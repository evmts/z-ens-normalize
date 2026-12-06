"""Run Z3 on each reviewed model and check its production source spans."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
NF = "src/nf/nf.zig"
ABI = "src/root_c.zig"
# Inclusive starts, exclusive ends. Each marker must uniquely identify its line.
SPANS = {
    "hangul_constants_and_predicate": (NF, "const S0:", "fn isAsciiOnly("),
    "hangul_compose": (NF, "    fn composePair(", "        // Table-based composition"),
    "hangul_decompose": (NF, "                } else if (isHangul(cp))",
                         "                    // Table lookup for decomposition"),
    "extension_guard": ("src/ensip15/ensip15.zig", "    fn checkLabelExtension(",
                        "    // Validation Functions - Methods"),
    "abi_allocate": (ABI, "export fn zens_alloc(", "/// Free a buffer allocated with zens_alloc"),
    "abi_release": (ABI, "export fn zens_dealloc(", "/// Normalize, writing the result struct"),
}
PROOFS = ("hangul_roundtrip", "label_extension", "abi_extent_32", "abi_extent_64")


def marker(lines, prefix):
    positions = [idx for idx, line in enumerate(lines) if line.startswith(prefix)]
    if len(positions) != 1:
        raise ValueError(f"expected one source marker {prefix!r}, found {len(positions)}")
    return positions[0]


def source_pins(root):
    pins = {}
    for name, (path, first, stop) in SPANS.items():
        lines = (root / path).read_bytes().decode().splitlines(keepends=True)
        start, end = marker(lines, first), marker(lines, stop)
        if end <= start:
            raise ValueError(f"invalid span {name}")
        pins[name] = hashlib.sha256("".join(lines[start:end]).encode()).hexdigest()
    return pins


def check_pins(root):
    expected = json.loads((HERE / "model_pins.json").read_text())
    observed = source_pins(root)
    if expected != observed:
        changed = sorted(k for k in expected.keys() | observed.keys()
                         if expected.get(k) != observed.get(k))
        raise ValueError(f"source pin drift: {', '.join(changed)}")


def mutation_test():
    # Change the allocation expression without changing its delimiting markers.
    import shutil
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        for path in {span[0] for span in SPANS.values()}:
            (root / path).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / path, root / path)
        abi = root / ABI
        abi.write_text(abi.read_text().replace("alloc(u8, @max(1, len))", "alloc(u8, len)"))
        try:
            check_pins(root)
        except ValueError as err:
            if str(err) == "source pin drift: abi_allocate":
                print("mutation detected: abi_allocate")
                return
            raise
        raise ValueError("allocation model accepted changed source")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="verify pins and solve all models (default)")
    mode.add_argument("--update-pins", action="store_true", help="record reviewed source spans")
    parser.add_argument("--self-test", action="store_true", help="also check rejection of a source mutation")
    args = parser.parse_args()
    if args.update_pins:
        (HERE / "model_pins.json").write_text(json.dumps(source_pins(ROOT), indent=2) + "\n")
        return
    check_pins(ROOT)
    proofs = HERE / "proofs"
    if {p.stem for p in proofs.glob("*.smt2")} != set(PROOFS):
        raise ValueError("missing or unregistered SMT proof")
    for name in PROOFS:
        proc = subprocess.run(["z3", "-T:30", str(proofs / f"{name}.smt2")],
                              capture_output=True, text=True, timeout=35, check=True)
        if proc.stderr or proc.stdout.splitlines() != ["sat", "unsat"]:
            raise ValueError(f"{name}: unexpected solver response {proc.stdout!r} {proc.stderr!r}")
        print(f"{name}: satisfiable domain, no counterexample")
    if args.self_test:
        mutation_test()
    print(f"SMT: {len(PROOFS)} proofs, {len(SPANS)} source pins")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        sys.exit(str(error))

#!/usr/bin/env python3
"""Compare the production Zig source, ownership operations and ABI to MEMORY.md."""
import argparse
from collections import Counter
import hashlib
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
# Retain string/character tokens (including multiline strings) in the hash but
# never interpret their contents as code. Strip comments and whitespace.
LEX = re.compile(r"""//[^\n]*|\\\\[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[\w@]+|[^\s]""")
OPERATIONS = set("""
alloc allocSentinel allocWithOptions alignedAlloc realloc remap resize create
dupe dupeZ free destroy deinit append appendSlice appendAssumeCapacity
ensureTotalCapacity ensureTotalCapacityPrecise ensureUnusedCapacity getOrPut
put putNoClobber toOwnedSlice print reset initCapacity insert fetchPut clone
""".split())


def production_tokens(path):
    tokens = iter(m[0] for m in LEX.finditer(path.read_text()) if not m[0].startswith("//"))
    for token in tokens:
        if token != "test":
            yield token
            continue
        for head in tokens:
            if head == "{":
                break
        else:
            raise ValueError(f"unterminated test declaration in {path}")
        depth = 1
        for body in tokens:
            depth += (body == "{") - (body == "}")
            if depth == 0:
                break
        else:
            raise ValueError(f"unterminated test body in {path}")


def inventory():
    for path in sorted((ROOT / "src").rglob("*.zig")):
        tokens = list(production_tokens(path))
        counts = Counter(
            name for before, name, after in zip(tokens, tokens[1:], tokens[2:])
            if before == "." and name in OPERATIONS and after == "("
        )
        exports = [name for a, b, name in zip(tokens, tokens[1:], tokens[2:])
                   if a == "export" and b == "fn"]
        operations = ", ".join(f"{name}×{n}" for name, n in sorted(counts.items()))
        # Hash every production token, including helper calls that may allocate
        # indirectly and ABI declarations whose implementation delegates.
        digest = hashlib.sha256("\0".join(tokens).encode()).hexdigest()
        yield f"| `{path.relative_to(ROOT)}` | `{digest}` | {operations or '—'} | {', '.join(exports) or '—'} |"
    header = ROOT / "include/z_ens_normalize.h"
    yield f"| `{header.relative_to(ROOT)}` | `{hashlib.sha256(header.read_bytes()).hexdigest()}` | C declarations | — |"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", action="store_true", help="print current rows for review")
    args = parser.parse_args()
    rows = list(inventory())
    if args.inventory:
        print("\n".join(rows))
        return
    doc = (ROOT / "MEMORY.md").read_text().splitlines()
    recorded = [line for line in doc if line.startswith(("| `src/", "| `include/"))]
    if recorded != rows:
        for row in rows:
            if row not in recorded:
                print("Review source or add audit entry:", row.split("|")[1].strip())
        raise SystemExit("Memory audit drift. Review ownership, then update the inventory.")
    print(f"{len(rows)} source and ABI entries match MEMORY.md")


if __name__ == "__main__":
    main()

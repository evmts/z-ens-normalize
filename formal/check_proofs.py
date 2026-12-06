"""Check public theorem dependencies and prohibit placeholders throughout the suite."""
import re
import subprocess
from pathlib import Path

root = Path(__file__).resolve().parent
modules = [root / "EnsNormFormal.lean", *sorted((root / "EnsNormFormal").rglob("*.lean"))]
theorems = []
for path in [*modules, root / "AsciiOracle.lean"]:
    source = path.read_text()
    if re.search(r"\b(?:sorry|admit|axiom)\b", source):
        raise SystemExit(f"{path.name}: forbidden proof placeholder or axiom declaration")
    theorems.extend(re.findall(r"^theorem\s+(\w+)", source, re.M))
if not theorems:
    raise SystemExit("no theorems found")

qualified = ["EnsNormFormal." + name for name in theorems]
commands = "\n".join(["import EnsNormFormal", *("#print axioms " + name for name in qualified)])
result = subprocess.run(["lake", "env", "lean", "--stdin"], cwd=root, input=commands,
                        text=True, stdout=subprocess.PIPE, check=True)
allowed = {"propext", "Classical.choice", "Quot.sound"}
for name in qualified:
    match = re.search(r"^'" + re.escape(name) +
                      r"' (?:does not depend on any axioms|depends on axioms: \[([^\]]*)\])$",
                      result.stdout, re.M)
    if not match:
        raise SystemExit(f"missing axiom report for {name}:\n{result.stdout}")
    dependencies = {dep.strip() for dep in (match[1] or "").split(",") if dep.strip()}
    if extra := dependencies - allowed:
        raise SystemExit(f"{name}: unexpected axioms {sorted(extra)}")

print(f"Audited {len(qualified)} public theorems in {len(modules)} proof modules")

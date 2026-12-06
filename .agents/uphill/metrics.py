import os
import subprocess
import sys

checks = {
    "memory-audit": ["scripts/check-memory-audit.py"],
    "smt-models": ["verify/smt/run_smt_suite.py", "--check", "--self-test"],
}

with open(os.environ["UPHILL_METRICS"], "a") as metrics:
    for name, args in checks.items():
        result = subprocess.run([sys.executable, *args])
        status = "pass" if result.returncode == 0 else "fail"
        print(f"{name} {args[0]} {status}", file=metrics)

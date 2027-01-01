#!/usr/bin/env python3
"""Build the testbench, run it with many seeds, and report pass or fail for each.

    python3 regress.py                   50 seeds on the real design
    python3 regress.py --seeds 200       more seeds
    python3 regress.py --bug NAME        plant a bug first; the testbench should catch it
    python3 regress.py --bug all         check that every planted bug is caught
"""
import argparse
import re
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
BUILD = Path(tempfile.gettempdir()) / "sv-fifo-build"   # make can't build in a path with spaces

# Each bug is one small edit to a copy of fifo.sv: (original text, broken text).
BUGS = {
    # in_ready stays high even when the FIFO is full
    "overflow": ("assign in_ready  = (count != (PTR_W+1)'(DEPTH));",
                 "assign in_ready  = 1'b1;"),
    # the read pointer moves even when out_ready is low
    "lostdata": ("if (do_read) begin",
                 "if (out_valid) begin"),
    # a read and a write in the same cycle is counted as only a write
    "wrongcount": ("2'b10:   count <= count + 1'b1;",
                   "2'b10, 2'b11: count <= count + 1'b1;"),
    # the FIFO says it is full with one slot still free
    "earlyfull": ("assign in_ready  = (count != (PTR_W+1)'(DEPTH));",
                  "assign in_ready  = (count != (PTR_W+1)'(DEPTH-1));"),
    # reset does nothing
    "noreset": ("if (rst) begin",
                "if (1'b0) begin"),
}


def build(bug):
    """Compile with Verilator and return the path of the simulation program."""
    out = BUILD / (bug or "good")
    out.mkdir(parents=True, exist_ok=True)
    source = (HERE / "fifo.sv").read_text()
    if bug:
        original, broken = BUGS[bug]
        if source.count(original) != 1:
            sys.exit(f"Can't plant '{bug}': its line in fifo.sv has changed")
        source = source.replace(original, broken)
    (out / "fifo.sv").write_text(source)

    cmd = ["env", "verilator", "--binary", "--assert", "--trace", "--top-module", "tb",
           "--Mdir", str(out / "obj"), str(HERE / "tb.sv"), str(out / "fifo.sv")]
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0:
        sys.exit(result.stdout + result.stderr)
    return out / "obj" / "Vtb"


def run_seeds(program, seeds):
    """Run every seed. Return the number of failures and which checks caught them."""
    failures, caught_by = 0, Counter()
    for seed in range(1, seeds + 1):
        result = subprocess.run([str(program), f"+seed={seed}"], capture_output=True, text=True)
        output = result.stdout + result.stderr
        # A pass needs a clean exit code and the PASS line.
        if result.returncode == 0 and "PASS" in output.splitlines():
            print(f"seed {seed:3}  pass")
            continue
        failures += 1
        found = re.search(r"([A-Z_]+): .*", output)
        caught_by[found.group(1) if found else "unknown"] += 1
        print(f"seed {seed:3}  FAIL  {found.group(0) if found else output.strip()[-200:]}")
        print(f"          replay: {program.as_posix()} +seed={seed} +trace")
    print(f"{seeds - failures} of {seeds} seeds passed")
    return failures, caught_by


def main():
    parser = argparse.ArgumentParser(description="Run the FIFO testbench with many seeds.")
    parser.add_argument("--seeds", type=int, default=50)
    parser.add_argument("--bug", choices=[*BUGS, "all"])
    args = parser.parse_args()

    if args.bug is None:
        failures, _ = run_seeds(build(None), args.seeds)
        return 1 if failures else 0

    missed = []
    for bug in BUGS if args.bug == "all" else [args.bug]:
        print(f"--- planted bug: {bug}")
        failures, caught_by = run_seeds(build(bug), args.seeds)
        print(f"caught by: {dict(caught_by)}\n")
        if failures == 0:
            missed.append(bug)
    if missed:
        print("NOT CAUGHT:", ", ".join(missed))
    return 1 if missed else 0


if __name__ == "__main__":
    sys.exit(main())

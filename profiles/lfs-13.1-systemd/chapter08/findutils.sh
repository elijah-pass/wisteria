#!/bin/bash
# LFS 13.1-systemd, section 8.63 — Findutils-4.11.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/findutils.html

# Locate searches a database maintained by updatedb. Store it in the
# FHS location rather than in the directory for immutable programs.
./configure --prefix=/usr --localstatedir=/var/lib/locate
make

# The unprivileged account needs to create its own test fixtures. Only
# change ownership inside the freshly extracted, verified package tree.
[[ $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
    step_fail 'Unexpected Findutils source directory.'
chown -R tester .

# -k continues into the final shell tests after a Gnulib failure. Keep
# the exit status from su separately from the status of the log writer.
results=$section4_test_results
if su tester -c "PATH=$PATH MAKEFLAGS=$MAKEFLAGS make check -k" 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P lib find xargs locate gnulib-tests tests -xdev -type f \
    \( -name '*.log' -o -name '*.trs' -o -name '*.sum' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# Findutils runs three DejaGNU suites and three Automake suites. Require
# each suite to finish with the pinned release's number of tests. The
# book documents one Greek locale regex failure, whose test compares
# case-insensitive matches with and without a fastmap lookup table.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/861-findutils-4.11.0
if ! python3 - "$results/native-reports" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
for tool, expected in (("find", 487), ("xargs", 96), ("locate", 32)):
    suite = root / tool / "testsuite" / tool
    summary = suite.with_suffix(".sum").read_text(errors="replace")
    log = suite.with_suffix(".log").read_text(errors="replace")
    for report in (summary, log):
        passes = re.findall(r"^# of expected passes\s+(\d+)$", report, re.M)
        if (passes != [str(expected)] or f"=== {tool} Summary ===" not in report
                or re.search(r"^(?:FAIL|XPASS|UNRESOLVED|ERROR|UNTESTED|UNSUPPORTED):", report, re.M)):
            sys.exit(f"Unexpected DejaGNU results: {tool}")
    print(f"{tool}: {expected} expected passes")

failed = False
for directory, expected in (("lib", 2), ("gnulib-tests", 424), ("tests", 29)):
    suite = root / directory
    counts = Counter()
    for report in suite.rglob("*.trs"):
        verdict, = re.findall(r"^:test-result: (\w+)$", report.read_text(), re.M)
        log = report.with_suffix(".log").read_text(errors="replace").splitlines()
        if verdict == "PASS":
            code = 0
        elif verdict == "SKIP":
            code = 77
        elif verdict == "FAIL" and report == root / "gnulib-tests/test-regex-el.trs":
            code = 1
            if not any(line.startswith("test-regex: fastmap mismatch:") for line in log):
                sys.exit("Unexpected Greek locale failure diagnostic.")
            failed = True
            print("Documented failure: test-regex-el")
        else:
            sys.exit(f"Unexpected Findutils outcome: {report} {verdict}")
        if not log[-1].startswith(verdict + " ") or not log[-1].endswith(f" (exit status: {code})"):
            sys.exit(f"Unexpected Findutils log: {report}")
        counts[verdict] += 1

    aggregate = (suite / "test-suite.log").read_text(errors="replace").split("\n\n")[1]
    totals = dict(re.findall(r"^# (\w+):\s*(\d+)$", aggregate, re.M))
    actual = {label: str(counts[label]) for label in ("PASS", "SKIP", "FAIL", "ERROR", "XFAIL", "XPASS")}
    actual["TOTAL"] = str(counts.total())
    print(directory, actual)
    if counts.total() != expected or not counts["PASS"] or totals != actual:
        sys.exit(f"Incomplete or inconsistent Findutils suite: {directory}")
if sys.argv[2:] != ["2" if failed else "0", "0"]:
    sys.exit("Findutils test status disagrees with the saved reports.")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Findutils test results require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"
make install

#!/bin/bash
# LFS 13.1-systemd, section 8.48 — Automake-1.18.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/automake.html

# Automake creates portable Makefile.in files for Autoconf to configure.
# Install its programs, macro collections and versioned documentation.
./configure --prefix=/usr --docdir=/usr/share/doc/automake-1.18.1
make

# The book allows overriding its suggested parallelism. The native
# runner's MAKEFLAGS already applies the selected job count, including
# an explicit -Jobs override from PowerShell. Keep all native reports
# because parallel console lines can be interleaved.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\ntest-jobs=%s\n' "${test_status[@]}" "${MAKEFLAGS#-j}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P t contrib/t -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +
if [[ -f test-suite.log && ! -L test-suite.log ]]; then
    cp -- test-suite.log "$results/native-reports/"
fi
if (( test_status[0] != 0 || test_status[1] != 0 )) || [[ ! -s test-suite.log ]]; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Automake test suite or log capture failed.'
fi

# Use the same three test directories and script suffixes as Automake's
# own test-list check. A .tap script can report multiple individual
# assertions, so reconcile every outcome in its .trs file with the
# suite's counters. Honour harness skips and expected failures while
# requiring a report for every pinned test script.
if ! python3 - <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

scripts = {
    script.with_suffix(".trs")
    for directory in (Path("t"), Path("t/pm"), Path("contrib/t"))
    for suffix in ("*.sh", "*.pl", "*.tap")
    for script in directory.glob(suffix)
}
reports = {
    report
    for directory in (Path("t"), Path("t/pm"), Path("contrib/t"))
    for report in directory.glob("*.trs")
}
if not scripts or scripts != reports:
    sys.exit(f"Missing or unexpected Automake reports: {sorted(scripts ^ reports)}")

counts = Counter()
for report in sorted(reports):
    log = report.with_suffix(".log")
    if log.is_symlink() or not log.is_file() or log.stat().st_size == 0:
        sys.exit(f"Missing Automake diagnostic: {log}")
    if report.is_symlink() or not report.is_file():
        sys.exit(f"Invalid Automake report type: {report}")
    entries = [
        line.removeprefix(":test-result: ")
        for line in report.read_text(errors="replace").splitlines()
        if line.startswith(":test-result: ")
    ]
    if not entries or any(entry not in {"PASS", "SKIP", "XFAIL"} for entry in entries):
        sys.exit(f"Automake result requires review: {report}")
    counts.update(entries)

labels = ("TOTAL", "PASS", "SKIP", "XFAIL", "FAIL", "XPASS", "ERROR")
summary = {}
# The aggregate is the first block after Automake's title. The remainder
# contains individual diagnostics, including nested sample suites that
# deliberately produce their own summaries and failing TAP records.
header, separator, details = Path("test-suite.log").read_text(errors="replace").partition("\n\n")
if not separator or "GNU Automake 1.18.1: ./test-suite.log" not in header:
    sys.exit("Missing Automake test-suite header.")
aggregate, separator, _ = details.partition("\n\n")
if not separator:
    sys.exit("Incomplete Automake aggregate report.")
for line in aggregate.splitlines():
    match = re.fullmatch(r"# (TOTAL|PASS|SKIP|XFAIL|FAIL|XPASS|ERROR):\s+(\d+)", line)
    if not match or match[1] in summary:
        sys.exit(f"Unexpected Automake summary row: {line}")
    summary[match[1]] = int(match[2])
counts["TOTAL"] = counts.total()
if not counts["PASS"] or summary != {label: counts[label] for label in labels}:
    sys.exit("Automake individual results disagree with the suite totals.")
print(f"test-scripts={len(reports)}")
for label in labels:
    print(f"{label}={summary[label]}")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Automake test dispositions require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

#!/bin/bash
# LFS 13.1-systemd, section 8.79 — Man-DB-2.13.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/man-db.html

# Man-DB indexes the manuals installed by earlier packages. Keep its
# configuration under /etc and give the system-wide cache to bin. Disable
# setuid so the man program runs with the caller's ordinary permissions.
# The optional browser and Groff preprocessors are configured by path
# for use if installed later.
./configure --prefix=/usr                         \
            --docdir=/usr/share/doc/man-db-2.13.1 \
            --sysconfdir=/etc                     \
            --disable-setuid                      \
            --enable-cache-owner=bin              \
            --with-browser=/usr/bin/lynx          \
            --with-vgrind=/usr/bin/vgrind         \
            --with-grap=/usr/bin/grap
make

# Capture the suite's exit code and tee's separately. PIPESTATUS changes
# after each shell command, so save both values immediately in either branch.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"

# Retain the script verdicts and diagnostics in their original subtrees.
# The Italian and main manual suites use some of the same filenames.
mkdir -m 0700 -- "$results/native-reports"
find -P src/tests man -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# The release's three Automake runs cover the programs, Italian manuals
# and main manuals. Match each script's PASS to its suite totals.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/877-man-db-2.13.1
if ! python3 -I - "$results/native-reports" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
if sys.argv[2:] != ["0", "0"]:
    sys.exit("Man-DB suite or log capture failed.")
for name, expected in (("src/tests", 32), ("man/it", 9), ("man", 12)):
    suite = root / name
    reports = [report for report in suite.rglob("*.trs")
               if name != "man" or (suite / "it") not in report.parents]
    for report in reports:
        verdicts = re.findall(r"^:test-result: (\w+)$", report.read_text(), re.M)
        log = report.with_suffix(".log")
        if verdicts != ["PASS"] or not log.is_file() or not log.stat().st_size:
            sys.exit(f"Missing or unexpected Man-DB test result: {report}")
    aggregate = (suite / "test-suite.log").read_text(errors="replace").split("\n\n")[1]
    counts = dict(re.findall(r"^# (\w+):\s*(\d+)$", aggregate, re.M))
    if len(reports) != expected or counts != {
        "TOTAL": str(expected), "PASS": str(expected), "SKIP": "0",
        "FAIL": "0", "XFAIL": "0", "XPASS": "0", "ERROR": "0",
    }:
        sys.exit(f"Incomplete Man-DB results: {name}")
    print(f"{name}: {expected} PASS")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Man-DB test results require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"
make install

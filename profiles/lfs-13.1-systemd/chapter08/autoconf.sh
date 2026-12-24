#!/bin/bash
# LFS 13.1-systemd, section 8.47 — Autoconf-2.73.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/autoconf.html

# Autoconf uses M4 and Perl to generate portable configure scripts.
# Build it in the system prefix now that both languages are installed.
./configure --prefix=/usr
make

# Autotest runs the tests using the TESTSUITEFLAGS passed by the native
# runner, and writes tests/testsuite.log as well as its console transcript.
# Preserve its native log and any per-case diagnostics before cleanup.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P tests -xdev -type f -name '*.log' \
    -exec cp --parents -t "$results/native-reports" -- {} +
if (( test_status[0] != 0 || test_status[1] != 0 )) || [[ ! -s tests/testsuite.log ]]; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Autoconf Autotest suite or log capture failed.'
fi

# The pinned test suite defines 629 numbered groups. Parallel results can
# finish in any order. Count all registered groups once and reconcile them
# with the harness's totals. The release can skip unavailable integrations
# and mark specific regression checks as expected failures.
if ! python3 - "$results/make-check.log" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

output = Path(sys.argv[1]).read_text(errors="replace").splitlines()
row = re.compile(r"^\s*(\d+):.*?\s+(ok|skipped \(.+\)|expected failure \(.+\))\s*$")
by_id = {}
counts = Counter()
for line in output:
    match = row.fullmatch(line)
    if match:
        number = int(match[1])
        if number in by_id:
            sys.exit(f"Duplicate Autoconf test result: {number}")
        outcome = match[2].split(" (", 1)[0]
        by_id[number] = outcome
        counts[outcome] += 1

expected = [
    (int(match[2]), bool(match[1]), match[3] == "behaved as expected")
    for line in output
    if (match := re.fullmatch(
        r"(All )?(\d+) tests? (behaved as expected|(?:was|were) successful)\.", line
    ))
]
skipped = [
    int(match[1]) for line in output
    if (match := re.fullmatch(r"(\d+) tests? (?:was|were) skipped\.", line))
]
completed = counts["ok"] + counts["expected failure"]
if (by_id.keys() != set(range(1, 630)) or not counts["ok"]
        or expected != [(completed, not counts["skipped"] and completed > 1,
                         bool(counts["expected failure"]))]
        or skipped != ([counts["skipped"]] if counts["skipped"] else [])):
    sys.exit("Autoconf results are incomplete or disagree with the Autotest totals.")
print(f'passed={counts["ok"]}\nexpected-failures={counts["expected failure"]}\nskipped={counts["skipped"]}')
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Autoconf test dispositions require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

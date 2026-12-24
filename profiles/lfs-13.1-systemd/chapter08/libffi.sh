#!/bin/bash
# LFS 13.1-systemd, section 8.51 — Libffi-3.8.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libffi.html

# Libffi describes calls to native code at runtime. Python's ctypes module
# will use it in this phase. The build and target share the same CPU, so
# native tuning is appropriate here. A build intended for another CPU
# would need a compatible architecture selected before configuration.
./configure --prefix=/usr    \
            --disable-static \
            --with-gcc-arch=native
make

# DejaGNU's make target can finish without running the tests if runtest
# is missing. Preserve both the individual results and the detailed log
# and require the full test suite to have run before installation.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P . -xdev -type f \( -name '*.sum' -o -name '*.log' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# The native x86_64 release run exercises all seven DejaGNU groups.
# Check the summary and detailed log together, including repeated runs
# of the same test with different optimization settings.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/849-libffi-3.8.0
if ! python3 - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

root = Path(sys.argv[1]) / 'native-reports/x86_64-pc-linux-gnu/testsuite'
groups = {'bhaible', 'call', 'closures', 'complex', 'go', 'threads', 'vector'}
expected = {f'libffi.{group}/{"closure" if group == "closures" else group}.exp' for group in groups}
reports = []
for suffix in ('sum', 'log'):
    path = root / f'libffi.{suffix}'
    if not path.is_file():
        sys.exit(f'Missing Libffi report: {path}')
    lines = path.read_text(errors='replace').splitlines()
    runs = [m[1] for line in lines if (m := re.match(r'^Running .*?/(libffi\.[^ ]+\.exp) \.\.\.$', line))]
    outcomes = Counter(line for line in lines if re.match(
        r'^(PASS|FAIL|XFAIL|XPASS|KFAIL|KPASS|UNRESOLVED|UNSUPPORTED|UNTESTED|ERROR):', line))
    if (Counter(runs) != Counter(expected) or any(not line.startswith('PASS:') for line in outcomes)
            or sum(outcomes.values()) != 2564
            or not any(line.strip() == '=== libffi Summary ===' for line in lines)
            or [line.split() for line in lines if line.startswith('# of ')] !=
               [['#', 'of', 'expected', 'passes', '2564']]):
        sys.exit(f'Incomplete or unexpected Libffi results in {path}')
    reports.append(outcomes)
if sys.argv[2:] != ['0', '0'] or reports[0] != reports[1]:
    sys.exit('Libffi test statuses or paired reports disagree.')
print('Libffi: seven DejaGNU groups, 2564 PASS')
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Libffi tests require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

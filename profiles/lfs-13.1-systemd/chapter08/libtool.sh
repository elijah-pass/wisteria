#!/bin/bash
# LFS 13.1-systemd, section 8.40 — Libtool-2.6.2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libtool.html

# Libtool provides a portable interface for compiling and linking code
# into libraries, including shared objects and loadable modules. It also
# installs libltdl, the helper library for loading modules at runtime.
./configure --prefix=/usr
make

# Preserve the complete Autotest suite and the small, separate Automake
# Gnulib suite. The Autotest tests expect some optional compilers and
# build utilities to be unavailable in the Chapter 8 installation order.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P tests gnulib-tests -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# The 187 Autotest test-group numbers are stable in Libtool 2.6.2. Match
# expected failures and skips to the numbered groups in the pinned LFS
# reference and require the harness to account for every group. In this
# phase Automake and Autoconf are not yet installed, and the platform is
# Linux with C/C++ enabled rather than a multi-language compiler setup.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/838-libtool-2.6.2
if ! python3 - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
import collections
import pathlib
import re
import sys

results = pathlib.Path(sys.argv[1])
valid = sys.argv[2:] == ['0', '0']
skip_groups = {26, 35, 48, 49, 50, 64, 65, 66, 67, 68, 69, 73, 80, 82, 86, 91,
               97, 98, 99, 100, 101, 102, 105, 123, 125, 165, 166, 167, 168, 169,
               170, 171, 173, 175, 176, 178, 179, 180, 184}
xfail_groups = {13, 14, 28, 29, 30, 31, 32, 33, 34, 36, 37, 38, 39, 40, 41, 42,
                43, 44, 45, 51, 52, 53, 54, 55, 93, 103, 108, 111, 112, 113, 115,
                116, 119, 126, 130, 131, 132, 133, 134, 135, 136, 137, 138, 139, 140,
                141, 142, 143, 144, 145, 146, 147, 148, 149, 150, 151, 152, 157, 158,
                159, 160, 161, 162, 163, 164, 174, 182, 183, 185}
output = (results / 'make-check.log').read_text(errors='replace').splitlines()
groups = collections.Counter()
outcomes = collections.Counter()
for line in output:
    match = re.match(r'^\s*(\d+):\s+(.*)$', line)
    if not match:
        continue
    number = int(match[1])
    groups[number] += 1
    item = re.search(r'\s+(ok|skipped \([^()]+\)|expected failure \([^()]+\))$', match[2])
    if item and item[1] == 'ok':
        outcomes['PASS'] += 1
    elif item and item[1].startswith('skipped ') and number in skip_groups:
        outcomes['SKIP'] += 1
        print(line)
    elif item and item[1].startswith('expected failure ') and number in xfail_groups:
        outcomes['XFAIL'] += 1
        print(line)
    else:
        print(f'Libtool Autotest result requires review: {line}')
        valid = False
expected = outcomes['PASS'] + outcomes['XFAIL']
if (groups != collections.Counter(range(1, 188)) or
        not (results / 'native-reports/tests/testsuite.log').is_file() or
        f'{expected} tests behaved as expected.' not in output or
        f'{outcomes["SKIP"]} tests were skipped.' not in output):
    print('Incomplete Libtool Autotest group records or summary.')
    valid = False
print('Libtool Autotest:', dict(outcomes))

# Automake writes .trs verdicts and the final exit status to each .log.
# Only the Git and CVS tests may skip in the reference Gnulib suite.
gnulib = results / 'native-reports/gnulib-tests'
cases = sorted(gnulib.glob('*.trs'))
outcomes = collections.Counter()
for case in cases:
    records = re.findall(r'^:test-result: (\w+)$', case.read_text(), re.M)
    log = case.with_suffix('.log')
    lines = log.read_text(errors='replace').splitlines() if log.is_file() else []
    name = case.stem
    if len(records) != 1 or not lines:
        print(f'Missing Libtool Gnulib evidence: {name}')
        valid = False
        continue
    result = records[0]
    outcomes[result] += 1
    accepted = (result == 'PASS' and lines[-1] == f'PASS {name} (exit status: 0)' or
                result == 'SKIP' and name in {'test-vc-list-files-git.sh', 'test-vc-list-files-cvs.sh'} and
                lines[-1] == f'SKIP {name} (exit status: 77)')
    if not accepted:
        print(f'Libtool Gnulib result requires review: {name} ({result})')
        valid = False
summary = gnulib / 'test-suite.log'
declared = dict(re.findall(r'^# (TOTAL|PASS|SKIP|XFAIL|FAIL|XPASS|ERROR):\s*(\d+)\s*$',
                           summary.read_text() if summary.is_file() else '', re.M))
actual = {key: str(outcomes[key]) for key in ('PASS', 'SKIP', 'XFAIL', 'FAIL', 'XPASS', 'ERROR')}
actual['TOTAL'] = str(sum(outcomes.values()))
if len(cases) != 6 or declared != actual:
    print('Incomplete Libtool Gnulib summary.')
    valid = False
print('Libtool Gnulib:', dict(outcomes))
sys.exit(0 if valid else 1)
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Libtool test suites failed or require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

# The only installed libltdl static archive is needed by the test suite.
# The book removes it once the suite and installation are complete.
rm -fv /usr/lib/libltdl.a

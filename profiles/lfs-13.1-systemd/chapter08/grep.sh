#!/bin/bash
# LFS 13.1-systemd, section 8.38 — Grep-3.12.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/grep.html

# The compatibility scripts egrep and fgrep still forward to grep -E and
# grep -F. Suppress their obsolete-command warning as required by the book,
# since later packages test their output with exact comparisons.
sed -i 's/echo/#echo/' src/egrep.sh
./configure --prefix=/usr
make

# Keep both the Grep and bundled Gnulib suites, including the per-test
# return records and corresponding diagnostic logs. PIPESTATUS captures
# the upstream test and the log writer separately, even on failure.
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

# The pinned x86_64 Linux reference runs 128 Grep cases and 315 Gnulib
# cases. Two upstream regex regressions are marked XFAIL by the pinned
# tests/Makefile.am. Resource-intensive, locale-dependent, Windows-only
# and version-control tests can report SKIP (Automake exit 77), but only
# the particular reference cases below are recognized automatically.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/836-grep-3.12
if ! python3 - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
import collections
import pathlib
import re
import sys

reports = pathlib.Path(sys.argv[1]) / 'native-reports'
valid = sys.argv[2:] == ['0', '0']
grep_skips = {
    '100k-entries', 'big-hole', 'big-match', 'long-line-vs-2GiB-read',
    'long-pattern-perf', 'many-regex-performance', 'mb-non-UTF8-performance', 'sjis-mb',
}
gnulib_skips = {
    'test-setlocale-w32', 'test-vc-list-files-git.sh', 'test-vc-list-files-cvs.sh',
    'test-windows-mutex-type', 'test-windows-recmutex-type',
    'test-windows-timedmutex-type', 'test-windows-timedrecmutex-type',
}
windows_case = re.compile(r'test-(?:c32rtomb|fnmatch|mbrtoc32|wcrtomb)-w32-[2-8]\.sh')
for directory, expected in (('tests', 128), ('gnulib-tests', 315)):
    root = reports / directory
    summary = root / 'test-suite.log'
    counters = collections.Counter()
    tests = sorted(root.rglob('*.trs'))
    for path in tests:
        name = path.relative_to(root).as_posix().removesuffix('.trs')
        # TEST_EXTENSIONS in tests/Makefile.am strips .pl from the report
        # basename. The driver's footer retains the registered script name.
        if directory == 'tests' and name == 'filename-lineno':
            name = 'filename-lineno.pl'
        records = re.findall(r'^:test-result: (\w+)$', path.read_text(), re.M)
        log = path.with_suffix('.log')
        lines = log.read_text(errors='replace').splitlines() if log.is_file() else []
        if len(records) != 1 or not lines:
            print(f'Missing or incomplete Grep test evidence: {directory}/{name}')
            valid = False
            continue
        outcome = records[0]
        counters[outcome] += 1
        known_skip = (name in grep_skips if directory == 'tests' else
                      name in gnulib_skips or bool(windows_case.fullmatch(name)))
        known_xfail = directory == 'tests' and name in {'glibc-infloop', 'triple-backref'}
        exit_code = None
        if outcome == 'PASS':
            exit_code = 0
        elif outcome == 'SKIP' and known_skip:
            exit_code = 77
        elif outcome == 'XFAIL' and known_xfail:
            exit_code = 1
        if exit_code is None or lines[-1] != f'{outcome} {name} (exit status: {exit_code})':
            print(f'Grep test requires review: {directory}/{name} ({outcome})')
            valid = False
        elif outcome != 'PASS':
            print(f'{directory}/{name}: {outcome} (exit status: {exit_code})')
    declared = dict(re.findall(r'^# (TOTAL|PASS|SKIP|XFAIL|FAIL|XPASS|ERROR):\s*(\d+)\s*$',
                               summary.read_text() if summary.is_file() else '', re.M))
    actual = {key: str(counters[key]) for key in ('PASS', 'SKIP', 'XFAIL', 'FAIL', 'XPASS', 'ERROR')}
    actual['TOTAL'] = str(sum(counters.values()))
    print(f'{directory}: {len(tests)} records, {dict(counters)}')
    if len(tests) != expected or declared != actual:
        print(f'Incomplete or inconsistent Grep summary: {directory}')
        valid = False
sys.exit(0 if valid else 1)
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Grep test suites failed or require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

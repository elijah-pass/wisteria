#!/bin/bash
# LFS 13.1-systemd, section 8.50 — Libelf from Elfutils-0.195.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libelf.html

# Elfutils includes many other ELF utilities and libraries. Build the
# common support code and Libelf first. The dummy client avoids a network
# dependency on the debuginfod service. -C selects a Makefile directory.
./configure --prefix=/usr        \
            --disable-debuginfod \
            --enable-libdebuginfod=dummy
make -C lib
make -C libelf

# The book's full suite also builds the remaining tools for testing.
# -k lets independent cases finish even if one target fails. Preserve the
# test logs and Automake result files before deciding whether to install.
results=$section4_test_results
if make -k check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P . -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# The pinned native configuration runs two single-case suites and a
# 260-case suite. Only the specific platform and feature skips in the
# release reference are expected. Exit 77 is Automake's skip convention.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/848-libelf-0.195
if ! python3 - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

reports = Path(sys.argv[1]) / 'native-reports'
known_skips = {
    'run-large-elf-file.sh', 'run-backtrace-native-biarch.sh',
    'run-backtrace-native-core-biarch.sh', 'run-backtrace-native-core.sh',
    'run-lfs-symbols.sh', 'run-eu-search-cfi.sh', 'run-eu-search-macros.sh',
    'run-eu-search-lines.sh', 'run-eu-search-die.sh',
}
valid = sys.argv[2:] == ['0', '0']
for directory, expected in [('libelf', 1), ('libdw', 1), ('tests', 260)]:
    root = reports / directory
    counts = Counter()
    cases = sorted(root.glob('*.trs'))
    for case in cases:
        name = case.stem
        records = re.findall(r'^:test-result: (\w+)$', case.read_text(), re.M)
        log = case.with_suffix('.log')
        lines = log.read_text(errors='replace').splitlines() if log.is_file() else []
        if records == ['PASS'] and lines and lines[-1] == f'PASS {name} (exit status: 0)':
            counts['PASS'] += 1
        elif (directory == 'tests' and name in known_skips and records == ['SKIP']
              and lines and lines[-1] == f'SKIP {name} (exit status: 77)'):
            counts['SKIP'] += 1
            print(f'{directory}/{name}: SKIP (exit status: 77)')
        else:
            print(f'{directory}/{name}: missing or unexpected evidence: {records}')
            valid = False
    summary = root / 'test-suite.log'
    entries = re.findall(r'^# (TOTAL|PASS|SKIP|XFAIL|FAIL|XPASS|ERROR):\s*(\d+)$',
                         summary.read_text() if summary.is_file() else '', re.M)
    declared = {key: int(value) for key, value in entries}
    actual = {key: counts[key] for key in ('PASS', 'SKIP', 'XFAIL', 'FAIL', 'XPASS', 'ERROR')}
    actual['TOTAL'] = sum(counts.values())
    if len(entries) != 7 or declared != actual or len(cases) != expected:
        print(f'Incomplete or inconsistent Elfutils suite: {directory}')
        valid = False
    print(f'{directory}: {dict(counts)}')
sys.exit(0 if valid else 1)
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Elfutils tests require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

# Only Libelf belongs in this installation. Supply its pkg-config metadata
# separately and remove the static archive created by the library target.
make -C libelf install
install -vm644 config/libelf.pc /usr/lib/pkgconfig
[[ -f /usr/lib/libelf.a && ! -L /usr/lib/libelf.a ]] || step_fail 'Unexpected Libelf archive.'
rm /usr/lib/libelf.a

#!/bin/bash
# LFS 13.1-systemd, section 8.53 — mpdecimal-4.0.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpdecimal.html

# Replace the temporary decimal libraries with the final native C and
# C++ implementations. Python uses the C library for its _decimal module.
./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/mpdecimal-4.0.1
make

# check_local selects the cases bundled in the archive. The other check
# target can fetch external data. Keep the suite's output and the two
# independent statuses, because a successful tee cannot prove make passed.
results=$section4_test_results
if make check_local 2>&1 | tee "$results/make-check-local.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-local-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"

# Both shared libraries run the same 15 decimal test files. The C++ API
# runs its 35 named cases twice, first directly and then using threads.
# Reconcile the transcript with the source registrations rather than
# accepting a single PASS marker from an incomplete run.
if ! python3 - "$results/make-check-local.log" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

log = Path(sys.argv[1]).read_text().splitlines()
if sys.argv[2:] != ['0', '0']:
    sys.exit('mpdecimal suite or log capture failed.')
files = re.findall(r'^Dectest:\s+(\S+)', Path('tests/additional.decTest').read_text(), re.M)
api = re.findall(r'\{\s*"([a-zA-Z0-9]+Test)",', Path('tests++/apitest.cc').read_text())
if len(files) != 15 or len(set(files)) != 15 or len(api) != 35 or len(set(api)) != 35:
    sys.exit('Unexpected mpdecimal test registrations.')
expected = Counter(files + api)
observed = Counter()
for line in log:
    match = re.fullmatch(r'(\S+) \.\.\. PASS', line)
    if match:
        observed[match[1]] += 1
    elif re.search(r'\b(?:FAIL|ERROR)\b', line):
        sys.exit(f'mpdecimal test requires review: {line}')
if observed != {case: 2 for case in expected}:
    sys.exit('mpdecimal case results do not match the two required runs.')
for mode in ('single thread', 'threaded'):
    if sum(line.strip() == f'Running API tests ({mode}) ...' for line in log) != 1:
        sys.exit(f'Missing or repeated mpdecimal API mode: {mode}')
print('C and C++ decimal case files: 15 each; C++ API cases: 35 per mode.')
print('Total passing results: 100')
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'mpdecimal local tests require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"
make install

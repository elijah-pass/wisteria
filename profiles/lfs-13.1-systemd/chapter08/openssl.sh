#!/bin/bash
# LFS 13.1-systemd, section 8.49 — OpenSSL-4.0.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/openssl.html

# OpenSSL's config script detects the native machine. Keep system settings
# under /etc/ssl, put the shared libraries in /usr/lib, and load the Zlib
# shared library installed earlier when compression support is requested.
./config --prefix=/usr         \
         --openssldir=/etc/ssl \
         --libdir=lib          \
         shared                \
         zlib-dynamic
make

# The Perl harness schedules tests separately from Make. Use the selected
# job count and keep both its console summary and raw TAP (Test Anything
# Protocol) output. PIPESTATUS distinguishes the test and capture exits.
results=$section4_test_results
jobs=${MAKEFLAGS#-j}
if HARNESS_JOBS=$jobs HARNESS_TAP_COPY="$results/tests.tap" make test 2>&1 |
    tee "$results/make-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-test-exit=%s\ntee-exit=%s\ntest-jobs=%s\n' "${test_status[@]}" "$jobs" > "$results/status.txt"

# OpenSSL 4.0.1 has no 30-test_afalg.t in the pinned archive. Require
# the actual registered files and their results, with no failure waiver.
# The non-FIPS build skips its separate preparation recipe, so that
# harness reports NOTESTS before the main harness reports PASS.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/847-openssl-4.0.1
if ! python3 - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

results = Path(sys.argv[1])
lines = (results / 'make-test.log').read_text(errors='replace').splitlines()
registered = {path.name for path in Path('test/recipes').glob('[0-9][0-9]-*.t')}
prep = '00-prep_fipsmodule_cnf.t'
known_skips = {
    prep, '01-test_fipsmodule_cnf.t', '02-test_windows_registry.t',
    '03-test_fipsinstall.t', '04-test_bio_tfo.t', '05-test_rc5.t',
    '15-test_lms_codecs.t', '20-test_cli_fips.t', '30-test_acvp.t',
    '30-test_lms.t', '30-test_pairwise_fail.t', '70-test_sslkeylogfile.t',
    '82-test_tfo_cli.t', '90-test_fipsload.t', '90-test_memfail.t',
    '95-test_external_cf_quiche.t', '95-test_external_ech_bssl.t',
    '95-test_external_ech_nss.t', '95-test_external_krb5.t',
    '95-test_external_oqsprovider.t', '95-test_external_pkcs11_provider.t',
    '95-test_external_pyca.t', '95-test_external_rpki-client-portable.t',
    '95-test_external_tlsfuzzer.t',
}
reports = Counter()
skips = set()
for line in lines:
    # The parallel harness may prefix completion lines with a timestamp.
    match = re.match(r'^(?:\[\d+:\d+:\d+\]\s+)?(\d\d-\S+\.t)\s+\.+\s+(ok\b|skipped: .+)', line)
    if match:
        name, result = match.groups()
        reports[name] += 1
        if result.startswith('skipped:'):
            skips.add(name)
            print(line)
totals = [tuple(map(int, m.groups())) for line in lines
          if (m := re.match(r'^Files=(\d+), Tests=(\d+),', line))]
if (sys.argv[2:] != ['0', '0'] or len(registered) != 364
        or reports != Counter(registered) or prep not in skips or skips - known_skips
        or len(totals) != 2 or totals[0] != (1, 0)
        or totals[1][0] != len(registered) - 1 or totals[1][1] <= 0
        or [line for line in lines if line.startswith('Result:')] != ['Result: NOTESTS', 'Result: PASS']
        or 'All tests successful.' not in lines or not (results / 'tests.tap').stat().st_size):
    sys.exit('OpenSSL test reports are incomplete or require review.')
print(f'files={totals[1][0]} assertions={totals[1][1]} skipped-files={len(skips) - 1}')
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'OpenSSL tests require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

# Clear INSTALL_LIBS to omit static archives. The ssl suffix keeps these
# manual pages distinct from unrelated manuals with the same names.
# The book's inventory also lists c_rehash and engines, but the pinned
# 4.0.1 source provides the rehash subcommand and ossl-modules instead.
make INSTALL_LIBS= MANSUFFIX=ssl install

# Version the documentation directory and include the optional sources
# and examples for study. Require a fresh destination before moving it.
[[ -d /usr/share/doc/openssl && ! -L /usr/share/doc/openssl &&
    ! -e /usr/share/doc/openssl-4.0.1 && ! -L /usr/share/doc/openssl-4.0.1 ]] ||
    step_fail 'Unexpected OpenSSL documentation layout.'
mv -v /usr/share/doc/openssl /usr/share/doc/openssl-4.0.1
cp -vfr doc/* /usr/share/doc/openssl-4.0.1

#!/bin/bash
# LFS 13.1-systemd, section 8.15 — Bc-7.0.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bc.html

# Configure the arithmetic language and its reverse-Polish calculator dc.
# CC selects the C99 language standard, -O3 enables optimization, and -r
# uses the newly installed Readline for terminal input. The book specifies
# -G to omit tests that require an already installed bc or dc to generate
# their reference data.
CC='gcc -std=c99' ./configure --prefix=/usr -G -O3 -r
make

# Bc has its own make test target. The scripts compare calculations and
# error handling against reference files. Keep the output and any test
# result files left behind by the scripts, including unsuccessful checks.
if make test 2>&1 | tee "$section4_test_results/make-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-test-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$section4_test_results/status.txt"
mkdir -m 0700 -- "$section4_test_results/native-reports"
find -P tests -xdev -type f \( -path 'tests/bc_outputs/*' -o -path 'tests/dc_outputs/*' \) \
    -exec cp --parents -t "$section4_test_results/native-reports" -- {} +
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Bc test suite or log capture failed.'

make install

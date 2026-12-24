#!/bin/bash
# LFS 13.1-systemd, section 8.8 — Xz-5.8.3.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/xz.html

# Build the XZ/LZMA tools and shared library in the standard /usr hierarchy.
# This package supports omitting the static library at configuration time.
# Keep its documentation together in a directory named for this release.
./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/xz-5.8.3
make

# Run the complete upstream test target. Automake saves an aggregate summary
# and per-test logs (.log) and result records (.trs). Save those even if make
# fails, and retain the relative paths with cp --parents for later inspection.
# pipefail makes the captured status reflect a failure of make or tee.
xz_check_status=0
make check 2>&1 | tee "$section4_test_results/make-check.log" || xz_check_status=$?
find -P tests -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$section4_test_results" -- {} +
printf 'make-check-pipeline-exit=%s\n' "$xz_check_status" > "$section4_test_results/status.txt"
(( xz_check_status == 0 )) || step_fail "Xz checks failed (status $xz_check_status)."
[[ -s $section4_test_results/tests/test-suite.log ]] ||
    step_fail 'Xz test suite summary was not produced.'
grep -Eq '^# PASS:[[:space:]]+[1-9][0-9]*$' "$section4_test_results/tests/test-suite.log" ||
    step_fail 'Xz test suite summary contains no passing tests.'

# Only install once the test runner has reported success.
make install

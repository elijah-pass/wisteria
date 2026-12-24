#!/bin/bash
# LFS 13.1-systemd, section 8.11 — File-5.48.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/file.html

# Configure the complete native File utility and its libmagic library.
# The build can now discover the final compression libraries and run its
# own File executable when producing the magic signature database.
./configure --prefix=/usr
make

# The upstream suite compares the classification of sample files against
# reference results. Its check-local target reports directly to the console.
# Save that output in the runner's private test-results directory. Capture
# PIPESTATUS immediately, since a successful tee must not hide a failed make.
if make check 2>&1 | tee "$section4_test_results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$section4_test_results/status.txt"
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'File test suite or log capture failed.'

make install

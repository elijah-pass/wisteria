#!/bin/bash
# LFS 13.1-systemd, section 8.6 — Zlib-1.3.2.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/zlib.html

# Configure the final compression library to use the target's standard
# installation prefix, then build both forms of the library and its test tools.
./configure --prefix=/usr
make

# The supplied check target exercises both the static and shared builds.
# tee keeps their output in the console log and a dedicated test log; the
# wrapper's pipefail setting also makes a failure on the make side fatal.
make check 2>&1 | tee "$section4_test_results/make-check.log"
grep -Fq '*** zlib test OK ***' "$section4_test_results/make-check.log" ||
    step_fail 'Zlib static-library test did not report success.'
grep -Fq '*** zlib shared test OK ***' "$section4_test_results/make-check.log" ||
    step_fail 'Zlib shared-library test did not report success.'

# Install the tested package, then remove the static archive as specified by
# the book. Programs should link to the installed shared library instead.
make install
rm -fv /usr/lib/libz.a

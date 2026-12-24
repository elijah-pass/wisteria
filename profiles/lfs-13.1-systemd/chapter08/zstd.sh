#!/bin/bash
# LFS 13.1-systemd, section 8.10 — Zstd-1.5.7.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/zstd.html

# The Zstd Makefile uses lowercase prefix for its installation directory.
# Build the library and command-line tools using the book's setting.
make prefix=/usr

# Some upstream checks intentionally attempt operations that should fail.
# The book distinguishes those diagnostics from an actual uppercase FAIL
# report. Require the check command's success and its final completion banner,
# and keep its output so any genuine test failure can be investigated.
make check 2>&1 | tee "$section4_test_results/make-check.log"
grep -Fxq 'All tests completed successfully' "$section4_test_results/make-check.log" ||
    step_fail 'Zstd checks did not report completion.'
if grep -Eq '(^|[^[:alnum:]_])FAIL([^[:alnum:]_]|$)' "$section4_test_results/make-check.log"; then
    step_fail 'Zstd checks reported an actual FAIL result.'
fi

# Install the tested library and tools, then remove the static archive. The
# shared library remains available for programs that link against Zstd.
make prefix=/usr install
rm -v /usr/lib/libzstd.a

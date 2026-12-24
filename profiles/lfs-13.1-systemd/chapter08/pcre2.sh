#!/bin/bash
# LFS 13.1-systemd, section 8.13 — Pcre2-10.47.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/pcre2.html

# Compile the Unicode-capable regular expression engine with all three
# code-unit widths (8, 16 and 32 bits) and just-in-time compilation. Link
# pcre2grep against Zlib and Bzip2 so it can search compressed files, and
# pcre2test against Readline for interactive editing and history.
./configure --prefix=/usr                       \
            --docdir=/usr/share/doc/pcre2-10.47 \
            --enable-unicode                    \
            --enable-jit                        \
            --enable-pcre2-16                   \
            --enable-pcre2-32                   \
            --enable-pcre2grep-libz             \
            --enable-pcre2grep-libbz2           \
            --enable-pcre2test-libreadline      \
            --disable-static
make

# Exercise the available matching modes, the JIT compiler and pcre2grep
# through the package's complete make check target. Capture both pipeline
# exit codes and copy the native Automake reports before deciding whether
# installation may proceed. The suite may leave raw outputs on a failure.
if make check 2>&1 | tee "$section4_test_results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$section4_test_results/status.txt"
mkdir -m 0700 -- "$section4_test_results/native-reports"
# -P and -type f select regular files without following symbolic links;
# --parents preserves the original relative report paths in the log tree.
find -P . -xdev -type f \( -name '*.log' -o -name '*.trs' -o \
    -path './testoutput[0-9]*/*' -o -name testtrygrep -o -name teststdout -o -name teststderrgrep \) \
    -exec cp --parents -t "$section4_test_results/native-reports" -- {} +
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Pcre2 test suite or log capture failed.'
[[ -s test-suite.log && ! -L test-suite.log ]] || step_fail 'Missing Pcre2 test summary.'

make install

#!/bin/bash
# LFS 13.1-systemd, section 8.14 — M4-1.4.21.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/m4.html

# Rebuild the macro processor for the final native system. Configure now
# probes the installed Glibc and can execute the resulting programs, so
# cross-compilation parameters and Chapter 6's cached answers are unnecessary.
./configure --prefix=/usr
make

# The native tests exercise both M4's macro language and its gnulib
# portability code. Keep the console output as well as Automake's test
# summary and per-test .log and .trs result files, even when make fails.
if make check 2>&1 | tee "$section4_test_results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$section4_test_results/status.txt"
mkdir -m 0700 -- "$section4_test_results/native-reports"
find -P tests -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$section4_test_results/native-reports" -- {} +
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'M4 test suite or log capture failed.'
[[ -s tests/test-suite.log && ! -L tests/test-suite.log ]] || step_fail 'Missing M4 test summary.'

make install

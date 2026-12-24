#!/bin/bash
# LFS 13.1-systemd, section 8.29 — Libxcrypt-4.5.2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libxcrypt.html

# Adjust the two uses of strchr for Glibc 2.43 and later, as specified in the
# book. The library provides password-hashing algorithms for Shadow and other
# system software. Enable the recommended strong hashes and Glibc-compatible
# algorithms, using the modern shared-library interface without legacy APIs.
sed -i '/strchr/s/const//' lib/crypt-{sm3,gost}-yescrypt.c
./configure --prefix=/usr               \
            --enable-hashes=strong,glibc \
            --enable-obsolete-api=no     \
            --disable-static             \
            --disable-failure-tokens
make

# The full upstream suite includes known-answer vectors, boundary conditions
# and error handling. Some vector tests are skipped when their algorithms are
# disabled by the selected hash/API settings. Preserve the detailed reports.
if make check 2>&1 | tee "$section4_test_results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$section4_test_results/status.txt"
mkdir -m 0700 -- "$section4_test_results/native-reports"
find -P test -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$section4_test_results/native-reports" -- {} +
if [[ -f test-suite.log && ! -L test-suite.log ]]; then
    cp -- test-suite.log "$section4_test_results/native-reports/"
fi
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Libxcrypt test suite or log capture failed.'
[[ -s test-suite.log ]] || step_fail 'Missing Libxcrypt test summary.'

# With static and obsolete APIs disabled, the pinned Makefile registers 52
# test programs. Require a report for every case, and rely on the harness's
# exit-77 skip status for tests of deliberately excluded features.
passed=0
skipped=0
for report in test/*.trs; do
    [[ -f $report && ! -L $report && -s ${report%.trs}.log ]] ||
        step_fail "Missing Libxcrypt test result: $report"
    case $(sed -n 's/^:test-result: //p' "$report") in
        PASS) passed=$((passed + 1)) ;;
        SKIP) skipped=$((skipped + 1)) ;;
        *) step_fail "Unexpected Libxcrypt test result: $report" ;;
    esac
done
(( passed > 0 && passed + skipped == 52 )) || step_fail 'Missing Libxcrypt configured test results.'
printf 'passed=%d\nskipped=%d\ndecision=accepted\n' "$passed" "$skipped" >> "$section4_test_results/status.txt"

make install

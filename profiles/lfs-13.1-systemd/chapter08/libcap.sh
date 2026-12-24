#!/bin/bash
# LFS 13.1-systemd, section 8.28 — Libcap-2.78.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libcap.html

# Linux capabilities split traditional superuser privileges into individually
# managed permissions. The library's Makefile normally installs static archives
# as well; remove only those installation lines. The lib=lib setting keeps the
# shared libraries in /usr/lib on the 64-bit LFS target.
sed -i '/install -m.*STA/d' libcap/Makefile
make prefix=/usr lib=lib

# The prescribed make test target runs Libcap and Libpsx library checks.
# It includes the threaded capability propagation and shared-library tests;
# the separately named sudotest target is outside the book's suite.
if make test 2>&1 | tee "$section4_test_results/make-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-test-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$section4_test_results/status.txt"
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Libcap test suite or log capture failed.'

# The pinned Makefiles invoke these commands when shared libraries and POSIX
# threads are enabled, as they are by default for this Linux build. Check the
# console report contains each invocation and the explicit completion markers.
# The two threaded tests run concurrently, so their command and diagnostic
# output can share a line. A successful make status plus the markers confirms
# the suite finished even when the invocation is not on a line of its own.
for program in cap_test psx_test libcap_psx_test weaver.so b219174; do
    grep -Fq "./$program" "$section4_test_results/make-test.log" ||
        step_fail "Missing Libcap test invocation: $program"
done
grep -Fq 'cap_test PASS' "$section4_test_results/make-test.log" &&
    grep -Fq './psx_test PASSED' "$section4_test_results/make-test.log" ||
    step_fail 'Missing Libcap or Libpsx test completion marker.'
grep -Eq '^\./libcap\.so[^[:space:]]*[[:space:]]+--summary$' "$section4_test_results/make-test.log" ||
    step_fail 'Missing Libcap shared-library summary test.'
grep -Eq '^\./libpsx\.so[^[:space:]]*$' "$section4_test_results/make-test.log" ||
    step_fail 'Missing Libpsx shared-library test.'
printf 'decision=accepted\n' >> "$section4_test_results/status.txt"

make prefix=/usr lib=lib install

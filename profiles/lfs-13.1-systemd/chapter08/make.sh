#!/bin/bash
# LFS 13.1-systemd, section 8.70 — Make-4.4.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/make.html

# Build the final Make with the temporary copy from Chapter 6. The tests
# invoke the new executable in this tree before it replaces /usr/bin/make.
./configure --prefix=/usr
make

# Permission tests need an unprivileged account. Give tester ownership
# of this extracted tree only. Pass the target PATH through su so that
# the test shell resolves the same tools as the build.
chown -R tester .
results=$section4_test_results
if su tester -c "PATH=$PATH make check" 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"

# The Makefile pipes its Perl driver through tee and writes the driver's
# exit status separately. Require both artifacts so a missing Perl driver
# cannot masquerade as a successful check.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/868-make-4.4.1
for report in test-suite.log tests/.test-result; do
    if [[ -f $report && ! -L $report ]]; then
        cp -- "$report" "$results/"
    fi
done
if (( test_status[0] != 0 || test_status[1] != 0 )) ||
    [[ ! -s $results/.test-result || $(<"$results/.test-result") != 0 ]] ||
    ! grep -Fx '1431 Tests in 133 Categories Complete ... No Failures :-)' \
        "$results/test-suite.log" > "$results/summary.txt"; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Make regression tests failed or have incomplete results.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

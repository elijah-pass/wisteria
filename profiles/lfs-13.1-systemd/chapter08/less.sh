#!/bin/bash
# LFS 13.1-systemd, section 8.45 — Less-704.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/less.html

# Less is the pager used by the upcoming Perl build. --sysconfdir keeps
# configuration such as the system-wide lesskey file under /etc.
./configure --prefix=/usr --sysconfdir=/etc
make

# The upstream check target rebuilds with LESSTEST support, then compares
# terminal output for the pinned .lt scenarios. The runner records the
# total and errors in its console output and removes its temporary data.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
expected_tests=$(find -P lesstest/lt -xdev -type f -name '*.lt' -printf '.' | wc -c)
if (( test_status[0] != 0 || test_status[1] != 0 || expected_tests == 0 )) ||
    ! grep -Fx "RAN  $expected_tests tests with 0 errors" "$results/make-check.log" > "$results/summary.txt"; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Less terminal tests failed or their result count differs from the pinned scenarios.'
fi
cat "$results/summary.txt"
printf 'decision=accepted\n' >> "$results/status.txt"

# Install following the book's build, check, and install sequence. This
# release installs lessecho and less-osc8-open in /usr/libexec.
make install

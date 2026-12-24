#!/bin/bash
# LFS 13.1-systemd, section 8.43 — Expat-2.8.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/expat.html

# Expat parses XML in a stream. Install its shared C library and the
# xmlwf checker under /usr, with a versioned directory for documentation.
./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/expat-2.8.3
make

# The upstream harness runs one executable, which exercises the parser
# across different chunk sizes and deferral modes. Preserve Automake's
# detailed report, including the parser's internal assertion count.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P tests -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +
if (( test_status[0] != 0 || test_status[1] != 0 )) ||
    [[ ! -s tests/test-suite.log || ! -f tests/runtests.trs || ! -s tests/runtests.log ]] ||
    [[ $(sed -n 's/^:test-result: //p' tests/runtests.trs) != PASS ]] ||
    ! grep -E '^100%: Checks: [1-9][0-9]*, Failed: 0$' tests/runtests.log > "$results/summary.txt"; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Expat tests failed or the parser assertion report is incomplete.'
fi
cat "$results/summary.txt"
printf 'decision=accepted\n' >> "$results/status.txt"

make install

# Include the book's optional HTML documentation and stylesheet. The
# installed documentation directory is already created by make install.
install -v -m644 doc/*.{html,css} /usr/share/doc/expat-2.8.3

#!/bin/bash
# LFS 13.1-systemd, section 8.19 — DejaGNU-1.6.3.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/dejagnu.html

# DejaGNU is a framework written in Tcl and Expect. Configure in a
# separate build directory as upstream recommends. makeinfo transforms
# its Texinfo documentation into HTML and plain-text versions; --no-split
# creates one HTML document instead of an index of separate pages.
mkdir -v build
cd build
../configure --prefix=/usr
makeinfo --html --no-split -o doc/dejagnu.html ../doc/dejagnu.texi
makeinfo --plaintext       -o doc/dejagnu.txt  ../doc/dejagnu.texi

# The source Makefile tests four groups through its own runtest program.
# make check can otherwise succeed if it could not invoke runtest at all.
# Save its output and every available top-level .sum and .log before
# judging the status, including artifacts from a failed test attempt.
results=$section4_test_results/dejagnu
mkdir -m 0700 -- "$results"
printf 'make-check-started=yes\n' > "$results/status.txt"
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[0]}" "${test_status[1]}" >> "$results/status.txt"
for tool in launcher libdejagnu report-card runtest; do
    for extension in sum log; do
        report=$tool.$extension
        if [[ -f $report && ! -L $report ]]; then
            cp -- "$report" "$results/$report"
        fi
    done
done

# Check the outer harness summaries, not the output of nested test cases
# which deliberately exercise error reporting. The ordinary framework
# outcomes XFAIL and UNSUPPORTED are distinct from unanticipated FAIL,
# XPASS, KPASS or UNRESOLVED results.
if (( test_status[0] != 0 || test_status[1] != 0 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'DejaGNU make check did not succeed.'
fi
for tool in launcher libdejagnu report-card runtest; do
    if [[ ! -s $results/$tool.sum || ! -s $results/$tool.log ]] ||
        ! grep -Fq "=== $tool Summary" "$results/$tool.sum" ||
        ! grep -Eq '^# of expected passes[[:space:]]+[1-9][0-9]*' "$results/$tool.sum" ||
        grep -Eq '^(FAIL|XPASS|KPASS|UNRESOLVED|ERROR):' "$results/$tool.sum"; then
        printf 'decision=review-required\n' >> "$results/status.txt"
        step_fail "DejaGNU $tool tests failed or are incomplete."
    fi
done
printf 'decision=accepted\n' >> "$results/status.txt"

# Install the framework, launcher and documentation for use by later
# Binutils and GCC test suites. install -d creates a directory, and -m
# specifies explicit permissions for the directory or installed files.
make install
install -v -dm755 /usr/share/doc/dejagnu-1.6.3
install -v -m644 doc/dejagnu.{html,txt} /usr/share/doc/dejagnu-1.6.3

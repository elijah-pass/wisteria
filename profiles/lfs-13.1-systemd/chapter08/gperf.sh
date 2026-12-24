#!/bin/bash
# LFS 13.1-systemd, section 8.42 — Gperf-3.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gperf.html

# Gperf generates a hash function and lookup table tailored to a fixed
# set of keywords, typically for parsers. Keep its HTML documentation
# under the release-specific directory named by the book.
./configure --prefix=/usr --docdir=/usr/share/doc/gperf-3.3
make

# The upstream check target runs both generated-code comparisons and
# compiled lookup tests. Save its command trace and the actual/expected
# output pairs. Copies outside the source tree survive package cleanup.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P tests -maxdepth 1 -type f \( -name '*.out' -o -name '*.exp' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# These 24 output comparisons are explicitly registered in the pinned
# tests/Makefile.in. Verify the bytes of every result, not merely the final
# make status. The SMTP tests exercise compiled, case-insensitive lookups
# without an output file; the suite runs the executable three ways.
checks=(c ada-res ada-pred modula pascal lang-utf8 lang-ucs2 c-parse objc chill
        cplusplus java modula2 test-4 gpc permut2 permut3 permutc2 charsets
        languages incomplete test-6 test-7 5000)
valid=1
for name in "${checks[@]}"; do
    actual=tests/$name.out
    expected=tests/$name.exp
    if [[ ! -f $actual || -L $actual || ! -f $expected || -L $expected ]] ||
       ! cmp -s -- "$actual" "$expected"; then
        printf 'Gperf output differs or is missing: %s\n' "$name"
        valid=0
    fi
done
smtp_runs=$(grep -Fxc './smtp' "$results/make-check.log" || :)
if (( test_status[0] != 0 || test_status[1] != 0 || valid != 1 || smtp_runs != 3 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Gperf test suite failed or is incomplete.'
fi
printf 'identical-output-pairs=%s\nsmtp-runs=%s\ndecision=accepted\n' "${#checks[@]}" "$smtp_runs" >> "$results/status.txt"

make install

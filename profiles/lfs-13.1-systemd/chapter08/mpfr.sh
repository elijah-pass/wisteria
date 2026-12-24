#!/bin/bash
# LFS 13.1-systemd, section 8.24 — MPFR-4.2.2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpfr.html

# MPFR builds on the installed GMP library to provide correctly rounded,
# multiple-precision floating-point arithmetic. Enable thread-local
# storage for its internal state, as required by the book.
./configure --prefix=/usr        \
            --disable-static     \
            --enable-thread-safe \
            --docdir=/usr/share/doc/mpfr-4.2.2
make
make html

# The book considers all 198 tests critical. Retain the actual make and
# tee exit codes and copy the native logs even when the suite fails.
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

# Count the individual Automake test result files, not pass messages
# duplicated in aggregate summaries. Every registered test must have
# passed and have a corresponding native log recording a zero exit.
mapfile -d '' -t test_reports < <(find -P tests -xdev -type f -name '*.trs' -print0)
passed=0
for report in "${test_reports[@]}"; do
    log=${report%.trs}.log
    outcome=$(sed -n 's/^:test-result: //p' "$report")
    if [[ $outcome == PASS && -s $log && ! -L $log ]] &&
       [[ $(tail -n 1 "$log") == 'PASS '*' (exit status: 0)' ]]; then
        ((passed += 1))
    else
        printf 'MPFR test requires review: %s (%s)\n' "$report" "$outcome" >&2
    fi
done
printf 'Expected tests: 198\nResult records: %s\nPASS: %s\n' "${#test_reports[@]}" "$passed" |
    tee "$results/summary.txt"
if (( test_status[0] != 0 || test_status[1] != 0 ||
      ${#test_reports[@]} != 198 || passed != 198 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'MPFR critical test suite failed or is incomplete.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install
make install-html

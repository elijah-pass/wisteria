#!/bin/bash
# LFS 13.1-systemd, section 8.23 — GMP-6.3.0.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gmp.html

# Fix the configure-time compiler probe for GCC 15 and later. The address
# /long long t1;/,+1 selects the matching line and the line that follows;
# the substitution uses (...) for the old-style function declaration.
sed -i '/long long t1;/,+1s/()/(...)/' configure

# Install both C and C++ arbitrary-precision arithmetic interfaces as
# shared libraries. GMP selects optimized assembly for the build CPU by
# default, as in the book. The later final GCC uses these libraries.
./configure --prefix=/usr    \
            --enable-cxx     \
            --disable-static \
            --docdir=/usr/share/doc/gmp-6.3.0
make
make html

# GMP's test suite is critical. Keep the console log, aggregate summaries
# and every individual Automake result and diagnostic before deciding
# whether to proceed. Capture both sides of the pipe immediately.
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

# The book requires at least 199 passing tests. This release registers
# 200 with the C++ interface enabled. The optional t-addaddmul test
# returns exit 77 (SKIP) if its particular native assembly routine is
# absent. Pair every .trs result with the exit status appended to its
# .log by Automake; do not count aggregate summaries as individual tests.
mapfile -d '' -t test_reports < <(find -P tests -xdev -type f -name '*.trs' -print0)
passed=0
skipped=0
invalid=0
for report in "${test_reports[@]}"; do
    log=${report%.trs}.log
    outcome=$(sed -n 's/^:test-result: //p' "$report")
    if [[ ! -s $log || -L $log ]]; then
        printf 'Missing GMP test diagnostic: %s\n' "$log" >&2
        invalid=1
        continue
    fi
    last_line=$(tail -n 1 "$log")
    if [[ $outcome == PASS && $last_line == 'PASS '*' (exit status: 0)' ]]; then
        ((passed += 1))
    elif [[ $outcome == SKIP && $report == tests/mpn/t-addaddmul.trs &&
            $last_line == 'SKIP '*' (exit status: 77)' ]]; then
        ((skipped += 1))
    else
        printf 'GMP test requires review: %s (%s)\n' "$report" "$outcome" >&2
        invalid=1
    fi
done
printf 'Expected tests: 200\nResult records: %s\nPASS: %s\nSKIP: %s\n' "${#test_reports[@]}" "$passed" "$skipped" |
    tee "$results/summary.txt"
if (( test_status[0] != 0 || test_status[1] != 0 || invalid != 0 ||
      ${#test_reports[@]} != 200 || passed < 199 || passed + skipped != 200 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    # The book describes rebuilding with --host=none-linux-gnu when an
    # illegal instruction confirms that GMP misidentified the CPU. Keep
    # this attempt and its checkpoint for review before changing the
    # selected implementation or retrying a failed critical test suite.
    if grep -Eqi 'Illegal instruction|SIGILL' "$results/make-check.log" ||
       grep -rEqi --include='*.log' 'Illegal instruction|SIGILL' "$results/native-reports"; then
        printf '%s\n' 'GMP reported a possible illegal instruction; review the book’s CPU misidentification workaround.' >&2
    fi
    step_fail 'GMP critical test suite failed or is incomplete.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install
make install-html

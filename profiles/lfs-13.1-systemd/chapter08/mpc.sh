#!/bin/bash
# LFS 13.1-systemd, section 8.25 — MPC-1.4.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpc.html

# MPC uses GMP and MPFR to represent complex numbers with arbitrary
# precision and controlled rounding. Build and document its shared
# library in the standard target installation directories.
./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/mpc-1.4.1
make
make html

# Run the upstream complex-arithmetic tests. Automake registers 75 in
# the pinned source's tests/Makefile.am. Preserve each result and log
# before checking completion so failures remain available after recovery.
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

# Each .trs is the machine-readable result of one test; its .log ends
# with the actual harness status and exit code. Require all 75 to agree
# and pass rather than accepting a partial test run or a successful tee.
mapfile -d '' -t test_reports < <(find -P tests -xdev -type f -name '*.trs' -print0)
passed=0
for report in "${test_reports[@]}"; do
    log=${report%.trs}.log
    outcome=$(sed -n 's/^:test-result: //p' "$report")
    if [[ $outcome == PASS && -s $log && ! -L $log ]] &&
       [[ $(tail -n 1 "$log") == 'PASS '*' (exit status: 0)' ]]; then
        ((passed += 1))
    else
        printf 'MPC test requires review: %s (%s)\n' "$report" "$outcome" >&2
    fi
done
printf 'Expected tests: 75\nResult records: %s\nPASS: %s\n' "${#test_reports[@]}" "$passed" |
    tee "$results/summary.txt"
if (( test_status[0] != 0 || test_status[1] != 0 ||
      ${#test_reports[@]} != 75 || passed != 75 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'MPC test suite failed or is incomplete.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install
make install-html

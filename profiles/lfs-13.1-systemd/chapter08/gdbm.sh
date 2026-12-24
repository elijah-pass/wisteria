#!/bin/bash
# LFS 13.1-systemd, section 8.41 — GDBM-1.26.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gdbm.html

# GDBM stores key/value records in disk-based hashed databases. Enable
# the shared compatibility library for applications using the older DBM
# interface as well as the modern GDBM API. Omit static library archives.
./configure --prefix=/usr    \
            --disable-static \
            --enable-libgdbm-compat
make

# The upstream Autotest suite exercises record operations, database
# conversion, file locking, compatibility calls and command-line tools.
# Its pinned configuration with libgdbm-compat has 38 groups, and each
# must report success. Preserve the detailed Autotest log as well.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P tests -xdev -type f -name '*.log' \
    -exec cp --parents -t "$results/native-reports" -- {} +

# Unlike Automake's parallel-tests driver, Autotest prints the numbered
# groups and its final summary. Check that the numbered success records
# account for exactly 1 through 38, with no duplicates or missing groups.
if (( test_status[0] != 0 || test_status[1] != 0 )) ||
   ! [[ -s tests/testsuite.log ]] ||
   ! grep -Fxq 'All 38 tests were successful.' "$results/make-check.log" ||
   ! awk '/^[[:space:]]*[0-9]+:/ { if ($NF != "ok") bad=1; id=$1; sub(/:$/, "", id); seen[id]++ }
        END { for (i=1; i<=38; i++) if (seen[i]!=1) bad=1; exit (bad || length(seen)!=38) }' "$results/make-check.log"; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'GDBM test suite failed or is incomplete.'
fi
printf 'passed=38\ndecision=accepted\n' >> "$results/status.txt"

make install

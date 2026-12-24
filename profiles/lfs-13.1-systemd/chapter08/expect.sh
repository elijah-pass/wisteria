#!/bin/bash
# LFS 13.1-systemd, section 8.18 — Expect-5.45.4.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/expect.html

results=$section4_test_results/expect
mkdir -m 0700 -- "$results"

# Expect communicates with interactive programs through pseudo-terminals.
# Verify that the private devpts mount works before building the package.
# Python's pty.spawn echoes a carriage return as well as a line feed, so
# remove carriage returns only for the output comparison.
python3 -c 'from pty import spawn; spawn(["echo", "ok"])' 2>&1 | tee "$results/pty.log"
[[ $(tr -d '\r' < "$results/pty.log") == ok ]] ||
    step_fail 'Expect requires a working pseudo-terminal in the chroot.'

# Apply the pinned compatibility patch for recent GCC releases. Tcl's
# installed configuration and private headers now live below /usr. Build
# a shared library without embedding build-time library search paths.
verify_source_input expect-5.45.4-gcc15-1.patch
patch -Np1 -i ../expect-5.45.4-gcc15-1.patch
./configure --prefix=/usr          \
            --with-tcl=/usr/lib     \
            --enable-shared         \
            --disable-rpath         \
            --mandir=/usr/share/man \
            --with-tclinclude=/usr/include
make

# Expect's Tcl harness catches errors while sourcing test files, so a
# successful make exit by itself is not enough. Preserve the complete
# output and require the summary for all 29 pinned test declarations in
# the seven test files. The book does not designate any expected failures.
printf 'make-test-started=yes\n' > "$results/status.txt"
if make test 2>&1 | tee "$results/make-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-test-exit=%s\ntee-exit=%s\n' "${test_status[0]}" "${test_status[1]}" >> "$results/status.txt"
if ! awk '
    /^all\.tcl:[[:space:]]+Total[[:space:]]+[0-9]+[[:space:]]+Passed[[:space:]]+[0-9]+[[:space:]]+Skipped[[:space:]]+[0-9]+[[:space:]]+Failed[[:space:]]+[0-9]+[[:space:]]*$/ {
        print
        summaries++
        if ($3 != 29 || $5 != 29 || $7 != 0 || $9 != 0) invalid = 1
    }
    END { if (summaries != 1 || invalid) exit 1 }
' "$results/make-test.log" | tee "$results/summary.txt" ||
    (( test_status[0] != 0 || test_status[1] != 0 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Expect test suite failed or did not produce a complete passing summary.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

# Install the executable, Tcl extension and C library. The relative link
# exposes the shared library in the standard linker search directory.
make install
ln -svf expect5.45.4/libexpect5.45.4.so /usr/lib

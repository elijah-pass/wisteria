#!/bin/bash
# LFS 13.1-systemd, section 8.31 — Gawk-5.4.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gawk.html

# Remove the extras subdirectory from the makefile template, matching the
# book's installation policy. Build natively against the final GMP and
# MPFR libraries, unlike the temporary cross-compiled Chapter 6 Gawk.
sed -i 's/extras//' Makefile.in
./configure --prefix=/usr
make

# Some tests exercise permissions, process ownership and file operations
# that behave differently as root. Transfer ownership only of this
# extracted source directory to the temporary tester account, and use
# Shadow's su to execute the prescribed full test target as that user.
# Explicitly pass the managed executable path and job settings while
# su sets the new user's account environment. Root's tee retains the
# test output in the private result directory, which tester cannot write.
[[ $(id -u tester) == 101 && $(id -g tester) == 101 ]] ||
    step_fail 'The temporary tester account is missing or has changed.'
[[ $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
    step_fail 'Unexpected Gawk source directory before test ownership change.'
chown -R tester .
results=$section4_test_results
if su tester -c "PATH=$PATH MAKEFLAGS=$MAKEFLAGS make check" 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"

# Gawk uses its own test harness rather than Automake .trs records. Its
# pass-fail target checks leftover _* result files and explicitly prints
# ALL TESTS PASSED or a failure count, while some tests are conditionally
# skipped by the pinned harness. Save any regular residual test files
# and available logs as root before checking the reported outcome.
mkdir -m 0700 -- "$results/native-reports"
find -P test -xdev -type f \( -name '_*' -o -name 'X_*' -o -name '*.log' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +
if (( test_status[0] != 0 || test_status[1] != 0 )) ||
   ! grep -Fxq 'ALL TESTS PASSED' "$results/make-check.log" ||
   grep -Eq '^[0-9]+ TESTS FAILED' "$results/make-check.log"; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Gawk test suite failed or did not report completion.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

# The versioned executable is supposed to be a hard link to the final
# gawk binary. Remove the existing temporary link first because upstream
# install would otherwise keep it when reinstalling the same version.
rm -f /usr/bin/gawk-5.4.1
make install
ln -sv gawk.1 /usr/share/man/man1/awk.1

# Include the book's optional documentation for the learning milestone.
# -D creates the destination directory and -t specifies it explicitly.
install -vDm644 doc/{awkforai.txt,*.{eps,pdf,jpg}} -t /usr/share/doc/gawk-5.4.1

#!/bin/bash
# LFS 13.1-systemd, section 8.16 — Flex-2.6.4.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/flex.html

# Configure the lexical scanner generator and its shared libfl library.
# --disable-static excludes the static version of the library; --docdir
# places the release's documentation in the standard versioned directory.
./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/flex-2.6.4
make

# The test suite generates and builds scanners from many kinds of input
# rules, then exercises those native executables. Save its console and
# detailed Automake result files before the source directory is removed.
if make check 2>&1 | tee "$section4_test_results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$section4_test_results/status.txt"
mkdir -m 0700 -- "$section4_test_results/native-reports"
find -P tests -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$section4_test_results/native-reports" -- {} +
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Flex test suite or log capture failed.'
[[ -s tests/test-suite.log && ! -L tests/test-suite.log ]] || step_fail 'Missing Flex test summary.'

make install

# Existing software sometimes calls lex, the traditional scanner generator.
# Flex uses its lexical compatibility mode when invoked with that name.
# Relative symlinks keep the command and its manual page in their directories.
ln -sv flex   /usr/bin/lex
ln -sv flex.1 /usr/share/man/man1/lex.1

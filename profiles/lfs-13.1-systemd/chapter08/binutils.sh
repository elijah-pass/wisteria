#!/bin/bash
# LFS 13.1-systemd, section 8.22 — Binutils-2.47.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/binutils.html

# Build the final native assembler, linker and tools in a separate directory.
# The default linker is BFD, with plugin support for GCC's later LTO work.
# Use the system Zlib and the shared library configuration from the book.
# Restrict implicit library searching to /usr/lib so a misplaced lib64
# library cannot hide a target filesystem layout error.
mkdir -v build
cd build
../configure --prefix=/usr                \
             --sysconfdir=/etc            \
             --enable-ld=default          \
             --enable-plugins             \
             --enable-shared              \
             --disable-werror             \
             --enable-64-bit-bfd          \
             --enable-new-dtags           \
             --with-system-zlib           \
             --with-lib-path=/usr/lib     \
             --enable-default-hash-style=gnu

# tooldir tells the native installation to use /usr instead of creating
# a separate cross-toolchain directory named after the target triplet.
make tooldir=/usr

# The prescribed full test suite continues across individual failures with
# make -k. The helper collects the detailed DejaGNU and other harness logs
# and verifies the results before permitting the installation to proceed.
source /.wisteria-step/binutils-tests.sh
run_binutils_tests

make tooldir=/usr install

# The book removes these unnecessary static versions and profiling-tool
# documentation at this step. The shared libraries and executable debug
# symbols retain the package's normal build-time settings.
rm -fv /usr/lib/lib{bfd,ctf,ctf-nobfd,gprofng,opcodes,sframe}.a
if [[ -e /usr/share/doc/gprofng || -L /usr/share/doc/gprofng ]]; then
    [[ -d /usr/share/doc/gprofng && ! -L /usr/share/doc/gprofng &&
        $(readlink -e -- /usr/share/doc/gprofng) == /usr/share/doc/gprofng ]] ||
        step_fail 'Unexpected installed gprofng documentation directory.'
    rm -rfv --one-file-system --preserve-root=all -- /usr/share/doc/gprofng
fi

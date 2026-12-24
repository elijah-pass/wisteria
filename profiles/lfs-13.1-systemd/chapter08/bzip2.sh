#!/bin/bash
# LFS 13.1-systemd, section 8.7 — Bzip2-1.0.8.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bzip2.html

# Apply the pinned documentation patch after checking its source checksum.
# The relative symbolic links work even if the system is mounted elsewhere.
# In the first sed expression, \1 reproduces the captured ln command and
# removes the absolute prefix. The second substitution fixes the man directory.
verify_source_input bzip2-1.0.8-install_docs-1.patch
patch -Np1 -i ../bzip2-1.0.8-install_docs-1.patch
sed -i 's@\(ln -s -f \)$(PREFIX)/bin/@\1@' Makefile
sed -i 's@(PREFIX)/man@(PREFIX)/share/man@g' Makefile

# This package supplies a separate Makefile for its position-independent
# shared library and the dynamically linked bzip2 executable. Clean the
# intermediate objects before the normal build, as the two use different flags.
make -f Makefile-libbz2_so
make clean

# The default Makefile target also runs its test target, which compares
# compression and decompression of three known samples byte-for-byte. Preserve
# that combined build and test output before installing the package.
make 2>&1 | tee "$section4_test_results/make-and-test.log"
grep -Fq "If you got this far and the 'cmp's didn't complain" \
    "$section4_test_results/make-and-test.log" ||
    step_fail 'Bzip2 sample tests did not report completion.'

# Install the programs and headers, then place the shared library in /usr/lib.
# cp -a preserves the versioned symbolic link produced by the shared build.
make PREFIX=/usr install
cp -av libbz2.so.* /usr/lib
ln -sfv libbz2.so.1.0.8 /usr/lib/libbz2.so

# Supply the additional library name used by some applications. The book
# documents that both names refer to the same library ABI in this case.
ln -sfv libbz2.so.1.0.8 /usr/lib/libbz2.so.1

# Replace the statically linked executable and the duplicate copies installed
# by the normal Makefile with the shared build and relative symbolic links.
cp -v bzip2-shared /usr/bin/bzip2
for bzip2_link in /usr/bin/{bzcat,bunzip2}; do
    ln -sfv bzip2 "$bzip2_link"
done
rm -fv /usr/lib/libbz2.a

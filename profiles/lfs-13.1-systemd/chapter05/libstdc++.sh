#!/bin/bash
# LFS 13.1-systemd, section 5.6: Libstdc++ from GCC-16.2.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/gcc-libstdc%2B%2B.html
# Start with a fresh GCC source tree. The C++ standard library could not be
# built during GCC pass 1 because the target C library did not yet exist.

mkdir -v build
cd build

# Configure just the libstdc++ subproject. The build runs on Debian but the
# library will run on LFS. Use the cross gcc frontend for C++ code so the
# linker does not try to link the as-yet-uninstalled libstdc++ via g++.
#
# Skip multilib, localization and precompiled headers for this temporary
# library. Match the location of the included C++ headers to the GCC pass 1
# cross compiler's sysroot-relative search path.
../libstdc++-v3/configure       \
    --host="$LFS_TGT"          \
    --build="$(../config.guess)" \
    CXX="$LFS_TGT-gcc"         \
    --prefix=/usr              \
    --disable-multilib         \
    --disable-nls              \
    --disable-libstdcxx-pch    \
    --with-gxx-include-dir="/tools/$LFS_TGT/include/c++/16.2.0"

make
make DESTDIR="$LFS" install

# Libtool archive (.la) files can direct later cross builds to the host's
# libraries. Drop the four specified archives; brace expansion generates
# the individual names, including libstdc++ itself and its variants.
rm -v "$LFS/usr/lib"/lib{stdc++{,exp,fs},supc++}.la

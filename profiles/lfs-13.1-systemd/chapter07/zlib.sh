#!/bin/bash
# LFS 13.1-systemd, section 7.10 — Zlib-1.3.2.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/zlib.html

# Zlib provides compression routines used by other programs. Configure and
# install its native library and development headers under /usr in the target.
./configure --prefix=/usr
make
make install

# The temporary system needs Zlib's shared library. Remove the static archive
# as required by the book. -f accepts an absent file and -v reports its removal.
rm -fv /usr/lib/libz.a

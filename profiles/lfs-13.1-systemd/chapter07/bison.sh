#!/bin/bash
# LFS 13.1-systemd, section 7.8 — Bison-3.8.2.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/bison.html

# Bison generates parser code from a grammar description. Configure its
# installation under /usr and place the documentation in a directory named
# for this package version, matching the layout used by the LFS book.
./configure --prefix=/usr \
            --docdir=/usr/share/doc/bison-3.8.2

# Build and install directly into the chroot's filesystem with native tools.
make
make install

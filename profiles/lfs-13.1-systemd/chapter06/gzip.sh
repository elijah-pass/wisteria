#!/bin/bash
# LFS 13.1-systemd, section 6.11 — Gzip-1.14.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/gzip.html

# The book specifies the target tuple and final installation prefix for
# the gzip compression utilities. Configure determines the build machine.
./configure --prefix=/usr --host="$LFS_TGT"

make
# Stage the installation in the target root so those final paths will
# resolve after Chapter 7 enters the chroot.
make DESTDIR="$LFS" install

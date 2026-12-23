#!/bin/bash
# LFS 13.1-systemd, section 6.15 — Tar-1.35.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/tar.html

# Cross-compile the archive utility that will unpack the remaining source
# packages inside the target chroot.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)"

make
make DESTDIR="$LFS" install

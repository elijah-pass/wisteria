#!/bin/bash
# LFS 13.1-systemd, section 6.14 — Sed-4.10.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/sed.html

# Build the stream editor for use by configure scripts and other text
# processing tasks once we enter the target system.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)"

make
make DESTDIR="$LFS" install

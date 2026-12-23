#!/bin/bash
# LFS 13.1-systemd, section 6.13 — Patch-2.8.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/patch.html

# Cross-compile the patch utility needed to apply source changes during
# later builds. --build describes the machine doing this compilation.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)"

make
make DESTDIR="$LFS" install

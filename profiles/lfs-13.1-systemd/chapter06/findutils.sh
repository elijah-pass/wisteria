#!/bin/bash
# LFS 13.1-systemd, section 6.8 — Findutils-4.11.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/findutils.html

# Configure find and its related utilities for the target. localstatedir
# selects the conventional location for the locate database at runtime.
./configure --prefix=/usr \
    --localstatedir=/var/lib/locate \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)"

make
make DESTDIR="$LFS" install

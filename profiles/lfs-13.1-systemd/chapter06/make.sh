#!/bin/bash
# LFS 13.1-systemd, section 6.12 — Make-4.4.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/make.html

# Use the host's build tools to cross-compile GNU Make so it will be
# available inside the target for later package builds.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)"

make
make DESTDIR="$LFS" install

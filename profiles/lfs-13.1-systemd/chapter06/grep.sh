#!/bin/bash
# LFS 13.1-systemd, section 6.10 — Grep-3.12.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/grep.html

# The build system identifies Debian via config.guess. --host specifies
# the target tuple, selecting the cross-compiler for the search utilities.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(./build-aux/config.guess)"

make
# Install the target executables in their eventual /usr paths under $LFS.
make DESTDIR="$LFS" install

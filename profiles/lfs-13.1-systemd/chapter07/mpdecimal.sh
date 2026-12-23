#!/bin/bash
# LFS 13.1-systemd, section 7.11 — mpdecimal-4.0.1.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/mpdecimal.html

# Build the arbitrary-precision decimal libraries Python needs. Install
# them under /usr inside the chroot, omit static archives, and place the
# documentation in the versioned directory specified by the book.
./configure --prefix=/usr \
    --disable-static \
    --docdir=/usr/share/doc/mpdecimal-4.0.1

make
make install

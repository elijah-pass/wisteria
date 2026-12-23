#!/bin/bash
# LFS 13.1-systemd, section 6.16 — Xz-5.8.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/xz.html

# Cross-compile Xz and its compression library. Disable static libraries
# and use the versioned documentation directory specified by the book.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)" \
    --disable-static \
    --docdir=/usr/share/doc/xz-5.8.3

make
make DESTDIR="$LFS" install

# Remove the libtool metadata archive that can interfere with the remaining
# cross-compiled packages. The shared liblzma library stays available.
rm -v "$LFS/usr/lib/liblzma.la"

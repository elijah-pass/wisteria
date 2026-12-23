#!/bin/bash
# LFS 13.1-systemd, section 6.9 — Gawk-5.4.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/gawk.html

# Edit the makefile template to omit extras that the temporary tools do
# not need. sed's -i option applies the substitution directly to the file.
sed -i 's/extras//' Makefile.in

# Configure GNU Awk for the intended target tuple, then build and install
# under the named LFS root.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)"

make
make DESTDIR="$LFS" install

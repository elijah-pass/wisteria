#!/bin/bash
# LFS 13.1-systemd, section 6.4 — Bash-5.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/bash.html

# Identify the machine running configure and the target that will run Bash.
# Use Glibc's memory allocator and place documentation under its versioned
# directory in /usr/share/doc.
./configure --prefix=/usr \
    --build="$(sh support/config.guess)" \
    --host="$LFS_TGT" \
    --without-bash-malloc \
    --docdir=/usr/share/doc/bash-5.3

make
make DESTDIR="$LFS" install

# The existing target /bin links into /usr/bin. Create the relative sh
# link there so programs using /bin/sh will find the newly built Bash.
ln -sv bash "$LFS/bin/sh"

#!/bin/bash
# LFS 13.1-systemd, section 6.5 — Coreutils-9.11.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/coreutils.html

# Build the standard command-line utilities for the target system. Enable
# hostname explicitly because the Perl test suite later uses this program.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)" \
    --enable-install-program=hostname

make
make DESTDIR="$LFS" install

# Some programs expect chroot in the system-administration directory, so
# move it there. Move its manual page from section 1 (user commands) to
# section 8 (administration), then edit the section recorded in that page.
mv -v "$LFS/usr/bin/chroot" "$LFS/usr/sbin"
mkdir -pv "$LFS/usr/share/man/man8"
mv -v "$LFS/usr/share/man/man1/chroot.1" "$LFS/usr/share/man/man8/chroot.8"
sed -i 's/"1"/"8"/' "$LFS/usr/share/man/man8/chroot.8"

#!/bin/bash
# LFS 13.1-systemd, section 6.3 — Ncurses-6.6.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/ncurses.html

# Build tic for the current host first. This utility compiles terminal
# descriptions during the target build and must run in Debian. pushd saves
# the current directory, and popd returns to it when this build is done.
mkdir build
pushd build
  ../configure --prefix="$LFS/tools" AWK=gawk
  # -C selects the directory in which make runs. Build the generated
  # headers before the tic program that needs them.
  make -C include
  make -C progs tic
  # The clean LFS environment searches tools/bin before the host programs.
  install progs/tic "$LFS/tools/bin"
popd

# Cross-compile the target library. Keep man pages uncompressed, select
# shared C and C++ libraries, and omit static, debug, and Ada libraries.
# Disabling stripping prevents host strip from touching target binaries;
# AWK explicitly selects GNU Awk for configure and the build.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(./config.guess)" \
    --mandir=/usr/share/man \
    --with-manpage-format=normal \
    --with-shared \
    --without-normal \
    --with-cxx-shared \
    --without-debug \
    --without-ada \
    --disable-stripping \
    AWK=gawk

make
make DESTDIR="$LFS" install

# Some later packages look for libncurses.so. Link that name to the
# wide-character library, and make curses.h always use its data layout.
# -s creates a symbolic link and -v reports the link that was created.
ln -sv libncursesw.so "$LFS/usr/lib/libncurses.so"
sed -e 's/^#if.*XOPEN.*$/#if 1/' -i "$LFS/usr/include/curses.h"

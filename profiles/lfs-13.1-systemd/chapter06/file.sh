#!/bin/bash
# LFS 13.1-systemd, section 6.7 — File-5.48.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/file.html

# Compile a matching host executable to generate the magic signature
# database. Disable optional libraries so this temporary utility works
# even if Debian has those runtime libraries without development headers.
mkdir build
pushd build
  ../configure --disable-bzlib \
      --disable-libseccomp \
      --disable-xzlib \
      --disable-zlib
  make
popd

# Cross-compile File for the target, telling the build to use the host-native
# tool from above whenever it generates the database. $(pwd) captures the
# absolute source directory so the path works from nested make directories.
./configure --prefix=/usr --host="$LFS_TGT" --build="$(./config.guess)"
make FILE_COMPILE="$(pwd)/build/src/file"
make DESTDIR="$LFS" install

# The libtool archive contains library-linking metadata that may interfere
# with later cross-compilation. The shared library itself remains installed.
rm -v "$LFS/usr/lib/libmagic.la"

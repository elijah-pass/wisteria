#!/bin/bash
# LFS 13.1-systemd, section 6.17 — Binutils-2.47, pass 2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/binutils-pass2.html

# The bundled libtool can inadvertently search libraries from Debian
# while linking against bundled libiberty and zlib. Apply the book's
# version-specific substitution on line 6031 of ltmain.sh to fix this.
sed '6031s/$add_dir//' -i ltmain.sh

mkdir -v build
cd build

# This pass cross-compiles tools that will themselves run inside LFS.
# Enable shared libraries and 64-bit BFD support. The new-dtags and GNU
# hash settings control the dynamic-search tags and lookup table used for
# linked executables. Skip internationalization, gprofng, and fatal warnings.
../configure \
    --prefix=/usr \
    --build="$(../config.guess)" \
    --host="$LFS_TGT" \
    --disable-nls \
    --enable-shared \
    --enable-gprofng=no \
    --disable-werror \
    --enable-64-bit-bfd \
    --enable-new-dtags \
    --enable-default-hash-style=gnu

make
make DESTDIR="$LFS" install

# Remove the unneeded static libraries and libtool metadata. Bash expands
# the two brace expressions into one argument per library and extension.
rm -v "$LFS"/usr/lib/lib{bfd,ctf,ctf-nobfd,opcodes,sframe}.{a,la}

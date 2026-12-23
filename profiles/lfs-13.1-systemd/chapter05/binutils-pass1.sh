#!/bin/bash
# LFS 13.1-systemd, section 5.2: Binutils-2.47, pass 1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/binutils-pass1.html
# The runner extracts the verified archive and enters its source directory
# before sourcing this recipe as lfs in the Chapter 4 environment.

# Binutils is the first tool in the new toolchain. Building out of tree
# keeps the generated files separate from the original source files.
mkdir -v build
cd build

# Install these cross tools under $LFS/tools. The sysroot makes the linker
# look beneath $LFS for target system files, and the target triplet tells
# Binutils to generate object code for the emerging LFS system.
#
# Skip localization and gprofng profiling support for the temporary tools.
# Disable treating host compiler warnings as fatal. New ELF dynamic tags
# give shared libraries RUNPATH behavior, and the GNU hash style gives
# the eventual Glibc dynamic linker an efficient symbol lookup table.
../configure --prefix="$LFS/tools" \
             --with-sysroot="$LFS" \
             --target="$LFS_TGT"   \
             --disable-nls        \
             --enable-gprofng=no  \
             --disable-werror     \
             --enable-new-dtags   \
             --enable-default-hash-style=gnu

# The configured cross linker, assembler, and related tools are installed
# directly in $LFS/tools. Subsequent compiler builds use these versions.
make
make install

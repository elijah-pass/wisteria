#!/bin/bash
# LFS 13.1-systemd, section 5.3: GCC-16.2.0, pass 1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/gcc-pass1.html

# GCC needs three libraries for arithmetic with multiple precision numbers.
# Extract their source archives within the GCC source directory and rename
# them to the names GCC's build system recognizes automatically. Each
# archive is in $LFS/sources, the parent directory of this source tree.
tar -xf ../mpfr-4.2.2.tar.xz
mv -v mpfr-4.2.2 mpfr
tar -xf ../gmp-6.3.0.tar.xz
mv -v gmp-6.3.0 gmp
tar -xf ../mpc-1.4.1.tar.xz
mv -v mpc-1.4.1 mpc

# On an x86_64 host, LFS installs the 64-bit libraries in lib. Change the
# matching m64= line accordingly. -i.orig edits the file in place while
# keeping the original beside it with an .orig suffix for inspection.
case $(uname -m) in
    x86_64)
        sed -e '/m64=/s/lib64/lib/' -i.orig gcc/config/i386/t-linux64
        ;;
esac

mkdir -v build
cd build

# Build a cross compiler against the future target Glibc version. We do not
# yet have its headers or libraries, so --with-newlib suppresses libc-dependent
# code in libgcc and --without-headers prevents GCC looking for target headers.
# The sysroot and prefix connect GCC to the cross-toolchain installed in the
# preceding Binutils pass.
#
# PIE and stack-protector defaults anticipate the final system's compiler.
# The remaining switches disable header fixing, localization, shared and
# 32-bit libraries, threading and optional libraries that are not yet usable.
# Restrict this bootstrap compiler to the C and C++ frontends needed by LFS.
../configure                  \
    --target="$LFS_TGT"       \
    --prefix="$LFS/tools"     \
    --with-glibc-version=2.44 \
    --with-sysroot="$LFS"     \
    --with-newlib             \
    --without-headers         \
    --enable-default-pie      \
    --enable-default-ssp      \
    --disable-fixincludes     \
    --disable-nls             \
    --disable-shared          \
    --disable-multilib        \
    --disable-threads         \
    --disable-libatomic       \
    --disable-libgomp         \
    --disable-libquadmath     \
    --disable-libssp          \
    --disable-libvtv          \
    --disable-libstdcxx       \
    --enable-languages=c,c++

make
make install

# Because the target C headers were unavailable during installation, GCC's
# internal limits.h is incomplete. Recreate the full header by concatenating
# the three parts used by GCC's own build system. Bash's brace expansion
# supplies the filenames in their required order.
#
# Ask the new compiler where its internal include directory lives. Verify
# that the result resolves to the expected target toolchain directory before
# overwriting limits.h there.
gcc_include_dir=$("$LFS_TGT-gcc" -print-file-name=include)
gcc_include_dir=$(realpath -e -- "$gcc_include_dir")
if [[ $gcc_include_dir != "$LFS/tools/lib/gcc/$LFS_TGT/16.2.0/include" ]]; then
    printf 'Unexpected GCC internal include directory: %s\n' "$gcc_include_dir" >&2
    return 1
fi
cat ../gcc/{limitx,glimits,limity}.h > "$gcc_include_dir/limits.h"

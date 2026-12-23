#!/bin/bash
# LFS 13.1-systemd, section 6.18 — GCC-16.2.0, pass 2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/gcc-pass2.html

# Extract GCC's math-library prerequisites into its source tree. Renaming
# their directories to these fixed names allows GCC's build system to
# find and compile them as part of the overall build.
tar -xf ../mpfr-4.2.2.tar.xz
mv -v mpfr-4.2.2 mpfr
tar -xf ../gmp-6.3.0.tar.xz
mv -v gmp-6.3.0 gmp
tar -xf ../mpc-1.4.1.tar.xz
mv -v mpc-1.4.1 mpc

# Wisteria uses the x86_64 target. Keep this architecture condition from
# the book to set the default 64-bit library directory to lib. -i.orig
# edits the file in place and saves a copy with the .orig suffix.
case $(uname -m) in
  x86_64)
    sed -e '/m64=/s/lib64/lib/' -i.orig gcc/config/i386/t-linux64
    ;;
esac

mkdir -v build
cd build

# The clean build environment supplies no custom optimization flags.
# Ensure the C and C++ compiler defaults are used as the book requires.
unset CFLAGS CXXFLAGS

# The compiler we are building must run inside LFS, and its runtime
# libraries must be compiled by GCC pass 1 (also targeting LFS). The
# build sysroot points the additional build tools at target files.
# Enable default PIE and stack protection, omit multilib and unneeded
# runtimes, and disable fixincludes so GCC does not alter system headers.
# CXX_FOR_TARGET avoids mixing C++ headers from the previous installation;
# LDFLAGS_FOR_TARGET selects the libgcc from this build so exception
# handling works. Configure POSIX threading for the new target runtimes.
../configure \
    --build="$(../config.guess)" \
    --host="$LFS_TGT" \
    --target="$LFS_TGT" \
    --prefix=/usr \
    --with-build-sysroot="$LFS" \
    --enable-default-pie \
    --enable-default-ssp \
    --disable-fixincludes \
    --disable-nls \
    --disable-multilib \
    --disable-libatomic \
    --disable-libgomp \
    --disable-libquadmath \
    --disable-libsanitizer \
    --disable-libssp \
    --disable-libvtv \
    --enable-languages=c,c++ \
    CXX_FOR_TARGET="$LFS_TGT-gcc -nostdinc++" \
    LDFLAGS_FOR_TARGET="-L$PWD/$LFS_TGT/libgcc" \
    target_configargs=gcc_cv_target_thread_file=posix

make
make DESTDIR="$LFS" install

# Programs that invoke cc will now find the target's GNU C compiler.
ln -sv gcc "$LFS/usr/bin/cc"

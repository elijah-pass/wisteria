#!/bin/bash
# LFS 13.1-systemd, section 6.6 — Diffutils-3.12.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/diffutils.html

# The strcasecmp configure check normally runs a test program. Since the
# program is built for the target, supply the known Glibc 2.44 result
# directly; this check has no fallback for cross-compilation in this release.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    gl_cv_func_strcasecmp_works=yes \
    --build="$(./build-aux/config.guess)"

make
make DESTDIR="$LFS" install

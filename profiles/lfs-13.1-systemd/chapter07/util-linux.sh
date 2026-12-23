#!/bin/bash
# LFS 13.1-systemd, section 7.14 — Util-linux-2.42.2.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/util-linux.html

# Create the directory for hwclock's adjustment data at its FHS location.
# The configure assignment ADJTIME_PATH below selects the corresponding file.
mkdir -pv /var/lib/hwclock

# Place shared libraries under /usr/lib and volatile state under /run.
# Omit static libraries, account-management programs and Python bindings.
# These components are unnecessary during the bootstrap or need dependencies
# that the final system builds later. Keep documentation versioned.
./configure --libdir=/usr/lib \
    --runstatedir=/run \
    --disable-chfn-chsh \
    --disable-login \
    --disable-nologin \
    --disable-su \
    --disable-setpriv \
    --disable-runuser \
    --disable-pylibmount \
    --disable-static \
    --disable-liblastlog2 \
    --without-python \
    ADJTIME_PATH=/var/lib/hwclock/adjtime \
    --docdir=/usr/share/doc/util-linux-2.42.2

make
make install

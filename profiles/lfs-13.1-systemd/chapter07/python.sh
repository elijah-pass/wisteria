#!/bin/bash
# LFS 13.1-systemd, section 7.12 — Python-3.14.7.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/Python.html

# This temporary Python provides the interpreter and standard-library
# modules needed by later builds. Enable the shared libpython library
# and omit both the static library and the bundled pip installation.
./configure --prefix=/usr \
    --enable-shared \
    --without-ensurepip \
    --without-static-libpython

# Optional modules can be unavailable until their dependencies are installed
# in Chapter 8. In particular, the book expects a warning about the required
# OpenSSL version here because OpenSSL is not installed yet. The top-level
# make command must still succeed.
make
make install

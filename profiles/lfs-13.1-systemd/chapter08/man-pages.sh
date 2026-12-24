#!/bin/bash
# LFS 13.1-systemd, section 8.3 — Man-pages-6.18.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/man-pages.html

# Libxcrypt will install documentation for the password-hashing routines.
# Remove the two overlapping manual pages from this source tree first.
rm -v man3/crypt*

# Install the Linux reference manuals under /usr. GNU Make's -R option
# disables its predefined variables, which interfere with this Makefile.
# GIT=false prevents the build system from trying the unavailable git tool.
make -R GIT=false prefix=/usr install

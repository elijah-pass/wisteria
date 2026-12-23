#!/bin/bash
# LFS 13.1-systemd, section 7.13 — Texinfo-7.3.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/texinfo.html

# Build and install the programs that generate and read Info documentation
# using the temporary system's own compiler, Perl, and other tools.
./configure --prefix=/usr

make
make install

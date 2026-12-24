#!/bin/bash
# LFS 13.1-systemd, section 8.66 — Gzip-1.14.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gzip.html

# Build the final compressor and its companion scripts under /usr.
./configure --prefix=/usr
make

# Exercise the freshly built tools before replacing the temporary Gzip.
# The shared helper saves the Automake results and checks the exit status.
run_phase6_check make check
make install

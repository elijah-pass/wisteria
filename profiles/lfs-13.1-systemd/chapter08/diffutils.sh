#!/bin/bash
# LFS 13.1-systemd, section 8.62 — Diffutils-3.12.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/diffutils.html

# Replace the temporary comparison utilities with programs linked against
# the final C library. The prefix gives both the commands and their manuals
# their permanent locations under /usr.
./configure --prefix=/usr
make

# The harness runs the comparison tools and bundled Gnulib tests. Save
# both suites' reports before removing the source tree. The reference
# includes an upstream expected failure (XFAIL) for large-subopt.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/860-diffutils-3.12
run_phase6_check make check

make install

#!/bin/bash
# LFS 13.1-systemd, section 8.71 — Patch-2.8.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/patch.html

# Patch applies the differences produced by diff to an existing file.
# Build it before Tar, which needs a compatibility patch for the new ACL.
./configure --prefix=/usr
make

# The shared checker saves the test transcripts and Automake verdicts.
# The upstream suite marks dash-o-append and context-format as XFAIL
# on Linux. Automake reports unexpected passes separately as XPASS.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/869-patch-2.8
run_phase6_check make check

make install

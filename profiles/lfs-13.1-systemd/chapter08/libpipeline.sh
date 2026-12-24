#!/bin/bash
# LFS 13.1-systemd, section 8.69 — Libpipeline-1.5.8.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libpipeline.html

# Libpipeline lets programs join subprocesses with pipes. Install the
# shared library and headers before building packages that depend on it.
./configure --prefix=/usr
make
make install

# The upstream suite requires the Check library, which the book excludes
# from the base system. The native verifier exercises the installed API.
printf '%s\n' 'upstream-suite=not-run' 'reason=missing-Check-library' \
    'decision=accepted' > "$section4_test_results/status.txt"

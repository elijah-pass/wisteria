#!/bin/bash
# LFS 13.1-systemd, section 8.9 — Lz4-1.10.0.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/lz4.html

# This package uses Makefile variables instead of a configure script. PREFIX
# selects the installation hierarchy; BUILD_STATIC=no requests the shared
# library without installing a static archive.
make BUILD_STATIC=no PREFIX=/usr

# The book specifies a single job for the check target. -j1 overrides the
# inherited parallel job count for this invocation, letting the checks run in
# sequence. Preserve their output before proceeding to installation.
make -j1 check 2>&1 | tee "$section4_test_results/make-check.log"

# Pass the same installation settings to make so the desired files are
# installed under /usr and the static library is omitted.
make BUILD_STATIC=no PREFIX=/usr install

#!/bin/bash
# LFS 13.1-systemd, section 8.60 — Kmod-34.2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/kmod.html

# Kmod is the first package here to use the final Meson and Ninja.
# Configure in a separate directory. The parent (..) holds meson.build.
# Release mode selects the optimized build. The man page generator needs
# an additional tool outside the base system, so the book disables it.
mkdir -p build
cd build
meson setup --prefix=/usr .. --buildtype=release -D manpages=false

# The installed Ninja honors NINJAJOBS. Pass the worker count from the
# runner's -jN setting to both the build and the install's rebuild check.
export NINJAJOBS="${MAKEFLAGS#-j}"
ninja

# The upstream suite needs raw kernel headers. LFS installed only the
# sanitized API headers, so leave module operations to the later system.
# The native verifier checks the installed library and command links.
printf 'upstream-suite=not-run\nreason=raw-kernel-headers-outside-LFS\n' > "$section4_test_results/status.txt"
ninja install
printf 'decision=accepted\n' >> "$section4_test_results/status.txt"

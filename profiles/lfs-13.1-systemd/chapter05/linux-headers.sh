#!/bin/bash
# LFS 13.1-systemd, section 5.4: Linux-7.1.8 API headers.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/linux-headers.html

# Glibc needs declarations for the kernel interfaces it uses. Clean the
# kernel source of any residual generated files, then produce the sanitized
# userspace headers. This does not compile or replace the WSL2 kernel.
make mrproper
make headers

# The headers target creates usr/include within this source tree. Restrict
# the installation to .h files, removing the other generated files here.
# find's ! negates the name test, and quoting *.h lets find match filenames
# instead of expanding the pattern in the shell.
find usr/include -type f ! -name '*.h' -delete

# Copy the sanitized target headers into the future LFS system's /usr/include
# directory, where the cross compiler and Glibc will look for them.
cp -rv usr/include "$LFS/usr"

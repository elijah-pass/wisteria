#!/bin/bash
# LFS 13.1-systemd, section 8.73 — Texinfo-7.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/texinfo.html

# Texinfo translates source manuals into Info pages, plain text and HTML.
# The interpreter and index tools together provide the system's Info reader.
./configure --prefix=/usr
make

# The recursive check covers the Info indexer and document conversion
# tests. Keep the reports from each directory before removing the tree.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/871-texinfo-7.3
run_phase6_check make check

make install

# The optional install-tex target is for a separate TeX installation.
# The base system uses the Info and HTML tools installed above.

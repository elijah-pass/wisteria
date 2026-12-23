#!/bin/bash
# LFS 13.1-systemd, section 7.7 — Gettext-1.0.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/gettext.html

# Gettext processes the message catalogs used to translate program output.
# Chapter 7 needs three of its tools. --disable-shared avoids building
# shared Gettext libraries during this temporary installation.
./configure --disable-shared

# Compile natively inside the chroot using the Make job count selected by
# the runner. Copy only the required programs into the target's /usr/bin.
# Bash expands the braced list to three source paths; cp -v logs each copy.
make
cp -v gettext-tools/src/{msgfmt,msgmerge,xgettext} /usr/bin

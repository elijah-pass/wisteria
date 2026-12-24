#!/bin/bash
# LFS 13.1-systemd, section 8.4 — Iana-Etc-20260805.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/iana-etc.html

# These are data files consumed by the C library's network lookup functions.
# services maps service names to protocol and port combinations; protocols
# maps Internet protocol names to numbers. Install both in the target /etc.
cp -v services protocols /etc

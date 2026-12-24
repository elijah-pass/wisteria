#!/bin/bash
# LFS 13.1-systemd, section 8.58 — Setuptools-84.0.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/setuptools.html

# Setuptools builds itself using its in-tree build_meta backend. The
# installed backend will build Meson next. This release provides the
# distutils compatibility package but no longer ships pkg_resources.
source /.wisteria-step/python-wheel.sh
install_local_wheel setuptools 84.0.0

# The book prescribes no suite here. Upstream testing needs extra tools.
# The fresh native verifier exercises the installed package separately.
printf '%s\n' 'upstream-suite=not-run' 'reason=pytest-and-plugins' \
    'decision=accepted' >> "$section4_test_results/status.txt"

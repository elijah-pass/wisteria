#!/bin/bash
# LFS 13.1-systemd, section 8.57 — Wheel-0.48.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/wheel.html

# Flit creates the wheel archive, while the installed packaging library
# supplies its runtime requirement. Installing this project also creates
# the wheel command for inspecting and repacking distribution archives.
source /.wisteria-step/python-wheel.sh
install_local_wheel wheel 0.48.0

# The book prescribes no suite here. Upstream testing needs extra tools.
# The fresh native verifier exercises the installed package separately.
printf '%s\n' 'upstream-suite=not-run' 'reason=pytest' \
    'decision=accepted' >> "$section4_test_results/status.txt"

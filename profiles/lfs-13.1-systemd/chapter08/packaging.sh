#!/bin/bash
# LFS 13.1-systemd, section 8.56 — Packaging-26.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/packaging.html

# Build version, requirement and compatibility-tag parsing with the
# previously installed flit_core backend. The wheel has no runtime
# dependencies and becomes a dependency of the next package.
source /.wisteria-step/python-wheel.sh
install_local_wheel packaging 26.3

# The book prescribes no suite here. Upstream testing needs extra tools.
# The fresh native verifier exercises the installed package separately.
printf '%s\n' 'upstream-suite=not-run' 'reason=pytest-and-hypothesis' \
    'decision=accepted' >> "$section4_test_results/status.txt"

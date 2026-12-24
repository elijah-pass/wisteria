#!/bin/bash
# LFS 13.1-systemd, section 8.55 — Flit-Core-4.0.2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/flit-core.html

# Bootstrap the first packaging backend from the source archive itself.
# The project's backend-path points at this tree, so Flit can build
# itself before any external Python packaging helpers are installed.
source /.wisteria-step/python-wheel.sh
install_local_wheel flit_core 4.0.2

# The book prescribes no suite here. Upstream testing needs extra tools.
# The fresh native verifier exercises the installed package separately.
printf '%s\n' 'upstream-suite=not-run' 'reason=testpath' \
    'decision=accepted' >> "$section4_test_results/status.txt"

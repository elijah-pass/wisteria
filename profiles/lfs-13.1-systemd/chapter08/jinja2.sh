#!/bin/bash
# LFS 13.1-systemd, section 8.76 — Jinja2-3.1.6.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/jinja2.html

# Systemd uses Jinja2 to render templates during its build. The pure
# Python wheel needs the installed Flit-Core backend and MarkupSafe.
# The book's offline procedure uses the existing backend even though
# the source declares flit_core<4 for isolated builds. Keep the pinned
# release and let the native verifier exercise an actual template.
source /.wisteria-step/python-wheel.sh
install_local_wheel jinja2 3.1.6

# The book goes directly from wheel creation to installation. The
# shared helper has already captured the wheel, pip logs and exit codes.
printf '%s\n' 'upstream-suite=not-run' 'reason=no-book-suite' \
    'decision=accepted' >> "$section4_test_results/status.txt"

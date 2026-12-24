#!/bin/bash
# LFS 13.1-systemd, section 8.59 — Meson-1.12.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/meson.html

# Build Meson using the now-installed Setuptools backend. This replaces
# the temporary use of meson.py from the Pkgconf recipe with a system
# command that can generate Ninja build files for later packages.
source /.wisteria-step/python-wheel.sh
install_local_wheel meson 1.12.0

# Install the shell completion scripts using the book's exact paths.
# -D creates any missing parent directories and -m644 sets the file mode.
install -vDm644 data/shell-completions/bash/meson /usr/share/bash-completion/completions/meson
install -vDm644 data/shell-completions/zsh/_meson /usr/share/zsh/site-functions/_meson

# The book notes that Meson's test suite requires packages outside LFS.
# The fresh native verifier exercises the installed build tool separately.
printf '%s\n' 'upstream-suite=not-run' 'reason=dependencies-outside-LFS' \
    'decision=accepted' >> "$section4_test_results/status.txt"

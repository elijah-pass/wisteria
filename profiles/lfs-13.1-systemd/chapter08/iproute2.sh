#!/bin/bash
# LFS 13.1-systemd, section 8.67 — IPRoute2-7.1.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/iproute2.html

# ARPD needs Berkeley DB, which is absent from the base system. Delete
# the Makefile lines that set up its directory and remove its manual page
# from this extracted source tree. The remaining tools use Linux netlink.
sed -i '/ARPD/d' Makefile
rm -fv -- man/man8/arpd.8

# Compile in the systemd runtime location for named network namespaces.
# SBINDIR places the administration tools under the target's /usr tree.
make NETNS_RUN_DIR=/run/netns
make SBINDIR=/usr/sbin install

# Install the optional documentation. -D creates missing directories,
# -m sets read permissions and -t names the destination for all inputs.
install -vDm644 COPYING README* -t /usr/share/doc/iproute2-7.1.0

# The book reports no working upstream suite. The native verifier can
# exercise the installed commands without changing network settings.
printf '%s\n' 'upstream-suite=not-run' 'reason=no-working-suite' \
    'decision=accepted' > "$section4_test_results/status.txt"

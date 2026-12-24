#!/bin/bash
# LFS 13.1-systemd, section 8.68 — Kbd-2.10.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/kbd.html

# Verify the extra input before applying the book's i386 keymap fix.
# Backspace should send ASCII 127 and Delete should send an escape
# sequence. -N rejects reversed patches and -p1 strips the archive prefix.
verify_source_input kbd-2.10.0-backspace-1.patch
patch -Np1 -i ../kbd-2.10.0-backspace-1.patch

# The obsolete resizecons utility needs svgalib. Disable it in configure
# and remove its manual page from the installation list. Console sizing
# is handled by setfont. The vlock screen locker would require PAM.
sed -i '/RESIZECONS_PROGS=/s/yes/no/' configure
sed -i 's/resizecons.8 //' docs/man/man8/Makefile.in
./configure --prefix=/usr --disable-vlock
make

# Kbd's make check target selects the Autotest unit tests by default.
# Preserve its testsuite.log before the runner removes the source tree.
run_phase6_check make check
make install

# Copy the optional documentation into its versioned destination.
# -T treats that path as the destination itself, avoiding a nested doc/.
cp -RvT -- docs/doc /usr/share/doc/kbd-2.10.0

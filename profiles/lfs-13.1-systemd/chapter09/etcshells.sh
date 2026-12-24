#!/bin/bash
# LFS 13.1-systemd, section 9.9 — Creating the /etc/shells File.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/etcshells.html
set -euo pipefail

fail() {
    printf 'Chapter 9 etcshells: %s\n' "$*" >&2
    exit 1
}

# Absolute /etc paths only belong to Wisteria inside the managed chroot.
# Check the staged script and the completed Chapter 8 tree before writing.
[[ $# == 0 && $0 == /.wisteria-step/etcshells.sh && $EUID == 0 &&
    $PWD == / && $(pwd -P) == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ! -v LFS && ! -v WSL_DISTRO_NAME && ! -v BASH_ENV && ! -v ENV &&
    -f /sources/md5sums && ! -L /sources/md5sums && -f /usr/lib/systemd/systemd &&
    ! -e /tools && ! -L /tools ]] || fail 'Expected the clean Chapter 9 chroot.'
[[ -d /.wisteria-step && ! -L /.wisteria-step &&
    $(stat -c '%a:%u:%g' /.wisteria-step) == 700:0:0 &&
    -f $0 && ! -L $0 && $(stat -c '%a:%u:%g:%h' "$0") == 600:0:0:1 &&
    -d /etc && ! -L /etc && $(stat -c '%a:%u:%g' /etc) == 755:0:0 ]] ||
    fail 'Unexpected staging or /etc permissions.'

# -L also catches dangling symlinks, which -e alone misses. Noclobber
# (set -C) protects existing regular files at the point of redirection.
for path in /etc/shells; do
    [[ ! -e $path && ! -L $path ]] || fail "Already exists: $path"
done
umask 022
set -C

# Programs such as chsh consult this list before accepting a login shell.
# Check both paths, including the sh link, before advertising them.
for shell in /bin/sh /bin/bash; do
    [[ -f $shell && -x $shell ]] || fail "Missing executable shell: $shell"
done

# Keep the public /bin paths that users select, one per line.
cat > /etc/shells <<'EOF'
# Begin /etc/shells

/bin/sh
/bin/bash

# End /etc/shells
EOF

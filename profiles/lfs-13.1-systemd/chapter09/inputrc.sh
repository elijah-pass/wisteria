#!/bin/bash
# LFS 13.1-systemd, section 9.8 — Creating the /etc/inputrc File.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/inputrc.html
set -euo pipefail

fail() {
    printf 'Chapter 9 inputrc: %s\n' "$*" >&2
    exit 1
}

# Absolute /etc paths only belong to Wisteria inside the managed chroot.
# Check the staged script and the completed Chapter 8 tree before writing.
[[ $# == 0 && $0 == /.wisteria-step/inputrc.sh && $EUID == 0 &&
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
for path in /etc/inputrc; do
    [[ ! -e $path && ! -L $path ]] || fail "Already exists: $path"
done
umask 022
set -C

# Readline reads the global defaults unless a user supplies a personal
# ~/.inputrc. Quoting EOF preserves each literal \e for Readline to
# interpret as Escape. Keep comments on their own lines.
cat > /etc/inputrc <<'EOF'
# Begin /etc/inputrc
# Modified by Chris Lynn <roryo@roryo.dynup.net>

# Allow the command prompt to wrap to the next line
set horizontal-scroll-mode Off

# Enable 8-bit input
set meta-flag On
set input-meta On
# Turns off 8th bit stripping
set convert-meta Off

# Keep the 8th bit for display
set output-meta On

# none, visible or audible
set bell-style none

# All of the following map the escape sequence of the value
# contained in the 1st argument to the readline specific functions
"\eOd": backward-word
"\eOc": forward-word

# for linux console
"\e[1~": beginning-of-line
"\e[4~": end-of-line
"\e[5~": beginning-of-history
"\e[6~": end-of-history
"\e[3~": delete-char
"\e[2~": quoted-insert

# for xterm
"\eOH": beginning-of-line
"\eOF": end-of-line

# for Konsole
"\e[H": beginning-of-line
"\e[F": end-of-line

# uncomment for history search mode with up/down
# "\e[A": history-search-backward
# "\e[B": history-search-forward

# End /etc/inputrc
EOF

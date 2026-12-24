#!/bin/bash
# LFS 13.1-systemd §11.1 — The End.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter11/theend.html
set -euo pipefail

fail() {
    printf 'Chapter 11 release metadata: %s\n' "$*" >&2
    exit 1
}

# The launcher passes the operation and codename as separate arguments.
# Restrict the codename to a single safe token before expanding it into
# either release file. This also rules out quotes and newlines.
[[ $# == 2 && ( $1 == --install || $1 == --verify ) &&
    $2 =~ ^[a-z][a-z0-9-]{0,31}$ ]] || fail 'Expected --install or --verify and a lowercase codename.'
codename=$2

# Absolute paths below must resolve inside the staged target. The launcher
# clears the environment and starts Bash without reading login profiles.
[[ $0 == /.wisteria-step/release.sh && $EUID == 0 &&
    $PWD == / && $(pwd -P) == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ! -v LFS && ! -v WSL_DISTRO_NAME && ! -v BASH_ENV && ! -v ENV &&
    -f /sources/md5sums && ! -L /sources/md5sums && -f /usr/lib/systemd/systemd &&
    ! -e /tools && ! -L /tools ]] || fail 'Expected the managed LFS chroot.'
[[ -d /.wisteria-step && ! -L /.wisteria-step &&
    $(stat -c '%a:%u:%g' /.wisteria-step) == 700:0:0 &&
    -f $0 && ! -L $0 && $(stat -c '%a:%u:%g:%h' "$0") == 600:0:0:1 &&
    -d /etc && ! -L /etc && $(stat -c '%a:%u:%g' /etc) == 755:0:0 ]] ||
    fail 'Unexpected staging or /etc permissions.'

# Keep the pinned LFS identity in all three formats. The two descriptive
# files share the codename chosen for this build. The unquoted heredoc
# delimiters expand that validated variable while preserving literal quotes.
lfs_release() {
    printf '%s\n' '13.1-systemd'
}

lsb_release() {
    cat <<EOF
DISTRIB_ID="Linux From Scratch"
DISTRIB_RELEASE="13.1-systemd"
DISTRIB_CODENAME="$codename"
DISTRIB_DESCRIPTION="Linux From Scratch"
EOF
}

os_release() {
    cat <<EOF
NAME="Linux From Scratch"
VERSION="13.1-systemd"
ID=lfs
PRETTY_NAME="Linux From Scratch 13.1-systemd"
VERSION_CODENAME="$codename"
HOME_URL="https://www.linuxfromscratch.org/lfs/"
RELEASE_TYPE="stable"
EOF
}

# stat reports mode, numeric owner, numeric group and hard-link count.
# A single link ensures the file has no second name elsewhere in the tree.
require_release_file() {
    [[ -f $1 && ! -L $1 && $(stat -c '%a:%u:%g:%h' -- "$1") == 644:0:0:1 ]] ||
        fail "Unexpected release file or permissions: $1"
}

if [[ $1 == --install ]]; then
    # Chapter 8 created a minimal os-release for systemd. Compare bytes,
    # including the final newline, before replacing that particular file.
    require_release_file /etc/os-release
    printf '%s\n' 'NAME="Linux From Scratch"' | cmp -s - /etc/os-release ||
        fail 'Expected the Chapter 8 /etc/os-release placeholder.'
    for path in /etc/lfs-release /etc/lsb-release; do
        # -L catches dangling links that -e alone would miss.
        [[ ! -e $path && ! -L $path ]] || fail "Already exists: $path"
    done

    # A 022 umask gives new files mode 0644. Noclobber (set -C) prevents
    # ordinary redirection from overwriting an existing regular file.
    umask 022
    set -C
    lfs_release > /etc/lfs-release
    lsb_release > /etc/lsb-release

    # mktemp creates a private file in the same directory. >| allows this
    # one intentional write to the newly created file. Once complete, mv -T
    # replaces the placeholder atomically without following a directory link.
    temporary=$(mktemp /etc/.os-release.XXXXXXXX)
    trap 'rm -f -- "$temporary"' EXIT
    os_release >| "$temporary"
    chmod 0644 -- "$temporary"
    require_release_file "$temporary"
    mv -fT -- "$temporary" /etc/os-release
    trap - EXIT
fi

# Both operations check the exact installed bytes. cmp reads the expected
# output from stdin, so verification never evaluates a release file as code.
for path in /etc/{lfs,lsb,os}-release; do
    require_release_file "$path"
done
lfs_release | cmp -s - /etc/lfs-release || fail 'Unexpected /etc/lfs-release content.'
lsb_release | cmp -s - /etc/lsb-release || fail 'Unexpected /etc/lsb-release content.'
os_release | cmp -s - /etc/os-release || fail 'Unexpected /etc/os-release content.'
printf 'Verified LFS 13.1-systemd release metadata for codename %s.\n' "$codename"

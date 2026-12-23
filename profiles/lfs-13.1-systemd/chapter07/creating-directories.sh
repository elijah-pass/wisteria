#!/bin/bash
# LFS 13.1-systemd, section 7.5 — Creating Directories.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/creatingdirs.html
set -euo pipefail

# These are absolute paths in the target root. Confirm the script is running
# from its reserved staging path in the prepared chroot's clean environment
# before issuing any commands that could otherwise change the build host.
if [[ $EUID != 0 || $0 != /.wisteria-step/creating-directories.sh ||
    $HOME != /root || $PATH != /usr/bin:/usr/sbin ||
    -v LFS || -v WSL_DISTRO_NAME || ! -f /sources/md5sums ]]; then
    printf '%s\n' 'Creating directories requires the clean Section 3 chroot.' >&2
    exit 1
fi
umask 022

# Extend the minimal Chapter 4 hierarchy to the full directory layout. Bash
# expands brace expressions into individual paths; the empty alternative in
# {,local/} creates both the system and local-administration directories.
# mkdir -p also accepts directories already created during package installation.
mkdir -pv /{boot,home,mnt,opt,srv}
mkdir -pv /etc/{opt,sysconfig}
mkdir -pv /lib/firmware
mkdir -pv /media/{floppy,cdrom}
mkdir -pv /usr/{,local/}{include,src}
mkdir -pv /usr/lib/locale
mkdir -pv /usr/local/{bin,lib,sbin}
mkdir -pv /usr/{,local/}share/{color,dict,doc,info,locale,man}
mkdir -pv /usr/{,local/}share/{misc,terminfo,zoneinfo}
mkdir -pv /usr/{,local/}share/man/man{1..8}
mkdir -pv /var/{cache,local,log,mail,opt,spool}
mkdir -pv /var/lib/{color,misc,locate}

# Programs using the traditional /var paths should find their volatile state
# under /run, which is mounted as a temporary in-memory filesystem.
ln -sfv /run /var/run
ln -sfv /run/lock /var/lock

# install -d creates directories and applies explicit permissions. Mode 0750
# restricts access to root's home; mode 1777 allows everyone to write temporary
# files while the sticky bit limits deletion of files belonging to other users.
install -dv -m 0750 /root
install -dv -m 1777 /tmp /var/tmp

# LFS keeps its x86-64 library directory at /usr/lib. Creating /usr/lib64
# accidentally can misdirect later package installations.
[[ ! -e /usr/lib64 && ! -L /usr/lib64 ]] || {
    printf '%s\n' 'The LFS hierarchy must not contain /usr/lib64.' >&2
    exit 1
}

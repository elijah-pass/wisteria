#!/bin/bash
# LFS 13.1-systemd, section 7.15.1 — Cleaning.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/cleanup.html
set -euo pipefail

fail() {
    printf 'Chapter 7 cleanup: %s\n' "$*" >&2
    exit 1
}

# Every path below is absolute within the chroot. Confirm the target's clean
# root environment and private staging directory before removing anything.
# The host runner has already saved a verified pre-cleanup checkpoint.
[[ $# == 0 && $EUID == 0 && $0 == /.wisteria-step/cleanup.sh &&
    $PWD == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    $(id -un) == root && $(id -g) == 0 &&
    ! -v LFS && ! -v LFS_TGT && ! -v CONFIG_SITE && ! -v WSL_DISTRO_NAME && ! -v WSLENV &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_LIBRARY_PATH && ! -v LD_PRELOAD &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && $(umask) == 0022 ]] ||
    fail 'Expected the clean native Chapter 7 chroot.'
[[ -f /sources/md5sums && ! -L /sources/md5sums &&
    -d /.wisteria-step && ! -L /.wisteria-step &&
    $(stat -c '%a:%u:%g' -- /.wisteria-step) == 700:0:0 ]] ||
    fail 'Expected the managed target and private staging directory.'

# Require real root-owned directories at the exact expected locations.
# readlink -e resolves each component, exposing a link anywhere in a parent
# path. These checks also catch a /tools directory replaced by a symlink.
for path in / /usr /usr/share /usr/share/{info,man,doc} /usr/{lib,libexec} /tools; do
    [[ -d $path && ! -L $path && $(readlink -e -- "$path") == "$path" &&
        $(stat -c '%a:%u:%g' -- "$path") == 755:0:0 ]] ||
        fail "Unexpected directory or permissions: $path"
done

# Reject mounts anywhere within a cleanup path or at one of its parents.
# Bind mounts can use the same filesystem device number as their parent, so
# --one-file-system alone is insufficient to catch them. Field five of the
# kernel's mountinfo records gives the mount point visible in this chroot.
[[ -r /proc/self/mountinfo ]] || fail 'Could not inspect the mount table.'
while IFS=' ' read -r _ _ _ _ mount_point _; do
    case $mount_point in
        /usr|/usr/share|/usr/share/info|/usr/share/info/*|/usr/share/man|/usr/share/man/*|\
        /usr/share/doc|/usr/share/doc/*|/usr/lib|/usr/lib/*|/usr/libexec|/usr/libexec/*|\
        /tools|/tools/*)
            fail "Unexpected mount in a cleanup path: $mount_point" ;;
    esac
done < /proc/self/mountinfo

# Remove the contents of the temporary documentation directories, retaining
# the directories themselves for the permanent installations in Chapter 8.
# dotglob includes hidden entries; nullglob produces no arguments for empty
# directories. rm removes symbolic links as links, and the extra options
# provide protection against recursing into a different mounted filesystem.
shopt -s nullglob dotglob
documentation=(/usr/share/{info,man,doc}/*)
if (( ${#documentation[@]} > 0 )); then
    rm -rf --one-file-system --preserve-root=all -- "${documentation[@]}"
fi
printf '%s\n' 'Removed temporary documentation contents.'

# Libtool's .la files describe how libraries were linked and can retain
# obsolete build paths. LFS removes them at this point. find -P traverses
# physical directories without following symlinks; -xdev limits it to each
# starting filesystem and -delete removes the matching archive entries.
find -P /usr/{lib,libexec} -xdev -name '*.la' -delete
printf '%s\n' 'Removed temporary libtool archive files.'

# Chapters 5–6 built the host-side cross-toolchain under /tools. The native
# compiler and runtimes installed under /usr now support the remaining build.
rm -rf --one-file-system --preserve-root=all -- /tools
printf '%s\n' 'Removed the temporary cross-toolchain at /tools.'

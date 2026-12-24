#!/bin/bash
# LFS 13.1-systemd, section 8.85 — Cleaning Up.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/cleanup.html
#
# The host saves a rolling checkpoint before staging this script. Keep
# the installed binaries and their debugging sections as built. The
# optional system-wide stripping pass in section 8.84 is skipped.
set -euo pipefail

fail() {
    printf 'Chapter 8 cleanup: %s\n' "$*" >&2
    exit 1
}

# The same absolute paths on the host would refer to a different system.
# Require the staged script, the managed chroot environment and the
# final installation before using any of the destructive commands below.
[[ $# == 0 && $0 == /.wisteria-step/cleanup.sh && $EUID == 0 &&
    $PWD == / && $(pwd -P) == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    $(id -un) == root && $(id -g) == 0 && $(uname -m) == x86_64 &&
    ! -v LFS && ! -v LFS_TGT && ! -v CONFIG_SITE && ! -v WSL_DISTRO_NAME && ! -v WSLENV &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_LIBRARY_PATH && ! -v LD_PRELOAD &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && $(umask) == 0022 ]] ||
    fail 'Expected the clean native Chapter 8 chroot.'
[[ -f /sources/md5sums && ! -L /sources/md5sums &&
    -f /usr/lib/systemd/systemd && -x /usr/sbin/mke2fs &&
    -f /usr/share/info/libext2fs.info && ! -e /tools && ! -L /tools ]] ||
    fail 'Expected the completed Chapter 8 package tree.'

# Resolve every parent of the cleanup paths. Checking a directory's
# owner alone would miss a symlink in one of its parent components.
for path in / /etc /home /usr /usr/{bin,lib,libexec,sbin} /var /var/mail /tmp /.wisteria-step; do
    mode=755
    case $path in
        /tmp) mode=1777 ;;
        /.wisteria-step) mode=700 ;;
    esac
    [[ -d $path && ! -L $path && $(readlink -e -- "$path") == "$path" &&
        $(stat -c '%a:%u:%g' -- "$path") == "$mode:0:0" ]] ||
        fail "Unexpected directory or permissions: $path"
done
[[ -f $0 && ! -L $0 && $(stat -c '%a:%u:%g:%h' -- "$0") == 600:0:0:1 ]] ||
    fail 'Unexpected staged cleanup script.'

# A bind mount can share the device number of its parent. Check the
# mount table as well as using single-filesystem traversal below. Field
# five of mountinfo is the mount point visible to this process.
[[ -r /proc/self/mountinfo ]] || fail 'Could not inspect the mount table.'
while IFS=' ' read -r _ _ _ _ mount_point _; do
    case $mount_point in
        /tmp|/tmp/*|/usr|/usr/*|/etc|/etc/*|/home|/home/*|/var|/var/mail|/var/mail/*)
            fail "Unexpected mount in a cleanup path: $mount_point" ;;
    esac
done < /proc/self/mountinfo

# userdel -r uses the home and mail paths from the account databases.
# Check the live records before deleting anything. Require regular
# single-link files, and never print the protected account fields.
for path in /etc/{passwd,group,shadow,gshadow,login.defs,subuid,subgid}; do
    [[ -f $path && ! -L $path && $(stat -c '%u:%g:%h' -- "$path") == 0:0:1 ]] ||
        fail "Unexpected account file: $path"
done
# Shadow writes its own backups. Check their destinations without
# opening or altering any saved account records.
for path in /etc/{passwd,group,shadow,gshadow}-; do
    [[ ! -L $path && ( ! -e $path ||
        ( -f $path && $(stat -c '%u:%g:%h' -- "$path") == 0:0:1 ) ) ]] ||
        fail "Unexpected account backup path: $path"
done
[[ $(getent passwd tester) == 'tester:x:101:101::/home/tester:/bin/bash' &&
    $(getent group tester) == 'tester:x:101:' &&
    -d /home/tester && ! -L /home/tester &&
    $(readlink -e /home/tester) == /home/tester &&
    $(stat -c '%a:%u:%g' -- /home/tester) == 755:101:0 ]] ||
    fail 'Unexpected tester account, group or home.'
awk -F: '
    $1 == "tester" { count++; next }
    $3 == 101 || $4 == 101 || $6 ~ /^\/home\/tester(\/|$)/ { bad=1 }
    END { exit (bad || count != 1) }
' /etc/passwd || fail 'The tester ID or home is shared by another account.'
awk -F: '
    $1 == "tester" { count++; next }
    $3 == 101 { bad=1 }
    END { exit (bad || count != 1) }
' /etc/group || fail 'The tester group ID is shared.'
awk '
    $1 == "USERGROUPS_ENAB" && $2 == "yes" { groups++ }
    $1 == "MAIL_DIR" && $2 == "/var/mail" { mail++ }
    $1 == "MAIL_FILE" || $1 == "USERDEL_CMD" { bad=1 }
    END { exit (bad || groups != 1 || mail != 1) }
' /etc/login.defs || fail 'Unexpected Shadow cleanup settings.'
[[ ! -L /var/mail/tester && ( ! -e /var/mail/tester ||
    ( -f /var/mail/tester && $(stat -c '%u:%h' -- /var/mail/tester) == 101:1 ) ) ]] ||
    fail 'Unexpected tester mail spool.'
[[ -z $(find -P /home/tester -xdev ! -uid 101 -print -quit) ]] ||
    fail 'Unexpected ownership inside the tester home.'

# The book selects the old compiler by its target prefix. Confirm the
# exact temporary locations before recursively removing any of them.
# The final compiler uses x86_64-pc-linux-gnu paths instead.
target=$(uname -m)-lfs-linux-gnu
find -P /usr -xdev -depth -name "$target*" -print0 |
    while IFS= read -r -d '' path; do
        case $path in
            /usr/"$target"|/usr/lib/gcc/"$target"|/usr/libexec/gcc/"$target"|\
            /usr/include/c++/16.2.0/"$target")
                [[ -d $path && ! -L $path ]] || fail "Unexpected compiler directory: $path" ;;
            /usr/bin/"$target"-gcc|/usr/bin/"$target"-g++|/usr/bin/"$target"-c++|\
            /usr/bin/"$target"-gcc-16.2.0|/usr/bin/"$target"-gcc-ar|\
            /usr/bin/"$target"-gcc-nm|/usr/bin/"$target"-gcc-ranlib)
                [[ -f $path && ! -L $path ]] || fail "Unexpected compiler file: $path" ;;
            *) fail "Unexpected temporary compiler path: $path" ;;
        esac
        [[ $(stat -c '%u:%g' -- "$path") == 0:0 ]] || fail "Unexpected compiler owner: $path"
    done
[[ -z $(find -P /usr/{lib,libexec} -xdev -name '*.la' \( ! -type f -o ! -uid 0 \) -print -quit) ]] ||
    fail 'Unexpected Libtool archive type or owner.'

# Select only direct children of /tmp. This includes hidden entries and
# excludes the directory itself. -exec ... + passes filenames as arguments
# without splitting spaces or newlines. rm unlinks symlinks without following
# them, and --one-file-system prevents crossing into a different filesystem.
find -P /tmp -xdev -mindepth 1 -maxdepth 1 \
    -exec rm -rf --one-file-system --preserve-root=all -- {} +
printf '%s\n' 'Removed temporary test files from /tmp.'

# Remove Libtool archive metadata while keeping shared and static libraries.
# Physical traversal (-P) prevents following symlinks into another tree.
find -P /usr/{lib,libexec} -xdev -name '*.la' -delete
printf '%s\n' 'Removed Libtool archives under /usr/lib and /usr/libexec.'

# Work from the deepest matches up, passing each validated path directly
# to rm. A failed removal stops the recipe and leaves the checkpoint active.
find -P /usr -xdev -depth -name "$target*" \
    -exec rm -rf --one-file-system --preserve-root=all -- {} +
printf 'Removed temporary %s compiler paths.\n' "$target"

# Shadow removes the account, its home and any mail spool with -r.
# USERGROUPS_ENAB also removes the now-unused private group. Leave
# Shadow's own account backups under its normal management.
userdel -r tester
printf '%s\n' 'Removed the temporary tester account and home.'

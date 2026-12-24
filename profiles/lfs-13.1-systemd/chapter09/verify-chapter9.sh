#!/bin/bash
# LFS 13.1-systemd Chapter 9. Check the offline chroot configuration.
# The separate verify-shell.sh covers §§9.7–9.9 in the same private view.
set -euo pipefail

fail() {
    printf 'Chapter 9 verification: %s\n' "$*" >&2
    exit 1
}

# Run only in the managed chroot. Bash starts without startup files so
# neither a user profile nor a timezone override can affect these checks.
[[ $# == 0 && $EUID == 0 && $0 == /.wisteria-step/verify-chapter9.sh &&
    $PWD == / && $(pwd -P) == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && ! -v LFS && ! -v WSL_DISTRO_NAME &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_PRELOAD && ! -v LD_LIBRARY_PATH && ! -v TZ ]] ||
    fail 'Expected the clean Chapter 9 chroot.'
[[ -f /sources/md5sums && -f /usr/lib/systemd/systemd && ! -e /tools && ! -L /tools ]] ||
    fail 'Expected the completed Chapter 8 package tree.'
[[ -d /.wisteria-step && ! -L /.wisteria-step &&
    $(stat -c '%a:%u:%g' /.wisteria-step) == 700:0:0 &&
    -f $0 && ! -L $0 && $(stat -c '%a:%u:%g:%h' "$0") == 600:0:0:1 ]] ||
    fail 'Unexpected verifier staging directory or script.'
export LC_ALL=C

# Require regular, root-owned configuration files. The last stat field
# counts hard links so a second name cannot silently share the same file.
require_config() {
    local path=$1
    [[ -f $path && ! -L $path && $(stat -c '%a:%u:%g:%h' -- "$path") == 644:0:0:1 ]] ||
        fail "Unexpected configuration file or permissions: $path"
}

# §9.2. Keep the alias recorded by §7.6. It describes the host at build
# time, so the current kernel hostname is irrelevant. NF counts fields.
require_config /etc/hosts
require_config /etc/nsswitch.conf
awk '
    NR == 1 { valid = ($1 == "127.0.0.1" && $2 == "localhost" && NF == 3) }
    NR == 2 { valid = valid && ($1 == "::1" && $2 == "localhost" && NF == 2) }
    END { exit !(valid && NR == 2) }
' /etc/hosts || fail 'Expected both loopback records and the Chapter 7 hostname alias.'
grep -Fxq 'hosts: mymachines resolve [!UNAVAIL=return] files myhostname dns' /etc/nsswitch.conf ||
    fail 'Unexpected Glibc host lookup order.'
for path in /etc/hostname /etc/resolv.conf; do
    [[ ! -e $path && ! -L $path ]] || fail "Unexpected offline network setting: $path"
done

# Use Glibc's configured NSS order. getent ahostsv4 sets AI_ADDRCONFIG,
# which filters out IPv4 in a network namespace with only loopback.
# Request each address family explicitly with no filtering flags. Python
# -I isolates imports, -B disables bytecode writes and -S skips site setup.
/usr/bin/python3 -I -B -S - <<'PY'
import socket

for family, expected in ((socket.AF_INET, "127.0.0.1"), (socket.AF_INET6, "::1")):
    records = socket.getaddrinfo("localhost", None, family, socket.SOCK_STREAM)
    addresses = {record[4][0] for record in records}
    if addresses != {expected}:
        raise SystemExit(f"Unexpected {family.name} localhost addresses: {addresses}")
    print(f"Verified localhost {family.name} = {expected}")
PY
printf '%s\n' 'Verified both localhost addresses and the retained Chapter 7 hostname alias.'

# §9.5. Check the Chapter 8 zoneinfo link and the effective zone name
# and offset. Reading the clock requires no hardware clock adjustment.
[[ -L /etc/localtime && $(readlink /etc/localtime) == /usr/share/zoneinfo/Etc/UTC &&
    -f /etc/localtime && $(date '+%Z %z') == 'UTC +0000' ]] ||
    fail 'Expected the installed Etc/UTC timezone and UTC +0000.'
printf '%s\n' 'Verified /etc/localtime and UTC +0000.'

# §§9.2, 9.5 and 9.10. The packaged configuration templates contain
# section headings and commented examples. An active assignment or a
# local drop-in would override the defaults chosen for this milestone.
for name in system networkd resolved timesyncd journald coredump logind; do
    path=/etc/systemd/$name.conf
    require_config "$path"
    awk '
        /^[[:space:]]*([#;]|$)/ { next }
        /^[[:space:]]*\[[^]]+\][[:space:]]*$/ { section = 1; next }
        { exit 1 }
        END { if (!section) exit 1 }
    ' "$path" || fail "Expected only default settings in $path."
    [[ ! -e $path.d && ! -L $path.d ]] || fail "Unexpected local overrides: $path.d"
done

# --root=/ checks the installed unit links on disk. is-enabled queries
# their state without asking a running systemd manager to start anything.
for unit in systemd-networkd.service systemd-resolved.service systemd-timesyncd.service; do
    [[ $(systemctl --root=/ is-enabled "$unit") == enabled ]] ||
        fail "Missing Chapter 8 preset: $unit"
done
[[ /etc/systemd/system/getty.target.wants/getty@tty1.service -ef /usr/lib/systemd/system/getty@.service ]] ||
    fail 'Missing Chapter 8 console preset.'
printf '%s\n' 'Verified systemd configuration defaults and offline service presets.'

# §9.10. The sticky bit (the leading 1 in 1777) protects files belonging
# to other users. Inspect the future tmpfs mount and cleanup policy on
# disk while the chroot still uses its ordinary /tmp directory.
[[ -d /tmp && ! -L /tmp && $(stat -c '%a:%u:%g' /tmp) == 1777:0:0 ]] ||
    fail 'Expected a root-owned /tmp with mode 1777.'
require_config /usr/lib/systemd/system/tmp.mount
require_config /usr/lib/tmpfiles.d/tmp.conf
[[ /usr/lib/systemd/system/local-fs.target.wants/tmp.mount -ef /usr/lib/systemd/system/tmp.mount ]] ||
    fail 'Missing default tmp.mount dependency.'
grep -Fxq 'Where=/tmp' /usr/lib/systemd/system/tmp.mount &&
    grep -Fxq 'Type=tmpfs' /usr/lib/systemd/system/tmp.mount &&
    grep -Fxq 'q /tmp 1777 root root 10d' /usr/lib/tmpfiles.d/tmp.conf ||
    fail 'Unexpected default /tmp mount or cleanup policy.'
for path in /etc/systemd/system/tmp.mount /etc/systemd/system/tmp.mount.d /etc/tmpfiles.d/tmp.conf; do
    [[ ! -e $path && ! -L $path ]] || fail "Unexpected local /tmp override: $path"
done
printf '%s\n' 'Verified /tmp permissions, default tmpfs unit and ten-day cleanup policy.'

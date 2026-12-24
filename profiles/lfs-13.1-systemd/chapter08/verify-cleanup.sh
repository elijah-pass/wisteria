#!/bin/bash
# LFS 13.1-systemd §8.85. The Phase 7 verifier invokes this check last,
# after exercising the 80 installed packages in the cleaned target.
set -euo pipefail

fail() {
    printf 'Chapter 8 cleanup verification: %s\n' "$*" >&2
    exit 1
}

[[ $# == 0 && $EUID == 0 && $0 == /.wisteria-step/verify-cleanup.sh &&
    $PWD == / && ${WISTERIA_AFTER_CLEANUP:-} == 1 ]] ||
    fail 'Expected the managed post-cleanup chroot.'

# Check the parent directories before searching. Physical traversal sees
# hidden entries and dangling links without following them to other trees.
for path in /usr /usr/{lib,libexec} /tmp /etc /home /var /var/mail; do
    mode=755
    if [[ $path == /tmp ]]; then mode=1777; fi
    [[ -d $path && ! -L $path && $(readlink -e -- "$path") == "$path" &&
        $(stat -c '%a:%u:%g' -- "$path") == "$mode:0:0" ]] ||
        fail "Unexpected directory or permissions: $path"
done
remaining=$(find -P /tmp -xdev -mindepth 1 -print -quit)
[[ -z $remaining ]] || fail "Temporary file remains: $remaining"
remaining=$(find -P /usr/{lib,libexec} -xdev -name '*.la' -print -quit)
[[ -z $remaining ]] || fail "Libtool archive remains: $remaining"
remaining=$(find -P /usr -xdev -name "$(uname -m)-lfs-linux-gnu*" -print -quit)
[[ -z $remaining ]] || fail "Temporary compiler path remains: $remaining"

# A name lookup alone would miss an orphaned numeric identity or an
# old group membership. Check only the live databases. Shadow's own
# backup files are historical records and can contain the old entries.
for database in passwd group shadow gshadow; do
    [[ -f /etc/$database && ! -L /etc/$database ]] || fail "Missing account database: $database"
    awk -F: '$1 == "tester" { exit 1 }' "/etc/$database" ||
        fail "Tester entry remains in /etc/$database."
done
awk -F: '$3 == 101 || $4 == 101 { exit 1 }' /etc/passwd ||
    fail 'Temporary user or primary group ID remains.'
awk -F: '$3 == 101 || $4 ~ /(^|,)tester(,|$)/ { exit 1 }' /etc/group ||
    fail 'Temporary group or membership remains.'
awk -F: '$3 ~ /(^|,)tester(,|$)/ || $4 ~ /(^|,)tester(,|$)/ { exit 1 }' /etc/gshadow ||
    fail 'Temporary group administrator or member remains.'
for path in /home/tester /var/mail/tester; do
    [[ ! -e $path && ! -L $path ]] || fail "Temporary account path remains: $path"
done
printf '%s\n' 'Verified empty /tmp, removed Libtool archives and temporary compiler, and absent tester account.'

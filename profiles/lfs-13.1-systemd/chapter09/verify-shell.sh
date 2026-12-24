#!/bin/bash
# LFS 13.1-systemd §§9.7–9.9. The host starts this verifier in a fresh
# chroot with Bash's startup files disabled. Only the child shells below
# should read the new configuration.
set -euo pipefail

fail() {
    printf 'Chapter 9 shell verification: %s\n' "$*" >&2
    exit 1
}

# Check the managed environment before touching absolute paths. In
# particular, a host login shell would read the host's /etc/profile.
[[ $# == 0 && $EUID == 0 && $0 == /.wisteria-step/verify-shell.sh &&
    $PWD == / && $(pwd -P) == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && ! -v LFS && ! -v WSL_DISTRO_NAME &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_PRELOAD && ! -v LD_LIBRARY_PATH ]] ||
    fail 'Expected the clean Chapter 9 chroot.'
[[ -f /sources/md5sums && -f /usr/lib/systemd/systemd && ! -e /tools && ! -L /tools ]] ||
    fail 'Expected the completed Chapter 8 package tree.'
[[ -d /etc && ! -L /etc && $(stat -c '%a:%u:%g' /etc) == 755:0:0 &&
    -d /.wisteria-step && ! -L /.wisteria-step &&
    $(stat -c '%a:%u:%g' /.wisteria-step) == 700:0:0 ]] ||
    fail 'Unexpected configuration or staging directory.'

# These files are readable by every account, but only root may change
# them. The final stat field counts hard links. Require a single name
# for each file and reject symlinks before reading any of the settings.
for file in /etc/{locale.conf,profile,inputrc,shells}; do
    [[ -f $file && ! -L $file && $(stat -c '%a:%u:%g:%h' -- "$file") == 644:0:0:1 ]] ||
        fail "Unexpected file, ownership or permissions: $file"
done

# Give Bash an empty home so user profiles, history and ~/.inputrc
# cannot affect the result. The EXIT trap also runs on a failed check.
probe_dir=$(mktemp -d /.wisteria-step/shell-check.XXXXXXXX)
trap 'rm -rf --one-file-system --preserve-root=all -- "$probe_dir"' EXIT
cd "$probe_dir"

# §9.7. Verify the persistent systemd setting separately from the
# terminal-specific behavior of a login shell.
grep -Fxq 'LANG=en_US.UTF-8' /etc/locale.conf ||
    fail 'Expected LANG=en_US.UTF-8 in /etc/locale.conf.'

check_login() {
    local terminal=$1 expected=$2
    shift 2

    # env -i starts with no inherited variables. The optional assignments
    # exercise the same profile with stale locale settings. --login reads
    # /etc/profile and -c gives the child our checks as a command string.
    # The argument after that string becomes $0, so the expected LANG is $1.
    env -i HOME="$probe_dir" PATH=/usr/bin:/usr/sbin TERM="$terminal" "$@" \
        /bin/bash --login -ec '
            [[ $LANG == "$1" && $(printenv LANG) == "$1" ]] || exit 1
            [[ ! -v LANGUAGE && ! -v LC_ALL && ! -v LC_CTYPE ]] || exit 1
            [[ $(locale charmap) == UTF-8 ]] || exit 1
            printf "Verified TERM=%s, exported LANG=%s and UTF-8 character map.\n" "$TERM" "$LANG"
        ' login-check "$expected" || fail "Login locale check failed for TERM=$terminal."
}

check_login xterm en_US.UTF-8
check_login linux C.UTF-8
# LC_ALL normally overrides LANG. A stale value must not defeat the
# default locale or the Linux console override.
check_login xterm en_US.UTF-8 LANG=C LC_ALL=C LC_CTYPE=C LANGUAGE=C
check_login linux C.UTF-8 LANG=C LC_ALL=C LC_CTYPE=C LANGUAGE=C

# §9.8. Force interactive mode with -i so Bash initializes Readline.
# With no INPUTRC override or personal file, it reads /etc/inputrc.
# bind -v prints the live settings and bind -p the active key bindings.
env -i HOME="$probe_dir" PATH=/usr/bin:/usr/sbin TERM=xterm \
    /bin/bash --login -iec 'bind -v; bind -p' </dev/null >readline ||
    fail 'Could not inspect interactive Bash Readline settings.'

# Readline reports the meta-flag alias under its canonical name,
# input-meta. Match whole literal lines so grep treats escape sequences
# and square brackets as text instead of regular expressions.
for setting in \
    'set horizontal-scroll-mode off' 'set input-meta on' \
    'set convert-meta off' 'set output-meta on' 'set bell-style none' \
    '"\eOd": backward-word' '"\eOc": forward-word' \
    '"\e[1~": beginning-of-line' '"\e[4~": end-of-line' \
    '"\e[5~": beginning-of-history' '"\e[6~": end-of-history' \
    '"\e[3~": delete-char' '"\e[2~": quoted-insert' \
    '"\eOH": beginning-of-line' '"\eOF": end-of-line' \
    '"\e[H": beginning-of-line' '"\e[F": end-of-line'; do
    grep -Fxq -- "$setting" readline || fail "Missing Readline setting: $setting"
done
printf '%s\n' 'Verified interactive Readline settings and terminal key bindings.'

# §9.9. Ignore comments and blank lines, but require exactly the two
# login paths in book order. Bash's -ef compares the underlying files
# after following links, so both names must reach the installed Bash.
shells=$(awk '!/^[[:space:]]*(#|$)/ { print }' /etc/shells)
[[ $shells == $'/bin/sh\n/bin/bash' ]] || fail 'Unexpected /etc/shells entries.'
[[ -x /bin/sh && -x /bin/bash && /bin/sh -ef /usr/bin/bash &&
    /bin/bash -ef /usr/bin/bash ]] || fail 'Expected both login shells to resolve to Bash.'
printf '%s\n' 'Verified /bin/sh and /bin/bash in /etc/shells.'

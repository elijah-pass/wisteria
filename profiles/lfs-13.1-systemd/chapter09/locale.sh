#!/bin/bash
# LFS 13.1-systemd, section 9.7 — Configuring the System Locale.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/locale.html
set -euo pipefail

fail() {
    printf 'Chapter 9 locale: %s\n' "$*" >&2
    exit 1
}

# Absolute /etc paths only belong to Wisteria inside the managed chroot.
# Check the staged script and the completed Chapter 8 tree before writing.
[[ $# == 0 && $0 == /.wisteria-step/locale.sh && $EUID == 0 &&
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
for path in /etc/locale.conf /etc/profile; do
    [[ ! -e $path && ! -L $path ]] || fail "Already exists: $path"
done
umask 022
set -C

# LC_ALL overrides every category for one command. Check the installed
# Glibc data before making either locale a login default. The currency
# field includes a space after USD, as specified by the locale.
check_locale() {
    local value
    value=$(LC_ALL="$1" locale "$2") || fail "Cannot read $1 $2."
    printf '%s %s = %s\n' "$1" "$2" "$value"
    [[ $value == "$3" ]] || fail "Unexpected $1 $2."
}

# Glibc's en_US locale identifies the language as American English.
check_locale en_US.UTF-8 language 'American English'
check_locale en_US.UTF-8 charmap UTF-8
check_locale en_US.UTF-8 int_curr_symbol 'USD '
check_locale en_US.UTF-8 int_prefix 1
check_locale C.UTF-8 charmap UTF-8

# systemd reads locale.conf at boot. A login shell also needs /etc/profile
# to export the settings to its child processes. Quoting the heredoc
# delimiter leaves the shell expansions for login time.
cat > /etc/locale.conf <<'EOF'
LANG=en_US.UTF-8
EOF

cat > /etc/profile <<'EOF'
# Begin /etc/profile

# Clear inherited overrides by name. An inherited value can contain
# whitespace, so splitting the output of locale into words is unsafe.
unset LANG LANGUAGE LC_ALL LC_CTYPE LC_NUMERIC LC_TIME LC_COLLATE \
      LC_MONETARY LC_MESSAGES LC_PAPER LC_NAME LC_ADDRESS LC_TELEPHONE \
      LC_MEASUREMENT LC_IDENTIFICATION

# The Linux console has a limited glyph set. An unset TERM selects the
# system default even when Bash is running with nounset (set -u).
if [[ "${TERM:-}" = linux ]]; then
    export LANG=C.UTF-8
else
    source /etc/locale.conf
    export LANG

    # Export category overrides added later to locale.conf. The -v test
    # checks whether a variable is set without reading an unset value.
    for wisteria_locale_key in LC_CTYPE LC_NUMERIC LC_TIME LC_COLLATE \
            LC_MONETARY LC_MESSAGES LC_PAPER LC_NAME LC_ADDRESS LC_TELEPHONE \
            LC_MEASUREMENT LC_IDENTIFICATION; do
        if [[ -v $wisteria_locale_key ]]; then
            export "$wisteria_locale_key"
        fi
    done
    unset wisteria_locale_key
fi

# End /etc/profile
EOF

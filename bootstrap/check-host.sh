#!/bin/bash
# Check the host against section 2.2 of the LFS 13.1-systemd book.
set -u
set -o pipefail
export LC_ALL=C PATH=/usr/bin:/bin

if (( $# != 0 )); then
    printf 'Usage: bash %s\n' "$0" >&2
    exit 2
fi
if (( EUID == 0 )); then
    printf 'ERROR: Run the LFS host check as the unprivileged build user.\n' >&2
    exit 1
fi

failures=0
version_pattern='[0-9]+(\.[0-9]+)+[a-z]?'

fail() {
    printf 'ERROR: %s\n' "$1" >&2
    failures=$((failures + 1))
}

version_at_least() {
    printf '%s\n' "$2" "$1" | sort --version-sort --check=quiet
}

check_version() {
    local tool=$1 minimum=$2 tested_maximum=${3-} output version
    if ! command -v "$tool" >/dev/null; then
        fail "Missing $tool (requires $minimum or later)."
        return
    fi
    if ! output=$("$tool" --version 2>&1) || ! [[ $output =~ $version_pattern ]]; then
        fail "Could not determine the $tool version: ${output%%$'\n'*}"
        return
    fi
    version=${BASH_REMATCH[0]}
    if ! version_at_least "$version" "$minimum"; then
        fail "$tool $version is too old (requires $minimum or later)."
        return
    fi
    printf 'OK: %-9s %s (minimum %s)\n' "$tool" "$version" "$minimum"
    if [[ -n $tested_maximum ]] && ! version_at_least "$tested_maximum" "$version"; then
        printf 'WARNING: %s %s is newer than %s, the newest version tested by LFS 13.1-systemd.\n' \
            "$tool" "$version" "$tested_maximum" >&2
    fi
}

check_alias() {
    local name=$1 target=$2 resolved
    if [[ $name -ef $target ]]; then
        printf 'OK: %s resolves to %s\n' "$name" "$target"
    else
        resolved=$(readlink -e -- "$name" 2>/dev/null) || resolved='missing'
        fail "$name resolves to $resolved (requires $target)."
    fi
}

probe_compiler() (
    local probe
    probe=$(mktemp -d /tmp/wisteria-host-check.XXXXXXXX) || exit 1
    trap 'rm -rf -- "$probe"' EXIT
    export TMPDIR=$probe
    g++ -x c++ -o "$probe/check" - <<'CPP'
#include <iostream>

int main() {
    std::cout << "LFS host check\n";
}
CPP
)

printf 'Host prerequisites for LFS 13.1-systemd\n'
if [[ -r /etc/os-release ]]; then
    (
        . /etc/os-release
        printf 'Distribution: %s\n' "${PRETTY_NAME:-${ID:-unknown}}"
    )
fi
printf 'Architecture: %s\n' "$(uname -m)"

if ! sort_output=$(sort --version 2>&1) || ! version_at_least 10 2; then
    printf 'ERROR: A working sort with version comparison is required.\n' >&2
    exit 1
fi
case $sort_output in
    *uutils*) check_version sort 0.8 ;;
    *) check_version sort 8.1 ;;
esac

check_version bash 3.2
check_version ld 2.13.1 2.47
check_version bison 2.7
check_version diff 2.8.1
check_version find 4.2.31
check_version gawk 4.0.1
check_version gcc 5.4 16.2.0
check_version g++ 5.4 16.2.0
check_version grep 2.5.1a
check_version gzip 1.3.12
check_version m4 1.4.10
check_version make 4.0
check_version patch 2.5.4
check_version perl 5.8.8
check_version python3 3.4
check_version sed 4.1.5
check_version tar 1.22
check_version texi2any 5.0
check_version xz 5.0.0

kernel=$(uname -r) || kernel=unknown
if [[ $kernel =~ ^$version_pattern ]] && version_at_least "${BASH_REMATCH[0]}" 5.10; then
    printf 'OK: Linux kernel %s (minimum 5.10)\n' "$kernel"
else
    fail "Linux kernel $kernel does not meet the 5.10 minimum."
fi

if [[ -c /dev/ptmx ]] && grep -Eq '^[^ ]+ [^ ]+ [^ ]+ [^ ]+ /dev/pts .* - devpts ' /proc/self/mountinfo; then
    printf 'OK: UNIX 98 pseudo-terminals are available.\n'
else
    fail 'UNIX 98 pseudo-terminals require /dev/ptmx and devpts at /dev/pts.'
fi

check_alias /bin/sh /bin/bash
check_alias /usr/bin/awk /usr/bin/gawk
if yacc_version=$(/usr/bin/yacc --version 2>/dev/null) && [[ $yacc_version == *'GNU Bison'* ]]; then
    printf 'OK: /usr/bin/yacc invokes Bison.\n'
else
    fail '/usr/bin/yacc must invoke Bison.'
fi

if cores=$(nproc) && [[ $cores =~ ^[1-9][0-9]*$ ]]; then
    printf 'OK: %s logical CPU(s) available.\n' "$cores"
else
    fail 'nproc did not report a positive CPU count.'
fi

if probe_compiler; then
    printf 'OK: g++ compiled and linked a C++ program.\n'
else
    fail 'g++ could not compile and link the C++ probe.'
fi

if (( failures != 0 )); then
    printf 'LFS host check failed (%d required checks).\n' "$failures" >&2
    exit 1
fi
printf 'LFS host check passed.\n'

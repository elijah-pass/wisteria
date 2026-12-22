#!/bin/bash
# Check the host against section 2.2 of the LFS 13.1-systemd book.
# set -u treats unset variables as errors. With pipefail, a failed command
# anywhere in a pipeline makes the entire pipeline report failure.
# Each prerequisite check handles its own failures and contributes to the report.
set -u
set -o pipefail

# Use the system tools and consistent English command output and sort order.
export LC_ALL=C PATH=/usr/bin:/bin

# (( ... )) evaluates an arithmetic test. $# counts the supplied arguments,
# $0 names this script, and an effective UID of 0 identifies root.
# The check needs the same permissions as the unprivileged LFS build user.
if (( $# != 0 )); then
    printf 'Usage: bash %s\n' "$0" >&2
    exit 2
fi
if (( EUID == 0 )); then
    printf 'ERROR: Run the LFS host check as the unprivileged build user.\n' >&2
    exit 1
fi

# Collect failures so the report can show all unmet requirements together.
# The regular expression finds a dotted version with an optional letter suffix.
# + means one or more repetitions, \. matches a literal dot, and ? makes the
# final letter optional, as in the minimum version 2.5.1a for grep.
failures=0
version_pattern='[0-9]+(\.[0-9]+)+[a-z]?'

# >&2 sends the diagnostic to standard error. $(( ... )) evaluates arithmetic
# and increments the failure count for the final exit-status decision.
fail() {
    printf 'ERROR: %s\n' "$1" >&2
    failures=$((failures + 1))
}

# $1 is the actual version and $2 is the required minimum. Print the minimum
# first and use version-aware sorting so 10 comes after 2. --check=quiet
# returns success if those two lines are already in ascending version order.
version_at_least() {
    printf '%s\n' "$2" "$1" | sort --version-sort --check=quiet
}

check_version() {
    # ${3-} supplies an empty value when the optional tested maximum is omitted.
    local tool=$1 minimum=$2 tested_maximum=${3-} output version
    # command -v finds the tool on PATH. Its output is discarded because the
    # check only needs its exit status to determine whether the tool is available.
    if ! command -v "$tool" >/dev/null; then
        fail "Missing $tool (requires $minimum or later)."
        return
    fi

    # Capture --version output, including standard error via 2>&1. The =~
    # operator matches the version pattern, and %% strips the longest suffix
    # starting at a newline to keep the error message's first line.
    if ! output=$("$tool" --version 2>&1) || ! [[ $output =~ $version_pattern ]]; then
        fail "Could not determine the $tool version: ${output%%$'\n'*}"
        return
    fi

    # BASH_REMATCH[0] holds the full text matched by the regular expression.
    version=${BASH_REMATCH[0]}
    if ! version_at_least "$version" "$minimum"; then
        fail "$tool $version is too old (requires $minimum or later)."
        return
    fi

    # %-9s left-aligns the tool name in a column at least nine characters wide.
    # Versions above the book's tested range are warnings and leave the failure
    # count as it is.
    printf 'OK: %-9s %s (minimum %s)\n' "$tool" "$version" "$minimum"
    if [[ -n $tested_maximum ]] && ! version_at_least "$tested_maximum" "$version"; then
        printf 'WARNING: %s %s is newer than %s, the newest version tested by LFS 13.1-systemd.\n' \
            "$tool" "$version" "$tested_maximum" >&2
    fi
}

# -ef tests whether two paths refer to the same device and inode, following
# symlinks. This checks that an alias reaches the implementation LFS expects.
check_alias() {
    local name=$1 target=$2 resolved
    if [[ $name -ef $target ]]; then
        printf 'OK: %s resolves to %s\n' "$name" "$target"
    else
        # readlink -e gives the canonical path when every component exists.
        resolved=$(readlink -e -- "$name" 2>/dev/null) || resolved='missing'
        fail "$name resolves to $resolved (requires $target)."
    fi
}

# The parenthesized function body runs in a subshell. Its temporary directory,
# TMPDIR setting, and EXIT trap are scoped to the compiler probe.
probe_compiler() (
    local probe
    # mktemp -d creates a directory with a unique suffix. The EXIT trap
    # removes that directory when the probe ends, even after a compile failure.
    probe=$(mktemp -d /tmp/wisteria-host-check.XXXXXXXX) || exit 1
    trap 'rm -rf -- "$probe"' EXIT
    export TMPDIR=$probe

    # -x c++ selects the language, - reads source from standard input, and
    # -o specifies the output executable. Including iostream tests the standard
    # C++ headers and linking against the standard library. A quoted here-document
    # delimiter preserves the C++ source exactly as written.
    g++ -x c++ -o "$probe/check" - <<'CPP'
#include <iostream>

int main() {
    std::cout << "LFS host check\n";
}
CPP
)

# Identify the distribution and machine architecture alongside the tool results.
printf 'Host prerequisites for LFS 13.1-systemd\n'
if [[ -r /etc/os-release ]]; then
    (
        # Load the distribution metadata only in this subshell. The nested
        # :- expressions choose the first nonempty value for display.
        . /etc/os-release
        printf 'Distribution: %s\n' "${PRETTY_NAME:-${ID:-unknown}}"
    )
fi
printf 'Architecture: %s\n' "$(uname -m)"

# Check that sort can perform the version comparisons used by every tool check.
# The case patterns identify uutils in its version banner and select its minimum.
if ! sort_output=$(sort --version 2>&1) || ! version_at_least 10 2; then
    printf 'ERROR: A working sort with version comparison is required.\n' >&2
    exit 1
fi
case $sort_output in
    *uutils*) check_version sort 0.8 ;;
    *) check_version sort 8.1 ;;
esac

# The required tool versions come from the pinned LFS book. A third argument
# records the tested maximum for tools whose newer versions may affect a build.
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

# uname -r reports the running kernel release. Anchor the version pattern at
# the start to compare its numeric version while allowing a release suffix.
kernel=$(uname -r) || kernel=unknown
if [[ $kernel =~ ^$version_pattern ]] && version_at_least "${BASH_REMATCH[0]}" 5.10; then
    printf 'OK: Linux kernel %s (minimum 5.10)\n' "$kernel"
else
    fail "Linux kernel $kernel does not meet the 5.10 minimum."
fi

# UNIX 98 pseudo-terminals need the /dev/ptmx character device (-c) and a
# devpts filesystem at /dev/pts. Each [^ ]+ in the expression matches one of
# mountinfo's first four fields. The mount point follows, and the " - "
# separator precedes the filesystem type.
# grep -Eq quietly tests for a mount record matching the extended expression.
if [[ -c /dev/ptmx ]] && grep -Eq '^[^ ]+ [^ ]+ [^ ]+ [^ ]+ /dev/pts .* - devpts ' /proc/self/mountinfo; then
    printf 'OK: UNIX 98 pseudo-terminals are available.\n'
else
    fail 'UNIX 98 pseudo-terminals require /dev/ptmx and devpts at /dev/pts.'
fi

# Check the default shell and awk implementation. The yacc entry may be a
# wrapper, so its version output must identify GNU Bison.
check_alias /bin/sh /bin/bash
check_alias /usr/bin/awk /usr/bin/gawk
if yacc_version=$(/usr/bin/yacc --version 2>/dev/null) && [[ $yacc_version == *'GNU Bison'* ]]; then
    printf 'OK: /usr/bin/yacc invokes Bison.\n'
else
    fail '/usr/bin/yacc must invoke Bison.'
fi

# nproc reports the logical CPUs available to this process. The pattern
# requires a positive integer so later build jobs have a valid CPU count.
if cores=$(nproc) && [[ $cores =~ ^[1-9][0-9]*$ ]]; then
    printf 'OK: %s logical CPU(s) available.\n' "$cores"
else
    fail 'nproc did not report a positive CPU count.'
fi

# Tool version checks establish prerequisites. Compiling and linking a real
# C++ program tests the compiler, linker, and development libraries together.
if probe_compiler; then
    printf 'OK: g++ compiled and linked a C++ program.\n'
else
    fail 'g++ could not compile and link the C++ probe.'
fi

# Report the accumulated required-check failures. Exit 1 signals setup that
# the host check failed. The final printf completes a successful check.
if (( failures != 0 )); then
    printf 'LFS host check failed (%d required checks).\n' "$failures" >&2
    exit 1
fi
printf 'LFS host check passed.\n'

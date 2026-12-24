#!/bin/bash
# First milestone acceptance for LFS 13.1-systemd. Exercise the finished
# userspace in the launcher's private, read-only view of the target.
set -euo pipefail

fail() {
    printf 'Acceptance probe: %s\n' "$*" >&2
    exit 1
}

# Check the chroot and staged copy before creating anything. The host
# launcher supplies a minimal environment and disables startup files for
# this wrapper so it can check the login shell separately.
[[ $# == 0 && $EUID == 0 && $0 == /.wisteria-step/probe.sh &&
    $PWD == / && $(pwd -P) == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && ! -v LFS && ! -v WSL_DISTRO_NAME &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_PRELOAD && ! -v LD_LIBRARY_PATH ]] ||
    fail 'Expected the managed acceptance chroot.'
[[ -f /sources/md5sums && -f /usr/lib/systemd/systemd && ! -e /tools && ! -L /tools &&
    -f /etc/lfs-release && ! -L /etc/lfs-release && $(</etc/lfs-release) == 13.1-systemd ]] ||
    fail 'Expected the finished LFS 13.1-systemd target.'
[[ -d /.wisteria-step && ! -L /.wisteria-step &&
    $(stat -c '%a:%u:%g' /.wisteria-step) == 700:0:0 &&
    -f $0 && ! -L $0 && $(stat -c '%a:%u:%g:%h' "$0") == 600:0:0:1 ]] ||
    fail 'Unexpected staging directory or probe permissions.'

# Use an empty home for the login shell and keep GCC's temporary files
# beside the source. The private tmpfs disappears with the namespace.
scratch=$(mktemp -d /.wisteria-step/acceptance.XXXXXXXX)
cd "$scratch"
export HOME="$scratch" TMPDIR="$scratch" LC_ALL=C

# The quoted delimiter leaves the C escape sequences intact. fputs calls
# libc and fflush makes a failed write visible in the program's status.
cat > probe.c <<'C'
#include <stdio.h>

int main(void)
{
    if (fputs("wisteria-c-ok\n", stdout) == EOF || fflush(stdout) == EOF)
        return 1;
    return 0;
}
C

# Start the installed Bash as a login shell. Its profile should export the
# default locale for TERM=dumb. Compile inside that shell using GCC's
# ordinary linker defaults so the probe exercises the native toolchain.
shell_version=$(/bin/bash --login -ec '
    [[ $LANG == en_US.UTF-8 && $(printenv LANG) == "$LANG" ]] ||
        { printf "Unexpected login locale: %s\n" "${LANG:-unset}" >&2; exit 1; }
    printf "%s\n" "$BASH_VERSION"
    /usr/bin/gcc -std=c17 -Wall -Wextra -Werror -o probe probe.c
') || fail 'Target Bash login or native C compilation failed.'
[[ $shell_version == 5.3.* ]] || fail "Unexpected Bash version: $shell_version"
compiler=$(/usr/bin/gcc -dumpfullversion)
target=$(/usr/bin/gcc -dumpmachine)
[[ $compiler == 16.2.0 && $target == x86_64-pc-linux-gnu ]] ||
    fail "Unexpected native compiler: $compiler ($target)"

# ELF program headers (-l) identify the loader. The dynamic section (-d)
# lists shared libraries under NEEDED. -W keeps each entry on one line.
elf=$(readelf -W -l -d -- probe) || fail 'Could not inspect the compiled ELF program.'
interpreter=/lib64/ld-linux-x86-64.so.2
library=libc.so.6
[[ $elf == *"[Requesting program interpreter: $interpreter]"* && -x $interpreter ]] ||
    fail "Expected dynamic interpreter $interpreter."
[[ $elf == *'(NEEDED)'*"Shared library: [$library]"* && -f /usr/lib/$library ]] ||
    fail "Expected a dynamic dependency on $library."

# Execute directly so the kernel selects the interpreter recorded above.
# Capture the status before any other command and compare stdout byte for
# byte, including the newline that command substitution would strip.
status=0
./probe > output || status=$?
(( status == 0 )) || fail "The compiled program exited with status $status."
printf 'wisteria-c-ok\n' | cmp -s - output || fail 'Unexpected C program output.'

# The driver compares only these stable observations. Temporary paths and
# compiler diagnostics stay out of the report's comparison fields.
printf 'ACCEPT shell=%s\n' "$shell_version"
printf 'ACCEPT compiler=%s\n' "$compiler"
printf 'ACCEPT target=%s\n' "$target"
printf 'ACCEPT interpreter=%s\n' "$interpreter"
printf 'ACCEPT library=%s\n' "$library"
printf 'ACCEPT output=%s\n' "$(<output)"
printf 'ACCEPT exit=%d\n' "$status"

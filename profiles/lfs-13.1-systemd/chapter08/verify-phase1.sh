#!/bin/bash
# Native acceptance checks for LFS 13.1-systemd sections 8.3–8.5.
# A fresh chroot checks the essential build environment and toolchain on
# every invocation, then the selected package installations at this boundary.
set -euo pipefail

fail() {
    printf 'Chapter 8 Phase 1 verification: %s\n' "$*" >&2
    exit 1
}

[[ $EUID == 0 && $0 == /.wisteria-step/verify-phase1.sh &&
    $(/usr/bin/id -un) == root && $(/usr/bin/id -g) == 0 &&
    $PWD == / && $(pwd -P) == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ! -v LFS && ! -v LFS_TGT && ! -v CONFIG_SITE && ! -v WSL_DISTRO_NAME && ! -v WSLENV &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_LIBRARY_PATH && ! -v LD_PRELOAD &&
    ! -v CC && ! -v CXX && ! -v CFLAGS && ! -v CXXFLAGS && ! -v CPPFLAGS && ! -v LDFLAGS &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && $(umask) == 0022 ]] ||
    fail 'Expected the clean native Chapter 8 verification environment.'
[[ -d /sources && ! -L /sources &&
    $(stat -c '%a:%u:%g' -- /sources) == 1777:0:0 &&
    -f /sources/md5sums && ! -L /sources/md5sums &&
    -d /.wisteria-step && ! -L /.wisteria-step &&
    $(stat -c '%a:%u:%g' -- /.wisteria-step) == 700:0:0 ]] ||
    fail 'Expected the managed sources and private staging directories.'
[[ ! -e /tools && ! -L /tools && ! -e /usr/lib64 && ! -L /usr/lib64 ]] ||
    fail 'Unexpected cross-toolchain or /usr/lib64 directory.'
for name in bin lib sbin; do
    [[ -L /$name && $(readlink -- "/$name") == "usr/$name" ]] ||
        fail "Unexpected merged-usr link: /$name"
done
if [[ ${WISTERIA_AFTER_CLEANUP:-} == 1 ]]; then
    [[ $(id -u nobody) == 65534 && $(id -g nobody) == 65534 ]] ||
        fail 'The permanent unprivileged account is missing.'
else
    [[ $(id -u tester) == 101 && $(id -g tester) == 101 ]] ||
        fail 'The unprivileged account needed for Chapter 8 tests is missing.'
fi

# Check that the private chroot still has the kernel interfaces needed by
# native programs. The temporary toolchain already includes Util-linux, so
# findmnt can now inspect the exact mount points and their filesystem types.
for entry in /dev/pts:devpts /proc:proc /sys:sysfs /run:tmpfs; do
    mount_path=${entry%:*}
    mount_type=${entry##*:}
    [[ $(findmnt -rn -o FSTYPE --mountpoint "$mount_path") == "$mount_type" ]] ||
        fail "Missing kernel filesystem at $mount_path."
done
[[ -c /dev/null && -c /dev/pts/ptmx && -r /proc/self/mountinfo && -d /sys/kernel ]] ||
    fail 'Missing devices or unusable kernel filesystems.'
printf '%s\n' 'Verified native Chapter 8 build environment.'

# The later verifier passes this flag only when Libxcrypt is part of the
# requested installed prefix. It owns the two crypt manual pages that
# were intentionally omitted by Man-pages in Chapter 8's first package.
libxcrypt_installed=false
if [[ ${1:-} == --libxcrypt-installed ]]; then
    libxcrypt_installed=true
    shift
fi

# With no arguments (or baseline), verify only the environment and native
# compilers. The host can also pass one step, a completed ordered subset,
# or all three steps once these package installations have succeeded.
if [[ $# == 1 && $1 == baseline ]]; then
    set --
elif [[ $# == 1 && $1 == all ]]; then
    set -- 08-03-man-pages 08-04-iana-etc 08-05-glibc
fi
previous_rank=0
for step in "$@"; do
    case $step in
        08-03-man-pages) rank=1 ;;
        08-04-iana-etc) rank=2 ;;
        08-05-glibc) rank=3 ;;
        *) fail "Unknown Phase 1 package step: $step" ;;
    esac
    (( rank > previous_rank )) || fail 'Expected unique package steps in book order.'
    previous_rank=$rank
done

# Temporary compiler outputs and other probe files stay below this
# invocation's private staging directory. TMPDIR also gives the tools a
# place for temporary files without modifying the installed system.
probe_dir=$(mktemp -d /.wisteria-step/phase1-check.XXXXXXXX)
readonly probe_dir
cleanup_probe() {
    cd -- /
    rm -rf --one-file-system --preserve-root=all -- "$probe_dir"
}
trap cleanup_probe EXIT
export TMPDIR=$probe_dir LC_ALL=C
cd -- "$probe_dir"

verify_native_toolchain() {
    # Compile and run real C and C++ executables. Before Glibc's final
    # installation these exercise the temporary system; afterwards they
    # also prove that the replacement C library can be loaded and used.
    local compiler program elf
    for compiler in gcc g++; do
        [[ $(command -v "$compiler") == /usr/bin/"$compiler" &&
            $("$compiler" -dumpfullversion) == 16.2.0 &&
            $("$compiler" -dumpmachine) == x86_64-*-linux-gnu ]] ||
            fail "Unexpected native compiler: $compiler"
    done
    [[ -f /usr/lib/libc.so.6 && -f /usr/lib/libstdc++.so.6 &&
        -f /lib64/ld-linux-x86-64.so.2 &&
        /lib64/ld-linux-x86-64.so.2 -ef /usr/lib/ld-linux-x86-64.so.2 ]] ||
        fail 'The target runtime libraries or dynamic loader are missing.'

    cat > hello.c <<'EOF'
#include <gnu/libc-version.h>
#include <stdio.h>
#include <string.h>

int main(void) {
    const char *version = gnu_get_libc_version();
    if (strcmp(version, "2.44") != 0)
        return 1;
    puts("Wisteria native C and Glibc 2.44 work.");
    return 0;
}
EOF
    cat > hello.cpp <<'EOF'
#include <iostream>
#include <string>

int main() {
    const std::string message = "Wisteria native C++ works.";
    std::cout << message << '\n';
}
EOF
    /usr/bin/gcc hello.c -o hello-c
    /usr/bin/g++ hello.cpp -o hello-cxx
    for program in hello-c hello-cxx; do
        elf=$(readelf -W -h -l -d -- "$program")
        [[ $elf =~ Class:[[:space:]]+ELF64 &&
            $elf =~ Machine:[[:space:]]+Advanced\ Micro\ Devices\ X86-64 &&
            $elf == *'[Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]'* &&
            $elf == *'Shared library: [libc.so.6]'* ]] ||
            fail "Unexpected ELF architecture or runtime dependencies: $program"
        if [[ $program == hello-cxx ]]; then
            [[ $elf == *'Shared library: [libstdc++.so.6]'* ]] ||
                fail 'The C++ runtime dependency is missing.'
        fi
    done
    [[ $(./hello-c) == 'Wisteria native C and Glibc 2.44 work.' &&
        $(./hello-cxx) == 'Wisteria native C++ works.' ]] ||
        fail 'Could not execute both native compiler probes.'
    printf '%s\n' 'Native C and C++ compilation, linking, ELF metadata and execution passed.'
}

# Compare representative installed data with a pinned source archive.
# The host already verified the archive's release checksum. tar -xO writes
# the selected member to stdout without extracting anything. A recipe may
# specify its known installation-time text substitution when applicable.
verify_archive_member() {
    local archive=$1 member=$2 installed=$3 expected actual
    [[ -f "$archive" && ! -L $archive &&
        $(stat -c '%a:%u:%g:%h' -- "$archive") == 644:0:0:1 &&
        -s $installed && -f $installed && ! -L $installed ]] ||
        fail "Missing archive or installed file: $installed"
    if [[ $# == 4 ]]; then
        expected=$(tar -xOf "$archive" "$member" | sed -e "$4" | sha256sum) ||
            fail "Could not transform source archive member: $member"
    else
        expected=$(tar -xOf "$archive" "$member" | sha256sum) ||
            fail "Could not read source archive member: $member"
    fi
    actual=$(sha256sum -- "$installed")
    [[ ${expected%% *} == "${actual%% *}" ]] ||
        fail "Installed data differs from the pinned input: $installed"
}

verify_man_pages() {
    # Section 8.3 installs the uncompressed documentation. The upstream
    # nonso.mk replaces the (unreleased) placeholder in each .TH header
    # with DISTVERSION (6.18). These sample pages already have dates, so
    # reproduce that version substitution and compare every resulting byte.
    local page count
    local archive=/sources/man-pages-6.18.tar.xz
    for page in man2/open.2 man3/printf.3 man5/proc.5 man7/man-pages.7; do
        verify_archive_member "$archive" "man-pages-6.18/man/$page" "/usr/share/man/$page" \
            '/^\.TH /s/(unreleased)/6.18/'
    done
    count=$(find /usr/share/man \( -type f -o -type l \) -printf '.' | wc -c)
    (( count >= 2400 )) || fail "Too few installed manual pages: $count"
    # The book removes both crypt-related pages because Libxcrypt installs
    # its own versions in Phase 3. Check the appropriate state at each
    # boundary instead of rejecting the later package's valid files.
    for page in crypt.3 crypt_r.3; do
        if [[ $libxcrypt_installed == true ]]; then
            [[ -s /usr/share/man/man3/$page && -f /usr/share/man/man3/$page ]] ||
                fail "Libxcrypt did not install its manual page: $page"
        else
            [[ ! -e /usr/share/man/man3/$page && ! -L /usr/share/man/man3/$page ]] ||
                fail "Unexpected Man-pages crypt file: $page"
        fi
    done
    printf 'Man-pages 6.18 verified (%s installed entries; sample bytes match the versioned source).\n' "$count"
}

verify_iana_etc() {
    # Section 8.4 copies these two data files verbatim. Verify every byte,
    # rather than relying only on the presence of a few entries.
    local name
    local archive=/sources/iana-etc-20260805.tar.gz
    for name in services protocols; do
        verify_archive_member "$archive" "iana-etc-20260805/$name" "/etc/$name"
    done
    printf '%s\n' 'Iana-Etc 20260805 verified: both installed files match the pinned archive.'
}

# Compare configuration directives independently of comments and blank
# lines. awk also normalizes repeated whitespace between fields.
config_directives() {
    awk 'NF && $1 !~ /^#/ { $1 = $1; print }' "$1"
}

verify_glibc() {
    local program path name encoding observed
    # These interfaces must be executable after replacing the temporary
    # Glibc. The loader and libc versions must agree with the pinned release.
    for program in gencat getconf getent iconv ldconfig ldd locale localedef tzselect zdump zic; do
        path=$(command -v "$program") || fail "Missing Glibc program: $program"
        [[ $path == /usr/bin/"$program" || $path == /usr/sbin/"$program" ]] ||
            fail "Unexpected Glibc program path: $path"
    done
    [[ $(getconf GNU_LIBC_VERSION) == 'glibc 2.44' ]] ||
        fail 'Unexpected installed Glibc version.'
    [[ -f /etc/nsswitch.conf && ! -L /etc/nsswitch.conf &&
        -f /etc/ld.so.conf && ! -L /etc/ld.so.conf &&
        -d /etc/ld.so.conf.d && ! -L /etc/ld.so.conf.d ]] ||
        fail 'Missing NSS or dynamic-loader configuration.'

    # ldd was adjusted to use the canonical loader paths specified by LFS.
    # Exercise it and the dynamic loader on a binary built just above.
    grep -q '^RTLDLIST=.*/lib' /usr/bin/ldd ||
        fail 'Missing loader paths in ldd.'
    if grep -q '^RTLDLIST=.*/usr/' /usr/bin/ldd; then
        fail 'ldd still contains the original hardcoded /usr loader path.'
    fi
    /lib64/ld-linux-x86-64.so.2 --verify ./hello-c
    ldd ./hello-cxx

    # Section 8.5.2.1 establishes the local and eventual systemd-backed
    # name service order. Exercise file-based resolution without a network
    # or needing Systemd to have been installed already.
    config_directives /etc/nsswitch.conf > nsswitch.actual
    diff -u nsswitch.actual - <<'EOF' || fail 'Unexpected NSS configuration.'
passwd: files systemd
group: files systemd
shadow: files systemd
hosts: mymachines resolve [!UNAVAIL=return] files myhostname dns
networks: files
protocols: files
services: files
ethers: files
rpc: files
EOF
    [[ $(getent passwd root) == root:x:0:0:* && $(getent group root) == root:x:0:* ]] ||
        fail 'Could not resolve the root account and group through NSS.'
    getent hosts localhost
    getent protocols tcp | awk '$1 == "tcp" && $2 == 6 { found=1 } END { exit !found }' ||
        fail 'Could not resolve the TCP protocol.'
    getent services ssh | awk '$1 == "ssh" && $2 == "22/tcp" { found=1 } END { exit !found }' ||
        fail 'Could not resolve the SSH service.'

    # The book lists this minimum locale set to support later test suites.
    # Exercise each requested spelling instead of relying on the normalized
    # spellings used by locale -a. An unavailable locale can silently fall
    # back to C, so check the reported character map and reject warnings.
    [[ -s /usr/lib/locale/locale-archive ]] || fail 'Missing installed locale archive.'
    while read -r name encoding; do
        observed=$(LC_ALL="$name" locale charmap 2>locale-errors) ||
            fail "Could not load locale $name."
        [[ $observed == "$encoding" && ! -s locale-errors ]] ||
            fail "Unexpected locale $name: $observed"
    done <<'EOF'
C.UTF-8 UTF-8
cs_CZ.UTF-8 UTF-8
de_DE ISO-8859-1
de_DE@euro ISO-8859-15
de_DE.UTF-8 UTF-8
el_GR ISO-8859-7
en_GB ISO-8859-1
en_GB.UTF-8 UTF-8
en_HK ISO-8859-1
en_PH ISO-8859-1
en_US ISO-8859-1
en_US.UTF-8 UTF-8
es_ES@euro ISO-8859-15
es_MX ISO-8859-1
fa_IR UTF-8
fr_FR ISO-8859-1
fr_FR@euro ISO-8859-15
fr_FR.UTF-8 UTF-8
is_IS ISO-8859-1
is_IS.UTF-8 UTF-8
it_IT ISO-8859-1
it_IT@euro ISO-8859-15
it_IT.UTF-8 UTF-8
ja_JP EUC-JP
ja_JP.UTF-8 UTF-8
nl_NL@euro ISO-8859-15
ru_RU.KOI8-R KOI8-R
ru_RU.UTF-8 UTF-8
se_NO.UTF-8 UTF-8
ta_IN.UTF-8 UTF-8
tr_TR.UTF-8 UTF-8
zh_CN.GB18030 GB18030
zh_HK.BIG5-HKSCS BIG5-HKSCS
zh_TW.UTF-8 UTF-8
EOF
    printf '%s\n' 'Verified language and character-set locales for Chapter 8 tests.'

    # Section 8.5.2.2 creates POSIX and leap-second zone tables. The project
    # chooses UTC for the default local time; env -u TZ ensures date uses
    # that configured timezone rather than an environment override.
    for path in Etc/UTC posix/Etc/UTC right/Etc/UTC America/New_York posixrules \
        zone.tab zone1970.tab iso3166.tab; do
        [[ -s /usr/share/zoneinfo/$path ]] || fail "Missing timezone data: $path"
    done
    [[ -L /etc/localtime && /etc/localtime -ef /usr/share/zoneinfo/Etc/UTC &&
        $(env -u TZ date -d @0 '+%Y-%m-%d %T %Z') == '1970-01-01 00:00:00 UTC' ]] ||
        fail 'The configured local timezone is not UTC.'

    # Section 8.5.2.3 adds local and optional software library paths, and
    # an include directory for later library configuration.
    config_directives /etc/ld.so.conf > ld-so.actual
    diff -u ld-so.actual - <<'EOF' || fail 'Unexpected dynamic-loader search configuration.'
/usr/local/lib
/opt/lib
include /etc/ld.so.conf.d/*.conf
EOF
    printf '%s\n' 'Glibc 2.44 loader, NSS databases, locale archive and UTC timezone verified.'
}

verify_native_toolchain
for step in "$@"; do
    case $step in
        08-03-man-pages) verify_man_pages ;;
        08-04-iana-etc) verify_iana_etc ;;
        08-05-glibc) verify_glibc ;;
    esac
    printf 'Native package verification passed: %s\n' "$step"
done

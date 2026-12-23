#!/bin/bash
# Wisteria's acceptance checks for the cleaned Chapter 7 system. These run
# before the host saves the permanent temporary-system backup in section 7.15.
set -euo pipefail

fail() {
    printf 'Chapter 7 cleanup verification: %s\n' "$*" >&2
    exit 1
}

# Require the same clean native shell used for the package builds. In this
# stage the old cross-toolchain directory must already have been removed.
[[ $# == 0 && $EUID == 0 && $0 == /.wisteria-step/verify-cleanup.sh &&
    $PWD == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    $(id -un) == root && $(id -g) == 0 &&
    ! -v LFS && ! -v LFS_TGT && ! -v CONFIG_SITE && ! -v WSL_DISTRO_NAME && ! -v WSLENV &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_LIBRARY_PATH && ! -v LD_PRELOAD &&
    ! -v CC && ! -v CXX && ! -v CFLAGS && ! -v CXXFLAGS && ! -v CPPFLAGS && ! -v LDFLAGS &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && $(umask) == 0022 ]] ||
    fail 'Expected the clean native Chapter 7 chroot.'
[[ -f /sources/md5sums && ! -L /sources/md5sums &&
    -d /.wisteria-step && ! -L /.wisteria-step &&
    $(stat -c '%a:%u:%g' -- /.wisteria-step) == 700:0:0 ]] ||
    fail 'Expected the managed target and private staging directory.'

# Verify each of the book's cleanup operations. Check the directory entries
# themselves with physical traversal so dangling symlinks and hidden files
# would also be reported. The shared libraries and headers remain available.
for path in /usr/share/{info,man,doc} /usr/{lib,libexec}; do
    [[ -d $path && ! -L $path && $(readlink -e -- "$path") == "$path" &&
        $(stat -c '%a:%u:%g' -- "$path") == 755:0:0 ]] ||
        fail "Unexpected directory or permissions: $path"
done
for path in /usr/share/{info,man,doc}; do
    remaining=$(find -P "$path" -xdev -mindepth 1 -maxdepth 1 -print -quit)
    [[ -z $remaining ]] || fail "Documentation remains at $remaining."
done
remaining=$(find -P /usr/{lib,libexec} -xdev -name '*.la' -print -quit)
[[ -z $remaining ]] || fail "A libtool archive remains at $remaining."
[[ ! -e /tools && ! -L /tools ]] || fail 'The /tools path remains.'
[[ ! -e /usr/lib64 && ! -L /usr/lib64 ]] || fail 'Unexpected /usr/lib64.'
printf '%s\n' 'Verified empty documentation directories, removed libtool archives, and absent /tools.'

# Confirm the temporary filesystem interfaces and critical paths still work.
# Util-linux is now installed, so findmnt can report mounts visible here.
[[ $(findmnt -rn -o FSTYPE --mountpoint /proc) == proc &&
    $(findmnt -rn -o FSTYPE --mountpoint /sys) == sysfs &&
    $(findmnt -rn -o FSTYPE --mountpoint /run) == tmpfs &&
    $(findmnt -rn -o FSTYPE --mountpoint /dev/pts) == devpts &&
    -c /dev/null && -r /etc/mtab ]] || fail 'The chroot kernel-backed filesystems are unusable.'
for link in bin lib sbin; do
    [[ -L /$link && $(readlink -- "/$link") == "usr/$link" &&
        $(stat -c '%u:%g' -- "/$link") == 0:0 ]] || fail "Unexpected merged-usr link: /$link"
done
[[ -L /usr/bin/sh && $(readlink -- /usr/bin/sh) == bash &&
    -L /usr/bin/cc && $(readlink -- /usr/bin/cc) == gcc &&
    $(stat -c '%a:%u:%g' -- /root) == 750:0:0 &&
    $(stat -c '%a:%u:%g' -- /tmp) == 1777:0:0 &&
    $(stat -c '%a:%u:%g' -- /var/tmp) == 1777:0:0 &&
    $(stat -c '%a:%u:%g' -- /sources) == 1777:0:0 &&
    $(id -u tester) == 101 && $(id -g tester) == 101 ]] ||
    fail 'The expected target layout or temporary build accounts are missing.'

# Confirm the compilers and their helper executables still come from the
# native GCC pass 2 installation. Then compile and run two small programs to
# demonstrate that removing /tools has left a self-contained build toolchain.
for compiler in gcc g++; do
    [[ $(command -v "$compiler") == /usr/bin/"$compiler" &&
        $("$compiler" -dumpfullversion) == 16.2.0 &&
        $("$compiler" -dumpmachine) == x86_64-lfs-linux-gnu ]] ||
        fail "Unexpected native compiler: $compiler"
    "$compiler" --version
done
native_helpers=/usr/libexec/gcc/x86_64-lfs-linux-gnu/16.2.0
[[ $(readlink -e -- "$(gcc -print-prog-name=cc1)") == "$native_helpers/cc1" &&
    $(readlink -e -- "$(g++ -print-prog-name=cc1plus)") == "$native_helpers/cc1plus" ]] ||
    fail 'The compiler drivers do not select the native helper executables.'
[[ -L /lib64/ld-linux-x86-64.so.2 &&
    /lib64/ld-linux-x86-64.so.2 -ef /usr/lib/ld-linux-x86-64.so.2 &&
    -f /usr/lib/libc.so.6 && -f /usr/lib/libstdc++.so.6 && -f /usr/lib/libgcc_s.so.1 ]] ||
    fail 'The native runtime libraries or dynamic loader are missing.'

# Keep the test sources, binaries and compiler temporary files inside the
# orchestrator's private staging directory. mktemp gives us a new directory
# and the EXIT trap removes that exact directory even if a probe fails.
probe_dir=$(mktemp -d /.wisteria-step/post-cleanup-check.XXXXXXXX)
readonly probe_dir
cleanup_probe() {
    cd -- /
    rm -rf --one-file-system --preserve-root=all -- "$probe_dir"
}
trap cleanup_probe EXIT
export TMPDIR=$probe_dir

cat > "$probe_dir/hello.c" << 'EOF'
#include <stdio.h>

int main(void) {
    puts("Native C works after Chapter 7 cleanup.");
    return 0;
}
EOF

cat > "$probe_dir/hello.cpp" << 'EOF'
#include <iostream>
#include <string>

int main() {
    const std::string message = "Native C++ works after Chapter 7 cleanup.";
    std::cout << message << '\n';
}
EOF

# Inspect the ELF program headers before execution. These fresh native
# binaries must load the target's C runtime through the x86-64 dynamic
# interpreter. The C++ program also links against the native Libstdc++.
/usr/bin/gcc "$probe_dir/hello.c" -o "$probe_dir/hello-c"
/usr/bin/g++ "$probe_dir/hello.cpp" -o "$probe_dir/hello-cxx"
for program in "$probe_dir/hello-c" "$probe_dir/hello-cxx"; do
    elf=$(LC_ALL=C /usr/bin/readelf -W -h -l -d -- "$program")
    [[ $elf =~ Class:[[:space:]]+ELF64 &&
        $elf =~ Machine:[[:space:]]+Advanced\ Micro\ Devices\ X86-64 &&
        $elf == *'[Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]'* &&
        $elf == *'Shared library: [libc.so.6]'* ]] || fail "Unexpected ELF metadata: $program"
    if [[ $program == "$probe_dir/hello-cxx" ]]; then
        [[ $elf == *'Shared library: [libstdc++.so.6]'* ]] || fail 'The C++ runtime dependency is missing.'
    fi
    printf 'Verified post-cleanup native ELF and dynamic loader: %s\n' "${program##*/}"
done
c_result=$("$probe_dir/hello-c")
cxx_result=$("$probe_dir/hello-cxx")
[[ $c_result == 'Native C works after Chapter 7 cleanup.' ]] || fail 'Native C execution failed.'
[[ $cxx_result == 'Native C++ works after Chapter 7 cleanup.' ]] || fail 'Native C++ execution failed.'
printf '%s\n' "$c_result" "$cxx_result"
printf '%s\n' 'Chapter 7 cleanup and post-cleanup native toolchain checks passed.'

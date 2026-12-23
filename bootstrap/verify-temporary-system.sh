#!/bin/bash
# Sourced by the Section 2 and Section 3 runners with LFS set to the
# validated target root and fail available for reporting validation errors.

# Final acceptance at the Chapter 6 boundary uses static inspection. The
# temporary target programs are cross-compiled and will first run in the
# Chapter 7 chroot. In particular GCC pass 2 deliberately ends the usefulness
# of the cross-toolchain, so these checks use Debian's readelf explicitly.
verify_temporary_system() {
    local program path output
    for program in bash m4 gawk grep gzip make patch sed tar xz file find diff gcc g++ ld as readelf; do
        [[ -f $LFS/usr/bin/$program && -x $LFS/usr/bin/$program ]] || fail "Missing target program: /usr/bin/$program"
    done
    [[ -f $LFS/usr/sbin/chroot && -x $LFS/usr/sbin/chroot ]] || fail 'Missing target chroot utility.'
    [[ -L $LFS/usr/bin/sh && $(readlink -- "$LFS/usr/bin/sh") == bash ]] || fail 'Expected target sh -> bash.'
    [[ -L $LFS/usr/bin/cc && $(readlink -- "$LFS/usr/bin/cc") == gcc ]] || fail 'Expected target cc -> gcc.'
    [[ -f $LFS/usr/lib/libc.so.6 && -f $LFS/usr/lib/ld-linux-x86-64.so.2 &&
        -L $LFS/lib64/ld-linux-x86-64.so.2 &&
        $(readlink -- "$LFS/lib64/ld-linux-x86-64.so.2") == ../lib/ld-linux-x86-64.so.2 &&
        $LFS/lib64/ld-linux-x86-64.so.2 -ef $LFS/usr/lib/ld-linux-x86-64.so.2 ]] ||
        fail 'The target C library or dynamic loader is missing.'
    [[ -f $LFS/usr/lib/libstdc++.so.6 ]] || fail 'Missing target C++ runtime library.'
    [[ -L $LFS/usr/lib/libncurses.so && $(readlink -- "$LFS/usr/lib/libncurses.so") == libncursesw.so &&
        -f $LFS/usr/lib/libncursesw.so ]] || fail 'Missing target Ncurses compatibility library link.'
    for path in "$LFS/usr/bin/bash" "$LFS/usr/bin/gcc" "$LFS/usr/bin/ld" "$LFS/usr/sbin/chroot"; do
        output=$(/usr/bin/readelf -W -l -- "$path") || fail "Could not inspect target executable: $path"
        [[ $output == *'[Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]'* ]] ||
            fail "Unexpected dynamic interpreter in $path"
        printf 'Verified target ELF interpreter: %s\n' "$path"
    done
    printf '%s\n' 'Temporary target system verified for Chapter 7.'
}

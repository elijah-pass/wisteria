#!/bin/bash
# LFS 13.1-systemd, section 5.5: Glibc-2.44.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/glibc.html

# On this x86_64 profile, executable files refer to their dynamic loader at
# /lib64/ld-linux-x86-64.so.2. Glibc installs that loader into /usr/lib,
# reachable through the /lib symlink. Create the relative loader links in
# lib64 now, so they will resolve correctly when LFS becomes the root.
# The first ln uses the existing lib64 directory and the basename of the
# link target; the second ln supplies the full compatibility link name.
ln -sfv ../lib/ld-linux-x86-64.so.2 "$LFS/lib64"
ln -sfv ../lib/ld-linux-x86-64.so.2 "$LFS/lib64/ld-lsb-x86-64.so.3"

# Apply the two pinned LFS patches. -N handles the patches in the forward
# direction only, -p1 strips one path component, and -i selects the patch file.
# The FHS patch adjusts runtime data paths; the upstream fixes include a
# fix for tanh on older x86_64 processors and parallel installation issues.
patch -Np1 -i ../glibc-fhs-1.patch
patch -Np1 -i ../glibc-2.44-upstream_fixes-1.patch

mkdir -v build
cd build

# Glibc's configparms sets make variables for this build. Put ldconfig and
# sln in /usr/sbin in the final filesystem layout.
echo 'rootsbindir=/usr/sbin' > configparms

# The eventual target installation prefix is /usr. Specify both triplets to
# force cross-compilation: build is the Debian host, host is the future LFS
# system. Disable the obsolete name service cache daemon, use /usr/lib for
# the shared libraries, and set Linux 5.10 as the minimum supported kernel.
../configure                             \
      --prefix=/usr                      \
      --host="$LFS_TGT"                  \
      --build="$(../scripts/config.guess)" \
      --disable-nscd                     \
      libc_cv_slibdir=/usr/lib           \
      --enable-kernel=5.10

# If the optional msgfmt check warns of a missing or incompatible program,
# the LFS book indicates this is generally harmless. It also advises using
# a single make job if Glibc fails to compile with parallel jobs.
make

# DESTDIR prepends the prepared LFS target to all installation paths while
# leaving the configured runtime prefix at /usr. The caller has verified
# that $LFS is the selected target and that this shell is unprivileged.
make DESTDIR="$LFS" install

# ldd is a shell script containing a list of dynamic loader paths. Remove
# /usr from its RTLDLIST assignment so it uses the /lib and /lib64 paths.
sed '/RTLDLIST=/s@/usr@@g' -i "$LFS/usr/bin/ldd"

# The newly installed C library completes the initial cross-toolchain.
# Test that a minimal program can be compiled and linked. -v and
# -Wl,--verbose reveal the compiler and linker searches. Keep their whole
# output in the build log, including on failure, before checking its details.
# Never run a.out here: its interpreter and libraries belong to the target.
glibc_compile_status=0
echo 'int main(){}' | "$LFS_TGT-gcc" -x c - -v -Wl,--verbose &> dummy.log || glibc_compile_status=$?
cat dummy.log
if (( glibc_compile_status != 0 )); then
    printf 'Glibc sanity check: test compilation failed (exit %d).\n' "$glibc_compile_status" >&2
    return "$glibc_compile_status"
fi

# Each check compares the relevant output with the x86_64 paths documented
# in section 5.5, substituting the actual build's $LFS for /mnt/lfs. Print
# what we observed and stop at the first discrepancy. The compiler log and
# extracted build directory are retained by the runner if a check fails.
verify_glibc_result() {
    local description=$1 expected=$2 actual=$3
    printf '\n%s:\n%s\n' "$description" "$actual"
    if [[ $actual != "$expected" ]]; then
        printf 'Glibc sanity check failed: %s\nExpected:\n%s\n' "$description" "$expected" >&2
        return 1
    fi
}

# Read the ELF program header to confirm the requested interpreter is a
# target runtime path with no $LFS prefix. Strip the readelf label and
# brackets to compare the complete path exactly.
glibc_interpreter=$("$LFS_TGT-readelf" -l a.out |
    sed -n 's/^[[:space:]]*\[Requesting program interpreter: \(.*\)\]$/\1/p')
verify_glibc_result 'Requested program interpreter' '/lib64/ld-linux-x86-64.so.2' "$glibc_interpreter" || return 1

# The linker must have found all three start objects in the new LFS libc.
# Use the book's grep expression; its expected paths include lib/../lib.
# An empty result is a failed check, so allow grep's no-match exit status
# to reach the comparison and produce a diagnostic with the expected output.
glibc_startup_files=$(grep -E -o "$LFS/lib.*/S?crt[1in].*succeeded" dummy.log || true)
glibc_expected_startup=$(printf '%s\n' \
    "$LFS/lib/../lib/Scrt1.o succeeded" \
    "$LFS/lib/../lib/crti.o succeeded" \
    "$LFS/lib/../lib/crtn.o succeeded")
verify_glibc_result 'Target startup files' "$glibc_expected_startup" "$glibc_startup_files" || return 1

# Extract the entire compiler header search list, rather than just the last
# lines, to establish that the new compiler is not searching host headers.
# awk starts collecting after the opening label and stops at the closing one.
glibc_headers=$(awk '
    /^#include <\.\.\.> search starts here:$/ { searching=1; next }
    searching && /^End of search list\.$/ { exit }
    searching { print }
' dummy.log)
glibc_expected_headers=$(printf ' %s\n' \
    "$LFS/tools/lib/gcc/$LFS_TGT/16.2.0/include" \
    "$LFS/tools/lib/gcc/$LFS_TGT/16.2.0/include-fixed" \
    "$LFS/usr/include")
verify_glibc_result 'Compiler header search paths' "$glibc_expected_headers" "$glibc_headers" || return 1

# Extract the linker's SEARCH_DIR entries, one per line. Each leading equal
# sign denotes the configured sysroot; without it, the path is relative to
# the host's filesystem root. The book ignores triplet-specific locations
# when comparing the conventional library directories, so check the equal
# sign on every entry first, then compare the remaining entries in order.
glibc_linker_dirs=$(grep 'SEARCH.*/usr/lib' dummy.log | grep -Eo 'SEARCH_DIR\("[^"]+"\)' || true)
printf '\nLinker search paths:\n%s\n' "$glibc_linker_dirs"
while IFS= read -r glibc_linker_dir; do
    if [[ $glibc_linker_dir != 'SEARCH_DIR("='* ]]; then
        printf 'Glibc sanity check: expected a sysroot-relative linker path, got %s\n' "$glibc_linker_dir" >&2
        return 1
    fi
done <<< "$glibc_linker_dirs"
glibc_standard_dirs=$(grep -v -- '-linux-gnu' <<< "$glibc_linker_dirs" || true)
glibc_expected_dirs=$(printf '%s\n' \
    'SEARCH_DIR("=/usr/local/lib64")' \
    'SEARCH_DIR("=/lib64")' \
    'SEARCH_DIR("=/usr/lib64")' \
    'SEARCH_DIR("=/usr/local/lib")' \
    'SEARCH_DIR("=/lib")' \
    'SEARCH_DIR("=/usr/lib")')
verify_glibc_result 'Conventional linker search paths' "$glibc_expected_dirs" "$glibc_standard_dirs" || return 1

# Finally, verify that the C library and loader selected by the linker
# actually came from the target system's /usr/lib.
glibc_libc=$(grep -E '/lib.*/libc\.so\.6 ' dummy.log || true)
verify_glibc_result 'Target libc' "attempt to open $LFS/usr/lib/libc.so.6 succeeded" "$glibc_libc" || return 1
glibc_loader=$(grep 'found' dummy.log || true)
verify_glibc_result 'Target dynamic loader' "found ld-linux-x86-64.so.2 at $LFS/usr/lib/ld-linux-x86-64.so.2" "$glibc_loader" || return 1

printf '\nGlibc cross-toolchain sanity checks passed.\n'
# The diagnostic output is already in the package log. Delete the temporary
# program and diagnostic file only once every check has passed successfully.
rm -v a.out dummy.log

#!/bin/bash
# LFS 13.1-systemd, section 8.32 — GCC-16.2.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gcc.html

# The final compiler uses the system's standard library directory on x86_64.
# -i.orig modifies the file in place while retaining the original.
case $(uname -m) in
    x86_64) sed -e '/m64=/s/lib64/lib/' -i.orig gcc/config/i386/t-linux64 ;;
esac

# GCC uses an out-of-tree build. At this point GMP, MPFR and MPC are already
# installed in /usr; configure discovers those libraries directly. LD=ld
# selects the final native Binutils linker. The sandbox's temporary compiler
# is already native, so the book omits GCC's own multistage bootstrap here.
# Default PIE and SSP enable position-independent executables and protection
# against stack corruption. Build C and C++ and their native runtimes.
mkdir -v build
cd build
../configure --prefix=/usr            \
             LD=ld                    \
             --enable-languages=c,c++ \
             --enable-default-pie     \
             --enable-default-ssp     \
             --enable-host-pie        \
             --enable-targets=all     \
             --disable-multilib       \
             --disable-bootstrap      \
             --disable-fixincludes    \
             --with-system-zlib
make

# Complex compiler tests can need a larger stack. Set the hard limit as
# the book specifies; GCC adjusts its own soft limit when necessary.
# Use the already-created unprivileged tester account for the full suite.
# The helper keeps each report and the upstream test_summary output in
# the root-owned staging directory before the runner can remove this build.
ulimit -s -H unlimited
source /.wisteria-step/gcc-tests.sh
run_gcc_tests

make install

# The tester owns the build outputs. The installed compiler's include
# directories must belong to root. Resolve these locations before chowning
# them, restricting the operation to this installed GCC version directory.
gcc_include=$(gcc -print-file-name=include)
gcc_triplet=$(gcc -dumpmachine)
[[ $gcc_triplet =~ ^x86_64-[A-Za-z0-9_]+-linux-gnu$ &&
    $gcc_include == "/usr/lib/gcc/$gcc_triplet/16.2.0/include" ]] ||
    step_fail 'Unexpected GCC private include location.'
for gcc_dir in "$gcc_include" "$gcc_include-fixed"; do
    [[ -d $gcc_dir && ! -L $gcc_dir && $(readlink -e -- "$gcc_dir") == "$gcc_dir" ]] ||
        step_fail "Invalid installed GCC include directory: $gcc_dir"
done
chown -v -R root:root "$gcc_include" "$gcc_include-fixed"

# The FHS historical preprocessor path and cc's manual page are relative
# links. cc itself was created during the temporary compiler stage.
ln -svr /usr/bin/cpp /usr/lib
ln -sv gcc.1 /usr/share/man/man1/cc.1

# Binutils loads the compiler's plugin for link-time optimization of GCC
# objects. Confirm the file belongs to the installed compiler before
# publishing the compatibility link in the standard plugin directory.
lto_plugin=$(gcc -print-prog-name=liblto_plugin.so)
[[ -f $lto_plugin &&
    ( $lto_plugin == "/usr/lib/gcc/$gcc_triplet/16.2.0/liblto_plugin.so" ||
      $lto_plugin == "/usr/libexec/gcc/$gcc_triplet/16.2.0/liblto_plugin.so" ) &&
    $(readlink -e -- "$lto_plugin") == "${lto_plugin%/*}/"* &&
    -d /usr/lib/bfd-plugins && $(readlink -e -- /usr/lib/bfd-plugins) == /usr/lib/bfd-plugins ]] ||
    step_fail 'Unexpected GCC LTO plugin installation.'
ln -sfvr "$lto_plugin" /usr/lib/bfd-plugins/

# Verify the final compiler's native source and linker paths before the
# package is committed. The book's verbose link test is saved in the attempt
# logs so the exact startup files, headers, libc and interpreter remain
# inspectable after a successful build. A later fresh chroot verifies that
# the installed compiler works outside this build directory as well.
mkdir -m 0700 -- "$section4_test_results/sanity"
(
    cd "$section4_test_results/sanity"
    printf '%s\n' 'int main(){}' | cc -x c - -v -Wl,--verbose > dummy.log 2>&1
    readelf -W -l a.out | tee interpreter.txt
    grep -Fq 'Requesting program interpreter: /lib64/ld-linux-x86-64.so.2' interpreter.txt ||
        step_fail 'Unexpected final GCC program interpreter.'
    ./a.out

    # Resolve the successful startup-file searches: linker's verbose output
    # contains relative .. components beneath the GCC installation directory.
    for startup in Scrt1.o crti.o crtn.o; do
        found=$(awk -v file="$startup" '$1 == "attempt" && $2 == "to" && $3 == "open" &&
            $4 ~ ("/" file "$") && $5 == "succeeded" {print $4; exit}' dummy.log)
        [[ $found == /usr/lib/* && $(readlink -e -- "$found") == "/usr/lib/$startup" ]] ||
            step_fail "GCC did not use the installed $startup."
        printf '%s\n' "$found succeeded"
    done

    # Read the compiler's angle-bracket include search list and check the
    # installed compiler and system directories. /usr/local/include can be
    # omitted by GCC if it doesn't exist yet; it must never search /tools or
    # an extracted sources path for ordinary system header files.
    awk '/^#include <\.\.\.> search starts here:$/ {in_list=1; next}
         /^End of search list\.$/ {in_list=0} in_list {sub(/^ +/, ""); print}' dummy.log > header-search.txt
    grep -Fxq "$gcc_include" header-search.txt &&
        grep -Fxq "$gcc_include-fixed" header-search.txt &&
        grep -Fxq /usr/include header-search.txt || step_fail 'Unexpected GCC header search list.'
    if [[ -d /usr/local/include ]]; then
        grep -Fxq /usr/local/include header-search.txt || step_fail 'Missing local include directory.'
    fi
    if grep -Eq '^(/tools|/sources|/mnt|/usr/lib64)(/|$)' header-search.txt; then
        step_fail 'GCC header search contains an unexpected temporary path.'
    fi
    grep 'SEARCH_DIR(' dummy.log | sed 's|; |\n|g' > linker-search.txt
    grep -Fq 'SEARCH_DIR("/usr/lib")' linker-search.txt || step_fail 'Missing system library search path.'
    if grep -Eq 'SEARCH_DIR\("(/usr/lib64|/tools[^" ]*|/sources[^" ]*)"\)' linker-search.txt; then
        step_fail 'Final Binutils searches an unexpected temporary or lib64 directory.'
    fi
    grep -Fxq 'attempt to open /usr/lib/libc.so.6 succeeded' dummy.log || step_fail 'GCC did not link installed Glibc.'
    grep -Fxq 'found ld-linux-x86-64.so.2 at /usr/lib/ld-linux-x86-64.so.2' dummy.log ||
        step_fail 'GCC did not find the installed dynamic linker.'

    # Unlike the temporary compiled object, the diagnostic files are kept
    # outside the source tree for inspection and eventual recovery.
    rm -v a.out
)

# GDB auto-load scripts belong in the debugger's conventional share tree
# rather than in the directory reserved for system libraries.
mkdir -pv /usr/share/gdb/auto-load/usr/lib
mv -v /usr/lib/*gdb.py /usr/share/gdb/auto-load/usr/lib

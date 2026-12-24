#!/bin/bash
# Native acceptance checks for LFS 13.1-systemd sections 8.60–8.74.
# Run against the installed system utilities and libraries in a fresh chroot.
set -euo pipefail

fail() {
    printf 'Chapter 8 Phase 6 verification: %s\n' "$*" >&2
    exit 1
}

[[ $EUID == 0 && $0 == /.wisteria-step/verify-phase6.sh && $PWD == / ]] ||
    fail 'Expected the managed native verification environment.'

# The earlier verifier chain still owns the common environment, the final
# C/C++ toolchain and all previously installed packages. Accept either a
# single requested package or an entire ordered completion prefix.
earlier_steps=()
phase6_steps=()
previous_section=0
if [[ $# == 1 && $1 == baseline ]]; then set --; fi
for step in "$@"; do
    case $step in
        08-03-man-pages|08-04-iana-etc|08-05-glibc|08-06-zlib|08-07-bzip2|08-08-xz|08-09-lz4|08-10-zstd|\
        08-11-file|08-12-readline|08-13-pcre2|08-14-m4|08-15-bc|08-16-flex|08-17-tcl|08-18-expect|\
        08-19-dejagnu|08-20-ninja|08-21-pkgconf|08-22-binutils|08-23-gmp|08-24-mpfr|08-25-mpc|08-26-attr|\
        08-27-acl|08-28-libcap|08-29-libxcrypt|08-30-shadow|08-31-gawk|08-32-gcc|08-33-ncurses|08-34-sed|\
        08-35-psmisc|08-36-gettext|08-37-bison|08-38-grep|08-39-bash|08-40-libtool|08-41-gdbm|08-42-gperf|\
        08-43-expat|08-44-inetutils|08-45-less|08-46-perl|08-47-autoconf|08-48-automake|\
        08-49-openssl|08-50-libelf|08-51-libffi|08-52-sqlite|08-53-mpdecimal|08-54-python|\
        08-55-flit-core|08-56-packaging|08-57-wheel|08-58-setuptools|08-59-meson)
            earlier_steps+=("$step") ;;
        08-60-kmod|08-61-coreutils|08-62-diffutils|08-63-findutils|08-64-groff|08-65-grub|08-66-gzip|\
        08-67-iproute2|08-68-kbd|08-69-libpipeline|08-70-make|08-71-patch|08-72-tar|08-73-texinfo|08-74-vim)
            phase6_steps+=("$step") ;;
        *) fail "Unknown Chapter 8 package step: $step" ;;
    esac
    # Force decimal arithmetic for section numbers such as 08 and 09.
    section=$((10#${step:3:2}))
    (( section > previous_section )) || fail 'Expected unique package steps in book order.'
    previous_section=$section
done
/bin/bash --noprofile --norc /.wisteria-step/verify-phase5.sh "${earlier_steps[@]}"
if (( ${#phase6_steps[@]} == 0 )); then exit 0; fi

# Keep generated code, databases and wheels in a private staging
# directory. Separate subdirectories let each package probe run in a
# clean working directory. The EXIT trap removes them even after failure.
probe_dir=$(mktemp -d /.wisteria-step/phase6-check.XXXXXXXX)
readonly probe_dir
cleanup_probe() {
    cd -- /
    rm -rf --one-file-system --preserve-root=all -- "$probe_dir"
}
trap cleanup_probe EXIT
export TMPDIR=$probe_dir LC_ALL=C PYTHONDONTWRITEBYTECODE=1
# Keep tool-specific caches and configuration inside the disposable probe.
export HOME=$probe_dir

require_programs() {
    local directory=$1 program
    shift
    for program in "$@"; do
        [[ -x $directory/$program && $(command -v "$program") == "$directory/$program" ]] ||
            fail "Missing native program: $directory/$program"
    done
}

require_files() {
    local path
    for path in "$@"; do
        [[ -f $path && -s $path ]] || fail "Missing or empty installed file: $path"
    done
}

# Several tools replace temporary versions at the same paths. Check the
# first line of the version banner as well as the installed behavior.
require_version() {
    local program=$1 expected=$2 banner
    banner=$("$program" --version)
    [[ ${banner%%$'\n'*} == "$expected" ]] || fail "Unexpected version of $program: $banner"
}

# Check that the compiler, linker and loader agree on the shared ABI.
check_library() {
    local name=$1 soname=$2 dependencies
    gcc probe.c -o probe "-l$name"
    dependencies=$(readelf -W -d probe)
    [[ $dependencies == *"Shared library: [$soname]"* ]] || fail "Missing dependency on $soname"
    ./probe
}

verify_kmod() {
    require_programs /usr/bin kmod
    require_programs /usr/sbin depmod insmod lsmod modinfo modprobe rmmod
    require_files /usr/include/libkmod.h /usr/lib/libkmod.so.2.5.1
    [[ $(kmod --version) == "kmod version 34.2"* ]] || fail 'Unexpected Kmod version.'
    [[ $(pkg-config --modversion libkmod) == 34.2 ]] || fail 'Unexpected Libkmod metadata.'
    for tool in depmod insmod lsmod modinfo modprobe rmmod; do
        [[ -L /usr/sbin/$tool && /usr/sbin/$tool -ef /usr/bin/kmod ]] || fail "Incorrect Kmod link: $tool"
    done

    # Use an empty local directory. Creating a context exercises the API
    # without loading or unloading any kernel module.
    mkdir modules
    cat > probe.c <<'EOF'
#include <libkmod.h>
int main(void) {
    const char *config[] = {0};
    struct kmod_ctx *ctx = kmod_new("modules", config);
    if (!ctx) return 1;
    kmod_unref(ctx);
    return 0;
}
EOF
    check_library kmod libkmod.so.2
}

verify_coreutils() {
    require_programs /usr/bin cp mv ls sort stat sha256sum wc
    require_programs /usr/sbin chroot
    require_version ls 'ls (GNU coreutils) 9.11'
    require_version chroot 'chroot (GNU coreutils) 9.11'
    require_files /usr/share/man/man8/chroot.8
    [[ ! -e /usr/bin/chroot && ! -e /usr/share/man/man1/chroot.1 ]] || fail 'Unexpected old chroot path.'
    grep -Fq '"8"' /usr/share/man/man8/chroot.8 || fail 'Incorrect chroot manual section.'
    # Check both the temporary tester group name and its numeric ID.
    if grep -Eq '^dummy:|^[^:]+:[^:]*:102:' /etc/group; then
        fail 'Coreutils test group remains in the installed system.'
    fi
    printf 'aé中\n' > input
    [[ $(LC_ALL=en_US.UTF-8 wc -m < input) == 4 ]] || fail 'Incorrect multibyte character count.'
    cp -- input copy
    [[ $(sha256sum < input) == "$(sha256sum < copy)" ]] || fail 'Coreutils copy changed the input.'
}

verify_diffutils() {
    require_programs /usr/bin cmp diff diff3 sdiff
    require_version diff 'diff (GNU diffutils) 3.12'
    printf 'one\ntwo\n' > old
    printf 'one\nthree\n' > new
    # Exit 1 means a difference was found. Exit 2 means a tool error.
    local status=0
    diff -u old new > changes || status=$?
    [[ $status == 1 ]] || fail 'Diff did not report a changed line.'
    grep -Fxq -- '-two' changes && grep -Fxq -- '+three' changes || fail 'Incorrect unified diff.'
    cmp old old
}

verify_findutils() {
    require_programs /usr/bin find locate updatedb xargs
    require_version find 'find (GNU findutils) 4.11.0'
    [[ -d /var/lib/locate ]] || fail 'Missing locate database directory.'
    # A NUL delimiter preserves spaces across the find and xargs pipeline.
    touch 'two words'
    find . -name 'two words' -print0 | xargs -0 printf '%s\n' > names
    grep -Fxq './two words' names || fail 'Find or xargs changed a pathname.'
    strings /usr/bin/locate > paths
    grep -Fxq /var/lib/locate/locatedb paths || fail 'Unexpected default locate database path.'
}

verify_groff() {
    require_programs /usr/bin groff troff nroff grotty eqn neqn
    require_files /usr/share/groff/1.24.1/font/devps/DESC
    grep -Fxq 'papersize letter' /usr/share/groff/1.24.1/font/devps/DESC || fail 'Wrong Groff paper size.'
    # Run the formatter and its terminal output driver together.
    printf '.PP\nWisteria native probe\n' | groff -Tascii -mm > output
    grep -Fq 'Wisteria native probe' output || fail 'Groff failed to render text.'
}

verify_grub() {
    require_programs /usr/bin grub-mkimage grub-script-check
    require_programs /usr/sbin grub-install grub-mkconfig
    require_files /etc/grub.d/00_header
    printf 'set timeout=3\n' > grub.cfg
    grub-script-check grub.cfg

    # Build disposable images entirely from the installed modules. Only
    # local files are written. No disk or firmware access is needed.
    local platform
    for platform in i386-pc x86_64-efi; do
        require_files "/usr/lib/grub/$platform/kernel.img" "/usr/lib/grub/$platform/normal.mod"
        grub-mkimage -O "$platform" -p /boot/grub -o "$platform.img" normal
        require_files "$platform.img"
    done
    [[ $(head -c 2 x86_64-efi.img) == MZ ]] || fail 'Missing EFI executable signature.'
}

verify_gzip() {
    require_programs /usr/bin gzip gunzip zcat uncompress
    require_version gzip 'gzip 1.14'
    [[ /usr/bin/uncompress -ef /usr/bin/gunzip ]] || fail 'Missing uncompress hard link.'
    printf 'Gzip round trip\n' > input
    gzip -c input > input.gz
    gzip -t input.gz
    zcat input.gz | cmp input -
}

verify_iproute2() {
    require_programs /usr/sbin ip bridge ss tc lnstat ctstat rtstat
    require_files /usr/share/iproute2/rt_tables /usr/share/doc/iproute2-7.1.0/COPYING
    [[ $(ip -V) == 'ip utility, iproute2-7.1.0'* ]] || fail 'Unexpected IPRoute2 version.'
    [[ /usr/sbin/ctstat -ef /usr/sbin/lnstat && /usr/sbin/rtstat -ef /usr/sbin/lnstat ]] ||
        fail 'Missing lnstat aliases.'
    [[ ! -e /usr/sbin/arpd && ! -e /usr/share/man/man8/arpd.8 && ! -e /var/lib/arpd ]] ||
        fail 'Unexpected ARPD installation.'
    # Inspect the compiled namespace path and query the loopback device.
    # The command is a read-only netlink request.
    strings /usr/sbin/ip > paths
    grep -Fxq /run/netns paths || fail 'Incorrect network namespace path.'
    ip -o link show dev lo > loopback
    grep -Fq 'lo:' loopback || fail 'Missing loopback device in netlink response.'
}

verify_kbd() {
    require_programs /usr/bin loadkeys setfont psfxtable psfaddtable psfgettable psfstriptable
    require_files /usr/share/doc/kbd-2.10.0/iso8859-5.txt /usr/share/keymaps/i386/qwerty/us.map.gz
    [[ ! -e /usr/bin/vlock && ! -e /usr/bin/resizecons && ! -e /usr/share/man/man8/resizecons.8 ]] ||
        fail 'Unexpected Kbd utility or manual page.'
    # Read the installed map without applying it to a virtual console.
    gzip -dc /usr/share/keymaps/i386/qwerty/us.map.gz > us.map
    grep -Eq '^keycode[[:space:]]+14[[:space:]]*=[[:space:]]*Delete' us.map ||
        fail 'Missing US Backspace mapping.'
}

verify_libpipeline() {
    require_files /usr/include/pipeline.h /usr/lib/libpipeline.so.1.5.8
    [[ $(pkg-config --modversion libpipeline) == 1.5.8 ]] || fail 'Unexpected Libpipeline metadata.'
    # Construct a real two-process pipeline through the installed API.
    cat > probe.c <<'EOF'
#include <pipeline.h>
#include <stddef.h>
int main(void) {
    pipeline *p = pipeline_new_command_args("printf", "hello", NULL);
    pipeline_command_args(p, "tr", "a-z", "A-Z", NULL);
    pipeline_want_outfile(p, "output");
    /* pipeline_run starts the commands, waits and frees the pipeline. */
    return pipeline_run(p);
}
EOF
    check_library pipeline libpipeline.so.1
    [[ $(cat output) == HELLO ]] || fail 'Libpipeline returned unexpected output.'
}

verify_make() {
    require_programs /usr/bin make
    require_version make 'GNU Make 4.4.1'
    # Make must generate the prerequisite before running the copy recipe.
    printf 'output: input\n\tcp $< $@\ninput:\n\tprintf ready > $@\n' > Makefile
    make output
    [[ $(cat output) == ready ]] || fail 'Make dependency probe failed.'
}

verify_patch() {
    require_programs /usr/bin patch
    require_version patch 'GNU patch 2.8'
    printf 'before\n' > input
    printf 'after\n' > expected
    local status=0
    diff -u input expected > changes || status=$?
    [[ $status == 1 ]] || fail 'Missing patch difference.'
    patch --batch input < changes
    cmp input expected
}

verify_tar() {
    require_programs /usr/bin tar
    require_version tar 'tar (GNU tar) 1.35'
    require_files /usr/share/doc/tar-1.35/tar.html/index.html
    # Exercise the patched ACL support on the target filesystem. A named
    # ACL entry must survive extraction as well as the file's contents.
    printf 'archived\n' > input
    setfacl -m u:nobody:r-- input
    tar --acls -cf archive.tar input
    mkdir restored
    tar --acls -xf archive.tar -C restored
    cmp input restored/input
    getfacl -c input > original.acl
    getfacl -c restored/input > restored.acl
    cmp original.acl restored.acl
}

verify_texinfo() {
    require_programs /usr/bin info install-info makeinfo texi2any texindex
    require_version texi2any 'texi2any (GNU texinfo) 7.3'
    [[ /usr/bin/makeinfo -ef /usr/bin/texi2any ]] || fail 'Missing makeinfo link.'
    require_files /usr/share/info/dir /usr/lib/texi2any/XS_extension/{MiscXS,Parsetexi,XSParagraph}.so
    # Generate a standalone Info file and read its Top node back.
    cat > probe.texi <<'EOF'
\input texinfo
@setfilename probe.info
@node Top
@top Native probe
A Wisteria manual.
@bye
EOF
    makeinfo --no-split -o probe.info probe.texi
    info --file=./probe.info --output=output
    grep -Fq 'A Wisteria manual.' output || fail 'Texinfo round trip failed.'
}

verify_vim() {
    require_programs /usr/bin vim vi vimdiff xxd
    require_files /etc/vimrc /usr/share/vim/vim92/defaults.vim /usr/share/doc/vim-9.2.1025/help.txt
    [[ /usr/bin/vi -ef /usr/bin/vim && /usr/share/man/man1/vi.1 -ef /usr/share/man/man1/vim.1 ]] ||
        fail 'Missing vi aliases.'
    local banner
    banner=$(vim --version)
    [[ $banner == 'VIM - Vi IMproved 9.2'* && $banner == *'Included patches: 1-1025'* &&
        $banner == *'system vimrc file: "/etc/vimrc"'* ]] || fail 'Unexpected Vim build or configuration path.'
    # Silent Ex mode normally skips initialization. Explicitly load the
    # system configuration and disable the swap file and viminfo.
    printf 'before\n' > input
    vim -n -i NONE -es -u /etc/vimrc input <<'EOF'
if &compatible || &backspace !=# '2' || &mouse !=# ''
  cquit
endif
s/before/after/
wq
EOF
    [[ $(cat input) == after ]] || fail 'Vim edit failed.'
}

for step in "${phase6_steps[@]}"; do
    mkdir -- "$probe_dir/$step"
    cd -- "$probe_dir/$step"
    case $step in
        08-60-kmod) verify_kmod ;;
        08-61-coreutils) verify_coreutils ;;
        08-62-diffutils) verify_diffutils ;;
        08-63-findutils) verify_findutils ;;
        08-64-groff) verify_groff ;;
        08-65-grub) verify_grub ;;
        08-66-gzip) verify_gzip ;;
        08-67-iproute2) verify_iproute2 ;;
        08-68-kbd) verify_kbd ;;
        08-69-libpipeline) verify_libpipeline ;;
        08-70-make) verify_make ;;
        08-71-patch) verify_patch ;;
        08-72-tar) verify_tar ;;
        08-73-texinfo) verify_texinfo ;;
        08-74-vim) verify_vim ;;
    esac
    printf 'Native package verification passed: %s\n' "$step"
done

#!/bin/bash
# Native acceptance checks for LFS 13.1-systemd sections 8.6–8.21.
# The runner stages this script and the earlier Phase 1 verifier in a fresh
# chroot, after the package recipe has installed and cleaned its sources.
set -euo pipefail

fail() {
    printf 'Chapter 8 Phase 2 verification: %s\n' "$*" >&2
    exit 1
}

[[ $EUID == 0 && $0 == /.wisteria-step/verify-phase2.sh && $PWD == / ]] ||
    fail 'Expected the managed native verification environment.'

# Split the requested ordered prefix by phase. The existing verifier owns
# the common environment, mount, native C/C++ and final Glibc checks. Even
# a single Phase 2 package runs its baseline native toolchain probes.
phase1_steps=()
phase2_steps=()
previous_section=0
# Forward the later Libxcrypt ownership boundary to the Man-pages check.
phase1_options=()
if [[ ${1:-} == --libxcrypt-installed ]]; then
    phase1_options+=("$1")
    shift
fi
if [[ $# == 1 && $1 == baseline ]]; then set --; fi
for step in "$@"; do
    case $step in
        08-03-man-pages|08-04-iana-etc|08-05-glibc) phase1_steps+=("$step") ;;
        08-06-zlib|08-07-bzip2|08-08-xz|08-09-lz4|08-10-zstd|08-11-file|08-12-readline|08-13-pcre2|08-14-m4|08-15-bc|08-16-flex|08-17-tcl|08-18-expect|08-19-dejagnu|08-20-ninja|08-21-pkgconf)
            phase2_steps+=("$step") ;;
        *) fail "Unknown Phase 1 or Phase 2 package step: $step" ;;
    esac
    # A leading zero would otherwise be interpreted as octal in Bash
    # arithmetic. 10# explicitly interprets the section number as decimal.
    section=$((10#${step:3:2}))
    (( section > previous_section )) || fail 'Expected unique package steps in book order.'
    previous_section=$section
done
/bin/bash --noprofile --norc /.wisteria-step/verify-phase1.sh "${phase1_options[@]}" "${phase1_steps[@]}"
if (( ${#phase2_steps[@]} == 0 )); then exit 0; fi

# Keep generated source code, compiled probes and any test output below
# the reserved staging directory. Each check uses a separate subdirectory
# so a completed-prefix verification can run all of them independently.
probe_dir=$(mktemp -d /.wisteria-step/phase2-check.XXXXXXXX)
readonly probe_dir
cleanup_probe() {
    cd -- /
    rm -rf --one-file-system --preserve-root=all -- "$probe_dir"
}
trap cleanup_probe EXIT
export TMPDIR=$probe_dir LC_ALL=C

require_programs() {
    local program
    for program in "$@"; do
        [[ -x /usr/bin/$program && $(command -v "$program") == /usr/bin/"$program" ]] ||
            fail "Missing native program: $program"
    done
}

require_files() {
    local path
    for path in "$@"; do
        [[ -s $path && -f $path ]] || fail "Missing or empty installed file: $path"
    done
}

require_shared_libraries() {
    local library elf
    for library in "$@"; do
        require_files "/usr/lib/$library"
        elf=$(readelf -W -h -- "/usr/lib/$library")
        [[ $elf =~ Class:[[:space:]]+ELF64 && $elf =~ Type:[[:space:]]+DYN &&
            $elf =~ Machine:[[:space:]]+Advanced\ Micro\ Devices\ X86-64 ]] ||
            fail "Unexpected shared library architecture: $library"
    done
}

require_removed_static() {
    local library
    for library in "$@"; do
        [[ ! -e /usr/lib/$library && ! -L /usr/lib/$library ]] ||
            fail "Unexpected static library: $library"
    done
}

require_needed() {
    local binary=$1 library elf
    shift
    elf=$(readelf -W -d -- "$binary")
    for library in "$@"; do
        [[ $elf == *"Shared library: [$library]"* ]] || fail "$binary does not link to $library."
    done
}

# Compile a real program with the installed headers and shared library,
# inspect its dynamic dependency and run it with the current Glibc loader.
# This detects header/library ABI and runtime linkage problems in addition
# to checking the reported version of a package.
compile_and_run() {
    local program=$1 soname=$2
    shift 2
    gcc "$program.c" -o "$program" "$@"
    require_needed "$program" "$soname"
    "./$program"
}

# Every compression program in this phase accepts -c for standard output
# and -d for decompression. Use a regular input file and compare the exact
# restored bytes, exercising both operations without writing outside the
# probe directory. All package-specific library checks run separately.
compression_roundtrip() {
    local program=$1
    shift
    printf '%s\n' 'Wisteria Linux Chapter 8 compression verification.' > payload
    "$program" "$@" -c payload > compressed
    [[ -s compressed ]] || fail "$program produced no compressed data."
    "$program" "$@" -d -c compressed > restored
    cmp -- payload restored
}

verify_zlib() {
    require_shared_libraries libz.so
    require_files /usr/include/zlib.h /usr/include/zconf.h
    require_removed_static libz.a
    cat > zlib-check.c <<'EOF'
#include <string.h>
#include <zlib.h>
int main(void) {
    const unsigned char input[] = "Wisteria native zlib compression";
    unsigned char compressed[128], restored[sizeof input];
    uLongf compressed_size = sizeof compressed, restored_size = sizeof restored;
    if (strcmp(zlibVersion(), "1.3.2") != 0) return 1;
    if (compress(compressed, &compressed_size, input, sizeof input) != Z_OK) return 1;
    if (uncompress(restored, &restored_size, compressed, compressed_size) != Z_OK) return 1;
    return restored_size != sizeof input || memcmp(input, restored, sizeof input) != 0;
}
EOF
    compile_and_run zlib-check libz.so.1 -lz
}

verify_bzip2() {
    require_programs bzip2 bunzip2 bzcat bzip2recover
    require_shared_libraries libbz2.so libbz2.so.1 libbz2.so.1.0
    require_files /usr/include/bzlib.h
    require_removed_static libbz2.a
    [[ $(readlink /usr/bin/bzcat) == bzip2 && $(readlink /usr/bin/bunzip2) == bzip2 &&
        $(readlink /usr/lib/libbz2.so) == libbz2.so.1.0.8 &&
        $(readlink /usr/lib/libbz2.so.1) == libbz2.so.1.0.8 ]] || fail 'Unexpected Bzip2 compatibility links.'
    require_needed /usr/bin/bzip2 libbz2.so.1.0
    cat > bzip2-check.c <<'EOF'
#include <string.h>
#include <bzlib.h>
int main(void) { return strncmp(BZ2_bzlibVersion(), "1.0.8,", 6) != 0; }
EOF
    compile_and_run bzip2-check libbz2.so.1.0 -lbz2
    compression_roundtrip bzip2
}

verify_xz() {
    require_programs xz unxz xzcat xzdec
    require_shared_libraries liblzma.so
    require_files /usr/include/lzma.h
    require_removed_static liblzma.a
    cat > xz-check.c <<'EOF'
#include <string.h>
#include <lzma.h>
int main(void) { return strcmp(lzma_version_string(), "5.8.3") != 0; }
EOF
    compile_and_run xz-check liblzma.so.5 -llzma
    compression_roundtrip xz
}

verify_lz4() {
    require_programs lz4 lz4c lz4cat unlz4
    require_shared_libraries liblz4.so
    require_files /usr/include/lz4.h
    require_removed_static liblz4.a
    cat > lz4-check.c <<'EOF'
#include <string.h>
#include <lz4.h>
int main(void) { return strcmp(LZ4_versionString(), "1.10.0") != 0; }
EOF
    compile_and_run lz4-check liblz4.so.1 -llz4
    compression_roundtrip lz4 -q
}

verify_zstd() {
    require_programs zstd zstdcat unzstd zstdmt
    require_shared_libraries libzstd.so
    require_files /usr/include/zstd.h
    require_removed_static libzstd.a
    cat > zstd-check.c <<'EOF'
#include <string.h>
#include <zstd.h>
int main(void) { return strcmp(ZSTD_versionString(), "1.5.7") != 0; }
EOF
    compile_and_run zstd-check libzstd.so.1 -lzstd
    compression_roundtrip zstd -q
}

verify_file() {
    local version description
    require_programs file
    require_shared_libraries libmagic.so
    require_files /usr/include/magic.h /usr/share/misc/magic.mgc
    version=$(file --version)
    [[ ${version%%$'\n'*} == file-5.48 ]] || fail 'Unexpected File version.'
    printf '%s\n' 'Wisteria native file probe' > text
    [[ $(file -b text) == 'ASCII text' ]] || fail 'File could not identify plain text.'
    description=$(file -b /usr/bin/bash)
    [[ $description == 'ELF 64-bit LSB '* ]] || fail 'File could not identify the native Bash executable.'
    require_needed /usr/bin/file libmagic.so.1
}

verify_readline() {
    local elf
    require_shared_libraries libreadline.so libhistory.so
    require_files /usr/include/readline/readline.h /usr/include/readline/history.h \
        /usr/share/doc/readline-8.3/readline.html /usr/share/doc/readline-8.3/history.html
    require_removed_static libreadline.a libhistory.a
    require_needed /usr/lib/libreadline.so libncursesw.so.6
    elf=$(readelf -W -d /usr/lib/libreadline.so)
    [[ $elf != *'(RPATH)'* && $elf != *'(RUNPATH)'* ]] || fail 'Unexpected Readline search path.'
    cat > readline-check.c <<'EOF'
#include <stdio.h>
#include <string.h>
#include <readline/readline.h>
int main(void) { return strncmp(rl_library_version, "8.3", 3) != 0 || RL_READLINE_VERSION != 0x0803; }
EOF
    compile_and_run readline-check libreadline.so.8 -lreadline
    cat > history-check.c <<'EOF'
#include <stdio.h>
#include <string.h>
#include <readline/history.h>
int main(void) {
    using_history();
    add_history("Wisteria history");
    HIST_ENTRY *entry = history_get(history_base);
    int failed = history_length != 1 || !entry || strcmp(entry->line, "Wisteria history") != 0;
    clear_history();
    return failed;
}
EOF
    compile_and_run history-check libhistory.so.8 -lhistory
}

verify_pcre2() {
    local input features width
    require_programs pcre2grep pcre2test
    require_shared_libraries libpcre2-8.so libpcre2-16.so libpcre2-32.so libpcre2-posix.so
    require_files /usr/include/pcre2.h /usr/include/pcre2posix.h
    require_removed_static libpcre2-8.a libpcre2-16.a libpcre2-32.a libpcre2-posix.a
    require_needed /usr/bin/pcre2grep libz.so.1 libbz2.so.1.0
    require_needed /usr/bin/pcre2test libreadline.so.8
    features=$(pcre2test -C)
    for width in 8 16 32; do
        grep -Eq "^[[:space:]]+$width-bit support$" <<< "$features" ||
            fail "PCRE2 test program lacks $width-bit support."
    done
    cat > pcre2-check.c <<'EOF'
#define PCRE2_CODE_UNIT_WIDTH 8
#include <stdint.h>
#include <string.h>
#include <pcre2.h>
int main(void) {
    PCRE2_UCHAR version[64];
    uint32_t unicode, jit;
    int error, result;
    PCRE2_SIZE offset;
    if (pcre2_config(PCRE2_CONFIG_VERSION, version) < 0 ||
        strncmp((const char *)version, "10.47 ", 6) != 0 ||
        pcre2_config(PCRE2_CONFIG_UNICODE, &unicode) != 0 || !unicode ||
        pcre2_config(PCRE2_CONFIG_JIT, &jit) != 0 || !jit) return 1;
    pcre2_code *pattern = pcre2_compile((PCRE2_SPTR)"^phase[0-9]+$", PCRE2_ZERO_TERMINATED,
                                       0, &error, &offset, NULL);
    if (!pattern) return 1;
    pcre2_match_data *match = pcre2_match_data_create_from_pattern(pattern, NULL);
    if (!match) { pcre2_code_free(pattern); return 1; }
    result = pcre2_match(pattern, (PCRE2_SPTR)"phase2", 6, 0, 0, match, NULL);
    pcre2_match_data_free(match);
    pcre2_code_free(pattern);
    return result != 1;
}
EOF
    compile_and_run pcre2-check libpcre2-8.so.0 -lpcre2-8
    # The configured grep enables both compression formats. Verify the same
    # selected line is found in plain, Gzip and Bzip2 compressed files.
    printf '%s\n' phase2 ignored > input
    gzip -c input > input.gz
    bzip2 -c input > input.bz2
    for input in input input.gz input.bz2; do
        [[ $(pcre2grep '^phase[0-9]+$' "$input") == phase2 ]] || fail "PCRE2 could not match $input."
    done
}

verify_m4() {
    local version output
    require_programs m4
    version=$(m4 --version)
    [[ ${version%%$'\n'*} == 'm4 (GNU M4) 1.4.21' ]] || fail 'Unexpected M4 version.'
    output=$(printf '%s\n' 'define(wisteria,hello)dnl' wisteria | m4)
    [[ $output == hello ]] || fail 'M4 macro expansion failed.'
}

verify_bc() {
    local version
    require_programs bc dc
    version=$(bc --version)
    [[ ${version%%$'\n'*} == 'bc 7.0.3' ]] || fail 'Unexpected Bc version.'
    version=$(dc --version)
    [[ ${version%%$'\n'*} == 'dc 7.0.3' ]] || fail 'Unexpected Dc version.'
    [[ $(printf '%s\n' 'scale=3; 1/8 == 0.125' | bc -q) == 1 &&
        $(printf '%s\n' '7 2 * p' | dc) == 14 ]] || fail 'Bc or Dc arithmetic failed.'
}

verify_flex() {
    require_programs flex flex++ lex
    require_shared_libraries libfl.so
    require_removed_static libfl.a
    require_files /usr/include/FlexLexer.h
    [[ $(flex --version) == 'flex 2.6.4' && /usr/bin/flex++ -ef /usr/bin/flex &&
        $(readlink /usr/bin/lex) == flex && $(readlink /usr/share/man/man1/lex.1) == flex.1 ]] ||
        fail 'Unexpected Flex version or compatibility links.'
    # Generate a scanner from a small Lex grammar. Leave yywrap enabled
    # so the compiler links the installed shared libfl implementation.
    cat > scanner.l <<'EOF'
%%
[0-9]+   { puts("number"); }
[ \t\n]+ ;
.        { return 1; }
%%
int main(void) { return yylex(); }
EOF
    flex scanner.l
    gcc lex.yy.c -o scanner -lfl
    require_needed scanner libfl.so.2
    [[ $(printf '%s\n' 42 | ./scanner) == number ]] || fail 'Generated Flex scanner failed.'
}

verify_tcl() {
    require_programs tclsh tclsh8.6
    require_shared_libraries libtcl8.6.so
    require_files /usr/lib/libtclstub8.6.a /usr/lib/tclConfig.sh /usr/include/tcl.h /usr/include/tclInt.h \
        /usr/include/tclUnixPort.h /usr/share/man/man3/Tcl_Thread.3 /usr/share/doc/tcl-8.6.18/Keywords/A.htm
    [[ $(readlink /usr/bin/tclsh) == tclsh8.6 &&
        $(stat -c '%a' /usr/lib/libtclstub8.6.a) == 644 ]] || fail 'Unexpected Tcl installation layout.'
    require_needed /usr/bin/tclsh8.6 libtcl8.6.so
    if grep -Fq '/sources/tcl8.6.18' /usr/lib/tclConfig.sh; then fail 'Tcl configuration refers to extracted sources.'; fi
    # Tcl is the script interpreter used by Expect and DejaGNU.
    [[ $(printf '%s\n' 'puts [info patchlevel]' 'puts [expr {6*7}]' | tclsh) == $'8.6.18\n42' ]] ||
        fail 'The native Tcl interpreter failed.'
}

verify_expect() {
    require_programs expect
    require_shared_libraries libexpect5.45.4.so
    [[ $(expect -v) == 'expect version 5.45.4' &&
        $(readlink /usr/lib/libexpect5.45.4.so) == expect5.45.4/libexpect5.45.4.so ]] ||
        fail 'Unexpected Expect version or shared library link.'
    # Spawn a child on a pseudoterminal, match its output, and confirm both
    # the child's exit status and successful terminal teardown. A timeout
    # is a failure because compiler test harnesses depend on working PTYs.
    cat > dialogue.exp <<'EOF'
set timeout 10
log_user 0
spawn /usr/bin/echo wisteria-expect
expect {
    -re {wisteria-expect\r?\n} {}
    timeout { exit 1 }
    eof { exit 1 }
}
expect {
    eof {}
    timeout { exit 1 }
}
set result [wait]
if {[lindex $result 2] != 0 || [lindex $result 3] != 0} { exit 1 }
puts "expect-pty-ok"
EOF
    [[ $(expect dialogue.exp) == expect-pty-ok ]] || fail 'Expect pseudoterminal dialogue failed.'
}

verify_dejagnu() {
    local version
    require_programs dejagnu runtest
    require_files /usr/share/doc/dejagnu-1.6.3/dejagnu.html /usr/share/doc/dejagnu-1.6.3/dejagnu.txt
    # runtest queries the installed Tcl/Expect interpreter and framework;
    # checking all three confirms that the test harness can start.
    version=$(runtest --version 2>&1)
    [[ $version == *'Expect version'*5.45.4* && $version == *'Tcl version'*8.6* &&
        $version == *'DejaGnu version'*1.6.3* ]] || fail 'Unexpected DejaGNU test infrastructure versions.'
}

verify_ninja() {
    require_programs ninja
    require_files /usr/share/bash-completion/completions/ninja /usr/share/zsh/site-functions/_ninja
    [[ $(ninja --version) == 1.13.2 ]] || fail 'Unexpected Ninja version.'
    # Run Ninja on a real, minimal dependency graph using the job limit.
    # No compiler or extra build-system dependencies are needed for this.
    cat > build.ninja <<'EOF'
rule copy
  command = cp $in $out
build copied: copy original
default copied
EOF
    printf '%s\n' 'Wisteria Ninja verification' > original
    NINJAJOBS=1 ninja
    cmp -- original copied
}

verify_pkgconf() {
    local module expected actual
    local -a flags
    require_programs pkgconf pkg-config bomtool
    require_shared_libraries libpkgconf.so
    [[ $(pkgconf --version) == 3.0.5 && $(pkg-config --version) == 3.0.5 &&
        $(readlink /usr/bin/pkg-config) == pkgconf &&
        $(readlink /usr/share/man/man1/pkg-config.1) == pkgconf.1 ]] ||
        fail 'Unexpected Pkgconf version or compatibility links.'
    require_needed /usr/bin/pkgconf libpkgconf.so.8
    require_needed /usr/bin/bomtool libpkgconf.so.8
    # Query actual .pc metadata installed by earlier packages. This also
    # checks the default search directories before the final toolchain
    # and later build systems begin relying on pkg-config.
    while read -r module expected; do
        actual=$(pkg-config --modversion "$module")
        [[ $actual == "$expected" ]] || fail "Unexpected pkg-config version for $module: $actual"
    done <<'EOF'
zlib 1.3.2
liblzma 5.8.3
liblz4 1.10.0
libzstd 1.5.7
readline 8.3
libpcre2-8 10.47
libpkgconf 3.0.5
EOF
    # Compile using the flags returned by the installed metadata tool.
    # read -a splits this trusted, single-line flag list into arguments
    # without interpreting it as shell code.
    read -r -a flags <<< "$(pkg-config --cflags --libs zlib)"
    cat > pkgconf-check.c <<'EOF'
#include <string.h>
#include <zlib.h>
int main(void) { return strcmp(zlibVersion(), "1.3.2") != 0; }
EOF
    compile_and_run pkgconf-check libz.so.1 "${flags[@]}"
}

# Run only the requested Phase 2 package checks. The host already checked
# the pinned source inputs and the recipe's prescribed upstream suite.
for step in "${phase2_steps[@]}"; do
    mkdir -- "$probe_dir/$step"
    cd -- "$probe_dir/$step"
    case $step in
        08-06-zlib) verify_zlib ;;
        08-07-bzip2) verify_bzip2 ;;
        08-08-xz) verify_xz ;;
        08-09-lz4) verify_lz4 ;;
        08-10-zstd) verify_zstd ;;
        08-11-file) verify_file ;;
        08-12-readline) verify_readline ;;
        08-13-pcre2) verify_pcre2 ;;
        08-14-m4) verify_m4 ;;
        08-15-bc) verify_bc ;;
        08-16-flex) verify_flex ;;
        08-17-tcl) verify_tcl ;;
        08-18-expect) verify_expect ;;
        08-19-dejagnu) verify_dejagnu ;;
        08-20-ninja) verify_ninja ;;
        08-21-pkgconf) verify_pkgconf ;;
    esac
    printf 'Native package verification passed: %s\n' "$step"
done

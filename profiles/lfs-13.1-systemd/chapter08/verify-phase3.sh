#!/bin/bash
# Native acceptance checks for LFS 13.1-systemd sections 8.22–8.32.
# Build-system.sh invokes these checks in a fresh private chroot after
# package installations, and once more for the entire completed prefix.
set -euo pipefail

fail() {
    printf 'Chapter 8 Phase 3 verification: %s\n' "$*" >&2
    exit 1
}

[[ $EUID == 0 && $0 == /.wisteria-step/verify-phase3.sh && $PWD == / ]] ||
    fail 'Expected the managed native verification environment.'

# Delegate all earlier package checks and common C/C++ environment checks
# to the existing verifier. A full prefix including Libxcrypt changes the
# expected ownership of crypt.3 and crypt_r.3, which Man-pages omitted.
earlier_steps=()
phase3_steps=()
earlier_options=()
previous_section=0
if [[ $# == 1 && $1 == baseline ]]; then set --; fi
for step in "$@"; do
    case $step in
        08-03-man-pages|08-04-iana-etc|08-05-glibc|08-06-zlib|08-07-bzip2|08-08-xz|08-09-lz4|08-10-zstd|08-11-file|08-12-readline|08-13-pcre2|08-14-m4|08-15-bc|08-16-flex|08-17-tcl|08-18-expect|08-19-dejagnu|08-20-ninja|08-21-pkgconf)
            earlier_steps+=("$step") ;;
        08-22-binutils|08-23-gmp|08-24-mpfr|08-25-mpc|08-26-attr|08-27-acl|08-28-libcap|08-29-libxcrypt|08-30-shadow|08-31-gawk|08-32-gcc)
            phase3_steps+=("$step") ;;
        *) fail "Unknown Chapter 8 package step: $step" ;;
    esac
    section=$((10#${step:3:2}))
    (( section > previous_section )) || fail 'Expected unique package steps in book order.'
    previous_section=$section
    if [[ $step == 08-29-libxcrypt ]]; then earlier_options=(--libxcrypt-installed); fi
done
/bin/bash --noprofile --norc /.wisteria-step/verify-phase2.sh "${earlier_options[@]}" "${earlier_steps[@]}"
if (( ${#phase3_steps[@]} == 0 )); then exit 0; fi

# Each smoke check writes only to a separate directory in the root-owned
# staging area. This also confines temporary files with extended attributes,
# access control lists, or file capabilities to the probe directory.
probe_dir=$(mktemp -d /.wisteria-step/phase3-check.XXXXXXXX)
readonly probe_dir
cleanup_probe() {
    cd -- /
    rm -rf --one-file-system --preserve-root=all -- "$probe_dir"
}
trap cleanup_probe EXIT
export TMPDIR=$probe_dir LC_ALL=C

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
        [[ ! -e /usr/lib/$library && ! -L /usr/lib/$library ]] || fail "Unexpected static library: $library"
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

compile_and_run() {
    local program=$1 soname=$2
    shift 2
    gcc "$program.c" -o "$program" "$@"
    require_needed "$program" "$soname"
    "./$program"
}

verify_binutils() {
    local program version search symbols
    # dwp is part of Gold, whose source is excluded from the pinned 2.47
    # release archive. The book's executable inventory still lists it.
    require_programs /usr/bin addr2line ar as c++filt elfedit gprof gprofng ld ld.bfd nm objcopy objdump ranlib readelf size strings strip
    require_shared_libraries libbfd.so libctf.so libctf-nobfd.so libgprofng.so libopcodes.so libsframe.so
    require_removed_static libbfd.a libctf.a libctf-nobfd.a libgprofng.a libopcodes.a libsframe.a
    [[ -d /usr/lib/ldscripts && ! -e /usr/share/doc/gprofng && ! -L /usr/share/doc/gprofng ]] ||
        fail 'Unexpected Binutils linker-script or documentation layout.'
    [[ /usr/bin/ld -ef /usr/bin/ld.bfd ]] || fail 'The BFD linker compatibility link is missing.'
    for program in as ld ar readelf; do
        version=$("$program" --version)
        # The pinned 2.47 tarball's bfd/version.h supplies BFD_VERSION_DATE
        # 20260726, which is appended to this build's banner and SONAMEs.
        [[ ${version%%$'\n'*} == *' 2.47.20260726' ]] || fail "Unexpected final Binutils version: $program"
    done
    search=$(ld --verbose)
    grep -Eq 'SEARCH_DIR\("=?/usr/lib"\)' <<< "$search" || fail 'The linker is missing /usr/lib in its search path.'
    if grep -Eq 'SEARCH_DIR\("=?(/tools[^" ]*|/usr/lib64)"\)' <<< "$search"; then
        fail 'The final linker has an unexpected temporary or lib64 search path.'
    fi

    # Assemble a native function, put it in an archive, index its symbols,
    # and link it into a program with the current GCC. This exercises the
    # new assembler, archive tools, and linker together before GCC is rebuilt.
    cat > answer.s <<'EOF'
.text
.globl wisteria_answer
.type wisteria_answer, @function
wisteria_answer:
    mov $42, %eax
    ret
.size wisteria_answer, .-wisteria_answer
.section .note.GNU-stack,"",@progbits
EOF
    cat > answer.c <<'EOF'
extern int wisteria_answer(void);
int main(void) { return wisteria_answer() != 42; }
EOF
    as --64 answer.s -o answer.o
    ar rc libanswer.a answer.o
    ranlib libanswer.a
    [[ $(ar t libanswer.a) == answer.o ]] || fail 'Binutils archive contents differ.'
    symbols=$(nm answer.o)
    grep -Eq '[[:space:]]T[[:space:]]wisteria_answer$' <<< "$symbols" || fail 'The assembler symbol is missing.'
    gcc answer.c libanswer.a -o answer
    require_needed answer libc.so.6
    ./answer
}

verify_gmp() {
    require_shared_libraries libgmp.so libgmpxx.so
    require_removed_static libgmp.a libgmpxx.a
    require_files /usr/include/gmp.h /usr/include/gmpxx.h
    # Exercise arithmetic beyond the width of a native machine integer.
    cat > gmp-check.c <<'EOF'
#include <string.h>
#include <gmp.h>
int main(void) {
    mpz_t value;
    char buffer[64];
    if (strcmp(gmp_version, "6.3.0") != 0) return 1;
    mpz_init(value);
    mpz_ui_pow_ui(value, 2, 100);
    mpz_get_str(buffer, 10, value);
    mpz_clear(value);
    return strcmp(buffer, "1267650600228229401496703205376") != 0;
}
EOF
    compile_and_run gmp-check libgmp.so.10 -lgmp
    # Streaming mpz_class calls the C++ library's external operators,
    # so this verifies the separately configured C++ interface as well.
    cat > gmp-cxx.cpp <<'EOF'
#include <gmpxx.h>
#include <sstream>
int main() {
    mpz_class value = 1;
    value <<= 100;
    std::ostringstream output;
    output << value;
    return output.str() != "1267650600228229401496703205376";
}
EOF
    g++ gmp-cxx.cpp -o gmp-cxx -lgmpxx -lgmp
    require_needed gmp-cxx libgmpxx.so.4 libgmp.so.10
    ./gmp-cxx
}

verify_mpfr() {
    require_shared_libraries libmpfr.so
    require_removed_static libmpfr.a
    require_files /usr/include/mpfr.h
    cat > mpfr-check.c <<'EOF'
#include <string.h>
#include <mpfr.h>
int main(void) {
    mpfr_t value;
    if (strcmp(mpfr_get_version(), "4.2.2") != 0 || !mpfr_buildopt_tls_p()) return 1;
    mpfr_init2(value, 128);
    mpfr_set_ui(value, 81, MPFR_RNDN);
    mpfr_sqrt(value, value, MPFR_RNDN);
    int failed = mpfr_cmp_ui(value, 9) != 0;
    mpfr_clear(value);
    return failed;
}
EOF
    compile_and_run mpfr-check libmpfr.so.6 -lmpfr -lgmp
}

verify_mpc() {
    require_shared_libraries libmpc.so
    require_removed_static libmpc.a
    require_files /usr/include/mpc.h
    # (3 + 4i)(3 - 4i) is exactly 25 + 0i, exercising both components.
    cat > mpc-check.c <<'EOF'
#include <string.h>
#include <mpc.h>
int main(void) {
    mpc_t a, b, result;
    if (strcmp(mpc_get_version(), "1.4.1") != 0) return 1;
    mpc_init2(a, 128);
    mpc_init2(b, 128);
    mpc_init2(result, 128);
    mpc_set_si_si(a, 3, 4, MPC_RNDNN);
    mpc_set_si_si(b, 3, -4, MPC_RNDNN);
    mpc_mul(result, a, b, MPC_RNDNN);
    int failed = mpfr_cmp_ui(mpc_realref(result), 25) != 0 || mpfr_cmp_ui(mpc_imagref(result), 0) != 0;
    mpc_clear(a);
    mpc_clear(b);
    mpc_clear(result);
    return failed;
}
EOF
    compile_and_run mpc-check libmpc.so.3 -lmpc -lmpfr -lgmp
}

verify_attr() {
    local version
    require_programs /usr/bin attr getfattr setfattr
    require_shared_libraries libattr.so
    require_removed_static libattr.a
    require_files /usr/include/attr/libattr.h
    version=$(getfattr --version)
    [[ ${version%%$'\n'*} == 'getfattr 2.6.0' ]] || fail 'Unexpected Attr version.'
    # The target's ext4 filesystem must support extended attributes. Add,
    # read, and remove a user attribute on an isolated regular file.
    touch attr-probe
    setfattr -n user.wisteria -v 'Chapter 8' attr-probe
    [[ $(getfattr --only-values -n user.wisteria attr-probe) == 'Chapter 8' ]] || fail 'Extended attribute round trip failed.'
    setfattr -x user.wisteria attr-probe
    if getfattr -n user.wisteria attr-probe >/dev/null 2>&1; then fail 'Extended attribute removal failed.'; fi
}

verify_acl() {
    local version permissions
    require_programs /usr/bin chacl getfacl setfacl
    require_shared_libraries libacl.so
    require_removed_static libacl.a
    require_files /usr/include/acl/libacl.h /usr/include/sys/acl.h
    version=$(getfacl --version)
    [[ ${version%%$'\n'*} == 'getfacl 2.4.0' ]] || fail 'Unexpected ACL version.'
    # Assign a named ACL to a probe file and inspect the kernel's stored
    # metadata, then remove just that entry. The probe remains private.
    touch acl-probe
    # The permanent nobody account survives the final tester cleanup.
    setfacl -m u:nobody:r-- acl-probe
    permissions=$(getfacl -cpn acl-probe)
    grep -Fxq 'user:65534:r--' <<< "$permissions" || fail 'Named ACL entry was not stored.'
    setfacl -x u:nobody acl-probe
    permissions=$(getfacl -cpn acl-probe)
    if grep -Fq 'user:65534:' <<< "$permissions"; then fail 'ACL entry removal failed.'; fi
}

verify_libcap() {
    local capabilities
    require_programs /usr/sbin capsh getcap getpcaps setcap
    require_shared_libraries libcap.so libpsx.so
    require_removed_static libcap.a libpsx.a
    require_files /usr/include/sys/capability.h
    [[ $(pkg-config --modversion libcap) == 2.78 ]] || fail 'Unexpected Libcap version.'
    capsh --supports=cap_net_bind_service
    getpcaps "$$"
    # Change the capability attribute on a disposable copy of a program.
    # Read it back and clear it. The copy is never executed and is removed
    # with the probe directory when verification ends.
    cp /usr/bin/true cap-probe
    setcap cap_net_bind_service=ep cap-probe
    capabilities=$(getcap cap-probe)
    [[ $capabilities == 'cap-probe cap_net_bind_service=ep' ]] || fail 'Capability attribute round trip failed.'
    setcap -r cap-probe
    [[ -z $(getcap cap-probe) ]] || fail 'Capability attribute removal failed.'
}

verify_libxcrypt() {
    require_shared_libraries libcrypt.so libcrypt.so.2
    require_removed_static libcrypt.a
    require_files /usr/include/crypt.h /usr/share/man/man3/crypt.3 /usr/share/man/man3/crypt_r.3
    [[ $(pkg-config --modversion libxcrypt) == 4.5.2 ]] || fail 'Unexpected Libxcrypt version.'
    [[ ! -e /usr/lib/libcrypt.so.1 && ! -L /usr/lib/libcrypt.so.1 ]] || fail 'Unexpected optional obsolete Libxcrypt ABI.'
    # Generate a deterministic Yescrypt setting and hash a synthetic
    # string twice. No real account or password database is used, and
    # the test does not print the hash or change any installed credentials.
    cat > crypt-check.c <<'EOF'
#include <string.h>
#include <crypt.h>
int main(void) {
    const char entropy[] = "Wisteria synthetic probe entropy";
    char salt[CRYPT_GENSALT_OUTPUT_SIZE];
    struct crypt_data first = {0}, second = {0};
    if (!crypt_gensalt_rn("$y$", 0, entropy, sizeof entropy, salt, sizeof salt)) return 1;
    const char *hash = crypt_r("synthetic input", salt, &first);
    if (!hash || strncmp(hash, "$y$", 3) != 0) return 1;
    const char *other = crypt_r("synthetic input", hash, &second);
    return !other || strcmp(hash, other) != 0;
}
EOF
    compile_and_run crypt-check libcrypt.so.2 -lcrypt
}

verify_shadow() {
    local file group user_defaults
    require_programs /usr/bin passwd su login newgrp
    require_programs /usr/sbin useradd userdel groupadd groupdel pwconv grpconv pwck grpck
    require_shared_libraries libsubid.so
    require_files /etc/login.defs /etc/default/useradd /etc/passwd /etc/group /etc/shadow /etc/gshadow
    for file in /etc/shadow /etc/gshadow; do
        [[ ! -L $file && $(stat -c '%a:%u:%g' -- "$file") == 400:0:0 ]] || fail "Unexpected protected account database: $file"
    done
    for file in /etc/subuid /etc/subgid; do
        [[ -f $file && ! -L $file && ! -s $file && $(stat -c '%u:%g' -- "$file") == 0:0 ]] ||
            fail "Unexpected subordinate ID file: $file"
    done

    # Confirm that every public account and group has exactly one private
    # shadow record. Do not print any private fields. The interactive root
    # password step is deferred for this chroot-only milestone, so require
    # an explicit locked marker.
    awk -F: '
        NR == FNR { if (NF != 7 || $2 != "x" || users[$1]++) bad=1; next }
        { if (NF != 9 || !($1 in users) || shadow[$1]++) bad=1 }
        $1 == "root" { if ($2 !~ /^[!*]/) bad=1; locked++ }
        END { for (u in users) if (shadow[u] != 1) bad=1; exit (bad || locked != 1) }
    ' /etc/passwd /etc/shadow || fail 'Shadow password records are inconsistent or root is unlocked.'
    awk -F: '
        NR == FNR { if (NF != 4 || $2 != "x" || groups[$1]++) bad=1; next }
        { if (NF != 4 || !($1 in groups) || shadow[$1]++) bad=1 }
        END { for (g in groups) if (shadow[g] != 1) bad=1; exit (bad != 0) }
    ' /etc/group /etc/gshadow || fail 'Shadow group records are inconsistent.'
    group=$(getent group users)
    [[ $group == users:x:999:* ]] || fail 'Unexpected default users group.'
    awk '
        $1 == "ENCRYPT_METHOD" && $2 == "YESCRYPT" { encrypt=1 }
        $1 == "MAIL_DIR" && $2 == "/var/mail" { mail=1 }
        $1 == "ENV_PATH" || $1 == "ENV_SUPATH" {
            if ($2 == "PATH=/usr/bin" || $2 == "PATH=/usr/sbin:/usr/bin") paths++
        }
        END { exit !(encrypt && mail && paths == 2) }
    ' /etc/login.defs || fail 'Unexpected Shadow login configuration.'
    user_defaults=$(useradd -D)
    grep -Fxq 'GROUP=999' <<< "$user_defaults" || fail 'Unexpected default user group.'
    grep -Fxq 'CREATE_MAIL_SPOOL=yes' <<< "$user_defaults" || fail 'Unexpected default mail spool setting.'
    # Root can start an unprivileged test shell without enabling password
    # authentication. Start in / outside the private probe directory.
    # After cleanup, a single command uses nobody with an explicit shell.
    # This leaves its disabled login shell and account settings intact.
    if [[ ${WISTERIA_AFTER_CLEANUP:-} == 1 ]]; then
        (cd / && su -s /usr/bin/bash nobody -c 'test "$(id -u)" = 65534 && test "$(id -g)" = 65534') ||
            fail 'Could not verify the permanent unprivileged account.'
    else
        [[ $(getent passwd tester) == tester:x:101:101:* ]] || fail 'Unexpected tester account.'
        (cd / && su tester -c 'PATH=/usr/bin:/usr/sbin; test "$(id -u)" = 101 && test "$(id -g)" = 101') ||
            fail 'Could not enter the unprivileged tester account.'
    fi
}

verify_gawk() {
    local version
    require_programs /usr/bin awk gawk gawk-5.4.1
    require_files /usr/lib/gawk/ordchr.so /usr/share/doc/gawk-5.4.1/awkforai.txt
    [[ -L /usr/bin/awk && /usr/bin/awk -ef /usr/bin/gawk && /usr/bin/gawk-5.4.1 -ef /usr/bin/gawk &&
        $(readlink /usr/share/man/man1/awk.1) == gawk.1 ]] || fail 'Unexpected Gawk executable or manual page links.'
    version=$(gawk --version)
    [[ ${version%%$'\n'*} == 'GNU Awk 5.4.1,'* ]] || fail 'Unexpected final Gawk version.'
    [[ $(printf '%s\n' '1 2' '3 4' | awk '{sum += $1 + $2} END {print sum}') == 10 ]] || fail 'Gawk field processing failed.'
    [[ $(gawk -M -v PREC=128 'BEGIN {printf "%.0f\n", 2^100}') == 1267650600228229401496703205376 ]] ||
        fail 'Gawk arbitrary-precision arithmetic failed.'
    [[ $(gawk -l ordchr 'BEGIN {print chr(65) ord("B")}') == A66 ]] || fail 'Gawk extension loading failed.'
}

verify_gcc() {
    local version target root path name elf plugin cc1 option
    require_programs /usr/bin cc gcc g++ c++ cpp gcc-ar gcc-nm gcc-ranlib gcov gcov-dump gcov-tool lto-dump
    require_shared_libraries libstdc++.so.6 libgcc_s.so.1 libgomp.so libatomic.so
    target=$(gcc -dumpmachine)
    [[ $(gcc -dumpfullversion) == 16.2.0 && $(g++ -dumpfullversion) == 16.2.0 &&
        $target == x86_64-pc-linux-gnu ]] || fail 'Unexpected final native compiler version or target.'
    root=/usr/lib/gcc/$target/16.2.0
    version=$(gcc -v 2>&1)
    for option in --enable-languages=c,c++ --enable-default-pie --enable-default-ssp --enable-host-pie --disable-multilib --disable-bootstrap --disable-fixincludes --with-system-zlib; do
        [[ $version == *"$option"* ]] || fail "Final GCC configuration is missing $option."
    done
    # Check all startup objects against the actual native library path,
    # independently of the verbose linker diagnostics saved by the recipe.
    for name in Scrt1.o crti.o crtn.o; do
        path=$(gcc -print-file-name="$name")
        [[ -f $path && $(readlink -e -- "$path") == /usr/lib/"$name" ]] || fail "Final GCC did not select the native $name."
    done
    for name in include include-fixed; do
        path=$(gcc -print-file-name="$name")
        [[ $path == "$root/$name" && -d $path && $(stat -c '%u:%g' -- "$path") == 0:0 &&
            -z $(find -P "$path" \( ! -uid 0 -o ! -gid 0 \) -print -quit) ]] ||
            fail "Unexpected installed GCC header path or ownership: $name"
    done
    cc1=$(gcc -print-prog-name=cc1)
    [[ $cc1 == /usr/libexec/gcc/"$target"/16.2.0/cc1 && -x $cc1 ]] || fail 'Unexpected final GCC compiler backend.'
    require_needed "$cc1" libgmp.so.10 libmpfr.so.6 libmpc.so.3
    plugin=$(gcc -print-prog-name=liblto_plugin.so)
    [[ $plugin == /* && -f $plugin && -L /usr/lib/bfd-plugins/liblto_plugin.so &&
        /usr/lib/bfd-plugins/liblto_plugin.so -ef $plugin && -L /usr/lib/cpp && /usr/lib/cpp -ef /usr/bin/cpp &&
        $(readlink /usr/bin/cc) == gcc && $(readlink /usr/share/man/man1/cc.1) == gcc.1 ]] ||
        fail 'Final GCC or Binutils plugin compatibility links are missing.'

    # Compile without adding hardening flags. The result must be PIE and
    # must reference the stack-canary failure handler automatically.
    cat > hardening.c <<'EOF'
__attribute__((noinline)) static int probe(char input) {
    volatile char local[32];
    local[0] = input;
    return local[0];
}
int main(void) { return probe('W') != 'W'; }
EOF
    cc hardening.c -o hardening
    elf=$(readelf -W -h -l -s -- hardening)
    [[ $elf =~ Type:[[:space:]]+DYN && $elf == *'[Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]'* &&
        $elf == *'__stack_chk_fail'* ]] || fail 'Default PIE, SSP or native dynamic interpreter verification failed.'
    ./hardening

    # Exercise link-time optimization across an archive. GCC's archive
    # wrappers and final Binutils must both find the installed LTO plugin.
    cat > lto-value.c <<'EOF'
int wisteria_value(void) { return 42; }
EOF
    cat > lto-main.c <<'EOF'
extern int wisteria_value(void);
int main(void) { return wisteria_value() != 42; }
EOF
    gcc -flto -c lto-value.c -o lto-value.o
    gcc-ar rc liblto-probe.a lto-value.o
    gcc-ranlib liblto-probe.a
    gcc -flto lto-main.c liblto-probe.a -o lto-probe
    ./lto-probe

    # The book relocates GCC's debugger auto-load script into GDB's
    # dedicated directory. Confirm it is installed at that location.
    compgen -G '/usr/share/gdb/auto-load/usr/lib/*gdb.py' >/dev/null || fail 'Missing GCC debugger auto-load files.'
    if compgen -G '/usr/lib/*gdb.py' >/dev/null; then fail 'Misplaced GCC debugger auto-load files.'; fi
    printf '%s\n' 'Final GCC native paths, startup objects, PIE, SSP and link-time optimization verified.'
}

for step in "${phase3_steps[@]}"; do
    mkdir -- "$probe_dir/$step"
    cd -- "$probe_dir/$step"
    case $step in
        08-22-binutils) verify_binutils ;;
        08-23-gmp) verify_gmp ;;
        08-24-mpfr) verify_mpfr ;;
        08-25-mpc) verify_mpc ;;
        08-26-attr) verify_attr ;;
        08-27-acl) verify_acl ;;
        08-28-libcap) verify_libcap ;;
        08-29-libxcrypt) verify_libxcrypt ;;
        08-30-shadow) verify_shadow ;;
        08-31-gawk) verify_gawk ;;
        08-32-gcc) verify_gcc ;;
    esac
    printf 'Native package verification passed: %s\n' "$step"
done

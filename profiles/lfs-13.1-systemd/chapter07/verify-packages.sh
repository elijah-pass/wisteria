#!/bin/bash
# Wisteria's native acceptance checks for LFS 13.1-systemd §§7.7–7.14.
# Run the checks for one package, an already completed group, or all eight
# temporary packages. Each check uses only tools available at that stage.
set -euo pipefail

fail() {
    printf 'Chapter 7 package verification: %s\n' "$*" >&2
    exit 1
}

[[ $EUID == 0 && $0 == /.wisteria-step/verify-packages.sh &&
    $(/usr/bin/id -un) == root && $(/usr/bin/id -g) == 0 &&
    $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ! -v LFS && ! -v LFS_TGT && ! -v CONFIG_SITE && ! -v WSL_DISTRO_NAME && ! -v WSLENV &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_LIBRARY_PATH && ! -v LD_PRELOAD &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && $(umask) == 0022 ]] ||
    fail 'Expected the clean native Chapter 7 chroot.'
[[ -f /sources/md5sums && -d /.wisteria-step && ! -L /.wisteria-step &&
    $(/usr/bin/stat -c '%a:%u:%g' -- /.wisteria-step) == 700:0:0 ]] ||
    fail 'Expected the managed target and its private staging directory.'

# Expand "all" into book order. A partial build can pass only the completed
# package IDs, so the checks never require packages still awaiting a build.
(( $# > 0 )) || fail 'Usage: verify-packages.sh STEP_ID [STEP_ID ...] | all'
if [[ $# == 1 && $1 == all ]]; then
    set -- 07-07-gettext 07-08-bison 07-09-perl 07-10-zlib 07-11-mpdecimal \
        07-12-python 07-13-texinfo 07-14-util-linux
fi
for step in "$@"; do
    case $step in
        07-07-gettext|07-08-bison|07-09-perl|07-10-zlib|07-11-mpdecimal|07-12-python|07-13-texinfo|07-14-util-linux) ;;
        *) fail "Unknown package step: $step" ;;
    esac
done

# Probes create files only below the runner's short-lived staging directory.
# Point compiler temporary files there as well. Keep the directory name in
# a read-only variable so the EXIT trap cleans only the directory we created.
probe_dir=$(mktemp -d /.wisteria-step/package-check.XXXXXXXX)
readonly probe_dir
cleanup_probe() {
    cd -- /
    rm -rf --one-file-system --preserve-root=all -- "$probe_dir"
}
trap cleanup_probe EXIT
export TMPDIR=$probe_dir
export LC_ALL=C
cd -- "$probe_dir"

# For command-line tools with GNU-style version output, the first line
# ends with the installed version. Read all output before checking its
# first line, avoiding a pipeline that could terminate the program early.
require_version() {
    local program=$1 expected=$2 output first
    output=$("$program" --version) || fail "Could not execute $program."
    first=${output%%$'\n'*}
    [[ $first == *" $expected" ]] || fail "Unexpected $program version: $first"
    printf '%s\n' "$first"
}

verify_gettext() {
    # Section 7.7 installs three tools. Exercise all three stages of a
    # translation workflow by extracting a string, merging a translation,
    # and compiling a message catalog.
    require_version /usr/bin/xgettext 1.0
    require_version /usr/bin/msgmerge 1.0
    require_version /usr/bin/msgfmt 1.0
    printf '%s\n' '_("Wisteria");' > message.c
    /usr/bin/xgettext --language=C --keyword=_ --no-location \
        --output=messages.pot message.c
    /usr/bin/grep -Fx -- 'msgid "Wisteria"' messages.pot
    cat > messages.po <<'EOF'
msgid ""
msgstr "Content-Type: text/plain; charset=UTF-8\n"

msgid "Wisteria"
msgstr "Wisteria translation"
EOF
    /usr/bin/msgmerge --quiet --output-file=merged.po messages.po messages.pot
    /usr/bin/grep -Fx -- 'msgstr "Wisteria translation"' merged.po
    /usr/bin/msgfmt --output-file=messages.mo merged.po
    [[ -s messages.mo ]] || fail 'Gettext did not produce a compiled catalog.'
}

verify_bison() {
    # A working Bison must generate a parser with the installed M4 and
    # its own skeleton files. Compile the generated C and parse one token.
    require_version /usr/bin/bison 3.8.2
    cat > parser.y <<'EOF'
%{
int yylex(void);
void yyerror(const char *message);
%}
%%
input: 'x';
%%
int yylex(void) {
    static int consumed;
    return consumed++ ? 0 : 'x';
}
void yyerror(const char *message) {
    (void)message;
}
int main(void) {
    return yyparse();
}
EOF
    /usr/bin/bison --output=parser.c parser.y
    /usr/bin/gcc parser.c -o parser
    ./parser
}

verify_perl() {
    # Check interpreter version, the architecture-specific library path
    # selected by Configure, and the shared libperl installed beside its
    # headers. Loading Config also exercises the installed core modules.
    [[ $(/usr/bin/perl -e 'printf "%vd", $^V') == 5.44.0 ]] || fail 'Unexpected Perl version.'
    /usr/bin/perl -MConfig -e '
        die "Unexpected Perl archlib\n" unless $Config{archlib} eq "/usr/lib/perl5/5.44/core_perl";
        die "Missing shared libperl\n" unless -f "$Config{archlib}/CORE/$Config{libperl}";
        die "Unexpected libperl format\n" unless $Config{libperl} =~ /\.so(?:\.|$)/;
        die "Perl expression failed\n" unless join(q{,}, 6 * 7, length(q{Wisteria})) eq q{42,8};
        printf "Perl %vd; installed core configuration and shared library verified.\n", $^V;
    '
}

verify_zlib() {
    # Compiling and linking with the installed header and shared library
    # tests both halves of the development interface. Compare the header
    # and runtime versions, then compress and recover a small string.
    [[ -f /usr/include/zlib.h && -f /usr/lib/libz.so &&
        ! -e /usr/lib/libz.a && ! -L /usr/lib/libz.a ]] || fail 'Unexpected Zlib installation.'
    cat > zlib-check.c <<'EOF'
#include <string.h>
#include <zlib.h>

int main(void) {
    const unsigned char original[] = "Wisteria Zlib probe";
    unsigned char compressed[128], recovered[sizeof original];
    uLongf compressed_size = sizeof compressed, recovered_size = sizeof recovered;

    if (strcmp(ZLIB_VERSION, "1.3.2") || strcmp(zlibVersion(), ZLIB_VERSION))
        return 1;
    if (compress(compressed, &compressed_size, original, sizeof original) != Z_OK)
        return 2;
    if (uncompress(recovered, &recovered_size, compressed, compressed_size) != Z_OK)
        return 3;
    return recovered_size != sizeof original || memcmp(recovered, original, sizeof original);
}
EOF
    /usr/bin/gcc zlib-check.c -lz -o zlib-check
    ./zlib-check
    printf '%s\n' 'Zlib 1.3.2 compression round trip passed.'
}

verify_mpdecimal() {
    # Check the header and shared library before Python is available. A
    # native executable calls mpd_version() through the installed library;
    # the next package will also exercise its decimal arithmetic.
    [[ -f /usr/include/mpdecimal.h && -f /usr/lib/libmpdec.so &&
        ! -e /usr/lib/libmpdec.a && ! -L /usr/lib/libmpdec.a ]] || fail 'Unexpected mpdecimal installation.'
    cat > mpdecimal-check.c <<'EOF'
#include <string.h>
#include <mpdecimal.h>

int main(void) {
    return strcmp(mpd_version(), "4.0.1") != 0;
}
EOF
    /usr/bin/gcc mpdecimal-check.c -lmpdec -o mpdecimal-check
    ./mpdecimal-check
    printf '%s\n' 'mpdecimal 4.0.1 native library linkage passed.'
}

verify_python() {
    require_version /usr/bin/python3 3.14.7
    # Python's optional SSL and other unavailable modules are installed in
    # Chapter 8. Its Zlib and C decimal modules should already work because
    # those dependencies were supplied earlier in this chapter. -I ignores
    # user configuration and -B prevents bytecode writes to target files.
    /usr/bin/python3 -I -B - <<'PY'
import _decimal
import decimal
import sys
import zlib

assert sys.version_info[:3] == (3, 14, 7)
assert zlib.ZLIB_RUNTIME_VERSION == "1.3.2"
assert _decimal.__libmpdec_version__ == "4.0.1"
payload = b"Wisteria Python Zlib probe"
assert zlib.decompress(zlib.compress(payload)) == payload
assert _decimal.Decimal("0.1") + _decimal.Decimal("0.2") == decimal.Decimal("0.3")
print("Python 3.14.7 Zlib and native decimal checks passed.")
PY
    [[ -f /usr/lib/libpython3.14.so && ! -e /usr/lib/libpython3.14.a &&
        ! -L /usr/lib/libpython3.14.a ]] || fail 'Unexpected Python library installation.'
}

verify_texinfo() {
    require_version /usr/bin/texi2any 7.3
    require_version /usr/bin/makeinfo 7.3
    # Convert a minimal Texinfo document to plain text, using the installed
    # Texinfo scripts and the temporary Perl interpreter they require.
    cat > sample.texi <<'EOF'
\input texinfo
@setfilename sample.info
@node Top
@top Wisteria

Wisteria documentation probe.
@bye
EOF
    /usr/bin/makeinfo --plaintext --output=sample.txt sample.texi
    /usr/bin/grep -F -- 'Wisteria documentation probe.' sample.txt
}

verify_util_linux() {
    require_version /usr/bin/findmnt 2.42.2
    require_version /usr/bin/uuidgen 2.42.2
    # Inspect the proc mount in this chroot and generate a random UUID.
    # These operations exercise libmount and libuuid without changing
    # mounts, filesystems, clocks, or devices.
    [[ $(/usr/bin/findmnt -rn -o FSTYPE --mountpoint /proc) == proc ]] || fail 'Util-linux cannot inspect the proc mount.'
    local uuid
    uuid=$(/usr/bin/uuidgen --random)
    [[ ${uuid,,} =~ ^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$ ]] ||
        fail 'Util-linux did not generate a valid random UUID.'
    [[ -f /usr/lib/libmount.so && -f /usr/lib/libblkid.so && -f /usr/lib/libuuid.so &&
        -d /var/lib/hwclock ]] || fail 'Util-linux libraries or state directory are missing.'
    printf '%s\n' 'Util-linux native mount inspection and random UUID checks passed.'
}

for step in "$@"; do
    printf 'Checking %s.\n' "$step"
    case $step in
        07-07-gettext) verify_gettext ;;
        07-08-bison) verify_bison ;;
        07-09-perl) verify_perl ;;
        07-10-zlib) verify_zlib ;;
        07-11-mpdecimal) verify_mpdecimal ;;
        07-12-python) verify_python ;;
        07-13-texinfo) verify_texinfo ;;
        07-14-util-linux) verify_util_linux ;;
    esac
    printf 'Native package verification passed: %s\n' "$step"
done

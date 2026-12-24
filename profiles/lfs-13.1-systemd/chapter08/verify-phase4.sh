#!/bin/bash
# Native acceptance checks for LFS 13.1-systemd sections 8.33–8.48.
# A new chroot process loads the installed libraries and shell, so these
# checks see the replacement files even when an earlier shell was mapped
# to the temporary version during installation.
set -euo pipefail

fail() {
    printf 'Chapter 8 Phase 4 verification: %s\n' "$*" >&2
    exit 1
}

[[ $EUID == 0 && $0 == /.wisteria-step/verify-phase4.sh && $PWD == / ]] ||
    fail 'Expected the managed native verification environment.'

# The earlier verifier chain still owns the common environment, the final
# C/C++ toolchain and all previously installed packages. Accept either a
# single requested package or an entire ordered completion prefix.
earlier_steps=()
phase4_steps=()
previous_section=0
if [[ $# == 1 && $1 == baseline ]]; then set --; fi
for step in "$@"; do
    case $step in
        08-03-man-pages|08-04-iana-etc|08-05-glibc|08-06-zlib|08-07-bzip2|08-08-xz|08-09-lz4|08-10-zstd|\
        08-11-file|08-12-readline|08-13-pcre2|08-14-m4|08-15-bc|08-16-flex|08-17-tcl|08-18-expect|\
        08-19-dejagnu|08-20-ninja|08-21-pkgconf|08-22-binutils|08-23-gmp|08-24-mpfr|08-25-mpc|\
        08-26-attr|08-27-acl|08-28-libcap|08-29-libxcrypt|08-30-shadow|08-31-gawk|08-32-gcc)
            earlier_steps+=("$step") ;;
        08-33-ncurses|08-34-sed|08-35-psmisc|08-36-gettext|08-37-bison|08-38-grep|08-39-bash|08-40-libtool|\
        08-41-gdbm|08-42-gperf|08-43-expat|08-44-inetutils|08-45-less|08-46-perl|08-47-autoconf|08-48-automake)
            phase4_steps+=("$step") ;;
        *) fail "Unknown Chapter 8 package step: $step" ;;
    esac
    # Force decimal arithmetic for section numbers such as 08 and 09.
    section=$((10#${step:3:2}))
    (( section > previous_section )) || fail 'Expected unique package steps in book order.'
    previous_section=$section
done
/bin/bash --noprofile --norc /.wisteria-step/verify-phase3.sh "${earlier_steps[@]}"
if (( ${#phase4_steps[@]} == 0 )); then exit 0; fi

# Keep generated code, test databases and output in a private staging
# directory. Separate subdirectories let each package probe run in a
# clean working directory. The EXIT trap removes them even after failure.
probe_dir=$(mktemp -d /.wisteria-step/phase4-check.XXXXXXXX)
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

# Compile against the installed headers and shared libraries. The actual
# dynamic dependency and execution exercise the native ABI and loader.
compile_and_run() {
    local program=$1 soname=$2
    shift 2
    gcc "$program.c" -o "$program" "$@"
    require_needed "$program" "$soname"
    "./$program"
}

verify_ncurses() {
    local lib
    require_programs /usr/bin captoinfo clear infocmp infotocap ncursesw6-config reset tabs tic toe tput tset
    require_shared_libraries libncursesw.so libncurses++w.so libformw.so libpanelw.so libmenuw.so
    require_removed_static libncursesw.a libncurses++w.a libformw.a libpanelw.a libmenuw.a
    require_files /usr/include/curses.h /usr/include/term.h /usr/share/doc/ncurses-6.6/html/index.html
    [[ $(ncursesw6-config --version) == 6.6.20251230 && $(ncursesw6-config --abi-version) == 6 ]] ||
        fail 'Unexpected final Ncurses version or ABI.'
    for lib in ncurses form panel menu; do
        [[ $(readlink "/usr/lib/lib${lib}.so") == "lib${lib}w.so" &&
            $(readlink "/usr/lib/pkgconfig/${lib}.pc") == "${lib}w.pc" &&
            $(pkg-config --modversion "$lib") == "$(pkg-config --modversion "${lib}w")" ]] ||
            fail "Missing Ncurses compatibility alias: $lib"
    done
    [[ $(readlink /usr/lib/libcurses.so) == libncursesw.so ]] || fail 'Missing curses compatibility library.'
    [[ -d /usr/share/terminfo && -d /usr/share/tabset &&
        /usr/bin/captoinfo -ef /usr/bin/tic && /usr/bin/infotocap -ef /usr/bin/tic &&
        /usr/bin/reset -ef /usr/bin/tset ]] || fail 'Missing Ncurses terminal data or executable link.'

    # Compile without a wide-character feature-test macro to verify that
    # the installed header exposes the wide ABI through the traditional
    # linker alias. setupterm exercises the installed database without
    # requiring an interactive terminal. The probe also calls wide APIs.
    cat > ncurses-check.c <<'EOF'
#include <curses.h>
#include <term.h>
#include <wchar.h>
#if !NCURSES_WIDECHAR
#error Expected the wide-character curses header
#endif
int main(void) {
    int error;
    cchar_t cell;
    wchar_t text[8];
    attr_t attr;
    NCURSES_PAIRS_T pair;
    if (setupterm("xterm", 1, &error) == ERR || error != 1) return 1;
    if (tigetnum("colors") < 8 || setcchar(&cell, L"W", A_NORMAL, 0, 0) == ERR) return 1;
    if (getcchar(&cell, text, &attr, &pair, 0) == ERR) return 1;
    return text[0] != L'W' || text[1] != L'\0';
}
EOF
    compile_and_run ncurses-check libncursesw.so.6 -lncurses
    infocmp xterm > terminfo.txt
    grep -Fq 'xterm' terminfo.txt || fail 'Could not read the installed terminal description.'

    # Readline was built using the earlier wide-character Ncurses. Check
    # that its dynamic dependency and runtime linkage survive replacement.
    require_needed /usr/lib/libreadline.so.8 libncursesw.so.6
    cat > readline-link-check.c <<'EOF'
#include <stdio.h>
#include <readline/readline.h>
int main(void) { return rl_readline_version != RL_READLINE_VERSION; }
EOF
    compile_and_run readline-link-check libreadline.so.8 -lreadline
}

verify_sed() {
    require_programs /usr/bin sed
    require_files /usr/share/man/man1/sed.1 /usr/share/doc/sed-4.10/sed.html
    [[ $(sed --version | sed -n '1p') == 'sed (GNU sed) 4.10' ]] || fail 'Unexpected final Sed version.'
    # Exercise extended regular expressions and the atomic in-place edit
    # path, checking both its output and the requested backup file.
    printf '%s\n' 'old 42' 'unchanged' > sed-input.txt
    sed -E -i.bak 's/^old ([0-9]+)$/new:\1/' sed-input.txt
    [[ $(cat sed-input.txt) == $'new:42\nunchanged' &&
        $(cat sed-input.txt.bak) == $'old 42\nunchanged' ]] || fail 'Sed editing operation failed.'
}

verify_psmisc() {
    local hold_fd pids program version
    require_programs /usr/bin fuser killall peekfd prtstat pslog pstree pstree.x11
    [[ /usr/bin/pstree.x11 -ef /usr/bin/pstree ]] || fail 'Missing pstree.x11 compatibility link.'
    for program in fuser killall pstree; do
        version=$("$program" --version 2>&1)
        [[ $version == *23.7* ]] || fail "Unexpected final Psmisc version: $program"
    done
    # The verification chroot has its own /proc view. Inspect this shell's
    # process and a private file it has open, without signalling any task.
    pstree -p "$$" > process-tree.txt
    grep -Fq "($$)" process-tree.txt || fail 'Pstree did not report the verification shell.'
    prtstat "$$" > process-stat.txt
    [[ -s process-stat.txt ]] || fail 'Prtstat produced no process information.'
    killall -l > signals.txt
    grep -Eq '(^|[[:space:]])TERM([[:space:]]|$)' signals.txt || fail 'Killall could not list available signals.'
    : > fuser-check.txt
    exec {hold_fd}<> fuser-check.txt
    pids=$(fuser fuser-check.txt 2> fuser-diagnostic.txt)
    exec {hold_fd}>&-
    [[ " $pids " =~ [[:space:]]$$[[:space:]] ]] || fail 'Fuser did not identify the shell holding the file.'
}

verify_gettext() {
    require_programs /usr/bin autopoint envsubst gettext gettext.sh gettextize msgattrib msgcat msgcmp msgcomm msgconv msgen msgexec msgfilter msgfmt msggrep msginit msgmerge msgunfmt msguniq ngettext recode-sr-latin xgettext
    require_shared_libraries libasprintf.so libgettextlib.so libgettextpo.so libgettextsrc.so libtextstyle.so preloadable_libintl.so
    require_removed_static libasprintf.a libgettextlib.a libgettextpo.a libgettextsrc.a libtextstyle.a
    require_files /usr/include/gettext-po.h /usr/share/man/man1/gettext.1
    [[ $(gettext --version | sed -n '1p') == 'gettext (GNU gettext-runtime) 1.0' ||
        $(gettext --version | sed -n '1p') == 'gettext (GNU gettext-tools) 1.0' ]] || fail 'Unexpected final Gettext version.'
    [[ $(msgfmt --version | sed -n '1p') == 'msgfmt (GNU gettext-tools) 1.0' &&
        $(stat -c '%a' /usr/lib/preloadable_libintl.so) == 755 &&
        -d /usr/lib/gettext && -d /usr/share/gettext && -d /usr/share/gettext-1.0 &&
        -d /usr/share/doc/gettext-1.0 ]] || fail 'Incomplete final Gettext installation.'

    # Compile and decompile a tiny message catalog, then ask the runtime
    # for a translation using a locale already installed by Glibc. Keep
    # the catalog in this disposable probe, not the system locale tree.
    mkdir -p locale/fr/LC_MESSAGES
    cat > messages.po <<'EOF'
msgid ""
msgstr ""
"Project-Id-Version: Wisteria Native Probe 1\n"
"PO-Revision-Date: 2026-01-01 00:00+0000\n"
"Last-Translator: Wisteria Test\n"
"Language-Team: Test\n"
"Language: fr\n"
"MIME-Version: 1.0\n"
"Content-Type: text/plain; charset=UTF-8\n"
"Content-Transfer-Encoding: 8bit\n"
"Plural-Forms: nplurals=2; plural=(n > 1);\n"

msgid "Hello"
msgstr "Bonjour"
EOF
    msgfmt --check -o locale/fr/LC_MESSAGES/wisteria.mo messages.po
    msgunfmt locale/fr/LC_MESSAGES/wisteria.mo > roundtrip.po
    grep -Fxq 'msgstr "Bonjour"' roundtrip.po || fail 'Gettext could not read the compiled catalog.'
    [[ $(LC_ALL=fr_FR.UTF-8 LANGUAGE=fr TEXTDOMAINDIR="$PWD/locale" gettext -d wisteria Hello) == Bonjour ]] ||
        fail 'Gettext translation lookup failed.'
    [[ $(NAME=Wisteria envsubst '${NAME}' <<< 'Hello ${NAME}') == 'Hello Wisteria' ]] ||
        fail 'Gettext environment substitution failed.'
}

verify_bison() {
    require_programs /usr/bin bison yacc
    require_files /usr/lib/liby.a /usr/share/man/man1/bison.1 /usr/share/bison/skeletons/yacc.c
    [[ $(bison --version | sed -n '1p') == 'bison (GNU Bison) 3.8.2' ]] || fail 'Unexpected final Bison version.'
    [[ -n $(ar t /usr/lib/liby.a) ]] || fail 'Bison compatibility archive is empty.'

    # Generate and compile a small parser with a self-contained lexer. The
    # grammar consumes two numbers and checks their sum. Run it with both
    # the native Bison interface and the traditional Yacc wrapper.
    cat > grammar.y <<'EOF'
%{
static int yylex(void);
static void yyerror(const char *message);
%}
%token NUMBER
%%
input: NUMBER '+' NUMBER { if ($1 + $3 != 7) YYABORT; };
%%
static int yylex(void) {
    static int index = 0;
    switch (index++) {
        case 0: yylval = 3; return NUMBER;
        case 1: return '+';
        case 2: yylval = 4; return NUMBER;
        default: return 0;
    }
}
static void yyerror(const char *message) { (void) message; }
int main(void) { return yyparse(); }
EOF
    bison -d -o parser.c grammar.y
    [[ -s parser.c && -s parser.h ]] || fail 'Bison did not generate the requested parser files.'
    gcc parser.c -o parser
    ./parser
    yacc -d grammar.y
    [[ -s y.tab.c && -s y.tab.h ]] || fail 'Yacc did not produce compatibility parser files.'
    gcc y.tab.c -o yacc-parser
    ./yacc-parser
}

verify_grep() {
    local version result
    require_programs /usr/bin grep egrep fgrep
    require_files /usr/share/man/man1/grep.1
    version=$(grep --version)
    [[ ${version%%$'\n'*} == 'grep (GNU grep) 3.12' ]] || fail 'Unexpected final Grep version.'
    require_needed /usr/bin/grep libpcre2-8.so.0

    # Exercise the configured PCRE2 matcher and the two compatibility
    # wrappers under the final executable. The book's source edit must
    # keep their obsolete-command warnings out of package test output.
    printf '%s\n' 'tag=17' 'tag=no' 'wisteria-42' 'a.*b' 'aab' > grep-input
    result=$(grep -oP '(?<=tag=)[0-9]+' grep-input)
    [[ $result == 17 ]] || fail 'Grep PCRE2 matching failed.'
    result=$(egrep '^wisteria-[0-9]+$' grep-input 2> egrep.stderr)
    [[ $result == wisteria-42 && ! -s egrep.stderr ]] || fail 'egrep compatibility check failed.'
    result=$(fgrep 'a.*b' grep-input 2> fgrep.stderr)
    [[ $result == 'a.*b' && ! -s fgrep.stderr ]] || fail 'fgrep compatibility check failed.'
}

verify_bash() {
    local version
    require_programs /usr/bin bash bashbug sh
    require_files /usr/include/bash/builtins.h /usr/share/man/man1/bash.1
    [[ -d /usr/lib/bash && -d /usr/share/doc/bash-5.3 &&
        -L /usr/bin/sh && $(readlink -- /usr/bin/sh) == bash ]] || fail 'Unexpected final Bash layout.'
    version=$(bash --version)
    [[ ${version%%$'\n'*} == 'GNU bash, version 5.3.0(1)-release ('* ]] || fail 'Unexpected final Bash version.'
    require_needed /usr/bin/bash libreadline.so.8

    # Start fresh shell processes through the installed executables. The
    # version alone cannot distinguish the Chapter 6 build of Bash 5.3
    # from this release's native build linked to system Readline.
    bash --noprofile --norc -c 'declare -A items=([ready]=yes); [[ ${items[ready]} == yes ]]' ||
        fail 'Installed Bash language probe failed.'
    sh -c 'test "$(printf "%s" ready)" = ready' || fail 'Installed POSIX sh probe failed.'
}

verify_libtool() {
    local version
    require_programs /usr/bin libtool libtoolize
    require_files /usr/include/ltdl.h /usr/share/man/man1/libtool.1
    require_shared_libraries libltdl.so
    require_removed_static libltdl.a
    version=$(libtool --version)
    [[ ${version%%$'\n'*} == 'libtool (GNU libtool) 2.6.2' ]] || fail 'Unexpected Libtool version.'

    # Build a tiny loadable module with the installed Libtool driver,
    # then load it through the libltdl API and call its exported function.
    # The generated objects, library and probe remain in this directory.
    cat > module.c <<'EOF'
int wisteria_module_answer(void) { return 19; }
EOF
    libtool --mode=compile gcc -c module.c -o module.lo
    libtool --mode=link gcc -module -avoid-version -rpath "$PWD" -o libprobe.la module.lo
    cat > ltdl-check.c <<'EOF'
#include <ltdl.h>
int main(void) {
    if (lt_dlinit()) return 1;
    lt_dlhandle module = lt_dlopen("./.libs/libprobe.so");
    if (!module) return 2;
    int (*answer)(void) = (int (*)(void))lt_dlsym(module, "wisteria_module_answer");
    if (!answer || answer() != 19) return 3;
    return lt_dlclose(module) || lt_dlexit();
}
EOF
    compile_and_run ltdl-check libltdl.so.7 -lltdl
}

verify_gdbm() {
    local version
    require_programs /usr/bin gdbm_dump gdbm_load gdbmtool
    require_files /usr/include/gdbm.h /usr/include/ndbm.h
    require_shared_libraries libgdbm.so libgdbm_compat.so
    require_removed_static libgdbm.a libgdbm_compat.a
    version=$(gdbmtool --version)
    [[ ${version%%$'\n'*} == *' 1.26' ]] || fail 'Unexpected GDBM version.'

    # Round-trip independent temporary databases through GDBM's native
    # API and the compatibility DBM API selected by the package recipe.
    cat > gdbm-check.c <<'EOF'
#include <fcntl.h>
#include <gdbm.h>
#include <ndbm.h>
#include <stdlib.h>
#include <string.h>
int main(void) {
    datum key = {"tool", 4}, value = {"gdbm", 4};
    GDBM_FILE native = gdbm_open("native.db", 0, GDBM_NEWDB, 0600, NULL);
    if (!native || gdbm_store(native, key, value, GDBM_REPLACE)) return 1;
    datum found = gdbm_fetch(native, key);
    if (!found.dptr || found.dsize != value.dsize || memcmp(found.dptr, value.dptr, value.dsize)) return 2;
    free(found.dptr);
    gdbm_close(native);
    DBM *compat = dbm_open("compat", O_CREAT | O_RDWR | O_TRUNC, 0600);
    if (!compat || dbm_store(compat, key, value, DBM_REPLACE)) return 3;
    found = dbm_fetch(compat, key);
    if (!found.dptr || found.dsize != value.dsize || memcmp(found.dptr, value.dptr, value.dsize)) return 4;
    dbm_close(compat);
    return 0;
}
EOF
    gcc gdbm-check.c -o gdbm-check -lgdbm -lgdbm_compat
    require_needed gdbm-check libgdbm.so.6 libgdbm_compat.so.4
    ./gdbm-check
}

verify_gperf() {
    local version
    require_programs /usr/bin gperf
    require_files /usr/share/doc/gperf-3.3/gperf.html /usr/share/man/man1/gperf.1
    version=$(gperf --version)
    [[ ${version%%$'\n'*} == 'GNU gperf 3.3' ]] || fail 'Unexpected Gperf version.'

    # Generate C code from a small fixed keyword set and compile it with
    # the final native compiler. Check successful and rejected lookups.
    printf '%s\n' '%%' terminal shell package '%%' > keywords.gperf
    gperf -L ANSI-C -I keywords.gperf > keywords.c
    cat > gperf-check.c <<'EOF'
#include <string.h>
#include "keywords.c"
int main(void) {
    const char *found = in_word_set("terminal", 8);
    return !found || strcmp(found, "terminal") || in_word_set("missing", 7) != 0;
}
EOF
    gcc gperf-check.c -o gperf-check
    ./gperf-check
}

verify_expat() {
    require_programs /usr/bin xmlwf
    require_shared_libraries libexpat.so libexpat.so.1
    require_removed_static libexpat.a
    require_files /usr/include/expat.h /usr/include/expat_external.h \
        /usr/share/doc/expat-2.8.3/reference.html /usr/share/doc/expat-2.8.3/style.css
    [[ $(pkg-config --modversion expat) == 2.8.3 ]] || fail 'Unexpected Expat package version.'

    # The command-line checker must accept a valid document and reject
    # unmatched tags. A separate C probe verifies the installed parser.
    printf '%s\n' '<wisteria><leaf/></wisteria>' > well-formed.xml
    printf '%s\n' '<wisteria></leaf>' > malformed.xml
    xmlwf well-formed.xml
    if xmlwf malformed.xml > xmlwf-diagnostic.txt 2>&1; then
        fail 'xmlwf accepted malformed XML.'
    fi
    cat > expat-probe.c <<'EOF'
#include <expat.h>
#include <string.h>

static void start(void *data, const XML_Char *name, const XML_Char **attrs) {
    (void) attrs;
    if (strcmp(name, "wisteria") == 0) ++*(int *)data;
}

int main(void) {
    const char text[] = "<wisteria/>";
    XML_Parser parser = XML_ParserCreate(NULL);
    int seen = 0;
    if (!parser) return 1;
    XML_SetUserData(parser, &seen);
    XML_SetStartElementHandler(parser, start);
    enum XML_Status result = XML_Parse(parser, text, sizeof text - 1, 1);
    XML_ParserFree(parser);
    return result != XML_STATUS_OK || seen != 1
        || strcmp(XML_ExpatVersion(), "expat_2.8.3") != 0;
}
EOF
    compile_and_run expat-probe libexpat.so.1 -lexpat
}

verify_inetutils() {
    local program version list_status=0
    local -a interfaces
    require_programs /usr/bin dnsdomainname ftp hostname ping ping6 talk telnet tftp traceroute
    require_programs /usr/sbin ifconfig
    [[ ! -e /usr/bin/ifconfig && ! -L /usr/bin/ifconfig ]] ||
        fail 'Inetutils ifconfig was not moved into /usr/sbin.'
    for program in hostname ifconfig ping; do
        version=$("$program" --version)
        [[ ${version%%$'\n'*} == "$program (GNU inetutils) 2.8" ]] ||
            fail "Unexpected Inetutils version: $program"
    done

    # Read the hostname and the interface inventory. The fresh chroot's
    # native smoke check does not set a hostname or reconfigure interfaces.
    [[ $(hostname) == "$(uname -n)" ]] || fail 'The native hostname query disagrees with uname.'
    # In Inetutils 2.8, ifconfig.c increments its return value for each
    # interface printed in list mode. Match that count (the low eight bits
    # of the exit status) to the actual names before checking for loopback.
    ifconfig --list > interfaces.txt || list_status=$?
    read -r -a interfaces < interfaces.txt || fail 'Missing Inetutils interface inventory.'
    (( ${#interfaces[@]} > 0 && list_status == ${#interfaces[@]} % 256 )) ||
        fail 'Inetutils interface count disagrees with ifconfig list status.'
    grep -Eq '(^|[[:space:]])lo([[:space:]]|$)' interfaces.txt ||
        fail 'Inetutils did not list the loopback interface.'
}

verify_less() {
    local version
    require_programs /usr/bin less lesskey
    require_files /usr/libexec/lessecho /usr/libexec/less-osc8-open \
        /usr/share/man/man1/less.1 /usr/share/man/man1/lesskey.1 /usr/share/man/man1/lessecho.1
    [[ -x /usr/libexec/lessecho && -x /usr/libexec/less-osc8-open ]] ||
        fail 'Less helper programs are not executable.'
    version=$(less --version)
    [[ ${version%%$'\n'*} == 'less 704' || ${version%%$'\n'*} == 'less 704 '* ]] ||
        fail 'Unexpected Less release.'

    # In a nonterminal session Less should pass the file through intact.
    printf '%s\n' 'Wisteria pager probe' 'Second line' > pager-input.txt
    less pager-input.txt > pager-output.txt
    cmp -s pager-input.txt pager-output.txt || fail 'Less changed redirected text.'
}

verify_perl() {
    local core=/usr/lib/perl5/5.44/core_perl
    require_programs /usr/bin perl perl5.44.0 perlbug perlthanks cpan perldoc prove pod2man
    [[ /usr/bin/perl -ef /usr/bin/perl5.44.0 && /usr/bin/perlbug -ef /usr/bin/perlthanks ]] ||
        fail 'Missing Perl versioned or support-tool hard link.'
    require_files /usr/share/man/man1/perl.1 /usr/share/man/man3/Config.3
    require_shared_libraries perl5/5.44/core_perl/CORE/libperl.so
    require_needed /usr/bin/perl libperl.so
    require_needed "$core/auto/Compress/Raw/Zlib/Zlib.so" libz.so.1
    require_needed "$core/auto/Compress/Raw/Bzip2/Bzip2.so" libbz2.so.1.0

    # Exercise the installed interpreter's configured library paths and
    # thread support, then round-trip the same data through both extensions.
    perl -MConfig -Mthreads -MCompress::Zlib - "$core" <<'PERL'
use strict;
use warnings;
use IO::Compress::Bzip2 qw(bzip2);
use IO::Uncompress::Bunzip2 qw(bunzip2);

my ($core) = @ARGV;
my $base = "/usr/lib/perl5/5.44";
die "Unexpected Perl configuration\n" unless $Config{version} eq "5.44.0"
    && $Config{privlib} eq $core && $Config{archlib} eq $core
    && $Config{sitelib} eq "$base/site_perl" && $Config{sitearch} eq "$base/site_perl"
    && $Config{vendorlib} eq "$base/vendor_perl" && $Config{vendorarch} eq "$base/vendor_perl"
    && $Config{useshrplib} eq "true" && $Config{useithreads} eq "define"
    && $Config{pager} eq "/usr/bin/less -isR";
die "Perl thread did not return the expected value\n"
    unless threads->create(sub { 42 })->join == 42;
my $plain = "Perl compression probe\n" x 32;
my $zlib = Compress::Zlib::uncompress(Compress::Zlib::compress($plain));
die "Perl Zlib round trip failed\n" unless defined $zlib && $zlib eq $plain;
my ($packed, $unpacked);
die "Perl Bzip2 round trip failed\n" unless bzip2(\$plain => \$packed)
    && bunzip2(\$packed => \$unpacked) && $unpacked eq $plain;
PERL
}

verify_autoconf() {
    local version
    require_programs /usr/bin autoconf autoheader autom4te autoreconf autoscan autoupdate ifnames
    require_files /usr/share/autoconf/autom4te.cfg /usr/share/autoconf/autoconf/autoconf.m4f \
        /usr/share/autoconf/autotest/autotest.m4f /usr/share/man/man1/autoconf.1
    version=$(autoconf --version)
    [[ ${version%%$'\n'*} == 'autoconf (GNU Autoconf) 2.73' ]] ||
        fail 'Unexpected Autoconf version.'

    # Generate and run a configure script that uses native header and
    # compiler detection. All generated files stay in the probe directory.
    cat > configure.ac <<'EOF'
AC_INIT([wisteria-configure-probe], [1.0])
AC_CONFIG_SRCDIR([configure.ac])
AC_PROG_CC
AC_CHECK_HEADERS([stdio.h], [], [AC_MSG_ERROR([stdio.h is missing])])
AC_OUTPUT
EOF
    autoconf
    [[ -s configure && -x configure ]] || fail 'Autoconf did not generate an executable configure script.'
    ./configure
}

verify_automake() {
    local version
    require_programs /usr/bin aclocal aclocal-1.18 automake automake-1.18
    [[ /usr/bin/aclocal -ef /usr/bin/aclocal-1.18 && /usr/bin/automake -ef /usr/bin/automake-1.18 ]] ||
        fail 'Missing Automake compatibility hard links.'
    require_files /usr/share/aclocal-1.18/init.m4 /usr/share/automake-1.18/compile \
        /usr/share/doc/automake-1.18.1/amhello-1.0.tar.gz
    version=$(automake --version)
    [[ ${version%%$'\n'*} == 'automake (GNU automake) 1.18.1' ]] ||
        fail 'Unexpected Automake version.'

    # Generate a real Makefile.in from Makefile.am, configure it and build
    # a tiny native program. This crosses the Autoconf and Automake boundary.
    cat > configure.ac <<'EOF'
AC_INIT([wisteria-makefile-probe], [1.0])
AC_CONFIG_SRCDIR([probe.c])
AM_INIT_AUTOMAKE([foreign])
AC_PROG_CC
AC_CONFIG_FILES([Makefile])
AC_OUTPUT
EOF
    cat > Makefile.am <<'EOF'
noinst_PROGRAMS = probe
probe_SOURCES = probe.c
EOF
    cat > probe.c <<'EOF'
int main(void) { return 0; }
EOF
    autoreconf -fi
    require_files Makefile.in
    ./configure
    make
    ./probe
}

for step in "${phase4_steps[@]}"; do
    mkdir -- "$probe_dir/$step"
    cd -- "$probe_dir/$step"
    case $step in
        08-33-ncurses) verify_ncurses ;;
        08-34-sed) verify_sed ;;
        08-35-psmisc) verify_psmisc ;;
        08-36-gettext) verify_gettext ;;
        08-37-bison) verify_bison ;;
        08-38-grep) verify_grep ;;
        08-39-bash) verify_bash ;;
        08-40-libtool) verify_libtool ;;
        08-41-gdbm) verify_gdbm ;;
        08-42-gperf) verify_gperf ;;
        08-43-expat) verify_expat ;;
        08-44-inetutils) verify_inetutils ;;
        08-45-less) verify_less ;;
        08-46-perl) verify_perl ;;
        08-47-autoconf) verify_autoconf ;;
        08-48-automake) verify_automake ;;
    esac
    printf 'Native package verification passed: %s\n' "$step"
done

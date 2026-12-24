#!/bin/bash
# Native acceptance checks for LFS 13.1-systemd sections 8.49–8.59.
# Run against the installed libraries and interpreter in a fresh chroot.
set -euo pipefail

fail() {
    printf 'Chapter 8 Phase 5 verification: %s\n' "$*" >&2
    exit 1
}

[[ $EUID == 0 && $0 == /.wisteria-step/verify-phase5.sh && $PWD == / ]] ||
    fail 'Expected the managed native verification environment.'

# The earlier verifier chain still owns the common environment, the final
# C/C++ toolchain and all previously installed packages. Accept either a
# single requested package or an entire ordered completion prefix.
earlier_steps=()
phase5_steps=()
previous_section=0
if [[ $# == 1 && $1 == baseline ]]; then set --; fi
for step in "$@"; do
    case $step in
        08-03-man-pages|08-04-iana-etc|08-05-glibc|08-06-zlib|08-07-bzip2|08-08-xz|08-09-lz4|08-10-zstd|\
        08-11-file|08-12-readline|08-13-pcre2|08-14-m4|08-15-bc|08-16-flex|08-17-tcl|08-18-expect|\
        08-19-dejagnu|08-20-ninja|08-21-pkgconf|08-22-binutils|08-23-gmp|08-24-mpfr|08-25-mpc|08-26-attr|\
        08-27-acl|08-28-libcap|08-29-libxcrypt|08-30-shadow|08-31-gawk|08-32-gcc|08-33-ncurses|08-34-sed|\
        08-35-psmisc|08-36-gettext|08-37-bison|08-38-grep|08-39-bash|08-40-libtool|08-41-gdbm|08-42-gperf|\
        08-43-expat|08-44-inetutils|08-45-less|08-46-perl|08-47-autoconf|08-48-automake)
            earlier_steps+=("$step") ;;
        08-49-openssl|08-50-libelf|08-51-libffi|08-52-sqlite|08-53-mpdecimal|08-54-python|\
        08-55-flit-core|08-56-packaging|08-57-wheel|08-58-setuptools|08-59-meson)
            phase5_steps+=("$step") ;;
        *) fail "Unknown Chapter 8 package step: $step" ;;
    esac
    # Force decimal arithmetic for section numbers such as 08 and 09.
    section=$((10#${step:3:2}))
    (( section > previous_section )) || fail 'Expected unique package steps in book order.'
    previous_section=$section
done
/bin/bash --noprofile --norc /.wisteria-step/verify-phase4.sh "${earlier_steps[@]}"
if (( ${#phase5_steps[@]} == 0 )); then exit 0; fi

# Keep generated code, databases and wheels in a private staging
# directory. Separate subdirectories let each package probe run in a
# clean working directory. The EXIT trap removes them even after failure.
probe_dir=$(mktemp -d /.wisteria-step/phase5-check.XXXXXXXX)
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

verify_openssl() {
    local version
    require_programs /usr/bin openssl
    require_shared_libraries libssl.so libssl.so.4 libcrypto.so libcrypto.so.4
    require_removed_static libssl.a libcrypto.a
    require_files /etc/ssl/openssl.cnf /usr/include/openssl/ssl.h /usr/include/openssl/crypto.h \
        /usr/share/man/man1/openssl.1ssl /usr/share/doc/openssl-4.0.1/README.md \
        /usr/lib/ossl-modules/legacy.so
    version=$(openssl version)
    [[ $version == 'OpenSSL 4.0.1 '* && $(openssl version -d) == 'OPENSSLDIR: "/etc/ssl"' &&
        $(pkg-config --modversion openssl) == 4.0.1 ]] || fail 'Unexpected OpenSSL version or configuration path.'
    require_needed /usr/bin/openssl libssl.so.4 libcrypto.so.4

    # Initialize a local TLS context to exercise both installed libraries.
    # This checks the runtime interface without opening a network socket.
    cat > openssl-check.c <<'EOF'
#include <openssl/crypto.h>
#include <openssl/ssl.h>
int main(void) {
    if (OPENSSL_version_major() != OPENSSL_VERSION_MAJOR ||
        OPENSSL_version_minor() != OPENSSL_VERSION_MINOR ||
        OPENSSL_version_patch() != OPENSSL_VERSION_PATCH) return 1;
    SSL_CTX *context = SSL_CTX_new(TLS_method());
    if (!context) return 1;
    SSL_CTX_free(context);
    return 0;
}
EOF
    gcc openssl-check.c -o openssl-check -lssl -lcrypto
    require_needed openssl-check libssl.so.4 libcrypto.so.4
    ./openssl-check
}

verify_libelf() {
    require_shared_libraries libelf.so libelf.so.1
    require_removed_static libelf.a
    require_files /usr/include/libelf.h /usr/include/gelf.h /usr/include/elfutils/elf-knowledge.h \
        /usr/lib/pkgconfig/libelf.pc
    [[ $(pkg-config --modversion libelf) == 0.195 &&
        $(readlink /usr/lib/libelf.so) == libelf.so.1 &&
        $(readlink /usr/lib/libelf.so.1) == libelf-0.195.so ]] || fail 'Unexpected Libelf version or links.'

    # Open a familiar native program read-only and retrieve its ELF header
    # through the public API. GElf handles both ELF classes, so check the
    # result against this build's x86_64 architecture explicitly.
    cat > libelf-check.c <<'EOF'
#include <fcntl.h>
#include <gelf.h>
#include <unistd.h>
int main(void) {
    if (elf_version(EV_CURRENT) == EV_NONE) return 1;
    int fd = open("/usr/bin/ls", O_RDONLY);
    if (fd < 0) return 1;
    Elf *elf = elf_begin(fd, ELF_C_READ, NULL);
    GElf_Ehdr header;
    if (!elf || elf_kind(elf) != ELF_K_ELF || gelf_getclass(elf) != ELFCLASS64 ||
        !gelf_getehdr(elf, &header) || header.e_machine != EM_X86_64) return 1;
    elf_end(elf);
    return close(fd) != 0;
}
EOF
    compile_and_run libelf-check libelf.so.1 -lelf
}

verify_libffi() {
    require_shared_libraries libffi.so libffi.so.8
    require_removed_static libffi.a
    require_files /usr/include/ffi.h /usr/include/ffitarget.h /usr/lib/pkgconfig/libffi.pc
    [[ $(pkg-config --modversion libffi) == 3.8.0 ]] || fail 'Unexpected Libffi version.'

    # Describe two integer arguments and a result at runtime. ffi_call
    # passes the addresses of the inputs using the native calling convention.
    # ffi_arg provides a full machine word for the returned small integer.
    cat > libffi-check.c <<'EOF'
#include <ffi.h>
static int add(int left, int right) { return left + right; }
int main(void) {
    ffi_cif call;
    ffi_type *types[] = {&ffi_type_sint, &ffi_type_sint};
    int left = 19, right = 23;
    void *values[] = {&left, &right};
    ffi_arg result = 0;
    if (ffi_prep_cif(&call, FFI_DEFAULT_ABI, 2, &ffi_type_sint, types) != FFI_OK) return 1;
    ffi_call(&call, FFI_FN(add), &result, values);
    return result != 42;
}
EOF
    compile_and_run libffi-check libffi.so.8 -lffi
}

verify_sqlite() {
    local elf option version
    require_programs /usr/bin sqlite3
    require_shared_libraries libsqlite3.so
    require_removed_static libsqlite3.a
    require_files /usr/include/sqlite3.h /usr/include/sqlite3ext.h \
        /usr/share/doc/sqlite-3.53.4/index.html /usr/share/man/man1/sqlite3.1
    version=$(sqlite3 --version)
    [[ $version == '3.53.4 '* && $(pkg-config --modversion sqlite3) == 3.53.4 ]] ||
        fail 'Unexpected SQLite release.'
    elf=$(readelf -W -d /usr/lib/libsqlite3.so)
    [[ $elf != *'(RPATH)'* && $elf != *'(RUNPATH)'* ]] || fail 'Unexpected SQLite runtime search path.'
    # The pinned autoconf build creates two links to the versioned file
    # without embedding DT_SONAME. Consumers linked with -lsqlite3 record
    # the linker filename, libsqlite3.so, in their DT_NEEDED entries.
    [[ /usr/lib/libsqlite3.so -ef /usr/lib/libsqlite3.so.3.53.4 &&
        /usr/lib/libsqlite3.so.0 -ef /usr/lib/libsqlite3.so.3.53.4 ]] ||
        fail 'Unexpected SQLite shared library links.'

    # Query the installed engine's actual compilation settings. The
    # database is in memory, so the verifier never touches user data.
    for option in ENABLE_COLUMN_METADATA ENABLE_UNLOCK_NOTIFY ENABLE_DBSTAT_VTAB SECURE_DELETE; do
        [[ $(sqlite3 :memory: "SELECT sqlite_compileoption_used('$option');") == 1 ]] ||
            fail "Missing SQLite compilation option: $option"
    done
    [[ $(sqlite3 :memory: 'PRAGMA secure_delete;') == 1 ]] || fail 'SQLite secure deletion is not the default.'
    for version in 4 5; do
        [[ $(sqlite3 :memory: "CREATE VIRTUAL TABLE docs USING fts$version(body);
            INSERT INTO docs VALUES('native database'); SELECT body FROM docs WHERE docs MATCH 'native';") == 'native database' ]] ||
            fail "SQLite FTS$version query failed."
    done

    # Compile against the shared library in addition to using the CLI.
    cat > sqlite-check.c <<'EOF'
#include <sqlite3.h>
#include <string.h>
int main(void) {
    sqlite3 *db = NULL;
    if (strcmp(sqlite3_libversion(), "3.53.4") || sqlite3_open(":memory:", &db)) return 1;
    int result = sqlite3_exec(db, "CREATE TABLE sample(id INTEGER); INSERT INTO sample VALUES(42);",
                              NULL, NULL, NULL);
    return sqlite3_close(db) != SQLITE_OK || result != SQLITE_OK;
}
EOF
    compile_and_run sqlite-check libsqlite3.so -lsqlite3
}

verify_mpdecimal() {
    require_shared_libraries libmpdec.so libmpdec++.so
    require_removed_static libmpdec.a libmpdec++.a
    require_files /usr/include/mpdecimal.h /usr/include/decimal.hh /usr/share/doc/mpdecimal-4.0.1/COPYRIGHT.txt

    # The version function checks the installed C ABI. The C++ binding
    # then adds decimal fractions that binary floating point cannot
    # represent exactly and formats the result without rounding error.
    cat > mpdec-check.c <<'EOF'
#include <mpdecimal.h>
#include <string.h>
int main(void) { return strcmp(mpd_version(), "4.0.1") != 0; }
EOF
    compile_and_run mpdec-check libmpdec.so.4 -lmpdec
    cat > decimal-check.cc <<'EOF'
#include <decimal.hh>
int main() {
    using decimal::Decimal;
    return (Decimal("0.1") + Decimal("0.2")).to_sci() != "0.3";
}
EOF
    g++ decimal-check.cc -o decimal-check -lmpdec++ -lmpdec
    require_needed decimal-check libmpdec++.so.4
    ./decimal-check
}

verify_python() {
    local module path
    require_programs /usr/bin python3 python3.14 python3-config pip3 pydoc3 idle3
    require_shared_libraries libpython3.14.so libpython3.so
    require_removed_static libpython3.14.a
    require_files /usr/include/python3.14/Python.h /usr/share/doc/python-3.14.7/html/index.html /etc/pip.conf
    require_needed /usr/bin/python3 libpython3.14.so.1.0
    [[ $(python3 --version) == 'Python 3.14.7' && $(readlink /usr/bin/python3) == python3.14 ]] ||
        fail 'Unexpected Python interpreter.'
    [[ $(pip3 --version) == *' from /usr/lib/python3.14/site-packages/pip (python 3.14)' ]] ||
        fail 'Unexpected installed pip location.'
    grep -Fxq 'root-user-action = ignore' /etc/pip.conf &&
        grep -Fxq 'disable-pip-version-check = true' /etc/pip.conf || fail 'Unexpected system pip policy.'

    # The Chapter 7 interpreter has the same version. Check the final
    # build options and actual dynamic dependencies of its extensions.
    # -I ignores user configuration and -B avoids writing bytecode.
    for module in _ssl _hashlib _sqlite3 _decimal _ctypes pyexpat; do
        path=$(python3 -I -B -c "import $module; print($module.__file__)")
        [[ $path == /usr/lib/python3.14/lib-dynload/*.so ]] || fail "Unexpected Python extension path: $module"
        case $module in
            _ssl) require_needed "$path" libssl.so.4 ;;
            _hashlib) require_needed "$path" libcrypto.so.4 ;;
            _sqlite3) require_needed "$path" libsqlite3.so ;;
            _decimal) require_needed "$path" libmpdec.so.4 ;;
            _ctypes) require_needed "$path" libffi.so.8 ;;
            pyexpat) require_needed "$path" libexpat.so.1 ;;
        esac
    done
    python3 -I -B - <<'PY'
import _decimal
import ctypes
import sqlite3
import ssl
import sysconfig
import xml.etree.ElementTree as ET

args = sysconfig.get_config_var('CONFIG_ARGS')
assert all(flag in args for flag in ('--enable-shared', '--with-system-expat',
                                     '--enable-optimizations', '--without-static-libpython'))
# Python exposes the legacy five-field OpenSSL version tuple. OpenSSL 4
# encodes the patch in the fourth field, leaving the third field zero.
assert ssl.OPENSSL_VERSION.startswith('OpenSSL 4.0.1 ')
assert ssl.OPENSSL_VERSION_INFO[:4] == (4, 0, 0, 1)
assert sqlite3.sqlite_version == '3.53.4'
with sqlite3.connect(':memory:') as db:
    assert db.execute('SELECT 40 + 2').fetchone() == (42,)
assert _decimal.Decimal('0.1') + _decimal.Decimal('0.2') == _decimal.Decimal('0.3')
assert ET.fromstring('<phase>5</phase>').text == '5'
assert ctypes.CDLL(None).getpid() > 0
PY
}

# Validate distribution metadata and the import location independently.
# Python's isolated mode ignores the current directory and user packages,
# so these checks exercise only the system installation.
verify_python_distribution() {
    local distribution=$1 version=$2 module=$3
    require_files "/usr/lib/python3.14/site-packages/$distribution-$version.dist-info/METADATA" \
        "/usr/lib/python3.14/site-packages/$distribution-$version.dist-info/RECORD"
    python3 -I - "$distribution" "$version" "$module" <<'PY'
from base64 import urlsafe_b64encode
from hashlib import sha256
from importlib import import_module, metadata
from pathlib import Path
import sys

name, expected, module = sys.argv[1:]
site = Path("/usr/lib/python3.14/site-packages")
dist = metadata.distribution(name)
if dist.version != expected or Path(dist.locate_file("")).resolve() != site:
    sys.exit(f"Unexpected installed distribution: {name} {dist.version}")
# Meson ships an empty initializer. Check the exact bytes against the
# installed wheel's RECORD instead of assuming every module has content.
initializer = Path(module) / "__init__.py"
entry = next((file for file in dist.files if file == initializer), None)
if entry is None or entry.hash is None or entry.hash.mode != "sha256":
    sys.exit(f"Missing initializer record: {module}")
contents = (site / initializer).read_bytes()
digest = urlsafe_b64encode(sha256(contents).digest()).decode().rstrip("=")
if entry.size != len(contents) or entry.hash.value != digest:
    sys.exit(f"Initializer does not match RECORD: {module}")
if Path(import_module(module).__file__).resolve() != site / initializer:
    sys.exit(f"Unexpected module location: {module}")
PY
}

verify_flit_core() {
    require_programs /usr/bin python3 pip3
    verify_python_distribution flit_core 4.0.2 flit_core

    # Exercise the installed PEP 517 backend on a single local module.
    # The resulting wheel stays in the probe directory and is never
    # installed. Check both its payload and its distribution metadata.
    cat > pyproject.toml <<'EOF'
[build-system]
requires = ["flit_core"]
build-backend = "flit_core.buildapi"

[project]
name = "wisteria_probe"
version = "1.0"
description = "Local Flit backend probe"
EOF
    printf '%s\n' 'answer = 42' > wisteria_probe.py
    mkdir dist
    python3 -I - <<'PY'
from flit_core import buildapi
from pathlib import Path
from zipfile import ZipFile

name = buildapi.build_wheel("dist")
with ZipFile(Path("dist") / name) as wheel:
    if wheel.read("wisteria_probe.py") != b"answer = 42\n":
        raise SystemExit("Flit generated an unexpected module")
    if "wisteria_probe-1.0.dist-info/RECORD" not in wheel.namelist():
        raise SystemExit("Flit omitted the wheel record")
PY
}

verify_packaging() {
    verify_python_distribution packaging 26.3 packaging

    # PEP 440 orders a release candidate before its final release. Check
    # requirement parsing and whether the pure Python wheel tag is usable.
    python3 -I - <<'PY'
from packaging.requirements import Requirement
from packaging.tags import Tag, sys_tags
from packaging.version import Version

req = Requirement("wheel>=0.48,<1")
if not Version("1.0rc1") < Version("1.0") or not req.specifier.contains("0.48.0"):
    raise SystemExit("Packaging version or requirement parsing failed")
if Tag("py3", "none", "any") not in sys_tags():
    raise SystemExit("Packaging did not recognize the native Python wheel tag")
PY
}

verify_wheel() {
    require_programs /usr/bin wheel
    verify_python_distribution wheel 0.48.0 wheel
    [[ $(wheel version) == 'wheel 0.48.0' ]] || fail 'Unexpected Wheel command version.'

    # Use the library to write a small archive and its RECORD, then read
    # it with the installed command-line entry point.
    python3 -I - <<'PY'
from wheel.wheelfile import WheelFile

with WheelFile("probe-1.0-py3-none-any.whl", "w") as archive:
    archive.writestr("probe.py", "answer = 42\n")
    archive.writestr("probe-1.0.dist-info/METADATA", "Metadata-Version: 2.1\nName: probe\nVersion: 1.0\n")
    archive.writestr("probe-1.0.dist-info/WHEEL", "Wheel-Version: 1.0\nRoot-Is-Purelib: true\nTag: py3-none-any\n")
PY
    wheel unpack probe-1.0-py3-none-any.whl
    grep -Fxq 'answer = 42' probe-1.0/probe.py || fail 'Wheel unpack changed the module.'
    require_files probe-1.0/probe-1.0.dist-info/RECORD
}

verify_setuptools() {
    verify_python_distribution setuptools 84.0.0 setuptools
    # The pinned archive ships the compatibility shim and build_meta.
    # Its package list omits the historical pkg_resources module.
    require_files /usr/lib/python3.14/site-packages/_distutils_hack/__init__.py \
        /usr/lib/python3.14/site-packages/setuptools/build_meta.py
    python3 -I - <<'PY'
from setuptools import Distribution, build_meta
from pathlib import Path
import distutils

if not callable(build_meta.build_wheel) or Distribution({"name": "probe"}).get_name() != "probe":
    raise SystemExit("Setuptools build backend is unavailable")
if Path(distutils.__file__).resolve().parent.name != "_distutils":
    raise SystemExit("Setuptools distutils compatibility shim is unavailable")
PY
}

verify_meson() {
    require_programs /usr/bin meson ninja
    verify_python_distribution meson 1.12.0 mesonbuild
    require_files /usr/share/man/man1/meson.1 /usr/share/bash-completion/completions/meson \
        /usr/share/zsh/site-functions/_meson
    [[ $(meson --version) == 1.12.0 ]] || fail 'Unexpected Meson command version.'

    # Generate a native Ninja build, compile its C program and execute
    # the registered test. Keep caches and logs inside disposable staging
    # and prohibit downloading any subproject sources.
    cat > meson.build <<'EOF'
project('wisteria-probe', 'c')
probe = executable('probe', 'probe.c')
test('native-probe', probe)
EOF
    cat > probe.c <<'EOF'
int main(void) { return 0; }
EOF
    export XDG_CACHE_HOME=$PWD/cache MESON_TESTTHREADS="${MAKEFLAGS#-j}"
    meson setup --wrap-mode=nodownload build
    meson compile -C build -j "${MAKEFLAGS#-j}"
    meson test -C build --no-rebuild
    require_files build/build.ninja build/meson-logs/testlog.json
    python3 -I - <<'PY'
import json
from pathlib import Path

reports = [json.loads(line) for line in Path("build/meson-logs/testlog.json").read_text().splitlines()]
if len(reports) != 1 or reports[0]["result"] != "OK" or reports[0]["is_fail"]:
    raise SystemExit("Meson native test did not pass")
PY
}

for step in "${phase5_steps[@]}"; do
    mkdir -- "$probe_dir/$step"
    cd -- "$probe_dir/$step"
    case $step in
        08-49-openssl) verify_openssl ;;
        08-50-libelf) verify_libelf ;;
        08-51-libffi) verify_libffi ;;
        08-52-sqlite) verify_sqlite ;;
        08-53-mpdecimal) verify_mpdecimal ;;
        08-54-python) verify_python ;;
        08-55-flit-core) verify_flit_core ;;
        08-56-packaging) verify_packaging ;;
        08-57-wheel) verify_wheel ;;
        08-58-setuptools) verify_setuptools ;;
        08-59-meson) verify_meson ;;
    esac
    printf 'Native package verification passed: %s\n' "$step"
done

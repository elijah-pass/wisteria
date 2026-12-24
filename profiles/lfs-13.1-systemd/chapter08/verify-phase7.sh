#!/bin/bash
# Native acceptance checks for LFS 13.1-systemd sections 8.75–8.82.
# Run against the installed services, utilities and libraries in a fresh chroot.
set -euo pipefail

fail() {
    printf 'Chapter 8 Phase 7 verification: %s\n' "$*" >&2
    exit 1
}

[[ $EUID == 0 && $0 == /.wisteria-step/verify-phase7.sh && $PWD == / ]] ||
    fail 'Expected the managed native verification environment.'

# The final cleanup removes tester. Only the host's explicit, complete
# post-cleanup verification can select the account checks for that state.
# The earlier verifier processes inherit this flag through the environment.
if [[ ${1:-} == --after-cleanup ]]; then
    shift
    [[ $# == 80 ]] || fail 'Expected all 80 packages after cleanup.'
    export WISTERIA_AFTER_CLEANUP=1
fi

# The earlier verifier chain still owns the common environment, the final
# C/C++ toolchain and all previously installed packages. Accept either a
# single requested package or an entire ordered completion prefix.
earlier_steps=()
phase7_steps=()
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
        08-55-flit-core|08-56-packaging|08-57-wheel|08-58-setuptools|08-59-meson|\
        08-60-kmod|08-61-coreutils|08-62-diffutils|08-63-findutils|08-64-groff|08-65-grub|08-66-gzip|\
        08-67-iproute2|08-68-kbd|08-69-libpipeline|08-70-make|08-71-patch|08-72-tar|08-73-texinfo|08-74-vim)
            earlier_steps+=("$step") ;;
        08-75-markupsafe|08-76-jinja2|08-77-systemd|08-78-dbus|08-79-man-db|\
        08-80-procps-ng|08-81-util-linux|08-82-e2fsprogs)
            phase7_steps+=("$step") ;;
        *) fail "Unknown Chapter 8 package step: $step" ;;
    esac
    # Force decimal arithmetic for section numbers such as 08 and 09.
    section=$((10#${step:3:2}))
    (( section > previous_section )) || fail 'Expected unique package steps in book order.'
    previous_section=$section
done
/bin/bash --noprofile --norc /.wisteria-step/verify-phase6.sh "${earlier_steps[@]}"
if (( ${#phase7_steps[@]} == 0 )); then exit 0; fi

# Keep generated code, databases and wheels in a private staging
# directory. Separate subdirectories let each package probe run in a
# clean working directory. The EXIT trap removes them even after failure.
probe_dir=$(mktemp -d /.wisteria-step/phase7-check.XXXXXXXX)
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

# Verify the library metadata and the actual ELF dependencies of a
# small native probe. pkg-config supplies the installed include paths
# and linker flags. Its output is split into individual compiler options.
check_library() {
    local package=$1 version=$2 soname=$3 flags dependencies
    local -a options
    [[ $(pkg-config --modversion "$package") == "$version" ]] ||
        fail "Unexpected $package version."
    flags=$(pkg-config --cflags --libs "$package")
    read -r -a options <<< "$flags"
    gcc probe.c -o probe "${options[@]}"
    dependencies=$(readelf -W -d probe)
    [[ $dependencies == *"Shared library: [$soname]"* ]] || fail "Missing dependency on $soname"
    ./probe
}

# Use isolated Python so a source tree or a user site cannot satisfy
# the imports. Compare the installed module and wheel metadata together.
check_distribution() {
    python3 -I - "$@" <<'PY'
from importlib import import_module, metadata
from pathlib import Path
import sys

name, version, tag = sys.argv[1:]
site = Path("/usr/lib/python3.14/site-packages")
dist = metadata.distribution(name)
module = import_module(name)
if dist.version != version or Path(dist.locate_file("")).resolve() != site:
    sys.exit(f"Unexpected distribution: {name} {dist.version}")
if Path(module.__file__).resolve() != site / name / "__init__.py":
    sys.exit(f"Unexpected import path: {name}")
if f"Tag: {tag}" not in dist.read_text("WHEEL").splitlines():
    sys.exit(f"Unexpected installed wheel tag: {name}")
PY
}

verify_markupsafe() {
    check_distribution markupsafe 3.0.3 cp314-cp314-linux_x86_64
    # The package supports a slower pure-Python fallback. Check the
    # extension itself and ensure the public function actually uses it.
    python3 -I - <<'PY'
from importlib.machinery import ExtensionFileLoader
from markupsafe import Markup, _speedups, escape

if not isinstance(_speedups.__loader__, ExtensionFileLoader):
    raise SystemExit("MarkupSafe native extension is unavailable")
if escape.__globals__["_escape_inner"] is not _speedups._escape_inner:
    raise SystemExit("MarkupSafe selected its Python fallback")
value = escape("<b>&")
if not isinstance(value, Markup) or value != "&lt;b&gt;&amp;" or escape(value) != value:
    raise SystemExit("MarkupSafe escaping failed")
PY
}

verify_jinja2() {
    check_distribution jinja2 3.1.6 py3-none-any
    # Render both ordinary and already-escaped text. This checks the
    # Jinja2 compiler and its dependency on MarkupSafe in one operation.
    python3 -I - <<'PY'
from jinja2 import Environment
from markupsafe import Markup

template = Environment(autoescape=True).from_string("{{ user }} {{ label }}")
if template.render(user="<test>", label=Markup("<b>")) != "&lt;test&gt; <b>":
    raise SystemExit("Jinja2 template rendering failed")
PY
}

verify_systemd() {
    require_programs /usr/bin systemctl systemd-machine-id-setup journalctl udevadm
    require_programs /usr/sbin init
    require_files /usr/lib/systemd/systemd /usr/lib/systemd/system/systemd-journald.service \
        /usr/lib/udev/rules.d/50-udev-default.rules /usr/share/doc/systemd-261.2/README \
        /usr/share/man/man1/systemctl.1 /usr/share/man/man1/systemd.1 /usr/share/man/man8/udevadm.8
    [[ /usr/sbin/init -ef /usr/lib/systemd/systemd ]] || fail 'Unexpected init link.'
    local version rules=/usr/lib/udev/rules.d/50-udev-default.rules
    version=$(systemctl --version)
    [[ $version == 'systemd 261 (261.2)'* && $(udevadm --version) == 261 ]] ||
        fail 'Unexpected systemd or udev version.'
    grep -Fq 'KERNEL=="renderD*", GROUP="video"' "$rules" || fail 'Missing video group rule.'
    grep -Fq 'KERNEL=="kvm", GROUP="kvm", MODE="0660"' "$rules" || fail 'Incorrect KVM rule.'
    if grep -Eq 'GROUP="(render|sgx)"' "$rules"; then fail 'Unexpected udev group.'; fi

    # Check the private machine ID without printing it. Query presets
    # offline against the target tree, without starting a service manager.
    [[ -f /etc/machine-id && ! -L /etc/machine-id && $(stat -c '%s:%u:%g' /etc/machine-id) == 33:0:0 ]] ||
        fail 'Missing or invalid machine ID file.'
    grep -Eq '^[0-9a-f]{32}$' /etc/machine-id || fail 'Invalid machine ID format.'
    [[ /etc/systemd/system/getty.target.wants/getty@tty1.service -ef /usr/lib/systemd/system/getty@.service ]] ||
        fail 'Missing console preset.'
    [[ $(systemctl --root=/ is-enabled systemd-networkd.service) == enabled ]] ||
        fail 'Missing networkd preset.'
    cat > probe.c <<'EOF'
#include <systemd/sd-id128.h>
int main(void) {
    sd_id128_t id;
    return sd_id128_get_machine(&id) < 0 || sd_id128_is_null(id);
}
EOF
    check_library libsystemd 261 libsystemd.so.0
    cat > probe.c <<'EOF'
#include <libudev.h>
int main(void) {
    struct udev *udev = udev_new();
    if (!udev) return 1;
    udev_unref(udev);
    return 0;
}
EOF
    check_library libudev 261 libudev.so.1
}

verify_dbus() {
    require_programs /usr/bin dbus-daemon dbus-send dbus-uuidgen dbus-run-session
    require_files /usr/lib/libdbus-1.so.3.38.3 /usr/share/dbus-1/{session,system}.conf \
        /usr/lib/systemd/system/dbus.{socket,service} /usr/include/dbus-1.0/dbus/dbus.h
    [[ -L /var/lib/dbus/machine-id && $(readlink /var/lib/dbus/machine-id) == /etc/machine-id ]] ||
        fail 'D-Bus does not share the systemd machine ID.'
    [[ $(dbus-uuidgen --get) == "$(cat /etc/machine-id)" ]] || fail 'D-Bus machine ID mismatch.'
    [[ /usr/lib/systemd/system/sockets.target.wants/dbus.socket -ef /usr/lib/systemd/system/dbus.socket ]] ||
        fail 'Missing D-Bus socket activation link.'

    # Exercise the message API locally without connecting to a bus.
    cat > probe.c <<'EOF'
#include <dbus/dbus.h>
int main(void) {
    DBusMessage *message = dbus_message_new_method_call(
        "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames");
    if (!message) return 1;
    int ok = dbus_message_is_method_call(message, "org.freedesktop.DBus", "ListNames");
    dbus_message_unref(message);
    return !ok;
}
EOF
    check_library dbus-1 1.16.2 libdbus-1.so.3
}

verify_man_db() {
    require_programs /usr/bin man manpath mandb apropos whatis lexgrog
    require_programs /usr/sbin accessdb
    require_files /usr/lib/systemd/system/man-db.{timer,service} /etc/man_db.conf /usr/lib/man-db/libman-2.13.1.so /usr/lib/man-db/libmandb-2.13.1.so
    [[ ! -u /usr/bin/man && ! -u /usr/bin/mandb ]] || fail 'Unexpected setuid manual tool.'
    [[ /usr/bin/apropos -ef /usr/bin/whatis && $(man --version) == 'man 2.13.1'* ]] ||
        fail 'Unexpected Man-DB version or alias.'
    # Render a local manual installed in the preceding systemd step.
    # A local file bypasses the shared index and needs no cache rebuild.
    MANPAGER=cat man --local-file /usr/share/man/man1/systemctl.1 > manual
    grep -Fq 'systemctl' manual || fail 'Man-DB did not render the systemctl manual.'
}

verify_procps_ng() {
    require_programs /usr/bin ps free pgrep top watch vmstat
    require_programs /usr/sbin sysctl
    require_files /usr/lib/libproc2.so.1.0.2 /usr/include/libproc2/pids.h /usr/share/doc/procps-ng-4.0.7/FAQ
    [[ $(ps --version) == *'procps-ng 4.0.7'* ]] || fail 'Unexpected Procps-ng version.'
    # Inspect this verifier's own process inside its private PID namespace.
    [[ $(ps -p "$$" -o pid= | tr -d ' ') == "$$" ]] || fail 'ps did not find the verifier process.'
    cat > probe.c <<'EOF'
#include <libproc2/pids.h>
int main(void) {
    struct pids_info *info = 0;
    enum pids_item items[] = {PIDS_ID_PID};
    if (procps_pids_new(&info, items, 1) < 0 || !info) return 1;
    return procps_pids_unref(&info) < 0;
}
EOF
    check_library libproc2 4.0.7 libproc2.so.1
}

verify_util_linux() {
    require_programs /usr/bin mount findmnt lsfd uuidgen
    require_programs /usr/sbin blkid fsck uuidd
    require_files /usr/share/doc/util-linux-2.42.2/getopt-example.bash \
        /usr/lib/libuuid.so.1 /usr/lib/libblkid.so.1 /usr/lib/libmount.so.1
    # Bash's built-in kill shadows the installed utility on PATH.
    [[ -x /usr/bin/kill && $(mount --version) == 'mount from util-linux 2.42.2'* && $(/usr/bin/kill --version) == *'util-linux 2.42.2'* ]] ||
        fail 'Unexpected Util-linux command versions.'
    # Verify the replacement libraries without asking the utilities to
    # mount or scan block devices. Shadow still supplies su and login.
    [[ $(pkg-config --modversion uuid) == 2.42.2 && $(pkg-config --modversion blkid) == 2.42.2 ]] ||
        fail 'Unexpected UUID or block identification library version.'
    [[ $(findmnt -rn -o FSTYPE --mountpoint /proc) == proc ]] || fail 'findmnt missed the private proc mount.'
    cat > probe.c <<'EOF'
#include <libmount/libmount.h>
int main(void) {
    struct libmnt_context *ctx = mnt_new_context();
    if (!ctx) return 1;
    mnt_free_context(ctx);
    return 0;
}
EOF
    check_library mount 2.42.2 libmount.so.1
}

verify_e2fsprogs() {
    require_programs /usr/sbin mke2fs e2fsck tune2fs dumpe2fs fsck
    require_files /etc/mke2fs.conf /usr/include/ext2fs/ext2fs.h /usr/share/info/{libext2fs,com_err}.info
    grep -Fq 'metadata_csum_seed' /etc/mke2fs.conf || fail 'Missing default ext4 feature.'
    grep -Fq '(libext2fs)' /usr/share/info/dir && grep -Fq '(com_err)' /usr/share/info/dir ||
        fail 'Missing E2fsprogs Info entries.'
    local library type
    for library in com_err e2p ext2fs ss; do
        require_files "/usr/lib/lib$library.so"
        [[ ! -e /usr/lib/lib$library.a && ! -L /usr/lib/lib$library.a ]] ||
            fail "Unexpected static library: $library"
    done
    for type in ext2 ext3 ext4; do
        [[ /usr/sbin/mkfs.$type -ef /usr/sbin/mke2fs && /usr/sbin/fsck.$type -ef /usr/sbin/e2fsck ]] ||
            fail "Incorrect filesystem tool aliases: $type"
    done

    # Exercise the new tools on a disposable regular file inside the
    # private probe directory. Never use a block device or mount the
    # image. The -n flag keeps the consistency check read-only.
    [[ $PWD == "$probe_dir/08-82-e2fsprogs" && $(pwd -P) == "$PWD" &&
        ! -e image && ! -L image ]] || fail 'Unexpected filesystem probe path.'
    truncate -s 32M image
    [[ -f image && ! -L image && $(stat -c '%h' image) == 1 ]] || fail 'Expected a private regular image.'
    mke2fs -q -F -t ext4 -L wisteria-probe image
    e2fsck -fn image
    [[ $(blkid -p -s TYPE -o value image) == ext4 && $(blkid -p -s LABEL -o value image) == wisteria-probe ]] ||
        fail 'Util-linux could not identify the new ext4 image.'

    # Open that same image through the installed read-only library API.
    cat > probe.c <<'EOF'
#include <ext2fs/ext2fs.h>
int main(void) {
    ext2_filsys fs;
    if (ext2fs_open("image", EXT2_FLAG_64BITS, 0, 0, unix_io_manager, &fs)) return 1;
    int valid = ext2fs_blocks_count(fs->super) > 0;
    return ext2fs_close(fs) != 0 || !valid;
}
EOF
    check_library ext2fs 1.47.4 libext2fs.so.2
}

for step in "${phase7_steps[@]}"; do
    mkdir -- "$probe_dir/$step"
    cd -- "$probe_dir/$step"
    case $step in
        08-75-markupsafe) verify_markupsafe ;;
        08-76-jinja2) verify_jinja2 ;;
        08-77-systemd) verify_systemd ;;
        08-78-dbus) verify_dbus ;;
        08-79-man-db) verify_man_db ;;
        08-80-procps-ng) verify_procps_ng ;;
        08-81-util-linux) verify_util_linux ;;
        08-82-e2fsprogs) verify_e2fsprogs ;;
    esac
    printf 'Native package verification passed: %s\n' "$step"
done

# Check the cleanup boundary last, including any effects the package
# probes themselves might have had on temporary paths.
if [[ ${WISTERIA_AFTER_CLEANUP:-} == 1 ]]; then
    cd /
    /bin/bash --noprofile --norc /.wisteria-step/verify-cleanup.sh
fi

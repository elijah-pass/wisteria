#!/bin/bash
# Wisteria's acceptance checks for LFS sections 7.2–7.6. Everything here
# runs inside the prepared chroot with the Chapter 6 native tools. These
# checks can be repeated before the later Chapter 7 packages are installed.
set -euo pipefail

fail() {
    printf 'Chroot verification: %s\n' "$*" >&2
    exit 1
}

# Verify the new process's identity, root, and environment. The book's
# env -i removes all host variables, including the old LFS and cross-toolchain
# configuration. Only the native programs under /usr are on the search path.
[[ $EUID == 0 && $0 == /.wisteria-step/verify-chroot.sh &&
    $PWD == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    $(id -un) == root && $(id -g) == 0 && -f /sources/md5sums ]] ||
    fail 'Expected root and the target-only chroot environment.'
[[ ! -v LFS && ! -v LFS_TGT && ! -v CONFIG_SITE && ! -v WSL_DISTRO_NAME && ! -v WSLENV &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_LIBRARY_PATH && ! -v LD_PRELOAD &&
    ! -v CC && ! -v CXX && ! -v CFLAGS && ! -v CXXFLAGS && ! -v CPPFLAGS && ! -v LDFLAGS &&
    ${TERM:-} == dumb &&
    ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ && ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" &&
    $(umask) == 0022 ]] || fail 'The build environment or permissions mask is unexpected.'
printf 'Verified clean native environment as root (UID %s), PATH=%s, MAKEFLAGS=%s, TESTSUITEFLAGS=%s\n' \
    "$EUID" "$PATH" "$MAKEFLAGS" "$TESTSUITEFLAGS"

# Util-linux is still planned for section 7.14, so findmnt is unavailable
# inside the target. The kernel's mountinfo records list the mounts visible
# to this process, with the mount point in field five and the filesystem
# type after the hyphen separating the two parts of each record.
mount_type() {
    local path=$1 type
    type=$(/usr/bin/gawk -v path="$path" '
        $5 == path {
            for (field = 6; field <= NF; ++field) {
                if ($field == "-") {
                    type = $(field + 1)
                    ++found
                    break
                }
            }
        }
        END { if (found != 1) exit 1; print type }
    ' /proc/self/mountinfo) || fail "Expected a single mount at $path."
    printf '%s\n' "$type"
}

require_mount() {
    local path=$1 expected=$2 actual
    actual=$(mount_type "$path")
    [[ $actual == "$expected" ]] || fail "Expected $expected at $path; found $actual."
    printf 'Verified mount %s (%s)\n' "$path" "$actual"
}

[[ -r /proc/self/mountinfo ]] || fail 'The kernel mount information is unavailable.'
device_fs=$(mount_type /dev)
printf 'Verified device mount /dev (%s)\n' "$device_fs"
require_mount /dev/pts devpts
require_mount /proc proc
require_mount /sys sysfs
require_mount /run tmpfs

# The book handles both common /dev/shm layouts. A symlink must resolve to
# a directory beneath the mounted /run filesystem; otherwise /dev/shm needs
# its own tmpfs. The resulting directory must be available to all users.
if [[ -L /dev/shm ]]; then
    shared_memory=$(readlink -e -- /dev/shm) || fail 'Invalid /dev/shm link.'
    [[ $shared_memory == /run/* ]] || fail 'Expected /dev/shm to resolve under /run.'
else
    require_mount /dev/shm tmpfs
    shared_memory=/dev/shm
fi
[[ -d $shared_memory && $(stat -c '%a' -- "$shared_memory") == 1777 ]] ||
    fail 'Expected writable shared memory with a sticky bit.'
for device in /dev/null /dev/zero /dev/random /dev/urandom /dev/tty /dev/pts/ptmx; do
    [[ -c $device ]] || fail "Missing character device: $device"
done
printf '%s\n' 'Verifying device access.' > /dev/null
[[ -r /proc/self/status && -d /sys/kernel ]] || fail 'Kernel-backed filesystems are unusable.'

# Verify the directory layout and important permissions after the ownership
# transfer and section 7.5. GNU stat prints octal mode and numeric identities,
# so the checks are independent of how the accounts are displayed by ls.
require_directory() {
    local path=$1 expected=$2
    [[ -d $path && ! -L $path && $(stat -c '%a:%u:%g' -- "$path") == "$expected" ]] ||
        fail "Unexpected directory or ownership/mode: $path (expected $expected)."
}

for path in / /etc /usr /usr/{bin,lib,sbin} /var /lib64 /tools \
    /{boot,home,mnt,opt,srv} /etc/{opt,sysconfig} /lib/firmware /media/{floppy,cdrom} \
    /usr/{,local/}{include,src} /usr/lib/locale /usr/local/{bin,lib,sbin} \
    /usr/{,local/}share/{color,dict,doc,info,locale,man,misc,terminfo,zoneinfo} \
    /usr/{,local/}share/man/man{1..8} /var/{cache,local,log,mail,opt,spool} \
    /var/lib/{color,misc,locate}; do
    require_directory "$path" 755:0:0
done
require_directory /root 750:0:0
require_directory /tmp 1777:0:0
require_directory /var/tmp 1777:0:0
require_directory /sources 1777:0:0
# install -o tester in the book assigns the user while the group stays root.
require_directory /home/tester 755:101:0
[[ ! -e /usr/lib64 && ! -L /usr/lib64 ]] || fail 'Unexpected /usr/lib64.'

require_link() {
    local path=$1 expected=$2
    [[ -L $path && $(readlink -- "$path") == "$expected" &&
        $(stat -c '%u:%g' -- "$path") == 0:0 ]] || fail "Expected $path -> $expected owned by root."
}

for link in bin lib sbin; do
    require_link "/$link" "usr/$link"
done
require_link /var/run /run
require_link /var/lock /run/lock
require_link /etc/mtab /proc/self/mounts
require_link /usr/bin/sh bash
require_link /usr/bin/cc gcc
[[ -r /etc/mtab ]] || fail 'The mtab link is not readable.'
printf '%s\n' 'Verified target directory layout, modes, and symlinks.'

# Inspect the actual files and compare the account database records with
# section 7.6, including the temporary tester account. A textual diff gives
# a useful diagnostic if a record has the wrong numeric ID or other field.
require_file() {
    local path=$1 expected=$2
    [[ -f $path && ! -L $path && $(stat -c '%a:%u:%g' -- "$path") == "$expected" ]] ||
        fail "Unexpected file or ownership/mode: $path (expected $expected)."
}

for path in /etc/{hosts,passwd,group}; do
    require_file "$path" 644:0:0
done
# The hostname comes from the system at creation time. Verify the recorded
# localhost entries without requiring the hostname to remain unchanged later.
/usr/bin/gawk '
    NR == 1 { valid = ($1 == "127.0.0.1" && $2 == "localhost" && NF == 3) }
    NR == 2 { valid = valid && ($1 == "::1" && $2 == "localhost" && NF == 2) }
    END { exit !(valid && NR == 2) }
' /etc/hosts || fail 'Unexpected localhost records.'

diff -u /etc/passwd - << 'EOF' || fail 'The passwd records differ from section 7.6.'
root:x:0:0:root:/root:/bin/bash
bin:x:1:1:bin:/dev/null:/usr/bin/false
daemon:x:6:6:Daemon User:/dev/null:/usr/bin/false
messagebus:x:18:18:D-Bus Message Daemon User:/run/dbus:/usr/bin/false
systemd-journal-gateway:x:73:73:systemd Journal Gateway:/:/usr/bin/false
systemd-journal-remote:x:74:74:systemd Journal Remote:/:/usr/bin/false
systemd-journal-upload:x:75:75:systemd Journal Upload:/:/usr/bin/false
systemd-network:x:76:76:systemd Network Management:/:/usr/bin/false
systemd-resolve:x:77:77:systemd Resolver:/:/usr/bin/false
systemd-timesync:x:78:78:systemd Time Synchronization:/:/usr/bin/false
systemd-coredump:x:79:79:systemd Core Dumper:/:/usr/bin/false
uuidd:x:80:80:UUID Generation Daemon User:/dev/null:/usr/bin/false
systemd-oom:x:81:81:systemd Out Of Memory Daemon:/:/usr/bin/false
nobody:x:65534:65534:Unprivileged User:/dev/null:/usr/bin/false
tester:x:101:101::/home/tester:/bin/bash
EOF

diff -u /etc/group - << 'EOF' || fail 'The group records differ from section 7.6.'
root:x:0:
bin:x:1:daemon
sys:x:2:
kmem:x:3:
tape:x:4:
tty:x:5:
daemon:x:6:
floppy:x:7:
disk:x:8:
lp:x:9:
dialout:x:10:
audio:x:11:
video:x:12:
utmp:x:13:
clock:x:14:
cdrom:x:15:
adm:x:16:
messagebus:x:18:
systemd-journal:x:23:
input:x:24:
mail:x:34:
kvm:x:61:
systemd-journal-gateway:x:73:
systemd-journal-remote:x:74:
systemd-journal-upload:x:75:
systemd-network:x:76:
systemd-resolve:x:77:
systemd-timesync:x:78:
systemd-coredump:x:79:
uuidd:x:80:
systemd-oom:x:81:
wheel:x:97:
users:x:999:
nogroup:x:65534:
tester:x:101:
EOF

[[ $(id -u tester) == 101 && $(id -g tester) == 101 ]] ||
    fail 'The tester account does not resolve correctly.'
require_file /var/log/btmp 600:0:0
require_file /var/log/lastlog 664:0:13
require_file /var/log/faillog 644:0:0
require_file /var/log/wtmp 644:0:0
printf '%s\n' 'Verified accounts, groups, and login logs.'

# GCC pass 2 installed compilers intended to run inside the new root. Check
# their versions and target tuple before starting our first native build.
for compiler in gcc g++; do
    [[ $(command -v "$compiler") == /usr/bin/"$compiler" &&
        $("$compiler" -dumpfullversion) == 16.2.0 &&
        $("$compiler" -dumpmachine) == x86_64-lfs-linux-gnu ]] ||
        fail "Unexpected native compiler: $compiler"
    "$compiler" --version
done
# The driver programs invoke separate compiler executables. Resolve the paths
# to ensure they are the native pass 2 programs rather than files in /tools.
native_helpers=/usr/libexec/gcc/x86_64-lfs-linux-gnu/16.2.0
[[ $(readlink -e -- "$(gcc -print-prog-name=cc1)") == "$native_helpers/cc1" &&
    $(readlink -e -- "$(g++ -print-prog-name=cc1plus)") == "$native_helpers/cc1plus" ]] ||
    fail 'The compiler drivers do not select the native helper executables.'
[[ -f /lib64/ld-linux-x86-64.so.2 && /lib64/ld-linux-x86-64.so.2 -ef /usr/lib/ld-linux-x86-64.so.2 ]] ||
    fail 'Missing or incorrect dynamic loader.'

# Use the orchestrator's private staging area so an interrupted probe can be
# removed with the rest of the staged scripts. mktemp creates a uniquely named
# directory. The EXIT trap removes only the four files generated below and
# then removes their now-empty parent directory, even after a failed command.
probe_dir=$(mktemp -d /.wisteria-step/native-check.XXXXXXXX)
readonly probe_dir
cleanup_probe() {
    rm -f -- "$probe_dir"/{hello.c,hello.cpp,hello-c,hello-cxx}
    rmdir -- "$probe_dir"
}
trap cleanup_probe EXIT

cat > "$probe_dir/hello.c" << 'EOF'
#include <stdio.h>

int main(void) {
    puts("Wisteria native C compiler works.");
    return 0;
}
EOF

cat > "$probe_dir/hello.cpp" << 'EOF'
#include <iostream>
#include <string>

int main() {
    const std::string message = "Wisteria native C++ compiler works.";
    std::cout << message << '\n';
}
EOF

# Compile and link against the target's headers and libraries. readelf checks
# the architecture, interpreter and dynamic dependencies of the new programs.
# Finally, execute them using the chroot's own dynamic loader and runtimes.
/usr/bin/gcc "$probe_dir/hello.c" -o "$probe_dir/hello-c"
/usr/bin/g++ "$probe_dir/hello.cpp" -o "$probe_dir/hello-cxx"
for program in "$probe_dir/hello-c" "$probe_dir/hello-cxx"; do
    elf=$(LC_ALL=C /usr/bin/readelf -W -h -l -d -- "$program")
    [[ $elf =~ Class:[[:space:]]+ELF64 &&
        $elf =~ Machine:[[:space:]]+Advanced\ Micro\ Devices\ X86-64 &&
        $elf == *'[Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]'* &&
        $elf == *'Shared library: [libc.so.6]'* ]] || fail "Unexpected ELF metadata: $program"
    if [[ $program == "$probe_dir/hello-cxx" ]]; then
        [[ $elf == *'Shared library: [libstdc++.so.6]'* ]] || fail 'The C++ runtime dependency is missing.'
    fi
    printf 'Verified native ELF and dynamic loader: %s\n' "${program##*/}"
done

c_result=$("$probe_dir/hello-c")
cxx_result=$("$probe_dir/hello-cxx")
[[ $c_result == 'Wisteria native C compiler works.' ]] || fail 'Native C execution failed.'
[[ $cxx_result == 'Wisteria native C++ compiler works.' ]] || fail 'Native C++ execution failed.'
printf '%s\n' "$c_result" "$cxx_result"
printf '%s\n' 'Chroot filesystem, environment, and native toolchain checks passed.'

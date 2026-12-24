#!/bin/bash
# Run one trusted operation inside the selected LFS target.
# This host-side launcher owns the temporary mounts and their lifetime.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 022

fail() {
    printf 'Chroot launcher: %s\n' "$*" >&2
    exit 1
}

# unshare reenters this script in the new namespaces. The worker flag is
# internal; the outer runner supplies the build name, selected job count,
# its open workspace lock descriptor, and a staged script within the target.
worker=false
if [[ ${1:-} == --namespace-worker ]]; then
    worker=true
    shift
fi
[[ $# -ge 4 ]] || fail 'Usage: run-in-chroot.sh BUILD_NAME JOBS LOCK_FD TARGET_SCRIPT [ARG...]'
build_name=$1
jobs=$2
workspace_lock=$3
target_script=$4
shift 4
[[ $build_name =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$ ]] || fail 'Invalid build name.'
[[ $jobs =~ ^(0|[1-9][0-9]{0,9})$ && $jobs -le 2147483647 ]] || fail 'Invalid job count.'
[[ $target_script =~ ^/\.wisteria-step/[A-Za-z0-9][A-Za-z0-9._+-]*\.sh$ ]] ||
    fail 'Expected a staged script within /.wisteria-step.'
# Only the Chapter 9 checks, Chapter 11 verifier and acceptance probe can request a
# disposable view. The locked runner supplies the expected script digest.
read_only=false
if [[ ${1:-} == --read-only ]]; then
    [[ ${2:-} =~ ^[0-9a-f]{64}$ ]] || fail 'Expected the verifier SHA-256.'
    case $target_script in
        /.wisteria-step/verify-shell.sh|/.wisteria-step/verify-chapter9.sh)
            [[ $# == 2 ]] || fail 'Unexpected Chapter 9 verification arguments.'
            verifier_chapter=chapter09 ;;
        /.wisteria-step/probe.sh)
            [[ $# == 2 ]] || fail 'Unexpected acceptance probe arguments.'
            verifier_chapter=acceptance ;;
        /.wisteria-step/release.sh)
            [[ $# == 4 && $3 == --verify && $4 =~ ^[a-z][a-z0-9-]{0,31}$ ]] ||
                fail 'Expected a Chapter 11 verification and codename.'
            verifier_chapter=chapter11 ;;
        *) fail 'Unexpected read-only verifier.' ;;
    esac
    read_only=true
fi
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
    fail 'Run as root in the managed WisteriaBuild WSL instance.'

workspace=/var/lib/wisteria
build_dir=$workspace/builds/$build_name
lfs_root=$build_dir/rootfs

# The calling runner holds the same exclusive flock used for Section 2.
# Check the inherited file descriptor against the real workspace directory.
# /proc/self refers to readlink itself here, which inherits the descriptor;
# this also works after entering a private PID namespace.
[[ $workspace_lock =~ ^[1-9][0-9]*$ && $workspace_lock -ge 3 &&
    $(readlink -e -- "/proc/self/fd/$workspace_lock") == "$workspace" ]] ||
    fail 'Invalid inherited workspace lock descriptor.'
flock -xn "$workspace_lock" || fail 'Could not acquire the inherited workspace lock.'

require_directory() {
    local path=$1 mode=$2
    # Reject links in any path component. stat checks numeric ownership and
    # permissions of the real directory without relying on user names.
    [[ -d $path && ! -L $path && $(realpath -e -- "$path") == "$path" &&
        $(stat -c '%a:%u:%g' -- "$path") == "$mode:0:0" ]] ||
        fail "Unexpected directory type, ownership or permissions: $path"
}

for directory in /var /var/lib "$workspace" "$workspace/builds" "$build_dir" "$lfs_root"; do
    require_directory "$directory" 755
done
[[ $(findmnt -n -o FSTYPE -T "$lfs_root") == ext4 ]] ||
    fail 'The target must be on the guest ext4 filesystem.'

# Before any mounts, confirm that the host-side target has no preexisting
# mounts. Never bind or unmount over a previously mounted build directory.
# A private namespace starts with a copy of the caller's mount table, so
# this check is repeated there before mounting anything.
mount_targets=$(findmnt -rn -o TARGET) || fail 'Could not inspect the mount table.'
while IFS= read -r mount_target; do
    case $mount_target in
        "$workspace"|"$workspace/builds"|"$build_dir"|"$build_dir/"*)
            fail "Unexpected existing mount: $mount_target" ;;
    esac
done <<< "$mount_targets"

# The normal runner stages its script before unshare. The read-only
# worker creates its own staging directory only after mounting the view.
if [[ $read_only == true ]]; then
    [[ ! -e $lfs_root/.wisteria-step && ! -L $lfs_root/.wisteria-step ]] ||
        fail 'Unexpected staging directory in the completed target.'
    require_directory "$build_dir/logs/section5" 755
else
    require_directory "$lfs_root/.wisteria-step" 700
    [[ -f $lfs_root$target_script && ! -L $lfs_root$target_script &&
        $(realpath -e -- "$lfs_root$target_script") == "$lfs_root$target_script" &&
        $(stat -c '%u:%g:%h' -- "$lfs_root$target_script") == 0:0:1 ]] ||
        fail "Unexpected staged chroot script: $target_script"
    script_permissions=$(stat -c '%a' -- "$lfs_root$target_script")
    case $script_permissions in
        600|644|700|755) ;;
        *) fail "Unsafe permissions on the staged chroot script: $target_script" ;;
    esac
fi

if [[ $jobs == 0 ]]; then
    jobs=$(nproc)
fi
[[ $jobs =~ ^[1-9][0-9]{0,9}$ && $jobs -le 2147483647 ]] || fail 'Invalid resolved job count.'

if [[ $worker == false ]]; then
    # --mount gives the worker its own mount table. Private propagation
    # prevents mount or unmount events from reaching the host. --pid and
    # --fork make the worker PID 1 in its own PID namespace; Linux ends the
    # remaining namespace processes when it exits. --kill-child also ends
    # it if unshare dies. unshare retains the workspace lock and waits for
    # the worker to exit. The worker handles signals sent to its terminal's
    # process group (the pinned util-linux does not forward individual
    # SIGINT or SIGTERM signals sent only to unshare).
    script_path=$(realpath -e -- "${BASH_SOURCE[0]}")
    # Local hostname lookups need no external network or running services.
    namespace_options=()
    if [[ $read_only == true ]]; then namespace_options=(--net --uts); fi
    exec /usr/bin/unshare --mount --propagation private --pid --fork "${namespace_options[@]}" \
        --kill-child /bin/bash --noprofile --norc "$script_path" \
        --namespace-worker "$build_name" "$jobs" "$workspace_lock" "$target_script" "$@"
fi

[[ $$ == 1 && $(findmnt -n -o PROPAGATION -T "$lfs_root") == private ]] ||
    fail 'Expected the worker to run in its own private mount and PID namespaces.'
printf 'Preparing kernel filesystems in private namespaces for %s.\n' "$build_name"

# Section 7.3 creates these four directories. First check existing paths, and
# require empty, root-owned mount points so mounting cannot hide target data.
for name in dev proc sys run; do
    path=$lfs_root/$name
    if [[ ! -e $path && ! -L $path ]]; then
        [[ $read_only == false ]] || fail "Missing mount point in completed target: $path"
        mkdir -m 0755 -- "$path"
    fi
    require_directory "$path" 755
    contents=$(find "$path" -mindepth 1 -maxdepth 1 -print -quit) ||
        fail "Could not inspect mount point: $path"
    [[ -z $contents ]] ||
        fail "Expected an empty mount point: $path"
done

# Record each mount as it is attempted. The EXIT trap also runs on partial
# setup failure. In the private mount namespace, unmount in leaf-first order
# by walking this array backwards. Preserve the operation's exit status and
# treat a failed unmount as a failure even if the operation succeeded.
mounted=()
cleanup() {
    local result=$? index path
    trap - EXIT
    trap '' INT TERM HUP

    # The worker is PID 1 in a dedicated PID namespace. Any surviving jobs
    # belong to this invocation. End them before unmounting; this particularly
    # matters if wait was interrupted while a package still had children.
    # Linux excludes the namespace's PID 1 from kill(-1) and processes beyond
    # the namespace are invisible to it.
    kill -KILL -- -1 2>/dev/null || :
    wait || :
    for ((index=${#mounted[@]} - 1; index >= 0; index--)); do
        path=${mounted[index]}
        if mountpoint -q -- "$path"; then
            if ! umount -v -- "$path"; then
                printf 'Chroot launcher: Could not unmount %s\n' "$path" >&2
                if (( result == 0 )); then
                    result=1
                fi
            fi
        fi
    done
    # Exiting PID 1 reaps any remaining namespace descendants. Its mounts
    # disappear with the namespace, including ones that could not be unmounted.
    exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

mount_and_check() {
    local path=$1 expected_type=$2
    shift 2
    mounted+=("$path")
    mount "$@"
    [[ $(findmnt -rn -o FSTYPE --mountpoint "$path") == "$expected_type" ]] ||
        fail "Expected $expected_type mounted at $path"
}

# A private tmpfs temporarily covers the log directory only in this worker.
# The parent still sees the real logs and receives our output through a pipe.
# OverlayFS reads the target through a read-only bind mount. Staging files,
# the verifier's temporary home and any copy-on-write data live in memory.
if [[ $read_only == true ]]; then
    scratch=$build_dir/logs/section5
    mount_and_check "$scratch" tmpfs -vt tmpfs -o mode=0700,nosuid,nodev,size=64M tmpfs "$scratch"
    # OverlayFS takes the merged root's mode from the upper directory.
    # Match the validated target root while keeping the parent private.
    mkdir -m 0700 -- "$scratch"/{lower,work,view}
    mkdir -m 0755 -- "$scratch/upper"
    mount_and_check "$scratch/lower" ext4 -v --bind "$lfs_root" "$scratch/lower"
    mount -o remount,bind,ro "$scratch/lower"
    [[ ,$(findmnt -rn -o OPTIONS --mountpoint "$scratch/lower"), == *,ro,* ]] ||
        fail 'The target lower layer is not read-only.'
    mount_and_check "$scratch/view" overlay -vt overlay \
        -o "lowerdir=$scratch/lower,upperdir=$scratch/upper,workdir=$scratch/work" overlay "$scratch/view"
    lfs_root=$scratch/view
    require_directory "$lfs_root" 755
    mkdir -m 0700 -- "$lfs_root/.wisteria-step"
    verifier=$(
        cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../profiles/lfs-13.1-systemd/$verifier_chapter"
        printf '%s/%s\n' "$PWD" "${target_script##*/}"
    )
    [[ -f $verifier && ! -L $verifier ]] || fail "Invalid verifier: $verifier"
    install -o root -g root -m 0600 -- "$verifier" "$lfs_root$target_script"
    digest=$(sha256sum < "$lfs_root$target_script")
    [[ ${digest%% *} == "$2" ]] || fail "Changed verifier: $target_script"
    shift 2
fi

# These suites can inspect host devices or try to attach loop devices.
# Limit the private /dev to character devices and terminals so upstream
# tests can skip unavailable hardware without opening the WSL disk. Use
# the normal LFS mounts for verification and unrelated build steps.
# The shell configuration needs only character devices and a terminal.
# Give its login probes a private /dev as well as a clean environment.
private_devices=false
shell_options=(--login)
case $target_script in
    /.wisteria-step/verify-chapter9.sh|/.wisteria-step/probe.sh)
        [[ $read_only == true ]] || fail 'Verification requires a read-only target.'
        private_devices=true
        shell_options=(--noprofile --norc) ;;
    /.wisteria-step/locale.sh|/.wisteria-step/inputrc.sh|/.wisteria-step/etcshells.sh|/.wisteria-step/verify-shell.sh|/.wisteria-step/release.sh)
        private_devices=true
        shell_options=(--noprofile --norc) ;;
esac
if [[ $target_script == /.wisteria-step/run-system-build-step.sh ]]; then
    case ${1:-} in
        08-61-coreutils|08-77-systemd|08-81-util-linux|08-82-e2fsprogs)
            private_devices=true ;;
    esac
    # The lsfd suite compares statx mount IDs with findmnt's view of
    # /proc/self/mountinfo. A chroot directory alone has no visible root
    # mount entry. Bind the validated target to itself in this namespace
    # before mounting its children, so it is also unmounted last.
    if [[ ${1:-} == 08-81-util-linux ]]; then
        mount_and_check "$lfs_root" ext4 -v --bind "$lfs_root" "$lfs_root"
    fi
fi
if [[ $private_devices == true ]]; then
    mount_and_check "$lfs_root/dev" tmpfs -vt tmpfs -o mode=0755,nosuid tmpfs "$lfs_root/dev"
    for device in null:1:3 zero:1:5 full:1:7 random:1:8 urandom:1:9 tty:5:0; do
        IFS=: read -r name major minor <<< "$device"
        mknod -m 0666 -- "$lfs_root/dev/$name" c "$major" "$minor"
    done
    mkdir -m 0755 -- "$lfs_root/dev/pts" "$lfs_root/dev/shm"
    ln -s pts/ptmx "$lfs_root/dev/ptmx"
    ln -s /proc/self/fd "$lfs_root/dev/fd"
    for stream in stdin:0 stdout:1 stderr:2; do
        ln -s "fd/${stream#*:}" "$lfs_root/dev/${stream%:*}"
    done
else
    # LFS §7.3 binds only the host's /dev mount, excluding nested mounts.
    dev_type=$(findmnt -n -o FSTYPE -T /dev)
    mount_and_check "$lfs_root/dev" "$dev_type" -v --bind /dev "$lfs_root/dev"
fi
[[ -d $lfs_root/dev/pts && ! -L $lfs_root/dev/pts &&
    $(realpath -e -- "$lfs_root/dev/pts") == "$lfs_root/dev/pts" ]] ||
    fail 'The host /dev mount has no safe devpts mount point.'
devpts_options=gid=5,mode=0620
if [[ $private_devices == true ]]; then
    # Our private /dev/ptmx points at pts/ptmx. The devpts default mode
    # there is 0000. Give tester access to this namespace's multiplexer
    # while keeping individual terminals at mode 0620.
    devpts_options+=,ptmxmode=0666
fi
mount_and_check "$lfs_root/dev/pts" devpts -vt devpts devpts -o "$devpts_options" "$lfs_root/dev/pts"
mount_and_check "$lfs_root/proc" proc -vt proc proc "$lfs_root/proc"
# A mount namespace isolates mount operations, but sysfs still describes
# the running kernel. Allow inspection only during device-sensitive builds.
if [[ $private_devices == true ]]; then
    mount_and_check "$lfs_root/sys" sysfs -vt sysfs -o ro sysfs "$lfs_root/sys"
else
    mount_and_check "$lfs_root/sys" sysfs -vt sysfs sysfs "$lfs_root/sys"
fi
mount_and_check "$lfs_root/run" tmpfs -vt tmpfs tmpfs "$lfs_root/run"

# On hosts where /dev/shm is a link into /run, recreate its destination
# inside the target's new /run filesystem. Resolve the link lexically first
# (including relative links), and require it to agree with the host's
# resolved destination. This avoids writing outside the target tmpfs.
if [[ -L $lfs_root/dev/shm ]]; then
    shm_link=$(readlink -- "$lfs_root/dev/shm")
    if [[ $shm_link != /* ]]; then
        shm_link=/dev/$shm_link
    fi
    shm_directory=$(realpath -ms -- "$shm_link")
    [[ $shm_directory == /run/* && $(realpath -- /dev/shm) == "$shm_directory" ]] ||
        fail 'Expected /dev/shm to link to a directory beneath /run.'
    install -v -d -m 1777 -- "$lfs_root$shm_directory"
else
    # When /dev/shm is itself a host mount point, the nonrecursive /dev
    # bind above exposes its underlying directory. Mount a fresh tmpfs.
    [[ -d $lfs_root/dev/shm &&
        $(realpath -e -- "$lfs_root/dev/shm") == "$lfs_root/dev/shm" ]] ||
        fail 'The host /dev mount has no safe shared-memory mount point.'
    mount_and_check "$lfs_root/dev/shm" tmpfs \
        -vt tmpfs -o nosuid,nodev tmpfs "$lfs_root/dev/shm"
fi

# §7.4 uses env -i to start with an empty environment. HOME and PATH now
# refer to the target. There are no cross-compiler variables or /tools/bin
# on PATH. TERM=dumb suits a noninteractive build; both job-count variables
# follow the selected parallelism and are used by later package scripts.
# Only the verifier's deliberate login shells should read the new profile.
printf 'Entering chroot for %s.\n' "$target_script"
(
    # Keep the inherited workspace lock in the trusted chroot processes as
    # well as their supervisors, as in Section 2. If a host supervisor is
    # killed, a surviving build process still holds its copy of the lock
    # until the PID namespace has terminated its remaining processes.
    exec /usr/sbin/chroot "$lfs_root" /usr/bin/env -i \
        HOME=/root TERM=dumb PS1='(lfs chroot) \u:\w\$ ' PATH=/usr/bin:/usr/sbin \
        MAKEFLAGS="-j$jobs" TESTSUITEFLAGS="-j$jobs" \
        /bin/bash "${shell_options[@]}" -- "$target_script" "$@"
) &
# Bash reacts promptly to a signal while waiting on a background job. The
# worker remains alive to perform cleanup and reports the recipe's status.
if wait "$!"; then
    printf 'Chroot operation completed: %s\n' "$target_script"
else
    exit "$?"
fi

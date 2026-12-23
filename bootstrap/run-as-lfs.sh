#!/bin/bash
# Enter the LFS 13.1-systemd working environment (section 4.4) for a named
# build. With no command, verify the environment and directory access.
# With a command, start it in the same clean, unprivileged environment.
# The outer shell validates the guest and target before changing users.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
umask 022

fail() {
    printf 'LFS environment: %s\n' "$*" >&2
    exit 1
}

# The arguments identify a build within the managed workspace and select
# the number of parallel make jobs (zero means use the available CPUs).
# Limiting the name to a single path component prevents path traversal.
[[ $# -ge 2 ]] || fail 'Usage: run-as-lfs.sh BUILD_NAME JOBS [COMMAND ARG...]'
build_name=$1
jobs=$2
shift 2
[[ $build_name =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$ ]] || fail 'Invalid build name.'
[[ $jobs =~ ^(0|[1-9][0-9]{0,9})$ ]] && (( jobs <= 2147483647 )) ||
    fail 'JOBS must be zero or a positive integer of at most 2147483647.'

# EUID is Bash's effective user ID. Only root in the dedicated guest can
# switch to the build account. Confirm the host matches our pinned profile.
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
    fail 'Run this launcher as root in the WisteriaBuild WSL instance.'
source /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 && ${VERSION_CODENAME:-} == trixie &&
    $(dpkg --print-architecture) == amd64 && $(uname -m) == x86_64 ]] ||
    fail 'Expected Debian 13 (trixie), amd64.'

# Reuse the account created during host setup. Split the passwd and group
# records at colons. id -G returns numeric IDs for all effective groups.
# The required group must be the user's only group, so the build account
# cannot inherit extra privileges through an unexpected group membership.
account=$(getent passwd lfs) || fail 'The lfs account is missing.'
group=$(getent group lfs) || fail 'The lfs group is missing.'
IFS=: read -r _ _ uid primary_gid _ home shell <<< "$account"
IFS=: read -r _ _ gid members <<< "$group"
[[ $uid =~ ^[0-9]+$ && $uid -ge 1000 && $gid =~ ^[0-9]+$ && $gid -ge 1000 &&
    $primary_gid == "$gid" && ( -z $members || $members == lfs ) &&
    $(id -G lfs) == "$gid" && $home == /home/lfs && $shell == /bin/bash ]] ||
    fail 'The lfs account has unexpected settings or group membership.'
[[ -d $home && ! -L $home && $(stat -c '%u:%g' -- "$home") == "$uid:$gid" ]] ||
    fail 'The lfs home directory has unexpected ownership or type.'

workspace=/var/lib/wisteria
build_dir=$workspace/builds/$build_name
lfs_root=$build_dir/rootfs
state_file=$build_dir/section1.state

# readlink -e resolves every path component and fails for missing ones.
# The canonical path must match exactly, excluding symlinks anywhere in
# the path. stat reports the permission mode and numeric owner/group IDs.
check_directory() {
    local directory=$1 expected=$2
    [[ -d $directory && ! -L $directory && $(readlink -e -- "$directory") == "$directory" &&
        $(stat -c '%a:%u:%g' -- "$directory") == "$expected" ]] ||
        fail "Unexpected type, ownership or permissions of $directory (expected $expected)."
}

# Keep the target and its parents controlled by root. lfs receives access
# only to the selected directories established in sections 3.1 and 4.3.
check_directory "$workspace" 755:0:0

# For package work, take the same exclusive workspace lock as the preparer
# before inspecting the selected build. In verification-only mode, this
# script is called by the preparer while it already holds that lock.
# {workspace_lock} asks Bash to allocate an available file descriptor, and
# flock locks the opened workspace directory until the descriptor is closed.
if (( $# > 0 )); then
    # A build runner may already hold this lock across a complete checkpoint,
    # recipe and receipt transaction. Reuse its inherited descriptor only when
    # it refers to the actual workspace directory. flock on the same open file
    # description succeeds without acquiring a second, deadlocking lock.
    if [[ -n ${WISTERIA_WORKSPACE_LOCK_FD:-} ]]; then
        workspace_lock=$WISTERIA_WORKSPACE_LOCK_FD
        [[ $workspace_lock =~ ^[0-9]+$ &&
            $(readlink -e -- "/proc/$$/fd/$workspace_lock") == "$workspace" ]] ||
            fail 'The inherited workspace lock descriptor is invalid.'
    else
        exec {workspace_lock}<"$workspace" || fail 'Could not open the build workspace for locking.'
    fi
    flock -x "$workspace_lock" || fail 'Could not acquire the build workspace lock.'
fi
for directory in "$workspace/builds" "$build_dir" "$lfs_root"; do
    check_directory "$directory" 755:0:0
done
# Chapter 7 transfers ownership to the target's root user. Even if that
# transition stopped before chown, its receipt reserves the target for its
# checkpoint and chroot runner. The old shell must not begin more work here.
for receipt in "$build_dir/section3.state" "$build_dir/.section3.state.tmp"; do
    [[ ! -e $receipt && ! -L $receipt ]] || fail 'This build has advanced to Section 3; use prepare-chroot.ps1.'
done
[[ $(findmnt -n -o FSTYPE --target "$lfs_root") == ext4 ]] ||
    fail "The target must be on the guest's ext4 filesystem."

# At this point the LFS root should be an ordinary directory without the
# virtual filesystems mounted by Chapter 7. In Linux's mountinfo records,
# field five holds the mount point. Compare the complete target or a path
# starting with the target followed by '/' to avoid matching another build.
while IFS=' ' read -r _ _ _ _ mount_point _; do
    if [[ $mount_point == "$lfs_root" || $mount_point == "$lfs_root/"* ]]; then
        fail "Unexpected mount in target: $mount_point"
    fi
done < /proc/self/mountinfo

# Only a prepared build may run a user-supplied command. The preparer itself
# needs to probe the environment while its state still says preparing.
[[ -f $state_file && ! -L $state_file && $(stat -c '%a:%u:%g:%h' -- "$state_file") == 600:0:0:1 ]] ||
    fail 'The build state record is missing or has unexpected ownership, permissions, or type.'
IFS= read -r stage < "$state_file" || fail 'The build state record is empty or invalid.'
if (( $# > 0 )); then
    [[ $stage == stage=ready ]] || fail 'Finish preparing this build before running commands.'
else
    [[ $stage == stage=preparing || $stage == stage=ready ]] || fail 'Unexpected build stage.'
fi

# Section 4.2 creates the merged-/usr layout, lib64 on x86_64, and the
# temporary tools directory. Section 4.3 makes lfs the owner of these
# directories while keeping the target root under root's control.
for directory in etc var usr usr/bin usr/lib usr/sbin lib64 tools; do
    check_directory "$lfs_root/$directory" "755:$uid:0"
done
for link in bin lib sbin; do
    target=$lfs_root/$link
    [[ -L $target && $(readlink -- "$target") == "usr/$link" &&
        $(stat -c '%u:%g' -- "$target") == 0:0 ]] ||
        fail "Expected relative link $target -> usr/$link owned by root."
done
[[ ! -e $lfs_root/usr/lib64 && ! -L $lfs_root/usr/lib64 ]] || fail 'Unexpected usr/lib64 in target.'
check_directory "$lfs_root/sources" 1777:0:0

# Follow the book's PATH rule. A host with separate /bin and /usr/bin
# needs both paths. Put the cross-toolchain first as soon as it exists.
build_path=/usr/bin
if [[ ! -L /bin ]]; then
    build_path=/bin:$build_path
fi
build_path=$lfs_root/tools/bin:$build_path

# Store the body of the unprivileged shell in a quoted here-document. Its
# variables expand when that shell starts, rather than in the root shell.
# This is equivalent to the book's .bash_profile and .bashrc settings but
# is scoped to this invocation, so we can select different build targets.
shell_program=$(cat <<'BASH'
# Disable Bash's command hash table so newly installed tools are picked up
# immediately on PATH. The umask gives files and directories 0644/0755
# default permissions when their requested creation modes allow it.
set +h
umask 022

fail() {
    printf 'LFS environment: %s\n' "$*" >&2
    exit 1
}

# Confirm that runuser switched to the intended unprivileged account and
# that all required Chapter 4 settings survived the clean-shell invocation.
expected_root=$1
expected_uid=$2
jobs=$3
shift 3
[[ $EUID != 0 && $EUID == "$expected_uid" && $(/usr/bin/id -un) == lfs ]] ||
    fail 'The shell must run as lfs.'
expected_path=$expected_root/tools/bin:/usr/bin
if [[ ! -L /bin ]]; then
    expected_path=$expected_root/tools/bin:/bin:/usr/bin
fi
[[ $HOME == /home/lfs && $LFS == "$expected_root" && $LFS_TGT == x86_64-lfs-linux-gnu &&
    $PATH == "$expected_path" && $LC_ALL == POSIX &&
    $CONFIG_SITE == "$LFS/usr/share/config.site" && $(umask) == 0022 && $- != *h* ]] ||
    fail 'The shell does not have the expected LFS configuration.'
[[ ! -v BASH_ENV && ! -v ENV && ! -v WSLENV && ! -v WSL_DISTRO_NAME &&
    ! -v CFLAGS && ! -v CXXFLAGS && ! -v CPPFLAGS && ! -v LDFLAGS && ! -v LD_LIBRARY_PATH ]] ||
    fail 'Unexpected inherited variables in the clean environment.'

# Derive automatic parallelism inside this clean shell, independently of
# inherited OpenMP variables. Always give make a finite number of jobs.
if [[ $jobs == 0 ]]; then
    jobs=$(/usr/bin/nproc) || fail 'Could not count available CPUs.'
fi
[[ $jobs =~ ^[1-9][0-9]{0,9}$ ]] && (( jobs <= 2147483647 )) ||
    fail 'The selected make job count is invalid.'
export MAKEFLAGS=-j"$jobs"
cd -- "$LFS/sources" || fail 'Cannot enter the source directory.'

# A command uses the normal argument boundaries, including any spaces or
# special characters. The final command's exit status becomes this shell's
# exit status. Package recipes can use the source builtin to share settings
# such as disabled command hashing in this shell.
if (( $# > 0 )); then
    "$@"
    exit $?
fi

# For the preparation probe, test effective permissions as lfs. A writable
# directory also needs search permission (-x) for creating and accessing
# files within it. These access checks leave its contents and times intact.
[[ ! -w $LFS ]] || fail 'The lfs account can write directly to the target root.'
for directory in etc var usr usr/bin usr/lib usr/sbin lib64 tools sources; do
    [[ -w $LFS/$directory && -x $LFS/$directory ]] || fail "Cannot write to or search $LFS/$directory."
done

# Log settings alongside the source and filesystem verification in the
# preparation log. The values are also useful when choosing build jobs.
printf 'LFS environment verified as %s (UID %s)\n' "$(/usr/bin/id -un)" "$EUID"
printf '  HOME=%s\n  LFS=%s\n  LFS_TGT=%s\n' "$HOME" "$LFS" "$LFS_TGT"
printf '  PATH=%s\n  LC_ALL=%s\n  CONFIG_SITE=%s\n' "$PATH" "$LC_ALL" "$CONFIG_SITE"
printf '  MAKEFLAGS=%s\n  umask=%s\n  command hashing=disabled\n' "$MAKEFLAGS" "$(umask)"
BASH
)

# runuser changes to lfs, then env -i removes every inherited variable.
# Supplying only the documented values keeps Windows paths and host compiler
# settings out of the build. --noprofile and --norc skip all Bash startup
# files (the empty environment also excludes BASH_ENV for noninteractive
# shells). TERM=dumb is a fixed value appropriate for automated commands.
# With bash -c, the first argument after the program becomes $0 and the
# remaining arguments are available as $1, $2, ... inside the program.
launcher=(
    /usr/sbin/runuser -u lfs -- /usr/bin/env -i
    HOME=/home/lfs TERM=dumb LC_ALL=POSIX
    LFS="$lfs_root" LFS_TGT=x86_64-lfs-linux-gnu
    PATH="$build_path" CONFIG_SITE="$lfs_root/usr/share/config.site"
    /bin/bash --noprofile --norc -c "$shell_program" wisteria-lfs "$lfs_root" "$uid" "$jobs" "$@"
)

# Keep the workspace lock open during a build command. Descendant processes
# can retain the descriptor if the outer shell is interrupted, so a recovery
# run cannot restore a target while those processes still write to it.
# "${launcher[@]}" preserves the array's individual arguments. During the
# verification-only path the parent preparation process already holds a lock.
if (( $# > 0 )); then
    "${launcher[@]}"
else
    exec "${launcher[@]}"
fi

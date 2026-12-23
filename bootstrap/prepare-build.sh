#!/bin/bash
# Prepare Chapters 2–4 of the pinned LFS book inside WisteriaBuild.
# Exit on unhandled errors, unset variables, or a failure anywhere in a pipeline.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 022

fail() {
    printf 'Section 1: %s\n' "$*" >&2
    exit 1
}

# Build names are single directory components, never arbitrary filesystem paths.
# Match the Windows launcher's constraints here too, since this script can also
# be invoked directly. A job count of zero lets the clean environment use nproc.
[[ $# == 2 ]] || fail 'Usage: prepare-build.sh BUILD_NAME JOBS (0 = automatic)'
build_name=$1
jobs=$2
[[ $build_name =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$ ]] || fail 'Invalid build name.'
[[ $jobs =~ ^(0|[1-9][0-9]{0,9})$ && $jobs -le 2147483647 ]] || fail 'Invalid job count.'
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
    fail 'Run as root in the WisteriaBuild WSL instance using prepare-build.ps1.'

# pwd -P resolves the real script directory. The repository's profile contains
# the release-exact download URLs and checksums, separate from build logic.
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
release=13.1-systemd
snapshot=20261123T000000Z
profile_dir=$script_dir/../profiles/lfs-$release
workspace=/var/lib/wisteria
cache_parent=$workspace/cache
cache_dir=$cache_parent/lfs-$release
builds_dir=$workspace/builds
build_dir=$builds_dir/$build_name
logs_dir=$build_dir/logs
state_file=$build_dir/section1.state
state_tmp=$build_dir/.section1.state.tmp
export LFS=$build_dir/rootfs

# A dangling symbolic link also counts as an existing path. stat reports
# ownership and mode directly, without following symlinks unless requested.
exists() {
    [[ -e $1 || -L $1 ]]
}

require_directory() {
    local path=$1 mode=$2 owner=$3
    [[ -d $path && ! -L $path && $(stat -c '%a:%u:%g' -- "$path") == "$mode:$owner" ]] ||
        fail "Unexpected type, ownership, or permissions of $path (expected $mode:$owner)."
}

ensure_root_directory() {
    local path=$1 mode=$2
    # Create a single component after its parent has already been validated.
    if ! exists "$path"; then
        # Another initial invocation may create the workspace just before we
        # acquire its lock. Reuse it only if the validation below succeeds.
        mkdir -m "$mode" -- "$path" || exists "$path" || fail "Could not create $path."
    fi
    require_directory "$path" "$mode" 0:0
}

require_state_file() {
    # Require a private, ordinary file with exactly one hard link, so writing a
    # known temporary record cannot change another file elsewhere on the host.
    [[ -f $1 && ! -L $1 && $(stat -c '%a:%u:%g:%h' -- "$1") == 600:0:0:1 ]] ||
        fail "Unexpected preparation record: $1"
}

# Chapter 2.2: Require the existing pinned Debian host provisioning. The
# provisioner verifies the saved package inventory, account, shell selections,
# and unprivileged compilation probe on its ready path. Guard that path so a
# prepare invocation cannot start installing host packages.
source /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 && ${VERSION_CODENAME:-} == trixie &&
    $(dpkg --print-architecture) == amd64 && $(uname -m) == x86_64 ]] ||
    fail 'Expected the pinned Debian 13 (trixie) amd64 build host.'
require_directory /var 755 0:0
require_directory /var/lib 755 0:0
require_directory /var/lib/wisteria-bootstrap 755 0:0
exists /var/lib/wisteria-bootstrap/ready || fail 'Complete host setup with bootstrap/setup-wsl.ps1 first.'
require_state_file /var/lib/wisteria-bootstrap/ready

# Chapters 2.4–2.7: Replace partitioning and mounting with a directory on
# the guest's ext4 filesystem. Reject restrictive mount options and any mounts
# at or beneath the selected build and source-cache paths. This also prevents a
# rerun from preparing a target while Chapter 7's chroot filesystems are mounted.
[[ $(findmnt -n -o FSTYPE -T /var/lib) == ext4 ]] ||
    fail 'The build workspace needs the WSL guest ext4 filesystem.'
mount_options=$(findmnt -n -o OPTIONS -T /var/lib)
case ,$mount_options, in
    *,ro,*|*,noexec,*|*,nosuid,*|*,nodev,*) fail "Unsuitable filesystem options: $mount_options" ;;
esac

check_mounts() {
    local mount_targets target
    mount_targets=$(findmnt -rn -o TARGET)
    while IFS= read -r target; do
        case $target in
            "$workspace"|"$cache_parent"|"$cache_dir"|"$cache_dir/"*|"$builds_dir"|"$build_dir"|"$build_dir/"*)
                fail "Unexpected mount in the managed workspace: $target" ;;
        esac
    done <<< "$mount_targets"
}
check_mounts

ensure_root_directory "$workspace" 755
# Open the root-owned workspace directory and lock its inode with flock.
# Keep the descriptor open until this script exits to serialize work on the
# shared cache, including concurrent preparations of different build names.
exec {workspace_lock}<"$workspace"
flock -x "$workspace_lock"
check_mounts
ensure_root_directory "$cache_parent" 755
ensure_root_directory "$cache_dir" 755
ensure_root_directory "$builds_dir" 755
ensure_root_directory "$build_dir" 755

# Once Chapter 7 has started, the old unprivileged layout is historical.
# Leave the target and its recovery data to the Section 3 runner.
if exists "$build_dir/section3.state" || exists "$build_dir/.section3.state.tmp"; then
    fail 'This build has advanced to Section 3; use prepare-chroot.ps1.'
fi

# Remember the actual release manifests used for this build. SHA-256 here
# identifies the manifest files; individual archives use the book's checksums.
[[ -f $profile_dir/wget-list-systemd && -f $profile_dir/md5sums ]] || fail 'Missing LFS profile manifests.'
url_hash=$(sha256sum < "$profile_dir/wget-list-systemd")
checksum_hash=$(sha256sum < "$profile_dir/md5sums")
profile_record=$(printf 'release=%s\nwget-list-sha256=%s\nmd5sums-sha256=%s' \
    "$release" "${url_hash%% *}" "${checksum_hash%% *}")

# nullglob makes an empty directory produce no wildcard matches; dotglob also
# includes hidden entries so we do not mistake an occupied directory for empty.
shopt -s nullglob dotglob

write_state() {
    local stage=$1
    # Write beside the final receipt, then rename atomically. If an interruption
    # left our private temporary record, validate its type before replacing it.
    if exists "$state_tmp"; then
        require_state_file "$state_tmp"
    fi
    (umask 077; printf 'stage=%s\n%s\n' "$stage" "$profile_record" > "$state_tmp")
    mv -fT -- "$state_tmp" "$state_file"
}

# Establish ownership of the build name before making its target and logs.
# An existing receipt must match the requested release and manifest bytes.
stage=preparing
if exists "$state_file"; then
    require_state_file "$state_file"
    recorded_state=$(cat -- "$state_file")
    case $recorded_state in
        "stage=preparing"$'\n'"$profile_record") ;;
        "stage=ready"$'\n'"$profile_record") stage=ready ;;
        *) fail "The recorded build stage or LFS profile for $build_name differs from this preparation." ;;
    esac
    if exists "$state_tmp"; then
        require_state_file "$state_tmp"
        [[ $stage == preparing ]] || fail "Unexpected temporary receipt for ready build $build_name."
    fi
else
    for entry in "$build_dir"/*; do
        [[ $entry == "$state_tmp" ]] || fail "The build directory exists without a preparation receipt: $build_dir"
        require_state_file "$entry"
    done
    write_state preparing
fi

# These are all the entries this section creates beside the target filesystem.
# Later stages can introduce additional state; preparation must then stop.
for entry in "$build_dir"/*; do
    case ${entry##*/} in
        logs|rootfs|section1.state|.section1.state.tmp) ;;
        *) fail "Unexpected entry in build directory: $entry" ;;
    esac
done
if [[ $stage == ready ]]; then
    require_directory "$logs_dir" 755 0:0
    require_directory "$LFS" 755 0:0
else
    ensure_root_directory "$logs_dir" 755
    ensure_root_directory "$LFS" 755
fi

# Keep a separate log for every attempt, including healthy reruns. Redirect
# console output through tee so the same messages are saved beside the target.
log_file=$(mktemp "$logs_dir/section1.XXXXXXXX.log")
printf 'Section 1 log: %s\n' "$log_file"
exec {console_out}>&1 {console_err}>&2
exec > >(tee -a -- "$log_file" >&"$console_out") 2>&1
log_pid=$!
finish_logging() {
    local status=$?
    trap - EXIT
    if (( status != 0 )); then
        printf 'Section 1 failed (exit %d). Log: %s\n' "$status" "$log_file" >&2
    fi
    # Restore the original streams, closing the pipe to tee. Waiting ensures
    # the log is flushed before PowerShell receives the final exit status.
    exec 1>&"$console_out" 2>&"$console_err"
    exec {console_out}>&- {console_err}>&-
    if ! wait "$log_pid"; then
        printf 'Could not finish writing %s\n' "$log_file" >&2
        status=1
    fi
    exit "$status"
}
trap finish_logging EXIT

printf '\n== Chapter 2: host and target ==\nBuild: %s\nLFS: %s\n' "$build_name" "$LFS"
/bin/bash --noprofile --norc "$script_dir/setup-host.sh" "$snapshot" "$script_dir/check-host.sh"
build_uid=$(id -u lfs)
printf 'Available storage on the WSL filesystem:\n'
df -h -- "$LFS"
available_bytes=$(df -B1 --output=avail -- "$LFS" | tail -n 1)
if (( available_bytes < 30000000000 )); then
    printf 'WARNING: LFS recommends about 30 GB of workspace for growth.\n' >&2
fi

# Validate the exact layout this section is allowed to manage before touching
# any target entries. A preparing receipt allows missing components and initial
# root ownership where a crash could have interrupted the handoff to lfs.
# Ready targets must already have the final permissions. Populated temporary
# tool or system directories mean compilation has started and are out of scope.
layout_dirs=(etc var tools lib64 usr usr/bin usr/lib usr/sbin)
check_layout_directory() {
    local path=$1 ownership
    if ! exists "$path" && [[ $stage == preparing ]]; then
        return
    fi
    [[ -d $path && ! -L $path ]] || fail "Expected a real directory: $path"
    ownership=$(stat -c '%a:%u:%g' -- "$path")
    if [[ $ownership != "755:$build_uid:0" ]]; then
        [[ $stage == preparing && $ownership == 755:0:0 ]] ||
            fail "Unexpected directory ownership or mode: $path ($ownership)"
    fi
    if [[ $path != "$LFS/usr" ]]; then
        local contents=("$path"/*)
        (( ${#contents[@]} == 0 )) || fail "Build work has already populated $path."
    fi
}

validate_layout() {
    local entry relative link_name
    for entry in "$LFS"/*; do
        case ${entry##*/} in
            etc|var|usr|tools|lib64|bin|lib|sbin|sources) ;;
            *) fail "Unexpected entry in target root: $entry" ;;
        esac
    done
    # Validate usr before examining its nested paths, which must never be
    # traversed if usr is a symlink or otherwise unexpected.
    check_layout_directory "$LFS/usr"
    for entry in "$LFS/usr"/*; do
        case ${entry##*/} in
            bin|lib|sbin) ;;
            *) fail "Unexpected entry in target usr: $entry" ;;
        esac
    done
    for relative in "${layout_dirs[@]}"; do
        check_layout_directory "$LFS/$relative"
    done
    for link_name in bin lib sbin; do
        entry=$LFS/$link_name
        if ! exists "$entry" && [[ $stage == preparing ]]; then
            continue
        fi
        [[ -L $entry && $(readlink -- "$entry") == "usr/$link_name" &&
            $(stat -c '%u:%g' -- "$entry") == 0:0 ]] || fail "Unexpected target symlink: $entry"
    done
}

validate_layout

printf '\n== Chapter 3: packages and patches ==\n'
if [[ $stage == ready ]]; then
    require_directory "$LFS/sources" 1777 0:0
    /bin/bash --noprofile --norc "$script_dir/prepare-sources.sh" "$profile_dir" "$cache_dir" "$LFS/sources" --check-only
else
    # Sticky mode gives lfs space to unpack sources while protecting root-owned
    # archives from being deleted by the build user.
    ensure_root_directory "$LFS/sources" 1777
    /bin/bash --noprofile --norc "$script_dir/prepare-sources.sh" "$profile_dir" "$cache_dir" "$LFS/sources"
fi

printf '\n== Chapter 4: directory layout and lfs environment ==\n'
if [[ $stage == preparing ]]; then
    # Section 4.2: Create directories and relative merged-usr links as root.
    # The existing lfs account is ready from host provisioning (Section 4.3).
    # Complete the children of usr before handing the usr directory to lfs.
    for relative in "${layout_dirs[@]}"; do
        entry=$LFS/$relative
        if ! exists "$entry"; then
            if [[ $relative == usr/* ]]; then
                require_directory "$LFS/usr" 755 0:0
            fi
            mkdir -m 0755 -- "$entry"
        fi
    done
    for link_name in bin lib sbin; do
        if ! exists "$LFS/$link_name"; then
            ln -sT -- "usr/$link_name" "$LFS/$link_name"
        fi
    done
    # Validate the newly created layout before privileged ownership changes.
    validate_layout
    # Change only the specific directories named in the book, with usr last.
    # -h acts on a link itself rather than following it if the type changes.
    for relative in etc var tools lib64 usr/bin usr/lib usr/sbin usr; do
        entry=$LFS/$relative
        if [[ $(stat -c '%u' -- "$entry") == 0 ]]; then
            if [[ $relative == usr/* ]]; then
                require_directory "$LFS/usr" 755 0:0
            fi
            chown -h -- lfs "$entry"
        fi
        require_directory "$entry" 755 "$build_uid:0"
    done
fi

# Section 4.4: Verify through the same clean, unprivileged Bash environment
# that subsequent cross-toolchain commands will use. This checks the variables,
# umask, command hashing, and access to target paths without changing profiles.
/bin/bash --noprofile --norc "$script_dir/run-as-lfs.sh" "$build_name" "$jobs"

# A checkout can be edited while preparation is downloading packages. Ensure
# its manifests still match the bytes recorded at the start of this invocation.
[[ $(sha256sum < "$profile_dir/wget-list-systemd") == "$url_hash" &&
    $(sha256sum < "$profile_dir/md5sums") == "$checksum_hash" ]] ||
    fail 'The LFS source manifests changed during preparation.'

if [[ $stage == preparing ]]; then
    write_state ready
fi
printf '\nSection 1 ready for Chapter 5: %s\nLog: %s\n' "$LFS" "$log_file"

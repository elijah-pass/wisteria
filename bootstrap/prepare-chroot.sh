#!/bin/bash
# Section 3, Phases 1–3: LFS 13.1-systemd §§7.2–7.15. The host-side
# runner manages the ownership transition, checkpoints and progress receipt.
# The separate Windows launchers select setup, packages, or cleanup/backup.
# Each target script executes in a fresh, clean, privately mounted chroot.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 022

fail() {
    printf 'Section 3: %s\n' "$*" >&2
    exit 1
}

[[ $# == 2 || $# == 3 || $# == 4 ]] || fail 'Usage: prepare-chroot.sh BUILD_NAME JOBS [--packages [THROUGH_STEP] | --finalize]'
build_name=$1
jobs=$2
mode=prepare
through=''
if (( $# > 2 )); then
    case $3 in
        --packages)
            mode=packages
            through=${4:-}
            [[ $# == 3 || $through =~ ^07-(0[789]|1[0-4])-[a-z0-9][a-z0-9+-]*$ ]] || fail 'Invalid Through step.'
            ;;
        --finalize)
            [[ $# == 3 ]] || fail 'The finalization operation takes no Through step.'
            mode=finalize
            ;;
        *) fail 'Unknown Section 3 operation.' ;;
    esac
fi
[[ $build_name =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$ ]] || fail 'Invalid build name.'
[[ $jobs =~ ^(0|[1-9][0-9]{0,9})$ && $jobs -le 2147483647 ]] || fail 'Invalid job count.'
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
    fail 'Run as root in WisteriaBuild using prepare-chroot.ps1.'
source /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 && ${VERSION_CODENAME:-} == trixie &&
    $(dpkg --print-architecture) == amd64 && $(uname -m) == x86_64 ]] ||
    fail 'Expected the pinned Debian 13 (trixie) amd64 build host.'

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
release=13.1-systemd
snapshot=20261123T000000Z
profile_dir=$script_dir/../profiles/lfs-$release
workspace=/var/lib/wisteria
cache_dir=$workspace/cache/lfs-$release
build_dir=$workspace/builds/$build_name
export LFS=$build_dir/rootfs
logs_dir=$build_dir/logs/section3
state_file=$build_dir/section3.state
state_tmp=$build_dir/.section3.state.tmp
step_id=07-02-06-prepare-chroot
recipe_dir=$profile_dir/chapter07
step_scripts=(changing-ownership.sh creating-directories.sh creating-essential-files.sh verify-chroot.sh)
staged_scripts=$LFS/.wisteria-step
backup_archive=$build_dir/section3-ready.tar.xz
backup_tmp=$build_dir/.section3-ready.tar.xz.tmp

exists() {
    [[ -e $1 || -L $1 ]]
}

file_digest() {
    local digest
    [[ -f $1 ]] || fail "Missing required file: $1"
    digest=$(sha256sum < "$1") || fail "Could not fingerprint $1."
    printf '%s\n' "${digest%% *}"
}

# Reuse the same lock and checkpoint machinery as Section 2. The stage name
# selects a separate set of archive and restore paths beside the same rootfs.
# Validate the directories before opening the lock or touching target paths.
checkpoint_section=section3
source "$script_dir/section2-checkpoint.sh"
source "$script_dir/verify-temporary-system.sh"
for directory in /var /var/lib /var/lib/wisteria-bootstrap "$workspace" "$workspace/cache" "$cache_dir" "$workspace/builds" "$build_dir"; do
    checkpoint_require_directory "$directory" 755
done
checkpoint_require_file /var/lib/wisteria-bootstrap/ready
checkpoint_validate_context
exec {workspace_lock}<"$workspace"
flock -x "$workspace_lock"
checkpoint_validate_context
# Check the source cache as well as the selected build. A bind mount into
# either could otherwise direct a privileged operation outside this workspace.
mount_targets=$(findmnt -rn -o TARGET)
while IFS= read -r target; do
    case $target in
        "$workspace/cache"|"$cache_dir"|"$cache_dir/"*) fail "Unexpected source cache mount: $target" ;;
    esac
done <<< "$mount_targets"
mount_options=$(findmnt -n -o OPTIONS -T "$workspace")
case ,$mount_options, in
    *,ro,*|*,noexec,*|*,nosuid,*|*,nodev,*) fail "Unsuitable filesystem options: $mount_options" ;;
esac
checkpoint_require_directory "$build_dir/logs" 755

# Chapter 8 changes the finalized temporary system. Its receipt (including
# an interrupted initial publication or restoration) reserves the target
# and permanent Chapter 7 archive for the new runner.
if exists "$build_dir/section4.state" || exists "$build_dir/.section4.state.tmp"; then
    fail 'This build has advanced to Section 4; use build-system.ps1 or restore-bootstrap.ps1.'
fi

# Only the two earlier completed receipts and the reserved Section 3 paths
# are expected beside rootfs. A later stage or unrecognized state requires
# its own runner. Never guess which directory to remove or overwrite.
shopt -s nullglob dotglob
for entry in "$build_dir"/*; do
    case ${entry##*/} in
        rootfs|logs|section1.state|section2.state|section3.state|.section3.state.tmp|section3-checkpoint.tar|.section3-checkpoint.tar.tmp|.section3-restore|.section3-dirty|section3-ready.tar.xz|.section3-ready.tar.xz.tmp) ;;
        *) fail "Unexpected entry in build directory: $entry" ;;
    esac
done

# Reconstruct the complete Section 2 ready receipt from the committed release
# manifests, the ordered step plan and all 22 completed recipe fingerprints.
# This proves the named build reached the exact expected handoff, without
# running the old lfs environment again after changing ownership.
url_hash=$(file_digest "$profile_dir/wget-list-systemd")
checksum_hash=$(file_digest "$profile_dir/md5sums")
profile_record=$(printf 'release=%s\nwget-list-sha256=%s\nmd5sums-sha256=%s' "$release" "$url_hash" "$checksum_hash")
section2_plan=$profile_dir/section2-steps.txt
section2_plan_hash=$(file_digest "$section2_plan")
section2_expected=$(printf 'stage=ready\n%s\nplan-sha256=%s\nactive-step=none\ncheckpoint-sha256=none' "$profile_record" "$section2_plan_hash")
mapfile -t plan < "$section2_plan"
[[ ${#plan[@]} == 22 ]] || fail 'Expected 22 completed Chapter 5–6 recipes.'
step_pattern='^(0[56]-[0-9]{2}-[a-z0-9][a-z0-9+-]*)\|[A-Za-z0-9][A-Za-z0-9._+-]*\|[A-Za-z0-9][A-Za-z0-9._+-]*\|(chapter0[56]/[a-z0-9][a-z0-9+-]*\.sh)$'
declare -A earlier_steps=()
earlier_recipes=() earlier_recipe_hashes=()
for row in "${plan[@]}"; do
    [[ $row =~ $step_pattern ]] || fail "Invalid Section 2 plan entry: $row"
    earlier_id=${BASH_REMATCH[1]}
    earlier_recipe=${BASH_REMATCH[2]}
    [[ -z ${earlier_steps[$earlier_id]+x} ]] || fail "Repeated Section 2 step: $earlier_id"
    earlier_steps[$earlier_id]=1
    earlier_recipe_hash=$(file_digest "$profile_dir/$earlier_recipe")
    earlier_recipes+=("$profile_dir/$earlier_recipe")
    earlier_recipe_hashes+=("$earlier_recipe_hash")
    section2_expected+=$'\n'"completed=$earlier_id $earlier_recipe_hash"
done
checkpoint_require_file "$build_dir/section1.state"
checkpoint_require_file "$build_dir/section2.state"
[[ $(cat -- "$build_dir/section1.state") == "stage=ready"$'\n'"$profile_record" &&
    $(cat -- "$build_dir/section2.state") == "$section2_expected" ]] ||
    fail 'The target does not have a matching, completed Section 2 receipt.'
section2_hash=$(file_digest "$build_dir/section2.state")

# A single transaction covers all of the filesystem initialization. Fingerprint
# each component, including the native sanity check, so the completed marker
# identifies the actual steps that were successfully performed.
phase1_digest() {
    local script records='' digest
    for script in "${step_scripts[@]}"; do
        digest=$(file_digest "$recipe_dir/$script") || return 1
        records+="$script $digest"$'\n'
    done
    digest=$(printf '%s' "$records" | sha256sum) || return 1
    printf '%s\n' "${digest%% *}"
}
phase1_hash=$(phase1_digest)
stage=preparing
active_step=none
checkpoint_hash=none
completed_record=''
# The existing Phase 1 receipt has no package plan field. Phase 2 appends
# its plan hash and ordered completed records without changing the prefix.
package_plan_hash=''
package_records=()
# Phase 3 appends its cleanup fingerprint and, only once the compressed
# archive has been published and verified, the permanent backup digest.
cleanup_record=''
backup_hash=''

check_inputs_unchanged() {
    local index
    # The checkout lives on Windows and could be edited during the build.
    # Preserve the pinned handoff and the recipe fingerprint for this run.
    [[ $(phase1_digest) == "$phase1_hash" &&
        $(file_digest "$profile_dir/wget-list-systemd") == "$url_hash" &&
        $(file_digest "$profile_dir/md5sums") == "$checksum_hash" &&
        $(file_digest "$section2_plan") == "$section2_plan_hash" &&
        $(file_digest "$build_dir/section2.state") == "$section2_hash" ]] ||
        fail 'Phase 1 recipes or the pinned handoff inputs changed during execution.'
    for ((index=0; index<${#earlier_recipes[@]}; index++)); do
        [[ $(file_digest "${earlier_recipes[index]}") == "${earlier_recipe_hashes[index]}" ]] ||
            fail "A completed Section 2 recipe changed during execution: ${earlier_recipes[index]}"
    done
}

write_state() {
    if exists "$state_tmp"; then
        checkpoint_require_file "$state_tmp"
    fi
    # Write the private temporary file first, flush it, then publish the
    # complete receipt by renaming it within the same Linux filesystem.
    (
        umask 077
        {
            printf 'stage=%s\n%s\nsection2-sha256=%s\nactive-step=%s\ncheckpoint-sha256=%s\n' \
                "$stage" "$profile_record" "$section2_hash" "$active_step" "$checkpoint_hash"
            if [[ -n $completed_record ]]; then
                printf '%s\n' "$completed_record"
            fi
            if [[ -n $package_plan_hash ]]; then
                printf 'package-plan-sha256=%s\n' "$package_plan_hash"
                if (( ${#package_records[@]} > 0 )); then
                    printf '%s\n' "${package_records[@]}"
                fi
            fi
            if [[ -n $cleanup_record ]]; then
                printf '%s\n' "$cleanup_record"
            fi
            if [[ -n $backup_hash ]]; then
                printf 'backup-sha256=%s\n' "$backup_hash"
            fi
        } > "$state_tmp"
    )
    checkpoint_require_file "$state_tmp"
    sync -- "$state_tmp"
    mv -fT -- "$state_tmp" "$state_file"
    sync -f -- "$state_file"
}

state_exists=false
if exists "$state_tmp"; then
    checkpoint_require_file "$state_tmp"
fi
if exists "$state_file"; then
    state_exists=true
    checkpoint_require_file "$state_file"
    mapfile -t recorded < "$state_file"
    [[ ${#recorded[@]} -ge 7 ]] || fail 'Unexpected Section 3 receipt length.'
    [[ ${recorded[1]} == "release=$release" && ${recorded[2]} == "wget-list-sha256=$url_hash" &&
        ${recorded[3]} == "md5sums-sha256=$checksum_hash" && ${recorded[4]} == "section2-sha256=$section2_hash" ]] ||
        fail 'Section 3 was started with a different release or Section 2 receipt.'
    [[ ${recorded[5]} == active-step=* && ${recorded[6]} == checkpoint-sha256=* ]] || fail 'Invalid Section 3 active step.'
    active_step=${recorded[5]#active-step=}
    checkpoint_hash=${recorded[6]#checkpoint-sha256=}
    case ${recorded[0]} in
        stage=preparing)
            [[ $mode == prepare ]] || fail 'Complete Phase 1 using prepare-chroot.ps1 before building Chapter 7 packages.'
            [[ ${#recorded[@]} == 7 ]] || fail 'Preparing receipt contains a completed step.'
            if [[ $active_step == none ]]; then
                [[ $checkpoint_hash == none ]] || fail 'Inactive step contains a checkpoint hash.'
            else
                [[ $active_step == "$step_id" && $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Invalid active Phase 1 checkpoint.'
            fi
            ;;
        stage=chroot-ready)
            [[ $mode != finalize ]] || fail 'Complete Phase 2 using build-chroot-tools.ps1 before finalizing Chapter 7.'
            stage=chroot-ready
            completed_record="completed=$step_id $phase1_hash"
            [[ ${#recorded[@]} == 8 && ${recorded[7]} == "$completed_record" &&
                $active_step == none && $checkpoint_hash == none ]] || fail 'Completed Phase 1 recipe or receipt differs from this checkout.'
            ;;
        stage=building-packages|stage=packages-ready)
            if [[ $mode == finalize ]]; then
                [[ ${recorded[0]} == stage=packages-ready ]] || fail 'Complete Phase 2 using build-chroot-tools.ps1 before finalizing Chapter 7.'
            else
                [[ $mode == packages ]] || fail 'This build has advanced to Phase 2; use build-chroot-tools.ps1.'
            fi
            stage=${recorded[0]#stage=}
            completed_record="completed=$step_id $phase1_hash"
            [[ ${#recorded[@]} -ge 9 && ${recorded[7]} == "$completed_record" ]] || fail 'Phase 1 fingerprint differs from this checkout.'
            # The Phase 2 module checks its plan, exact ordered records, and
            # active checkpoint before any target restoration or package work.
            ;;
        stage=cleaning|stage=backing-up|stage=ready)
            [[ $mode == finalize ]] || fail 'This build has advanced to Phase 3; use finish-bootstrap.ps1.'
            stage=${recorded[0]#stage=}
            completed_record="completed=$step_id $phase1_hash"
            [[ ${#recorded[@]} -ge 17 && ${recorded[7]} == "$completed_record" ]] || fail 'Phase 1 fingerprint differs from this checkout.'
            # The finalization module validates the complete package prefix
            # and exact cleanup/backup state before acting on the target.
            ;;
        *) fail 'This build has an unexpected or later Section 3 stage.' ;;
    esac
else
    [[ $mode == prepare ]] || fail 'Complete Phase 1 using prepare-chroot.ps1 before building Chapter 7 packages.'
    for entry in "$build_dir/section3-checkpoint.tar" "$build_dir/.section3-checkpoint.tar.tmp" \
        "$build_dir/.section3-restore" "$build_dir/.section3-dirty"; do
        if exists "$entry"; then
            fail "Found a checkpoint without a Section 3 receipt: $entry"
        fi
    done
fi

# A permanent archive belongs only to the backup or ready state. Guard its
# paths even when an earlier launcher is called with a stray file nearby.
if [[ $stage != backing-up && $stage != ready ]]; then
    if exists "$backup_archive" || exists "$backup_tmp"; then
        fail 'Unexpected permanent backup before the Section 3 backup step.'
    fi
fi

# Keep every invocation's stage log and every actual setup attempt beside the
# target. A checkpoint rollback therefore keeps the failure evidence intact.
if ! exists "$logs_dir"; then
    mkdir -m 0755 -- "$logs_dir"
fi
checkpoint_require_directory "$logs_dir" 755
stage_log=$(mktemp "$logs_dir/section3.XXXXXXXX.log")
note() {
    printf '%s\n' "$*" | tee -a -- "$stage_log"
}
finish_stage_log() {
    local status=$?
    if (( status != 0 )); then
        printf 'Section 3 stopped (exit %d). See stage log: %s\n' "$status" "$stage_log" | tee -a -- "$stage_log" >&2 || true
    fi
}
trap finish_stage_log EXIT
case $mode in
    prepare) note "Section 3 Phase 1: $build_name; target: $LFS" ;;
    packages) note "Section 3 Phase 2: $build_name; target: $LFS" ;;
    finalize) note "Section 3 Phase 3: $build_name; target: $LFS" ;;
esac
note "Stage log: $stage_log"

# The host is already provisioned. Reuse its ready-path checks, resolve the
# job count, and prove that the guest supports the namespace options before
# making persistent changes to target ownership.
/bin/bash --noprofile --norc "$script_dir/setup-host.sh" "$snapshot" "$script_dir/check-host.sh" 2>&1 | tee -a -- "$stage_log"
if [[ $jobs == 0 ]]; then
    jobs=$(nproc)
fi
[[ $jobs =~ ^[1-9][0-9]{0,9}$ && $jobs -le 2147483647 ]] || fail 'Could not select the build job count.'
/usr/bin/unshare --mount --propagation private --pid --fork --kill-child /usr/bin/true 2>&1 | tee -a -- "$stage_log"

verify_sources() {
    /bin/bash --noprofile --norc "$script_dir/prepare-sources.sh" "$profile_dir" "$cache_dir" "$LFS/sources" --check-only
}

verify_handoff() {
    local owner=$1 tools_state=${2:-present} directory link path
    local directories=(usr var etc lib64 usr/bin usr/lib usr/sbin)
    checkpoint_require_directory "$LFS" 755
    # The Chapter 5 cross-toolchain is present through Phase 2. The book's
    # cleanup removes it permanently, so the cleaned target has a distinct
    # layout expectation while the native toolchain remains under /usr.
    case $tools_state in
        present) directories+=(tools) ;;
        absent) [[ ! -e $LFS/tools && ! -L $LFS/tools ]] || fail 'The temporary /tools directory remains after cleanup.' ;;
        *) fail 'Invalid target layout expectation.' ;;
    esac
    for directory in "${directories[@]}"; do
        path=$LFS/$directory
        [[ -d $path && ! -L $path && $(realpath -e -- "$path") == "$path" &&
            $(stat -c '%a:%u:%g' -- "$path") == "755:$owner:0" ]] ||
            fail "Unexpected type or ownership at the Chapter 7 handoff: $path"
    done
    for link in bin lib sbin; do
        [[ -L $LFS/$link && $(readlink -- "$LFS/$link") == "usr/$link" &&
            $(stat -c '%u:%g' -- "$LFS/$link") == 0:0 ]] || fail "Unexpected merged-usr link: $LFS/$link"
    done
    [[ ! -e $LFS/usr/lib64 && ! -L $LFS/usr/lib64 ]] || fail 'Unexpected usr/lib64 in target.'
    verify_sources
    verify_temporary_system
}

verify_pristine() {
    local entry
    # Before ownership changes, a Chapter 6 target has only its original
    # top-level directories and merged-usr links. In particular, target mount
    # directories and the script staging path must not already be populated.
    for entry in "$LFS"/*; do
        case ${entry##*/} in
            usr|var|etc|tools|lib64|bin|lib|sbin|sources) ;;
            *) fail "Unexpected entry in the pristine Chapter 6 target: $entry" ;;
        esac
    done
    verify_handoff "$(id -u lfs)"
}

verify_ownership() {
    local tools_state=${1:-present} lfs_owned
    local directories=("$LFS"/{usr,var,etc,lib64})
    verify_handoff 0 "$tools_state"
    if [[ $tools_state == present ]]; then directories+=("$LFS/tools"); fi
    # The Chapter 7 ownership transfer is limited to the system and tools
    # directories. find's default physical traversal examines symlinks as
    # entries without following them; -xdev also limits traversal to ext4.
    lfs_owned=$(find "${directories[@]}" -xdev -user lfs -print -quit)
    [[ -z $lfs_owned ]] || fail "A target system entry is still owned by lfs: $lfs_owned"
}

stage_target_file() {
    local source_file=$1 expected_digest=$2 script=${1##*/}
    # Copy the trusted recipe into a short-lived root-only directory in the
    # target. The chroot needs no mount of the Windows repository or cache.
    checkpoint_require_directory "$staged_scripts" 700
    [[ $script =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*\.sh$ && $source_file == /* &&
        -f $source_file && ! -L $source_file && $(file_digest "$source_file") == "$expected_digest" ]] ||
        fail "Invalid or changed recipe or runner: $source_file"
    if exists "$staged_scripts/$script"; then
        fail "Unexpected staged script: $script"
    fi
    install -o root -g root -m 0600 -- "$source_file" "$staged_scripts/$script"
    [[ $(file_digest "$staged_scripts/$script") == "$expected_digest" ]] || fail "Staged script differs from checkout: $script"
}

clear_target_scripts() {
    # This path is reserved for our trusted script copies and native probes.
    # A ready-state verification interrupted by WSL may leave it behind. The
    # workspace lock and mount check ensure that no worker is using it now.
    checkpoint_validate_context
    if exists "$staged_scripts"; then
        checkpoint_require_directory "$staged_scripts" 700
        rm -rf --one-file-system --preserve-root=all -- "$staged_scripts"
    fi
}

run_target_script() {
    local script=$1
    shift
    stage_target_file "$recipe_dir/$script" "$(file_digest "$recipe_dir/$script")"
    /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" "/.wisteria-step/$script" "$@"
}

if [[ $mode == packages ]]; then
    # Share the validated workspace, inherited lock, checkpoint, receipt and
    # staging helpers. The package loop owns its separate plan and states.
    source "$script_dir/section3-packages.sh"
    exit 0
fi

if [[ $mode == finalize ]]; then
    # Reuse the same host guards and transactional helpers, with the
    # finalization module owning the cleanup and permanent backup states.
    source "$script_dir/section3-finalize.sh"
    exit 0
fi

# A failed initialization can leave partially changed ownership, files, or
# directories. Restore the unmounted checkpoint before inspecting the target.
# Only after the old layout and source inputs pass can the active marker clear.
if [[ $active_step != none ]]; then
    note "Restoring checkpoint before $step_id."
    checkpoint_restore "$checkpoint_hash" 2>&1 | tee -a -- "$stage_log"
    verify_pristine 2>&1 | tee -a -- "$stage_log"
    active_step=none
    checkpoint_hash=none
    write_state
fi

if [[ $stage == chroot-ready ]]; then
    # A healthy rerun repeats the native sanity checks only. No ownership or
    # system configuration is replaced. Leftover verifier staging is private
    # and disposable once any prior worker has relinquished the lock.
    checkpoint_discard 2>&1 | tee -a -- "$stage_log"
    verify_ownership 2>&1 | tee -a -- "$stage_log"
    clear_target_scripts
    mkdir -m 0700 -- "$staged_scripts"
    run_target_script verify-chroot.sh 2>&1 | tee -a -- "$stage_log"
    clear_target_scripts
    check_inputs_unchanged
    note "Section 3 Phase 1 already complete: $LFS"
    exit 0
fi

verify_pristine 2>&1 | tee -a -- "$stage_log"
if [[ $state_exists == false ]]; then
    write_state
fi
checkpoint_discard 2>&1 | tee -a -- "$stage_log"
check_inputs_unchanged
checkpoint_hash=$(checkpoint_create 2> >(tee -a -- "$stage_log" >&2))
[[ $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Checkpoint did not return a valid digest.'
active_step=$step_id
write_state
attempt_log=$(mktemp "$logs_dir/$step_id.XXXXXXXX.log")
note "Phase 1 attempt log: $attempt_log"

# Section 7.2 runs outside the target as root. Section 7.3 creates and mounts
# the kernel filesystems in each isolated session; the helper then enters
# the Section 7.4 environment. Sections 7.5 and 7.6 use that native shell.
# The last invocation is also the first compile-and-execute test. Each call
# is synchronous, so all its mounts and processes exit before the next call.
source "$recipe_dir/changing-ownership.sh" 2>&1 | tee -a -- "$attempt_log"
verify_ownership 2>&1 | tee -a -- "$attempt_log"
mkdir -m 0700 -- "$staged_scripts"
run_target_script creating-directories.sh 2>&1 | tee -a -- "$attempt_log"
run_target_script creating-essential-files.sh 2>&1 | tee -a -- "$attempt_log"
run_target_script verify-chroot.sh 2>&1 | tee -a -- "$attempt_log"
clear_target_scripts
verify_ownership 2>&1 | tee -a -- "$attempt_log"

# All temporary mounts must be gone in the host namespace, and all recipe
# inputs still match the ones used at entry. Flush the target before marking
# Phase 1 complete, so a WSL shutdown cannot commit progress ahead of data.
checkpoint_validate_context
check_inputs_unchanged
sync -f -- "$LFS"
stage=chroot-ready
completed_record="completed=$step_id $phase1_hash"
active_step=none
checkpoint_hash=none
write_state
checkpoint_discard 2>&1 | tee -a -- "$stage_log"
note "Section 3 Phase 1 complete; ready for Chapter 7 packages: $LFS"

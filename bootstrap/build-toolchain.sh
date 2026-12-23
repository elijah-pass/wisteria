#!/bin/bash
# Build the ordered Chapters 5–6 recipes inside the prepared WSL2 guest.
# Root validates paths, manages the checkpoint and records progress. The
# actual package commands run as the unprivileged lfs account.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 022

fail() {
    printf 'Section 2: %s\n' "$*" >&2
    exit 1
}

[[ $# == 2 || $# == 3 ]] || fail 'Usage: build-toolchain.sh BUILD_NAME JOBS [THROUGH_STEP]'
build_name=$1
jobs=$2
through=${3:-}
[[ $build_name =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$ ]] || fail 'Invalid build name.'
[[ $jobs =~ ^(0|[1-9][0-9]{0,9})$ && $jobs -le 2147483647 ]] || fail 'Invalid job count.'
[[ -z $through || $through =~ ^0[56]-[0-9]{2}-[a-z0-9][a-z0-9+-]*$ ]] || fail 'Invalid Through step.'
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
    fail 'Run as root in WisteriaBuild using build-toolchain.ps1.'

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
release=13.1-systemd
snapshot=20261123T000000Z
profile_dir=$script_dir/../profiles/lfs-$release
plan_file=$profile_dir/section2-steps.txt
workspace=/var/lib/wisteria
cache_dir=$workspace/cache/lfs-$release
builds_dir=$workspace/builds
build_dir=$builds_dir/$build_name
export LFS=$build_dir/rootfs
logs_dir=$build_dir/logs/section2
section1_state=$build_dir/section1.state
state_file=$build_dir/section2.state
state_tmp=$build_dir/.section2.state.tmp

exists() {
    # Also detect dangling symlinks so that they cannot be confused with
    # a missing managed path.
    [[ -e $1 || -L $1 ]]
}

require_directory() {
    local path=$1
    [[ -d $path && ! -L $path && $(readlink -e -- "$path") == "$path" &&
        $(stat -c '%a:%u:%g' -- "$path") == 755:0:0 ]] ||
        fail "Expected a real root-controlled mode 0755 directory: $path"
}

require_state_file() {
    [[ -f $1 && ! -L $1 && $(stat -c '%a:%u:%g:%h' -- "$1") == 600:0:0:1 ]] ||
        fail "Unexpected state record: $1"
}

# Require the already-provisioned pinned host. The ready path in setup-host.sh
# rechecks its installed package inventory, shell selections and build user.
# These guards prevent a toolchain build from starting host provisioning.
source /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 && ${VERSION_CODENAME:-} == trixie &&
    $(dpkg --print-architecture) == amd64 && $(uname -m) == x86_64 ]] ||
    fail 'Expected the pinned Debian 13 (trixie) amd64 build host.'
for directory in /var /var/lib /var/lib/wisteria-bootstrap "$workspace" "$workspace/cache" "$cache_dir" "$builds_dir"; do
    require_directory "$directory"
done
require_state_file /var/lib/wisteria-bootstrap/ready

# Keep checkpoints and builds on the native WSL ext4 filesystem. In particular,
# no part of the selected build may be mounted for a future Chapter 7 chroot.
[[ $(findmnt -n -o FSTYPE -T "$workspace") == ext4 ]] || fail 'The build workspace must be on ext4.'
mount_options=$(findmnt -n -o OPTIONS -T "$workspace")
case ,$mount_options, in
    *,ro,*|*,noexec,*|*,nosuid,*|*,nodev,*) fail "Unsuitable filesystem options: $mount_options" ;;
esac

check_mounts() {
    local mount_targets target
    mount_targets=$(findmnt -rn -o TARGET)
    while IFS= read -r target; do
        case $target in
            "$workspace"|"$workspace/cache"|"$cache_dir"|"$cache_dir/"*|"$builds_dir"|"$build_dir"|"$build_dir/"*)
                fail "Unexpected mount in the managed workspace: $target" ;;
        esac
    done <<< "$mount_targets"
}

# Hold one workspace flock for the entire stage, including while a recipe
# installs files, the receipt is replaced, and a checkpoint is discarded.
# run-as-lfs.sh receives this same open descriptor, avoiding a nested lock.
check_mounts
exec {workspace_lock}<"$workspace"
flock -x "$workspace_lock"
check_mounts
require_directory "$build_dir"
require_directory "$build_dir/logs"
require_state_file "$section1_state"

# The source manifests are the same files prepared in Section 1. Record the
# SHA-256 fingerprint of the explicit step plan as well. A changed completed
# recipe is detected separately, so a failed recipe can be corrected and retried.
file_digest() {
    local digest
    [[ -f $1 ]] || fail "Missing profile file: $1"
    digest=$(sha256sum < "$1") || fail "Could not hash $1."
    printf '%s\n' "${digest%% *}"
}
url_hash=$(file_digest "$profile_dir/wget-list-systemd")
checksum_hash=$(file_digest "$profile_dir/md5sums")
plan_hash=$(file_digest "$plan_file")
profile_record=$(printf 'release=%s\nwget-list-sha256=%s\nmd5sums-sha256=%s' "$release" "$url_hash" "$checksum_hash")
[[ $(cat -- "$section1_state") == "stage=ready"$'\n'"$profile_record" ]] ||
    fail 'Section 1 is incomplete or was prepared with different source manifests.'

# Each line is STEP_ID|ARCHIVE|EXTRACTED_DIR|RECIPE, in the book's order.
# Treat the plan as data and strictly validate its path components before using
# them. mapfile reads it without evaluating shell syntax. Keep parallel arrays
# indexed by build order and a map to detect repeated step IDs.
mapfile -t plan < "$plan_file"
[[ ${#plan[@]} == 22 ]] || fail 'Expected 22 build steps for Chapters 5–6.'
step_ids=() archives=() source_dirs=() recipes=() recipe_hashes=()
declare -A known_steps=()
step_pattern='^(0[56]-[0-9]{2}-[a-z0-9][a-z0-9+-]*)\|([A-Za-z0-9][A-Za-z0-9._+-]*)\|([A-Za-z0-9][A-Za-z0-9._+-]*)\|(chapter0[56]/[a-z0-9][a-z0-9+-]*\.sh)$'
stop_after=${#plan[@]}
for row in "${plan[@]}"; do
    [[ $row =~ $step_pattern ]] || fail "Invalid build plan entry: $row"
    step_id=${BASH_REMATCH[1]}
    archive=${BASH_REMATCH[2]}
    source_dir=${BASH_REMATCH[3]}
    recipe=$profile_dir/${BASH_REMATCH[4]}
    [[ -z ${known_steps[$step_id]+x} ]] || fail "Duplicate build step: $step_id"
    known_steps[$step_id]=1
    step_ids+=("$step_id")
    archives+=("$archive")
    source_dirs+=("$source_dir")
    recipes+=("$recipe")
    recipe_hash=$(file_digest "$recipe")
    recipe_hashes+=("$recipe_hash")
    if [[ $through == "$step_id" ]]; then
        stop_after=${#step_ids[@]}
    fi
done
if [[ -n $through ]]; then
    [[ -n ${known_steps[$through]+x} ]] || fail "Unknown Through step: $through"
fi

# Only Section 1 and Section 2 artifacts may exist beside rootfs at this point.
# The checkpoint helper owns the four reserved archive/restore paths, which
# can legitimately be present on a rerun after an interruption.
shopt -s nullglob dotglob
for entry in "$build_dir"/*; do
    case ${entry##*/} in
        rootfs|logs|section1.state|section2.state|.section2.state.tmp|section2-checkpoint.tar|.section2-checkpoint.tar.tmp|.section2-restore|.section2-dirty) ;;
        *) fail "Unexpected entry in build directory: $entry" ;;
    esac
done
if exists "$state_tmp"; then
    require_state_file "$state_tmp"
fi

# The Section 2 receipt contains the immutable release/plan fingerprints and
# one completed record per successful recipe, followed in the exact plan order.
# Only an active recipe has a checkpoint hash. Keep the original receipt until
# its whole replacement has been written and synced, then publish by rename.
stage=building
active_step=none
checkpoint_hash=none
completed=0
completed_records=()

write_state() {
    if exists "$state_tmp"; then
        require_state_file "$state_tmp"
    fi
    (
        umask 077
        # Put redirection inside the subshell after setting the umask so a
        # newly created temporary receipt is private even if interrupted.
        {
            printf 'stage=%s\n%s\nplan-sha256=%s\nactive-step=%s\ncheckpoint-sha256=%s\n' \
                "$stage" "$profile_record" "$plan_hash" "$active_step" "$checkpoint_hash"
            if (( ${#completed_records[@]} > 0 )); then
                printf '%s\n' "${completed_records[@]}"
            fi
        } > "$state_tmp"
    )
    require_state_file "$state_tmp"
    sync -- "$state_tmp"
    mv -fT -- "$state_tmp" "$state_file"
    sync -f -- "$state_file"
}

state_exists=false
if exists "$state_file"; then
    state_exists=true
    require_state_file "$state_file"
    mapfile -t recorded < "$state_file"
    [[ ${#recorded[@]} -ge 7 && ${#recorded[@]} -le 29 ]] || fail 'Invalid Section 2 receipt length.'
    case ${recorded[0]} in
        stage=building) ;;
        stage=ready) stage=ready ;;
        *) fail 'Invalid Section 2 stage.' ;;
    esac
    [[ ${recorded[1]} == "release=$release" && ${recorded[2]} == "wget-list-sha256=$url_hash" &&
        ${recorded[3]} == "md5sums-sha256=$checksum_hash" && ${recorded[4]} == "plan-sha256=$plan_hash" ]] ||
        fail 'The recorded Section 2 profile or step plan differs from this checkout.'
    [[ ${recorded[5]} == active-step=* && ${recorded[6]} == checkpoint-sha256=* ]] || fail 'Invalid active step receipt.'
    active_step=${recorded[5]#active-step=}
    checkpoint_hash=${recorded[6]#checkpoint-sha256=}
    for (( line=7; line<${#recorded[@]}; line++ )); do
        expected="completed=${step_ids[completed]} ${recipe_hashes[completed]}"
        [[ ${recorded[line]} == "$expected" ]] ||
            fail "Completed step ${step_ids[completed]} has a different recipe or receipt. Start a new build to change completed steps."
        completed_records+=("$expected")
        completed=$((completed + 1))
    done
    if [[ $stage == ready ]]; then
        [[ $completed == ${#step_ids[@]} && $active_step == none && $checkpoint_hash == none ]] ||
            fail 'Ready receipt is inconsistent with completed steps.'
    else
        (( completed < ${#step_ids[@]} )) || fail 'All steps completed without a ready receipt.'
        if [[ $active_step == none ]]; then
            [[ $checkpoint_hash == none ]] || fail 'Inactive receipt contains a checkpoint hash.'
        else
            [[ $active_step == "${step_ids[completed]}" && $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] ||
                fail 'Active step receipt does not match the next build operation.'
        fi
    fi
else
    for entry in "$build_dir/section2-checkpoint.tar" "$build_dir/.section2-checkpoint.tar.tmp" \
        "$build_dir/.section2-restore" "$build_dir/.section2-dirty"; do
        if exists "$entry"; then
            fail "Found a Section 2 checkpoint without a receipt: $entry"
        fi
    done
fi

# Logs stay outside rootfs so a rollback preserves every attempt. The stage
# log summarizes validation, step transitions and recovery. Compiler output
# has a separate attempt log for each actual step, avoiding duplicate large logs.
if ! exists "$logs_dir"; then
    mkdir -m 0755 -- "$logs_dir"
fi
require_directory "$logs_dir"
stage_log=$(mktemp "$logs_dir/section2.XXXXXXXX.log")
note() {
    printf '%s\n' "$*" | tee -a -- "$stage_log"
}
finish_stage_log() {
    local status=$?
    if (( status != 0 )); then
        printf 'Section 2 stopped (exit %d). See stage log: %s\n' "$status" "$stage_log" |
            tee -a -- "$stage_log" >&2 || true
    fi
}
trap finish_stage_log EXIT
note "Section 2 build: $build_name; target: $LFS"
note "Stage log: $stage_log"

# Reuse host validation and the checkpoint helper. Source the helper after
# acquiring the workspace lock and validating the build parent above.
/bin/bash --noprofile --norc "$script_dir/setup-host.sh" "$snapshot" "$script_dir/check-host.sh" 2>&1 | tee -a -- "$stage_log"
source "$script_dir/section2-checkpoint.sh"

# An interrupted active step may have partially overwritten installed files.
# Restore its full checkpoint into the original rootfs path before starting
# another recipe. The active receipt stays published throughout restoration;
# a failed restore can therefore be repeated, including after WSL shutdown.
restored=false
if [[ $active_step != none ]]; then
    note "Recovering interrupted step $active_step from its checkpoint."
    checkpoint_restore "$checkpoint_hash" 2>&1 | tee -a -- "$stage_log"
    restored=true
fi

require_directory "$LFS"
verify_sources() {
    # At a clean recipe boundary sources contains exactly the verified inputs.
    # Reuse the read-only Section 1 source verifier, which also checks the cache.
    /bin/bash --noprofile --norc "$script_dir/prepare-sources.sh" "$profile_dir" "$cache_dir" "$LFS/sources" --check-only
}
verify_sources 2>&1 | tee -a -- "$stage_log"
# In verification-only mode run-as-lfs assumes the caller holds the lock. It
# verifies the clean shell, target layout and effective access as lfs.
/bin/bash --noprofile --norc "$script_dir/run-as-lfs.sh" "$build_name" "$jobs" 2>&1 | tee -a -- "$stage_log"

if [[ $restored == true ]]; then
    # Publish the inactive state only after confirming the restored source
    # set and directory/environment checks. Any earlier failure retains the
    # active receipt and checkpoint for another recovery attempt.
    active_step=none
    checkpoint_hash=none
    write_state
    note "Restored and verified the target before ${step_ids[completed]}."
fi

if [[ $state_exists == false ]]; then
    # Section 1's ready receipt alone is not permission to build over an
    # already populated target. A genuinely new Section 2 starts with the
    # minimal empty installation hierarchy and the verified sources.
    for entry in "$LFS"/*; do
        case ${entry##*/} in
            etc|var|usr|tools|lib64|bin|lib|sbin|sources) ;;
            *) fail "Unexpected initial target entry: $entry" ;;
        esac
    done
    for entry in "$LFS/usr"/*; do
        case ${entry##*/} in
            bin|lib|sbin) ;;
            *) fail "Unexpected initial target usr entry: $entry" ;;
        esac
    done
    for directory in etc var tools lib64 usr/bin usr/lib usr/sbin; do
        contents=("$LFS/$directory"/*)
        (( ${#contents[@]} == 0 )) || fail "The initial target already contains installed files: $LFS/$directory"
    done
    write_state
fi

# An inactive receipt means either no package began or completion was committed.
# A crash just before publication of an active step can leave an unused archive
# or partial temporary archive. A crash after committing a step can leave its
# old checkpoint. Both are disposable only after confirming the inactive state.
checkpoint_discard 2>&1 | tee -a -- "$stage_log"

check_profile_unchanged() {
    [[ $(file_digest "$profile_dir/wget-list-systemd") == "$url_hash" &&
        $(file_digest "$profile_dir/md5sums") == "$checksum_hash" &&
        $(file_digest "$plan_file") == "$plan_hash" ]] ||
        fail 'The pinned source manifests or step plan changed while building.'
}

# Final acceptance at the Chapter 6 boundary uses static inspection. The
# temporary target programs are cross-compiled and will first run in the
# Chapter 7 chroot. In particular GCC pass 2 deliberately ends the usefulness
# of the cross-toolchain, so these checks use Debian's readelf explicitly.
verify_temporary_system() {
    local program path output
    for program in bash m4 gawk grep gzip make patch sed tar xz file find diff gcc g++ ld as readelf; do
        [[ -f $LFS/usr/bin/$program && -x $LFS/usr/bin/$program ]] || fail "Missing target program: /usr/bin/$program"
    done
    [[ -f $LFS/usr/sbin/chroot && -x $LFS/usr/sbin/chroot ]] || fail 'Missing target chroot utility.'
    [[ -L $LFS/usr/bin/sh && $(readlink -- "$LFS/usr/bin/sh") == bash ]] || fail 'Expected target sh -> bash.'
    [[ -L $LFS/usr/bin/cc && $(readlink -- "$LFS/usr/bin/cc") == gcc ]] || fail 'Expected target cc -> gcc.'
    [[ -f $LFS/usr/lib/libc.so.6 && -f $LFS/usr/lib/ld-linux-x86-64.so.2 &&
        -L $LFS/lib64/ld-linux-x86-64.so.2 &&
        $(readlink -- "$LFS/lib64/ld-linux-x86-64.so.2") == ../lib/ld-linux-x86-64.so.2 &&
        $LFS/lib64/ld-linux-x86-64.so.2 -ef $LFS/usr/lib/ld-linux-x86-64.so.2 ]] ||
        fail 'The target C library or dynamic loader is missing.'
    [[ -f $LFS/usr/lib/libstdc++.so.6 ]] || fail 'Missing target C++ runtime library.'
    [[ -L $LFS/usr/lib/libncurses.so && $(readlink -- "$LFS/usr/lib/libncurses.so") == libncursesw.so &&
        -f $LFS/usr/lib/libncursesw.so ]] || fail 'Missing target Ncurses compatibility library link.'
    for path in "$LFS/usr/bin/bash" "$LFS/usr/bin/gcc" "$LFS/usr/bin/ld" "$LFS/usr/sbin/chroot"; do
        output=$(/usr/bin/readelf -W -l -- "$path") || fail "Could not inspect target executable: $path"
        [[ $output == *'[Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]'* ]] ||
            fail "Unexpected dynamic interpreter in $path"
        printf 'Verified target ELF interpreter: %s\n' "$path"
    done
    printf '%s\n' 'Temporary target system verified for Chapter 7.'
}

if [[ $stage == ready ]]; then
    verify_temporary_system 2>&1 | tee -a -- "$stage_log"
    note "Section 2 already ready for Chapter 7: $LFS"
    exit 0
fi

# Each iteration takes a complete pre-step checkpoint, commits the active step
# receipt, then executes the recipe as lfs. After a successful recipe (and the
# final target checks for the last recipe), commit its completed record before
# deleting the checkpoint. Any failure before that commit leaves a recoverable
# active-step receipt. No package is automatically retried within this run.
while (( completed < stop_after )); do
    step_id=${step_ids[completed]}
    recipe=${recipes[completed]}
    recipe_hash=${recipe_hashes[completed]}
    check_profile_unchanged
    [[ $(file_digest "$recipe") == "$recipe_hash" ]] || fail "Recipe changed during this invocation: $step_id"
    note "Starting $step_id ($((completed + 1))/${#step_ids[@]})."
    checkpoint_hash=$(checkpoint_create 2> >(tee -a -- "$stage_log" >&2))
    [[ $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Checkpoint did not return a valid digest.'
    active_step=$step_id
    write_state

    attempt_log=$(mktemp "$logs_dir/$step_id.XXXXXXXX.log")
    note "Recipe log: $attempt_log"
    # Pass the already-open workspace lock descriptor into run-as-lfs. The
    # source builtin runs the common extraction wrapper and package recipe in
    # the clean shell without resetting its command hashing or other settings.
    started_at=$SECONDS
    if ! WISTERIA_WORKSPACE_LOCK_FD=$workspace_lock /bin/bash --noprofile --norc \
        "$script_dir/run-as-lfs.sh" "$build_name" "$jobs" source "$script_dir/run-build-step.sh" \
        "$step_id" "${archives[completed]}" "${source_dirs[completed]}" "$recipe" 2>&1 | tee -a -- "$attempt_log"; then
        note "Step $step_id failed. The checkpoint and extracted sources are retained. See $attempt_log."
        fail "Rerun build-toolchain.ps1 for $build_name to restore and retry $step_id."
    fi
    note "Recipe $step_id finished in $((SECONDS - started_at)) seconds."
    check_profile_unchanged
    [[ $(file_digest "$recipe") == "$recipe_hash" ]] || fail "Recipe changed during execution: $step_id"
    # A recipe is complete only if its source tree was removed and the full
    # release input set is still available, unchanged, for the next step.
    verify_sources 2>&1 | tee -a -- "$attempt_log"

    if (( completed + 1 == ${#step_ids[@]} )); then
        verify_temporary_system 2>&1 | tee -a -- "$attempt_log"
        stage=ready
    fi
    # Flush the installed files and source cleanup before publishing progress.
    # If WSL stops between these operations, the active receipt still points
    # to the complete checkpoint and recovery can replay the step safely.
    sync -f -- "$LFS"
    completed_records+=("completed=$step_id $recipe_hash")
    completed=$((completed + 1))
    active_step=none
    checkpoint_hash=none
    write_state
    checkpoint_discard 2>&1 | tee -a -- "$stage_log"
    note "Committed completed step $step_id ($completed/${#step_ids[@]})."
done

if [[ $stage == ready ]]; then
    note "Section 2 ready for Chapter 7: $LFS"
else
    note "Section 2 paused at $completed/${#step_ids[@]} completed steps. Run build-toolchain.ps1 again to continue."
fi

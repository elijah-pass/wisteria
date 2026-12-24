#!/bin/bash
# Section 4: build the final LFS system in Chapter 8. The complete release
# order is pinned in section4-steps.txt. Phases 1–7 cover §§8.3–8.82.
# Phase 8 uses an explicit finalization command and its own checkpoint.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 022

fail() {
    printf 'Section %s: %s\n' "${section_number:-4}" "$*" >&2
    exit 1
}

[[ $# -ge 2 && $# -le 4 ]] || fail 'Usage: build-system.sh BUILD_NAME JOBS [THROUGH_STEP | --finalize | --restore-bootstrap | --configure-shell | --verify-chapter9 | --set-release CODENAME | --acceptance COMMIT]'
build_name=$1
jobs=$2
mode=build
through=${3:-}
if [[ $through == --acceptance ]]; then
    [[ $# == 4 && $4 =~ ^[0-9a-f]{40}$ && ( $build_name == build-004 || $build_name == build-005 ) ]] ||
        fail 'Expected a milestone build name and its pinned Git commit.'
    mode=acceptance
    acceptance_commit=$4
    codename=wisteria
    through=''
elif [[ $through == --set-release ]]; then
    [[ $# == 4 && $4 =~ ^[a-z][a-z0-9-]{0,31}$ ]] || fail 'Expected a lowercase release codename of 1–32 characters.'
    mode=set-release
    codename=$4
    through=''
elif (( $# == 4 )); then
    fail 'Only --set-release and --acceptance take an additional argument.'
elif [[ $through == --restore-bootstrap ]]; then
    mode=restore
    through=''
elif [[ $through == --finalize ]]; then
    mode=finalize
    through=''
elif [[ $through == --configure-shell ]]; then
    mode=configure
    through=''
elif [[ $through == --verify-chapter9 ]]; then
    mode=verify-chapter9
    through=''
elif (( $# == 3 )); then
    [[ $through =~ ^08-(0[3-9]|[1-7][0-9]|8[0-2])-[a-z0-9][a-z0-9+-]*$ ]] || fail 'Invalid Through step.'
fi
[[ $build_name =~ ^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$ ]] || fail 'Invalid build name.'
[[ $jobs =~ ^(0|[1-9][0-9]{0,9})$ && $jobs -le 2147483647 ]] || fail 'Invalid job count.'
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] || fail 'Run using the Windows launcher in WisteriaBuild.'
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
logs_dir=$build_dir/logs/section4
state_file=$build_dir/section4.state
state_tmp=$build_dir/.section4.state.tmp
staged_scripts=$LFS/.wisteria-step
plan_file=$profile_dir/section4-steps.txt
recipe_dir=$profile_dir/chapter08
step_runner=$script_dir/run-system-build-step.sh
phase1_verifier=$recipe_dir/verify-phase1.sh
phase2_verifier=$recipe_dir/verify-phase2.sh
phase3_verifier=$recipe_dir/verify-phase3.sh
phase4_verifier=$recipe_dir/verify-phase4.sh
phase5_verifier=$recipe_dir/verify-phase5.sh
phase6_verifier=$recipe_dir/verify-phase6.sh
step_verifier=$recipe_dir/verify-phase7.sh
glibc_tests=$recipe_dir/glibc-tests.sh
binutils_tests=$recipe_dir/binutils-tests.sh
gcc_tests=$recipe_dir/gcc-tests.sh
python_wheel=$recipe_dir/python-wheel.sh
phase6_tests=$recipe_dir/phase6-tests.sh
cleanup_id=08-85-cleanup
cleanup_recipe=$recipe_dir/cleanup.sh
cleanup_verifier=$recipe_dir/verify-cleanup.sh
symbols_script=$script_dir/section4-symbols.sh

exists() {
    [[ -e $1 || -L $1 ]]
}

file_digest() {
    local digest
    [[ -f $1 ]] || fail "Missing required file: $1"
    digest=$(sha256sum < "$1") || fail "Could not fingerprint $1."
    printf '%s\n' "${digest%% *}"
}

# Reuse the proven ext4 checkpoint and workspace lock. The Section 4
# receipt and restore filenames are separate from the permanent Chapter 7
# archive and its historical receipt. A failed restore may leave rootfs
# temporarily missing, so validate the parent before checking rootfs.
checkpoint_section=section4
# The cleanup receipt fingerprints this helper. Load the original Chapter 8
# inventory check before selecting the separate Chapter 9 checkpoint paths.
source "$symbols_script"
if [[ $mode == configure || $mode == verify-chapter9 || $mode == set-release || $mode == acceptance ]]; then
    checkpoint_section=section5
    logs_dir=$build_dir/logs/section5
fi
section_number=${checkpoint_section#section}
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

# Refuse unrecognized build artifacts. Earlier receipts and the permanent
# archive remain immutable while Chapter 8 changes rootfs. A later section
# must manage its own state, including any cross-section reset decision.
shopt -s nullglob dotglob
for entry in "$build_dir"/*; do
    case ${entry##*/} in
        rootfs|logs|section1.state|section2.state|section3.state|section3-ready.tar.xz|section4.state|.section4.state.tmp|section4-checkpoint.tar|.section4-checkpoint.tar.tmp|.section4-restore|.section4-dirty) ;;
        section5.state|.section5.state.tmp|section5-checkpoint.tar|.section5-checkpoint.tar.tmp|.section5-restore|.section5-dirty|section5-release.state|.section5-release.state.tmp)
            [[ $checkpoint_section == section5 ]] || fail 'This build has entered Section 5. Resume with configure-system.ps1.'
            ;;
        *) fail "Unexpected entry in build directory: $entry" ;;
    esac
done

# Validate the exact historical receipts, release manifests, previous
# recipe fingerprints, and permanent Chapter 7 backup. On a later resume
# the live target has evolved, so only the original handoff and explicit
# reset compare it against the permanent temporary-system archive.
source "$script_dir/section4-handoff.sh"
if [[ $mode == restore ]]; then source "$script_dir/section4-reset.sh"; fi

# Phase 7 completes the package list. Chapter 8 cleanup is a separate
# operation, so the ordered package receipt ends with E2fsprogs.
implemented_steps=80
plan_hash=$(file_digest "$plan_file")
mapfile -t plan < "$plan_file"
[[ ${#plan[@]} == 80 ]] || fail 'Expected all 80 Chapter 8 package operations in the pinned plan.'
step_runner_hash=$(file_digest "$step_runner")
phase1_verifier_hash=$(file_digest "$phase1_verifier")
phase2_verifier_hash=$(file_digest "$phase2_verifier")
phase3_verifier_hash=$(file_digest "$phase3_verifier")
phase4_verifier_hash=$(file_digest "$phase4_verifier")
phase5_verifier_hash=$(file_digest "$phase5_verifier")
phase6_verifier_hash=$(file_digest "$phase6_verifier")
step_verifier_hash=$(file_digest "$step_verifier")
glibc_tests_hash=$(file_digest "$glibc_tests")
binutils_tests_hash=$(file_digest "$binutils_tests")
gcc_tests_hash=$(file_digest "$gcc_tests")
python_wheel_hash=$(file_digest "$python_wheel")
phase6_tests_hash=$(file_digest "$phase6_tests")
cleanup_recipe_hash=$(file_digest "$cleanup_recipe")
cleanup_verifier_hash=$(file_digest "$cleanup_verifier")
symbols_script_hash=$(file_digest "$symbols_script")
# The cleanup fingerprint covers both the deletion rules and the two
# independent checks. Package fingerprints and the plan stay intact.
cleanup_digest=$(printf '%s\n' "cleanup.sh $cleanup_recipe_hash" \
    "verify-cleanup.sh $cleanup_verifier_hash" "section4-symbols.sh $symbols_script_hash" | sha256sum)
cleanup_record="completed=$cleanup_id ${cleanup_digest%% *}"

# Only these recipes use the shared test harness. Keep its fingerprint
# and staging rules together so a change affects exactly its consumers.
uses_phase6_tests() {
    case $1 in
        08-62-diffutils|08-66-gzip|08-68-kbd|08-71-patch|08-73-texinfo) return 0 ;;
        *) return 1 ;;
    esac
}

step_ids=() archives=() source_dirs=() recipes=() recipe_hashes=() recipe_file_hashes=()
declare -A known_steps=()
step_pattern='^(08-[0-9]{2}-[a-z0-9][a-z0-9+-]*)\|([A-Za-z0-9][A-Za-z0-9._+-]*)\|([A-Za-z0-9][A-Za-z0-9._+-]*)\|(chapter08/[a-z0-9][a-z0-9+-]*\.sh)$'
stop_after=$implemented_steps
for row in "${plan[@]}"; do
    [[ $row =~ $step_pattern ]] || fail "Invalid Chapter 8 plan entry: $row"
    step=${BASH_REMATCH[1]}
    archive=${BASH_REMATCH[2]}
    source_dir=${BASH_REMATCH[3]}
    recipe=$profile_dir/${BASH_REMATCH[4]}
    expected_section=$(printf '08-%02d-' "$(( ${#step_ids[@]} + 3 ))")
    [[ $step == "$expected_section"* && -z ${known_steps[$step]+x} ]] || fail "Unexpected or repeated Chapter 8 step: $step"
    known_steps[$step]=1
    step_ids+=("$step")
    archives+=("$archive")
    source_dirs+=("$source_dir")
    recipes+=("$recipe")
    if (( ${#step_ids[@]} <= implemented_steps )); then
        recipe_file_hash=$(file_digest "$recipe")
        recipe_file_hashes+=("$recipe_file_hash")
        # Each critical suite classifier is an explicit component of just
        # its own recipe. A later GCC test-handling correction must not
        # invalidate already completed Binutils or Glibc records.
        case $step in
            08-05-glibc)
                fingerprint=$(printf '%s\n' "glibc.sh $recipe_file_hash" "glibc-tests.sh $glibc_tests_hash" | sha256sum)
                recipe_hashes+=("${fingerprint%% *}") ;;
            08-22-binutils)
                fingerprint=$(printf '%s\n' "binutils.sh $recipe_file_hash" "binutils-tests.sh $binutils_tests_hash" | sha256sum)
                recipe_hashes+=("${fingerprint%% *}") ;;
            08-32-gcc)
                fingerprint=$(printf '%s\n' "gcc.sh $recipe_file_hash" "gcc-tests.sh $gcc_tests_hash" | sha256sum)
                recipe_hashes+=("${fingerprint%% *}") ;;
            08-55-flit-core|08-56-packaging|08-57-wheel|08-58-setuptools|08-59-meson|08-76-jinja2)
                # Each wheel recipe depends on the same offline build and
                # installation procedure. Record both inputs for that package.
                fingerprint=$(printf '%s\n' "${recipe##*/} $recipe_file_hash" "python-wheel.sh $python_wheel_hash" | sha256sum)
                recipe_hashes+=("${fingerprint%% *}") ;;
            *)
                if uses_phase6_tests "$step"; then
                    fingerprint=$(printf '%s\n' "${recipe##*/} $recipe_file_hash" "phase6-tests.sh $phase6_tests_hash" | sha256sum)
                    recipe_hashes+=("${fingerprint%% *}")
                else
                    recipe_hashes+=("$recipe_file_hash")
                fi ;;
        esac
    fi
    if [[ $through == "$step" ]]; then stop_after=${#step_ids[@]}; fi
done
if [[ -n $through ]]; then
    [[ -n ${known_steps[$through]+x} ]] || fail "Unknown Through step: $through"
    (( stop_after <= implemented_steps )) || fail "The requested step is not implemented yet. Current boundary: ${step_ids[implemented_steps-1]}"
fi

check_section4_inputs_unchanged() {
    local index
    check_handoff_unchanged
    [[ $(file_digest "$plan_file") == "$plan_hash" && $(file_digest "$step_runner") == "$step_runner_hash" &&
        $(file_digest "$phase1_verifier") == "$phase1_verifier_hash" &&
        $(file_digest "$phase2_verifier") == "$phase2_verifier_hash" &&
        $(file_digest "$phase3_verifier") == "$phase3_verifier_hash" &&
        $(file_digest "$phase4_verifier") == "$phase4_verifier_hash" &&
        $(file_digest "$phase5_verifier") == "$phase5_verifier_hash" &&
        $(file_digest "$phase6_verifier") == "$phase6_verifier_hash" &&
        $(file_digest "$step_verifier") == "$step_verifier_hash" && $(file_digest "$glibc_tests") == "$glibc_tests_hash" &&
        $(file_digest "$binutils_tests") == "$binutils_tests_hash" && $(file_digest "$gcc_tests") == "$gcc_tests_hash" &&
        $(file_digest "$python_wheel") == "$python_wheel_hash" &&
        $(file_digest "$phase6_tests") == "$phase6_tests_hash" &&
        $(file_digest "$cleanup_recipe") == "$cleanup_recipe_hash" &&
        $(file_digest "$cleanup_verifier") == "$cleanup_verifier_hash" &&
        $(file_digest "$symbols_script") == "$symbols_script_hash" ]] ||
        fail 'The Chapter 8 plan, runner or verification inputs changed during execution.'
    for ((index=0; index<implemented_steps; index++)); do
        [[ $(file_digest "${recipes[index]}") == "${recipe_file_hashes[index]}" ]] ||
            fail "Chapter 8 recipe changed during execution: ${step_ids[index]}"
    done
}

# Record the immutable Chapter 7 handoff and ordered Chapter 8 progress.
# The reset stage deliberately contains no completed packages or active
# checkpoint, preventing stale progress claims during a full replacement.
stage=building
active_step=none
checkpoint_hash=none
symbols_hash=none
completed=0
completed_records=()
state_exists=false

write_state() {
    if exists "$state_tmp"; then checkpoint_require_file "$state_tmp"; fi
    (
        umask 077
        {
            printf 'stage=%s\n%s\nsection3-sha256=%s\nbootstrap-backup-sha256=%s\nplan-sha256=%s\nactive-step=%s\ncheckpoint-sha256=%s\n' \
                "$stage" "$profile_record" "$section3_hash" "$bootstrap_backup_hash" "$plan_hash" "$active_step" "$checkpoint_hash"
            if (( ${#completed_records[@]} > 0 )); then printf '%s\n' "${completed_records[@]}"; fi
            if [[ $stage == cleaning || $stage == ready ]]; then
                printf 'symbols-sha256=%s\n' "$symbols_hash"
            fi
            if [[ $stage == ready ]]; then printf '%s\n' "$cleanup_record"; fi
        } > "$state_tmp"
    )
    checkpoint_require_file "$state_tmp"
    sync -- "$state_tmp"
    mv -fT -- "$state_tmp" "$state_file"
    sync -f -- "$state_file"
}

if exists "$state_tmp"; then checkpoint_require_file "$state_tmp"; fi
if exists "$state_file"; then
    state_exists=true
    checkpoint_require_file "$state_file"
    mapfile -t recorded < "$state_file"
    [[ ${#recorded[@]} -ge 9 && ${#recorded[@]} -le $((11 + implemented_steps)) ]] || fail 'Unexpected Section 4 receipt length.'
    [[ ${recorded[1]} == "release=$release" && ${recorded[2]} == wget-list-sha256=* && ${recorded[3]} == md5sums-sha256=* &&
        $(printf '%s\n' "${recorded[@]:1:3}") == "$profile_record" &&
        ${recorded[4]} == "section3-sha256=$section3_hash" && ${recorded[5]} == "bootstrap-backup-sha256=$bootstrap_backup_hash" &&
        ${recorded[6]} == "plan-sha256=$plan_hash" ]] || fail 'The recorded Chapter 8 handoff or plan differs from this checkout.'
    [[ ${recorded[7]} == active-step=* && ${recorded[8]} == checkpoint-sha256=* ]] || fail 'Invalid Section 4 active step fields.'
    active_step=${recorded[7]#active-step=}
    checkpoint_hash=${recorded[8]#checkpoint-sha256=}
    package_end=${#recorded[@]}
    case ${recorded[0]} in
        stage=building)
            (( package_end <= 9 + implemented_steps )) || fail 'Unexpected records in a package receipt.'
            ;;
        stage=cleaning|stage=ready)
            # Finalization is a separate transaction after all 80 package
            # records. Only the ready receipt has a completed cleanup.
            stage=${recorded[0]#stage=}
            package_end=$((9 + implemented_steps))
            symbols_hash=${recorded[package_end]:-}
            [[ $symbols_hash =~ ^symbols-sha256=[0-9a-f]{64}$ ]] || fail 'Invalid native binary fingerprint.'
            symbols_hash=${symbols_hash#symbols-sha256=}
            if [[ $stage == cleaning ]]; then
                [[ ${#recorded[@]} == $((package_end + 1)) && $active_step == "$cleanup_id" &&
                    $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Invalid active cleanup receipt.'
            else
                [[ ${#recorded[@]} == $((package_end + 2)) && $active_step == none && $checkpoint_hash == none ]] ||
                    fail 'Invalid finalized receipt.'
                if [[ $mode == restore ]]; then
                    [[ ${recorded[package_end+1]} =~ ^completed=08-85-cleanup\ [0-9a-f]{64}$ ]] ||
                        fail 'Malformed cleanup record in the reset source receipt.'
                else
                    [[ ${recorded[package_end+1]} == "$cleanup_record" ]] || fail 'The completed cleanup inputs differ from this checkout.'
                fi
            fi
            ;;
        stage=restoring-bootstrap)
            [[ $mode == restore && ${#recorded[@]} == 9 && $active_step == none && $checkpoint_hash == none ]] ||
                fail 'A bootstrap restore is pending. Resume it using restore-bootstrap.ps1.'
            stage=restoring-bootstrap
            ;;
        *) fail 'Unexpected or later Section 4 state.' ;;
    esac
    for ((line=9; line<package_end; line++)); do
        expected_step=${step_ids[completed]}
        if [[ $mode == restore ]]; then
            # An explicit reset discards the current Chapter 8 progress. It
            # can archive old, changed recipe fingerprints, but still requires
            # valid ordered step identities and syntactically valid hashes.
            recorded_hash=${recorded[line]#"completed=$expected_step "}
            [[ ${recorded[line]} == "completed=$expected_step $recorded_hash" &&
                $recorded_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Malformed completed record in the reset source receipt.'
        else
            [[ ${recorded[line]} == "completed=$expected_step ${recipe_hashes[completed]}" ]] ||
                fail "Completed step $expected_step has a different recipe. Use a new build or explicitly restore Chapter 7 to restart."
        fi
        completed_records+=("${recorded[line]}")
        completed=$((completed + 1))
    done
    if [[ $stage == cleaning ]]; then
        # The active cleanup and its checkpoint were validated above.
        :
    elif [[ $active_step == none ]]; then
        [[ $checkpoint_hash == none ]] || fail 'Inactive receipt contains a checkpoint hash.'
    else
        (( completed < implemented_steps )) || fail 'Active step after the implemented boundary.'
        [[ $active_step == "${step_ids[completed]}" && $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Active receipt does not identify the next package.'
    fi
else
    for entry in "$build_dir/section4-checkpoint.tar" "$build_dir/.section4-checkpoint.tar.tmp" \
        "$build_dir/.section4-restore" "$build_dir/.section4-dirty"; do
        if exists "$entry"; then fail "Found a Section 4 checkpoint or restore tree without a receipt: $entry"; fi
    done
fi

if [[ $checkpoint_section == section5 ]]; then
    [[ $stage == ready && $completed == "$implemented_steps" ]] ||
        fail 'Complete Chapter 8 and run finish-system.ps1 before starting Section 5.'
    for entry in "$state_tmp" "$build_dir/section4-checkpoint.tar" "$build_dir/.section4-checkpoint.tar.tmp" \
        "$build_dir/.section4-restore" "$build_dir/.section4-dirty"; do
        if exists "$entry"; then fail "Unfinished Chapter 8 operation: $entry"; fi
    done
fi
if [[ $mode == finalize && $completed != "$implemented_steps" ]]; then
    fail 'Complete all 80 Chapter 8 packages before running finish-system.ps1.'
fi

if ! exists "$logs_dir"; then mkdir -m 0755 -- "$logs_dir"; fi
checkpoint_require_directory "$logs_dir" 755
log_prefix=$checkpoint_section
if [[ $mode == acceptance ]]; then log_prefix=acceptance; fi
stage_log=$(mktemp "$logs_dir/$log_prefix.XXXXXXXX.log")
note() { printf '%s\n' "$*" | tee -a -- "$stage_log"; }
finish_stage_log() {
    local status=$?
    if (( status != 0 )); then
        printf 'Section %s stopped (exit %d). See stage log: %s\n' "$section_number" "$status" "$stage_log" | tee -a -- "$stage_log" >&2 || true
    fi
}
trap finish_stage_log EXIT
note "Section $section_number: $build_name; target: $LFS; operation: $mode"
note "Stage log: $stage_log"

# Verification uses the existing ready host and never invokes provisioning.
if [[ $checkpoint_section == section4 || $mode == configure ]]; then
    /bin/bash --noprofile --norc "$script_dir/setup-host.sh" "$snapshot" "$script_dir/check-host.sh" 2>&1 | tee -a -- "$stage_log"
fi
if [[ $jobs == 0 ]]; then jobs=$(nproc); fi
[[ $jobs =~ ^[1-9][0-9]{0,9}$ && $jobs -le 2147483647 ]] || fail 'Could not select the build job count.'

verify_sources() {
    /bin/bash --noprofile --norc "$script_dir/prepare-sources.sh" "$profile_dir" "$cache_dir" "$LFS/sources" --check-only
}

verify_target_boundary() {
    local directory link remaining
    checkpoint_validate_context
    checkpoint_require_directory "$LFS" 755
    for directory in usr var etc lib64 usr/bin usr/lib usr/sbin dev proc sys run; do
        checkpoint_require_directory "$LFS/$directory" 755
    done
    for directory in dev proc sys run; do
        remaining=$(find -P "$LFS/$directory" -mindepth 1 -maxdepth 1 -print -quit)
        [[ -z $remaining ]] || fail "Unexpected content in unmounted target: $remaining"
    done
    for link in bin lib sbin; do
        [[ -L $LFS/$link && $(readlink -- "$LFS/$link") == "usr/$link" &&
            $(stat -c '%u:%g' -- "$LFS/$link") == 0:0 ]] || fail "Unexpected merged-usr link: $LFS/$link"
    done
    [[ ! -e $LFS/tools && ! -L $LFS/tools && ! -e $LFS/usr/lib64 && ! -L $LFS/usr/lib64 ]] || fail 'Unexpected temporary tools or usr/lib64 in Chapter 8 target.'
    verify_sources
    # The final Binutils and GCC replace the temporary toolchain in Phase 3.
    # The essential executable paths and ELF interpreter are the same, so
    # retain the proven host readelf checks at each unmounted boundary.
    verify_temporary_system
}

stage_target_file() {
    local source_file=$1 expected_digest=$2 script=${1##*/}
    checkpoint_require_directory "$staged_scripts" 700
    [[ $script =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*\.sh$ && $source_file == /* &&
        -f $source_file && ! -L $source_file && $(file_digest "$source_file") == "$expected_digest" ]] ||
        fail "Invalid or changed staged file: $source_file"
    if exists "$staged_scripts/$script"; then fail "Unexpected staged file: $script"; fi
    install -o root -g root -m 0600 -- "$source_file" "$staged_scripts/$script"
    [[ $(file_digest "$staged_scripts/$script") == "$expected_digest" ]] || fail "Staged file differs from checkout: $script"
}

clear_target_scripts() {
    checkpoint_validate_context
    if exists "$staged_scripts"; then
        checkpoint_require_directory "$staged_scripts" 700
        rm -rf --one-file-system --preserve-root=all -- "$staged_scripts"
    fi
}

run_native_verifier() {
    # Each verifier delegates earlier packages to the preceding phase.
    # Phase 7 adds the final service, process and filesystem tools.
    # Staging verified copies keeps the Windows checkout outside the chroot.
    stage_target_file "$phase1_verifier" "$phase1_verifier_hash"
    stage_target_file "$phase2_verifier" "$phase2_verifier_hash"
    stage_target_file "$phase3_verifier" "$phase3_verifier_hash"
    stage_target_file "$phase4_verifier" "$phase4_verifier_hash"
    stage_target_file "$phase5_verifier" "$phase5_verifier_hash"
    stage_target_file "$phase6_verifier" "$phase6_verifier_hash"
    stage_target_file "$step_verifier" "$step_verifier_hash"
    if [[ ${1:-} == --after-cleanup ]]; then
        stage_target_file "$cleanup_verifier" "$cleanup_verifier_hash"
    fi
    /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
        '/.wisteria-step/verify-phase7.sh' "$@"
}

verify_completed_prefix() {
    local count=$1
    verify_target_boundary
    clear_target_scripts
    mkdir -m 0700 -- "$staged_scripts"
    if [[ ${2:-} == --after-cleanup ]]; then
        run_native_verifier --after-cleanup "${step_ids[@]:0:count}"
    elif (( count == 0 )); then
        run_native_verifier baseline
    else
        run_native_verifier "${step_ids[@]:0:count}"
    fi
    clear_target_scripts
    check_section4_inputs_unchanged
}

verify_symbol_inventory() {
    local actual
    actual=$(section4_symbol_digest)
    [[ $actual == "$symbols_hash" ]] || fail 'The installed native binary inventory changed during cleanup.'
    printf 'Verified native ELF and archive inventory SHA-256: %s\n' "$actual"
}

verify_final_system() {
    # All package probes run again in a fresh chroot. The cleanup check
    # runs last. Compare file contents only after every mount is gone.
    verify_completed_prefix "$implemented_steps" --after-cleanup
    verify_target_boundary
    verify_symbol_inventory
    check_section4_inputs_unchanged
}

finalize_system() {
    local attempt_log
    [[ $stage == building && $active_step == none && $completed == "$implemented_steps" ]] ||
        fail 'Expected a verified, inactive 80-package receipt.'
    note 'Retaining installed debugging symbols and skipping the optional §8.84 stripping pass.'
    symbols_hash=$(section4_symbol_digest)
    [[ $symbols_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Missing native binary inventory digest.'
    note "Pre-cleanup native ELF and archive inventory SHA-256: $symbols_hash"
    check_section4_inputs_unchanged

    # The original receipt is still valid until the archive is durable.
    # Publish the cleanup intent before any deletion. An interruption
    # anywhere after that point restores the entire pre-cleanup rootfs.
    checkpoint_hash=$(checkpoint_create 2> >(tee -a -- "$stage_log" >&2))
    [[ $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Checkpoint did not return a valid digest.'
    stage=cleaning
    active_step=$cleanup_id
    write_state
    attempt_log=$(mktemp "$logs_dir/$cleanup_id.XXXXXXXX.log")
    note "Cleanup attempt log: $attempt_log"
    mkdir -m 0700 -- "$staged_scripts"
    stage_target_file "$cleanup_recipe" "$cleanup_recipe_hash"
    /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
        '/.wisteria-step/cleanup.sh' 2>&1 | tee -a -- "$attempt_log"
    verify_final_system 2>&1 | tee -a -- "$attempt_log"

    # A crash after the ready receipt is durable only requires verification
    # and disposal of the obsolete archive. Never repeat a committed cleanup.
    sync -f -- "$LFS"
    stage=ready
    active_step=none
    checkpoint_hash=none
    write_state
    checkpoint_discard 2>&1 | tee -a -- "$stage_log"
    note 'Section 4 Phase 8 complete. Verified all 80 packages, retained debugging symbols and final cleanup.'
}

# Detailed test suite artifacts are separate from the recipe console log.
# Once the private chroot exits, copy them outside rootfs before any source
# cleanup rollback. Require the reserved staging directory and ordinary,
# root-owned report files, so copying cannot follow arbitrary target links.
collect_test_results() {
    local destination=$1 reports=$staged_scripts/test-results unexpected
    local glibc_build=$LFS/sources/glibc-2.44/build result output source_tree
    checkpoint_validate_context
    if ! exists "$reports"; then return 0; fi
    checkpoint_require_directory "$staged_scripts" 700
    checkpoint_require_directory "$reports" 700
    checkpoint_require_directory "$destination" 700
    unexpected=$(find -P "$reports" -xdev \( ! -type d -a ! -type f -o ! -uid 0 \) -print -quit)
    [[ -z $unexpected ]] || fail "Unexpected test artifact: $unexpected"
    if exists "$destination/test-results"; then fail 'A test report destination already exists.'; fi
    mkdir -m 0700 -- "$destination/test-results"
    cp -a -- "$reports/." "$destination/test-results/"

    # An abrupt interruption can happen before Glibc's test helper has
    # archived its detailed results. Save any results already on disk and
    # the corresponding failed test output while the source tree exists.
    # Physical find traversal avoids following links out of that tree.
    if [[ $active_step == 08-05-glibc ]] && exists "$glibc_build" &&
        ! grep -Eq '^decision=(accepted|review-required)$' "$reports/glibc/status.txt" 2>/dev/null; then
        [[ -d $glibc_build && ! -L $glibc_build && $(realpath -e -- "$glibc_build") == "$glibc_build" &&
            $(stat -c '%u:%g' -- "$glibc_build") == 0:0 ]] || fail 'Unexpected interrupted Glibc build directory.'
        mkdir -m 0700 -- "$destination/interrupted-glibc"
        (
            cd -- "$glibc_build"
            find -P . -xdev -type f \( -name '*.test-result' -o -name '*tests.sum' -o -name config.log \) \
                -exec cp --parents -t "$destination/interrupted-glibc" -- {} +
            find -P . -xdev -type f -name '*.test-result' -print0 |
                while IFS= read -r -d '' result; do
                    if grep -Eq '^FAIL: |^XPASS: ' "$result"; then
                        output=${result%.test-result}.out
                        if [[ -f $output && ! -L $output ]]; then
                            cp --parents -- "$output" "$destination/interrupted-glibc"
                        fi
                    fi
                done
        )
    fi

    # Later suites write their console logs directly into test-results.
    # If a recipe stopped before cleaning up its source tree, also save
    # any native harness reports (Automake, DejaGNU including parallel GCC
    # shards, Meson, Gawk residual output, and configure logs). This keeps
    # diagnostics produced before an abrupt interruption
    # even if the recipe had not copied them into staging yet.
    if [[ $active_step != none ]] && (( completed >= 3 && completed < implemented_steps )); then
        source_tree=$LFS/sources/${source_dirs[completed]}
        if exists "$source_tree"; then
            [[ -d $source_tree && ! -L $source_tree && $(realpath -e -- "$source_tree") == "$source_tree" ]] ||
                fail 'Unexpected interrupted package source directory.'
            mkdir -m 0700 -- "$destination/partial-native-results"
            (
                cd -- "$source_tree"
                find -P . -xdev -type f \( -name '*.log' -o -name '*.trs' -o -name '*.sum' -o \
                    -name '*.log.sep' -o -name '*.sum.sep' -o -path './test/_*' -o -path './test/X_*' -o \
                    -name 'testlog*.txt' -o -name 'testlog*.json' -o -name 'testlog*.xml' -o \
                    -path './src/testdir/test_result.log' -o -path './src/testdir/messages' -o \
                    -path './src/testdir/*.res' -o -path './tests/testsuite.dir/*' -o \
                    -path './build/tests/*.ok' -o -path './build/tests/*.failed' -o \
                    -path './build/tests/*.out' -o -path './build/tests/*.diff' -o \
                    -path './tests/output/*' -o -path './tests/diff/*' \) \
                    -exec cp --parents -t "$destination/partial-native-results" -- {} +
                # Gperf's check target compares generated output files
                # directly against expected files. Keep the pairs already
                # present if its test run is interrupted.
                if [[ $active_step == 08-42-gperf ]]; then
                    find -P . -xdev -type f \( -path './tests/*.out' -o -path './tests/*.exp' \) \
                        -exec cp --parents -t "$destination/partial-native-results" -- {} +
                fi
            )
        fi
    fi
    sync -f -- "$destination"
    printf 'Preserved test results: %s\n' "$destination/test-results"
}

if [[ $checkpoint_section == section5 ]]; then
    # Keep the lock and all validated handoff inputs. Never enter the
    # Chapter 8 code that publishes its receipt or discards its checkpoint.
    source "$script_dir/section5-shell.sh"
    exit 0
fi
if [[ $mode == restore ]]; then
    # Restoring Chapter 7 is distinct from an ordinary package retry. Save
    # any detailed test evidence, then archive the current receipt before
    # publishing the reset marker that clears all Chapter 8 progress.
    if [[ $stage != restoring-bootstrap ]]; then
        if exists "$LFS/.wisteria-step/test-results"; then
            recovery_logs=$(mktemp -d "$logs_dir/reset-evidence.XXXXXXXX")
            collect_test_results "$recovery_logs" 2>&1 | tee -a -- "$stage_log"
        fi
        if [[ $state_exists == true ]]; then
            history=$(mktemp "$logs_dir/section4-before-restore.XXXXXXXX.state")
            cat -- "$state_file" > "$history"
            sync -f -- "$history"
            note "Previous Section 4 receipt saved at $history."
        fi
        stage=restoring-bootstrap
        completed_records=()
        completed=0
        active_step=none
        checkpoint_hash=none
        write_state
    fi
    restore_bootstrap_backup 2>&1 | tee -a -- "$stage_log"
    verify_target_boundary 2>&1 | tee -a -- "$stage_log"
    check_section4_inputs_unchanged
    checkpoint_discard 2>&1 | tee -a -- "$stage_log"
    sync -f -- "$LFS"
    stage=building
    write_state
    note 'Chapter 7 backup restored and Chapter 8 progress reset; use build-system.ps1 to rebuild.'
    exit 0
fi

if [[ $state_exists == false ]]; then
    # Prove the first Chapter 8 target exactly matches the permanent archive
    # before even staging a native smoke probe. After this receipt is
    # published, Chapter 8 may modify the target and earlier runners stop.
    verify_bootstrap_target 2>&1 | tee -a -- "$stage_log"
    verify_target_boundary 2>&1 | tee -a -- "$stage_log"
    check_section4_inputs_unchanged
    write_state
fi

/usr/bin/unshare --mount --propagation private --pid --fork --kill-child /usr/bin/true 2>&1 | tee -a -- "$stage_log"
if [[ $stage == ready ]]; then
    verify_final_system 2>&1 | tee -a -- "$stage_log"
    checkpoint_discard 2>&1 | tee -a -- "$stage_log"
    note 'Section 4 already finalized. Verified all 80 packages and cleanup.'
    exit 0
fi

if [[ $active_step != none ]]; then
    # Preserve any test reports left by an interrupted wrapper before
    # replacing its target. If a prior restoration was interrupted the
    # live directory may already be displaced; its logs were saved earlier.
    if exists "$LFS/.wisteria-step/test-results"; then
        recovery_logs=$(mktemp -d "$logs_dir/$active_step-recovery.XXXXXXXX")
        collect_test_results "$recovery_logs" 2>&1 | tee -a -- "$stage_log"
    fi
    note "Recovering interrupted step $active_step from its checkpoint."
    checkpoint_restore "$checkpoint_hash" 2>&1 | tee -a -- "$stage_log"
    if exists "$staged_scripts"; then fail 'Restored checkpoint unexpectedly contains staged scripts.'; fi
fi
verify_completed_prefix "$completed" 2>&1 | tee -a -- "$stage_log"
if [[ $active_step != none ]]; then
    if [[ $stage == cleaning ]]; then
        verify_symbol_inventory 2>&1 | tee -a -- "$stage_log"
        stage=building
        symbols_hash=none
    fi
    active_step=none
    checkpoint_hash=none
    write_state
fi
checkpoint_discard 2>&1 | tee -a -- "$stage_log"

# Keep ordinary package runs at their requested boundary. In particular,
# a package-only rerun can recover an interrupted cleanup without deleting
# the restored tester account or temporary files again.
if [[ $mode == finalize ]]; then
    finalize_system
    exit 0
fi

# Build each package using current native tools. A critical test or native
# verification failure leaves its active checkpoint and attempt logs. Only
# after all operations, including mount teardown, source cleanup and a
# fresh-shell smoke check, can its completed record be published.
while (( completed < stop_after )); do
    step=${step_ids[completed]}
    archive=${archives[completed]}
    source_dir=${source_dirs[completed]}
    recipe=${recipes[completed]}
    recipe_hash=${recipe_hashes[completed]}
    check_section4_inputs_unchanged
    note "Starting $step ($((completed + 1))/${#step_ids[@]})."
    checkpoint_hash=$(checkpoint_create 2> >(tee -a -- "$stage_log" >&2))
    [[ $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Checkpoint did not return a valid digest.'
    active_step=$step
    write_state

    attempt_dir=$(mktemp -d "$logs_dir/$step.XXXXXXXX")
    attempt_log=$attempt_dir/build.log
    note "Recipe and test log directory: $attempt_dir"
    mkdir -m 0700 -- "$staged_scripts"
    stage_target_file "$step_runner" "$step_runner_hash"
    stage_target_file "$recipe" "${recipe_file_hashes[completed]}"
    case $step in
        08-05-glibc) stage_target_file "$glibc_tests" "$glibc_tests_hash" ;;
        08-22-binutils) stage_target_file "$binutils_tests" "$binutils_tests_hash" ;;
        08-32-gcc) stage_target_file "$gcc_tests" "$gcc_tests_hash" ;;
        08-55-flit-core|08-56-packaging|08-57-wheel|08-58-setuptools|08-59-meson|08-76-jinja2)
            stage_target_file "$python_wheel" "$python_wheel_hash" ;;
    esac
    if uses_phase6_tests "$step"; then
        stage_target_file "$phase6_tests" "$phase6_tests_hash"
    fi
    started_at=$SECONDS
    # Capture the worker's result so detailed test artifacts are preserved
    # even when an individual recipe or test stops with a nonzero status.
    # The separate target Bash still has normal errexit semantics.
    build_status=0
    if /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
        '/.wisteria-step/run-system-build-step.sh' "$step" "$archive" "$source_dir" "${recipe##*/}" \
        2>&1 | tee -a -- "$attempt_log"; then
        build_status=0
    else
        build_status=$?
    fi
    collect_test_results "$attempt_dir" 2>&1 | tee -a -- "$attempt_log"
    if (( build_status != 0 )); then
        fail "Package $step stopped (exit $build_status). Check $attempt_dir; the checkpoint is retained."
    fi
    run_native_verifier "$step" 2>&1 | tee -a -- "$attempt_log"
    clear_target_scripts
    verify_target_boundary 2>&1 | tee -a -- "$attempt_log"

    if (( completed + 1 == 3 || completed + 1 == 19 || completed + 1 == 30 ||
          completed + 1 == 46 || completed + 1 == 57 || completed + 1 == 72 ||
          completed + 1 == implemented_steps )); then
        # Recheck the whole installed prefix before publishing each phase's
        # final receipt, including all 80 packages after E2fsprogs.
        verify_completed_prefix "$((completed + 1))" 2>&1 | tee -a -- "$attempt_log"
    fi
    checkpoint_validate_context
    check_section4_inputs_unchanged
    sync -f -- "$LFS"
    completed_records+=("completed=$step $recipe_hash")
    completed=$((completed + 1))
    active_step=none
    checkpoint_hash=none
    write_state
    checkpoint_discard 2>&1 | tee -a -- "$stage_log"
    note "Committed completed package $step ($completed/${#step_ids[@]}) in $((SECONDS - started_at)) seconds."
done

if (( completed == implemented_steps )); then
    note "Section 4 Phase 7 complete ($completed/${#step_ids[@]} packages). Use finish-system.ps1 for Phase 8 cleanup."
elif (( completed == 72 )); then
    note "Section 4 Phase 6 complete ($completed/${#step_ids[@]} packages); system utilities, GRUB and Vim verified."
elif (( completed == 57 )); then
    note "Section 4 Phase 5 complete ($completed/${#step_ids[@]} packages); native libraries, Python and Meson verified."
elif (( completed == 46 )); then
    note "Section 4 Phase 4 complete ($completed/${#step_ids[@]} packages); terminal, language and build tools verified."
elif (( completed == 30 )); then
    note "Section 4 Phase 3 complete ($completed/${#step_ids[@]} packages); final native toolchain and supporting libraries verified."
elif (( completed == 19 )); then
    note "Section 4 Phase 2 complete ($completed/${#step_ids[@]} packages); final data, libraries and toolchain test infrastructure verified."
elif (( completed == 3 )); then
    note "Section 4 Phase 1 complete ($completed/${#step_ids[@]} packages); final Glibc and the native environment verified."
else
    note "Section 4 paused at $completed/${#step_ids[@]} packages; rerun build-system.ps1 to continue."
fi

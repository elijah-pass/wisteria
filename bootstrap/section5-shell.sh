#!/bin/bash
# LFS 13.1-systemd Chapter 9 and the handoff to §11.1. The locked runner
# has checked the Chapter 8 receipt, its recipe hashes and the Chapter 7 backup.
[[ ${BASH_SOURCE[0]} != "$0" && ( ${mode:-} == configure || ${mode:-} == verify-chapter9 ||
    ${mode:-} == set-release || ${mode:-} == acceptance ) &&
    ${checkpoint_section:-} == section5 &&
    ${stage:-} == ready && ${release:-} == 13.1-systemd ]] || {
    printf '%s\n' 'Use configure-system.ps1 after completing Chapter 8.' >&2
    exit 1
}

shell_state=$build_dir/section5.state
shell_tmp=$build_dir/.section5.state.tmp
release_state=$build_dir/section5-release.state
release_tmp=$build_dir/.section5-release.state.tmp
chapter8_hash=$(file_digest "$state_file")
shell_recipes=(locale.sh inputrc.sh etcshells.sh)
shell_scripts=("${shell_recipes[@]}" verify-shell.sh)
shell_files=(locale.conf profile inputrc shells)
declare -A script_hashes=()

# Bind the transaction to both the ordered recipes and the verifier. The
# final hash covers the actual installed bytes, including profile comments.
for script in "${shell_scripts[@]}"; do
    script_hashes[$script]=$(file_digest "$profile_dir/chapter09/$script")
done
inputs_hash=$(for script in "${shell_scripts[@]}"; do
    printf '%s %s\n' "$script" "${script_hashes[$script]}"
done | sha256sum)
inputs_hash=${inputs_hash%% *}

shell_files_digest() {
    local file digest
    for file in "${shell_files[@]}"; do
        [[ -f $LFS/etc/$file && ! -L $LFS/etc/$file &&
            $(stat -c '%a:%u:%g:%h' -- "$LFS/etc/$file") == 644:0:0:1 ]] ||
            fail "Unexpected target file: /etc/$file"
    done
    digest=$(cd "$LFS/etc" && sha256sum -- "${shell_files[@]}" | sha256sum) ||
        fail 'Could not fingerprint the shell configuration.'
    printf '%s\n' "${digest%% *}"
}

publish_section5_state() {
    local destination=$1 temporary=$2
    shift 2
    # Write a private sibling, flush it, then atomically replace the receipt.
    # A crash leaves either the previous complete record or the new one.
    checkpoint_validate_context
    if exists "$temporary"; then checkpoint_require_file "$temporary"; fi
    if exists "$destination"; then checkpoint_require_file "$destination"; fi
    (
        umask 077
        printf '%s\n' "$@" > "$temporary"
    )
    checkpoint_require_file "$temporary"
    sync -- "$temporary"
    mv -fT -- "$temporary" "$destination"
    sync -f -- "$destination"
}

publish_shell_state() {
    publish_section5_state "$shell_state" "$shell_tmp" "stage=$1" "release=$release" \
        "section4-sha256=$chapter8_hash" "inputs-sha256=$inputs_hash" "checkpoint-sha256=$2" "files-sha256=$3"
}

run_shell_script() {
    local script=$1
    # Each script gets a fresh chroot. Only the verifier starts login
    # shells, so the configuration cannot affect the next recipe.
    note "Chapter 9: $script"
    stage_target_file "$profile_dir/chapter09/$script" "${script_hashes[$script]}"
    /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
        "/.wisteria-step/$script" 2>&1 | tee -a -- "$stage_log"
}

check_shell_inputs_unchanged() {
    local script
    check_section4_inputs_unchanged
    [[ $(file_digest "$state_file") == "$chapter8_hash" ]] || fail 'The Chapter 8 receipt changed.'
    for script in "$@"; do
        [[ $(file_digest "$profile_dir/chapter09/$script") == "${script_hashes[$script]}" ]] ||
            fail "Changed Chapter 9 input: $script"
    done
}

verify_chapter9() {
    local script
    # The new verifier checks the other sections independently of the
    # four inputs already recorded in the shell transaction.
    script_hashes[verify-chapter9.sh]=$(file_digest "$profile_dir/chapter09/verify-chapter9.sh")
    for script in verify-chapter9.sh verify-shell.sh; do
        note "Chapter 9 read-only check: $script"
        /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
            "/.wisteria-step/$script" --read-only "${script_hashes[$script]}" 2>&1 | tee -a -- "$stage_log"
    done
    verify_target_boundary 2>&1 | tee -a -- "$stage_log"
    check_shell_inputs_unchanged "${shell_scripts[@]}" verify-chapter9.sh
    [[ $(file_digest "$shell_state") == "$receipt_hash" && ${receipt[5]} == "files-sha256=$(shell_files_digest)" ]] ||
        fail 'The Section 5 receipt or shell configuration changed during verification.'
    note "Verified Chapter 9 for $build_name. Configuration SHA-256: ${receipt[5]#files-sha256=}"
}

# Never evaluate receipt contents as shell code. An interrupted restore can
# leave rootfs temporarily absent, so handle the active record before probing it.
# The two transactions share one archive. Only the operation that owns an
# active checkpoint may restore it or remove it.
if [[ $mode != set-release ]]; then
    if exists "$release_tmp"; then fail 'Resume the pending release metadata step with set-release.ps1.'; fi
    if exists "$release_state"; then
        checkpoint_require_file "$release_state"
        [[ $(head -n 1 -- "$release_state") == stage=ready ]] ||
            fail 'Resume the pending release metadata step with set-release.ps1.'
    fi
fi
shell_stage=new
if exists "$shell_tmp"; then checkpoint_require_file "$shell_tmp"; fi
if exists "$shell_state"; then
    checkpoint_require_file "$shell_state"
    mapfile -t receipt < "$shell_state"
    [[ ${#receipt[@]} == 6 && ${receipt[1]} == "release=$release" &&
        ${receipt[2]} == "section4-sha256=$chapter8_hash" &&
        ${receipt[3]} =~ ^inputs-sha256=[0-9a-f]{64}$ ]] || fail 'Invalid Section 5 handoff.'
    shell_stage=${receipt[0]#stage=}
    case ${receipt[0]} in
        stage=applying)
            [[ $mode == configure ]] || fail 'Resume the interrupted configuration with configure-system.ps1 first.'
            if exists "$release_state"; then fail 'Unexpected release receipt beside an active shell checkpoint.'; fi
            [[ ${receipt[4]} =~ ^checkpoint-sha256=[0-9a-f]{64}$ && ${receipt[5]} == files-sha256=none ]] ||
                fail 'Invalid active shell checkpoint.'
            note 'Recovering the interrupted shell configuration.'
            checkpoint_restore "${receipt[4]#checkpoint-sha256=}" 2>&1 | tee -a -- "$stage_log"
            ;;
        stage=ready)
            [[ ${receipt[3]} == "inputs-sha256=$inputs_hash" && ${receipt[4]} == checkpoint-sha256=none &&
                ${receipt[5]} =~ ^files-sha256=[0-9a-f]{64}$ ]] || fail 'Invalid or changed completed shell configuration.'
            ;;
        *) fail 'Unexpected Section 5 stage.' ;;
    esac
fi

if [[ $mode != configure ]] || exists "$release_state"; then
    [[ $shell_stage == ready ]] || fail 'Run configure-system.ps1 before continuing Section 5.'
    receipt_hash=$(file_digest "$shell_state")
fi
if [[ $mode == verify-chapter9 || $mode == acceptance ]]; then
    # A check must never repair, discard or finish a pending transaction.
    for entry in "$shell_tmp" "$build_dir/section5-checkpoint.tar" "$build_dir/.section5-checkpoint.tar.tmp" \
        "$build_dir/.section5-restore" "$build_dir/.section5-dirty" "$staged_scripts"; do
        if exists "$entry"; then fail "Unfinished Section 5 operation: $entry"; fi
    done
fi
if [[ $mode == set-release || $mode == acceptance ]]; then
    if exists "$shell_tmp"; then fail 'Finish the shell configuration before installing release metadata.'; fi
    source "$script_dir/section5-release.sh"
    prepare_release
fi

verify_target_boundary 2>&1 | tee -a -- "$stage_log"
verify_symbol_inventory 2>&1 | tee -a -- "$stage_log"
if [[ $shell_stage == ready ]]; then
    [[ ${receipt[5]} == "files-sha256=$(shell_files_digest)" ]] || fail 'The installed shell configuration changed.'
    if [[ $mode != configure ]]; then
        verify_chapter9
        if [[ $mode == set-release || $mode == acceptance ]]; then finish_release; fi
        if [[ $mode == acceptance ]]; then
            # Verify the finished target under the same lock as Chapter 9
            # and §11.1. Only the temporary overlay can receive probe files.
            source "$script_dir/acceptance-inputs.sh"
            check_acceptance_inputs
            cat "$build_dir/logs/acceptance-inputs" | tee -a -- "$stage_log"
            probe=$profile_dir/acceptance/probe.sh
            probe_hash=$(file_digest "$probe")
            /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
                /.wisteria-step/probe.sh --read-only "$probe_hash" 2>&1 | tee -a -- "$stage_log"
            checkpoint_validate_context
            if exists "$staged_scripts"; then fail 'Unexpected staging directory after the probe.'; fi
            [[ $(file_digest "$probe") == "$probe_hash" ]] || fail 'The acceptance probe changed during execution.'
            check_acceptance_inputs
            note "Verified acceptance for $build_name."
        fi
        return 0
    fi
    # A killed verifier can leave its staged copy and temporary home.
    # Refuse unrelated entries before clearing that reserved directory.
    if exists "$staged_scripts"; then
        checkpoint_require_directory "$staged_scripts" 700
        for entry in "$staged_scripts"/*; do
            case ${entry##*/} in
                verify-shell.sh|shell-check.????????) ;;
                *) fail "Unexpected verifier remnant: $entry" ;;
            esac
        done
        clear_target_scripts
    fi
else
    # Refuse existing settings before opening a transaction. A retry after
    # restoration must also start with all four paths absent.
    for file in "${shell_files[@]}"; do
        if exists "$LFS/etc/$file"; then fail "Refusing to replace /etc/$file."; fi
    done
    if exists "$staged_scripts"; then fail "Unexpected staging directory: $staged_scripts"; fi
    if [[ $shell_stage == new ]]; then
        # A crash before the active receipt was published can leave a
        # partial archive. No target writes were allowed at that point.
        checkpoint_discard
        shell_checkpoint=$(checkpoint_create 2> >(tee -a -- "$stage_log" >&2))
    else
        # Keep the verified archive across retries. Never leave an active
        # receipt pointing at an archive that has already been removed.
        shell_checkpoint=${receipt[4]#checkpoint-sha256=}
    fi
    publish_shell_state applying "$shell_checkpoint" none
fi

mkdir -m 0700 -- "$staged_scripts"
if [[ $shell_stage != ready ]]; then
    for script in "${shell_recipes[@]}"; do
        run_shell_script "$script"
    done
fi
run_shell_script verify-shell.sh
clear_target_scripts
verify_target_boundary 2>&1 | tee -a -- "$stage_log"
check_shell_inputs_unchanged "${shell_scripts[@]}"
files_hash=$(shell_files_digest)
if [[ $shell_stage == ready ]]; then
    [[ ${receipt[5]} == "files-sha256=$files_hash" ]] || fail 'The shell configuration changed during verification.'
else
    sync -f -- "$LFS"
    publish_shell_state ready none "$files_hash"
fi
checkpoint_discard
note "Verified §§9.7–9.9 for $build_name. Configuration SHA-256: $files_hash"

#!/bin/bash
# LFS 13.1-systemd §11.1. The Section 5 runner calls prepare_release
# before probing rootfs and finish_release after fresh Chapter 9 checks.
[[ ${BASH_SOURCE[0]} != "$0" && ( ${mode:-} == set-release || ${mode:-} == acceptance ) && ${checkpoint_section:-} == section5 &&
    ${shell_stage:-} == ready && ${release:-} == 13.1-systemd && ${codename:-} =~ ^[a-z][a-z0-9-]{0,31}$ ]] || {
    printf '%s\n' 'Use set-release.ps1 after completing Chapter 9.' >&2
    exit 1
}

release_recipe=$profile_dir/chapter11/release.sh
release_recipe_hash=$(file_digest "$release_recipe")
release_stage=new
release_files=(lfs-release lsb-release os-release)

publish_release_state() {
    # Keep the shell receipt intact. The new receipt binds this operation
    # to the verified shell configuration, recipe and chosen codename.
    publish_section5_state "$release_state" "$release_tmp" "stage=$1" "release=$release" \
        "codename=$codename" "section5-sha256=$receipt_hash" "recipe-sha256=$release_recipe_hash" \
        "checkpoint-sha256=$2" "files-sha256=$3"
}

prepare_release() {
    # Acceptance may only read a completed release. It cannot trigger
    # recovery, install missing files or discard an active checkpoint.
    if [[ $mode == acceptance ]]; then
        checkpoint_require_file "$release_state"
        [[ $(head -n 1 -- "$release_state") == stage=ready ]] || fail 'Acceptance requires completed release metadata.'
    fi
    if exists "$release_tmp"; then checkpoint_require_file "$release_tmp"; fi
    if ! exists "$release_state"; then return 0; fi
    checkpoint_require_file "$release_state"
    mapfile -t release_record < "$release_state"
    [[ ${#release_record[@]} == 7 && ${release_record[1]} == "release=$release" &&
        ${release_record[2]} == "codename=$codename" && ${release_record[3]} == "section5-sha256=$receipt_hash" &&
        ${release_record[4]} =~ ^recipe-sha256=[0-9a-f]{64}$ ]] ||
        fail 'Release receipt differs from this build or codename. Use the original codename to resume.'
    case ${release_record[0]} in
        stage=applying)
            # A failed restore can leave rootfs missing between renames.
            # Authenticate the archive and recover before inspecting it.
            [[ ${release_record[5]} =~ ^checkpoint-sha256=[0-9a-f]{64}$ &&
                ${release_record[6]} == files-sha256=none ]] || fail 'Invalid active release checkpoint.'
            release_stage=applying
            release_checkpoint=${release_record[5]#checkpoint-sha256=}
            note 'Restoring the pre-release checkpoint.'
            checkpoint_restore "$release_checkpoint" 2>&1 | tee -a -- "$stage_log"
            ;;
        stage=ready)
            if exists "$release_tmp"; then fail 'Unexpected temporary receipt beside a completed release.'; fi
            [[ ${release_record[4]} == "recipe-sha256=$release_recipe_hash" &&
                ${release_record[5]} == checkpoint-sha256=none &&
                ${release_record[6]} =~ ^files-sha256=[0-9a-f]{64}$ ]] || fail 'Invalid or changed completed release inputs.'
            release_stage=ready
            ;;
        *) fail 'Unexpected release stage.' ;;
    esac
}

finish_release() {
    local file digest
    # Reject a pre-existing identity before saving a multi-gigabyte
    # archive. The chroot recipe repeats these checks at the write boundary.
    if [[ $release_stage != ready ]]; then
        [[ -f $LFS/etc/os-release && ! -L $LFS/etc/os-release &&
            $(stat -c '%a:%u:%g:%h' -- "$LFS/etc/os-release") == 644:0:0:1 ]] ||
            fail 'Unexpected Chapter 8 os-release file.'
        printf '%s\n' 'NAME="Linux From Scratch"' | cmp -s - "$LFS/etc/os-release" ||
            fail 'Expected the Chapter 8 os-release placeholder.'
        for file in lfs-release lsb-release; do
            if exists "$LFS/etc/$file"; then fail "Refusing to replace /etc/$file."; fi
        done
        if [[ $release_stage == new ]]; then
            # An interruption before publication can leave an unused archive.
            # Once applying, retain the original archive across every retry.
            checkpoint_discard
            release_checkpoint=$(checkpoint_create 2> >(tee -a -- "$stage_log" >&2))
        fi
        publish_release_state applying "$release_checkpoint" none
        note "Installing §11.1 metadata for $codename."
        mkdir -m 0700 -- "$staged_scripts"
        stage_target_file "$release_recipe" "$release_recipe_hash"
        /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
            /.wisteria-step/release.sh --install "$codename" 2>&1 | tee -a -- "$stage_log"
        clear_target_scripts
    fi

    # Use a fresh read-only view for the final check and for every rerun.
    # The verifier compares the exact bytes and never sources os-release.
    /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
        /.wisteria-step/release.sh --read-only "$release_recipe_hash" --verify "$codename" 2>&1 | tee -a -- "$stage_log"
    verify_target_boundary 2>&1 | tee -a -- "$stage_log"
    check_shell_inputs_unchanged "${shell_scripts[@]}" verify-chapter9.sh
    [[ $(file_digest "$release_recipe") == "$release_recipe_hash" &&
        $(file_digest "$shell_state") == "$receipt_hash" && ${receipt[5]} == "files-sha256=$(shell_files_digest)" ]] ||
        fail 'The release recipe or Chapter 9 handoff changed.'
    digest=$(cd "$LFS/etc" && sha256sum -- "${release_files[@]}" | sha256sum) ||
        fail 'Could not fingerprint the release metadata.'
    digest=${digest%% *}
    if [[ $release_stage == ready ]]; then
        [[ ${release_record[6]} == "files-sha256=$digest" ]] || fail 'The installed release metadata changed.'
    else
        sync -f -- "$LFS"
        publish_release_state ready none "$digest"
    fi
    if [[ $mode == set-release ]]; then checkpoint_discard; fi
    note "Verified §11.1 for $build_name. Release metadata SHA-256: $digest"
}

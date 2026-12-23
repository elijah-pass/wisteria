#!/bin/bash
# Section 3, Phase 3: LFS 13.1-systemd §7.15. Sourced by the host runner
# after acquiring the workspace lock and validating the named build.
[[ ${mode:-} == finalize && ${BASH_SOURCE[0]} != "$0" ]] || {
    printf '%s\n' 'Use finish-bootstrap.ps1 to complete Chapter 7.' >&2
    exit 1
}

# Validate the entire package plan and all eight records using exactly the
# same parser as Phase 2. Keep the original Phase 1 fingerprint intact.
source "$script_dir/section3-package-state.sh"
source "$script_dir/section3-backup.sh"

cleanup_id=07-15-cleanup
cleanup_recipe=$recipe_dir/cleanup.sh
cleanup_verifier=$recipe_dir/verify-cleanup.sh
cleanup_recipe_hash=$(file_digest "$cleanup_recipe")
cleanup_verifier_hash=$(file_digest "$cleanup_verifier")
# Like Phase 1, this completed operation fingerprints both its recipe and
# the native verification script. The package receipt prefix is unchanged.
cleanup_digest=$(printf '%s\n' "cleanup.sh $cleanup_recipe_hash" "verify-cleanup.sh $cleanup_verifier_hash" | sha256sum)
cleanup_digest=${cleanup_digest%% *}
expected_cleanup="completed=$cleanup_id $cleanup_digest"
[[ $cleanup_digest =~ ^[0-9a-f]{64}$ ]] || fail 'Could not fingerprint Chapter 7 cleanup.'

# Cleanup is a transaction using the rolling backup, followed by a separate
# durable backup publication state. Before cleanup completes the receipt
# has only its original 17 records. Once cleanup is committed, the rootfs
# must remain clean and any failed backup can be retried without replaying it.
case $stage in
    packages-ready)
        [[ ${#recorded[@]} == "$package_record_limit" && $active_step == none && $checkpoint_hash == none ]] ||
            fail 'Expected a complete, inactive Chapter 7 package receipt.'
        ;;
    cleaning)
        [[ ${#recorded[@]} == "$package_record_limit" ]] || fail 'Unexpected completed records during cleanup.'
        if [[ $active_step == none ]]; then
            [[ $checkpoint_hash == none ]] || fail 'Inactive cleanup contains a checkpoint fingerprint.'
        else
            [[ $active_step == "$cleanup_id" && $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] ||
                fail 'Invalid active cleanup checkpoint.'
        fi
        ;;
    backing-up|ready)
        [[ ${#recorded[@]} -ge $((package_record_limit + 1)) &&
            ${recorded[package_record_limit]} == "$expected_cleanup" &&
            $active_step == none && $checkpoint_hash == none ]] ||
            fail 'The completed cleanup fingerprint or checkpoint fields differ from the expected receipt.'
        cleanup_record=$expected_cleanup
        if [[ $stage == backing-up ]]; then
            [[ ${#recorded[@]} == $((package_record_limit + 1)) ]] || fail 'An uncommitted backup has unexpected receipt fields.'
        else
            [[ ${#recorded[@]} == $((package_record_limit + 2)) &&
                ${recorded[package_record_limit+1]} == backup-sha256=* ]] || fail 'The ready receipt lacks an exact backup fingerprint.'
            backup_hash=${recorded[package_record_limit+1]#backup-sha256=}
            [[ $backup_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Invalid permanent backup fingerprint.'
        fi
        ;;
    *) fail 'Complete Phase 2 before finalizing Chapter 7.' ;;
esac

check_finalize_inputs_unchanged() {
    check_package_inputs_unchanged
    [[ $(file_digest "$cleanup_recipe") == "$cleanup_recipe_hash" &&
        $(file_digest "$cleanup_verifier") == "$cleanup_verifier_hash" ]] ||
        fail 'The Chapter 7 cleanup or verification recipe changed during execution.'
}

verify_cleaned_target() {
    local directory remaining
    # These checks run from Debian without changing the target. The native
    # cleanup verifier has already tested the compiler and packages inside
    # the chroot. Avoid staging new files after cleanup commits: the backup
    # compares the exact unmounted filesystem, including directory metadata.
    checkpoint_validate_context
    verify_ownership absent
    for directory in usr/share/{info,man,doc} dev proc sys run; do
        checkpoint_require_directory "$LFS/$directory" 755
        remaining=$(find -P "$LFS/$directory" -mindepth 1 -maxdepth 1 -print -quit)
        [[ -z $remaining ]] || fail "Unexpected content in cleaned directory: $remaining"
    done
    checkpoint_require_directory "$LFS/usr/libexec" 755
    remaining=$(find -P "$LFS/usr/lib" "$LFS/usr/libexec" -xdev -name '*.la' -print -quit)
    [[ -z $remaining ]] || fail "Libtool archive remains after cleanup: $remaining"
    if exists "$staged_scripts"; then
        fail 'Unexpected script staging directory after cleanup.'
    fi
    printf '%s\n' 'Verified cleaned target layout, empty documentation and mount directories, and absent /tools.'
}

if [[ $stage == ready ]]; then
    # A completed backup is immutable. Verify the receipt digest, compressed
    # archive and current clean target without creating a new chroot session
    # or changing any target timestamps through script staging.
    verify_cleaned_target 2>&1 | tee -a -- "$stage_log"
    backup_verify "$backup_hash" 2>&1 | tee -a -- "$stage_log"
    check_finalize_inputs_unchanged
    note "Section 3 already ready for Chapter 8: $LFS"
    return 0
fi

if [[ $stage == packages-ready || $stage == cleaning ]]; then
    # A partially removed /tools or documentation tree cannot be repaired
    # reliably file by file. Restore the whole pre-cleanup checkpoint first,
    # and prove the original eight packages still work before retrying.
    if [[ $active_step != none ]]; then
        note "Recovering interrupted Chapter 7 cleanup from its checkpoint."
        checkpoint_restore "$checkpoint_hash" 2>&1 | tee -a -- "$stage_log"
        if exists "$staged_scripts"; then
            fail 'The restored cleanup checkpoint unexpectedly contains staged scripts.'
        fi
    fi
    verify_package_prefix "$completed_packages" 2>&1 | tee -a -- "$stage_log"
    check_finalize_inputs_unchanged
    if [[ $active_step != none ]]; then
        active_step=none
        checkpoint_hash=none
        write_state
    fi

    checkpoint_discard 2>&1 | tee -a -- "$stage_log"
    if [[ $stage == packages-ready ]]; then
        # Publish the start of Phase 3 before creating its checkpoint. Older
        # launchers will now refuse the build even if checkpointing is stopped.
        stage=cleaning
        write_state
    fi
    note "Starting $cleanup_id."
    checkpoint_hash=$(checkpoint_create 2> >(tee -a -- "$stage_log" >&2))
    [[ $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Checkpoint did not return a valid digest.'
    active_step=$cleanup_id
    write_state

    attempt_log=$(mktemp "$logs_dir/$cleanup_id.XXXXXXXX.log")
    note "Cleanup attempt log: $attempt_log"
    mkdir -m 0700 -- "$staged_scripts"
    stage_target_file "$cleanup_recipe" "$cleanup_recipe_hash"
    /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
        '/.wisteria-step/cleanup.sh' 2>&1 | tee -a -- "$attempt_log"

    # Use fresh chroot sessions to prove the native compiler and all eight
    # additional packages still work without the cross-toolchain or docs.
    stage_target_file "$cleanup_verifier" "$cleanup_verifier_hash"
    /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
        '/.wisteria-step/verify-cleanup.sh' 2>&1 | tee -a -- "$attempt_log"
    verify_staged_packages "$completed_packages" 2>&1 | tee -a -- "$attempt_log"
    clear_target_scripts
    verify_cleaned_target 2>&1 | tee -a -- "$attempt_log"
    check_finalize_inputs_unchanged

    # Commit successful cleanup before dropping its rollback archive. From
    # here on an interruption resumes only the permanent backup operation.
    # Sync the cleaned rootfs before publishing that durable boundary.
    sync -f -- "$LFS"
    stage=backing-up
    cleanup_record=$expected_cleanup
    active_step=none
    checkpoint_hash=none
    write_state
    note 'Committed Chapter 7 cleanup; ready to save the temporary system.'
fi

[[ $stage == backing-up ]] || fail 'Expected committed cleanup before creating the permanent backup.'
verify_cleaned_target 2>&1 | tee -a -- "$stage_log"
# The cleanup receipt is durable. A crash just after publishing it may
# have left the inactive rolling archive, which is now safe to discard.
checkpoint_discard 2>&1 | tee -a -- "$stage_log"
check_finalize_inputs_unchanged
backup_log=$(mktemp "$logs_dir/07-15-backup.XXXXXXXX.log")
note "Backup attempt log: $backup_log"

# Save and compare the verified, unmounted target. This returns the hash
# of a private, synced archive beside rootfs. If publication succeeded but
# the receipt write did not, the next run verifies and adopts that archive.
backup_hash=$(backup_create_or_resume 2> >(tee -a -- "$backup_log" >&2))
[[ $backup_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Backup did not return a valid digest.'
check_finalize_inputs_unchanged
stage=ready
write_state
note "Verified permanent backup: $backup_archive"
note "Backup SHA-256: $backup_hash"
note "Section 3 ready for Chapter 8: $LFS"

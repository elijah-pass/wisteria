#!/bin/bash
# Section 3, Phase 2: build the additional native temporary tools from
# LFS 13.1-systemd §§7.7–7.14. Sourced by prepare-chroot.sh after it has
# validated the named build, previous receipts and inherited workspace lock.
[[ ${mode:-} == packages && ${BASH_SOURCE[0]} != "$0" ]] || {
    printf '%s\n' 'Use build-chroot-tools.ps1 to run Chapter 7 packages.' >&2
    exit 1
}

# Phase 3 must be able to validate these same completed records. Share the
# plan parser and native verification helpers, keeping the build loop here.
source "$script_dir/section3-package-state.sh"

# An active receipt means the package may have partially installed files or
# left an extracted source tree. The earlier rootfs includes neither those
# changes nor the staged scripts. Restore it before any target verification.
if [[ $active_step != none ]]; then
    note "Recovering interrupted package $active_step from its checkpoint."
    checkpoint_restore "$checkpoint_hash" 2>&1 | tee -a -- "$stage_log"
    if exists "$staged_scripts"; then
        fail 'The restored package checkpoint unexpectedly contains staged scripts.'
    fi
fi
verify_package_prefix "$completed_packages" 2>&1 | tee -a -- "$stage_log"
if [[ $active_step != none ]]; then
    # Clearing the active marker only after verification preserves the
    # original checkpoint if restoration or a boundary check fails again.
    active_step=none
    checkpoint_hash=none
    write_state
fi

# An inactive receipt can have a stale checkpoint after interruption before
# a step began or immediately after successful progress publication. The
# generic checkpoint helper removes only the managed archive paths.
checkpoint_discard 2>&1 | tee -a -- "$stage_log"
if [[ $stage == packages-ready ]]; then
    note "Section 3 Phase 2 already complete: $LFS"
    return 0
fi
if [[ $stage == chroot-ready ]]; then
    # This is the durable transition from the original Phase 1 receipt.
    # Once the plan is recorded, all later reruns use the same order.
    stage=building-packages
    write_state
fi

# One transaction covers each package's build, installation, native smoke
# check and source cleanup. Stage scripts and enter the chroot only after
# publishing the active checkpoint. The worker tears down all mounts before
# returning, so the host-side checkpoint never traverses virtual filesystems.
while (( completed_packages < stop_after )); do
    package_id=${package_ids[completed_packages]}
    package_archive=${package_archives[completed_packages]}
    package_source=${package_sources[completed_packages]}
    package_recipe=${package_recipes[completed_packages]}
    recipe_hash=${package_recipe_hashes[completed_packages]}
    check_package_inputs_unchanged
    note "Starting $package_id ($((completed_packages + 1))/${#package_ids[@]})."
    checkpoint_hash=$(checkpoint_create 2> >(tee -a -- "$stage_log" >&2))
    [[ $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Checkpoint did not return a valid digest.'
    active_step=$package_id
    write_state

    attempt_log=$(mktemp "$logs_dir/$package_id.XXXXXXXX.log")
    note "Recipe log: $attempt_log"
    mkdir -m 0700 -- "$staged_scripts"
    stage_target_file "$package_runner" "$package_runner_hash"
    stage_target_file "$package_verifier" "$package_verifier_hash"
    stage_target_file "$package_recipe" "$recipe_hash"
    started_at=$SECONDS
    # Pass each argument separately. The staged wrapper verifies and unpacks
    # the source, sources the package recipe, runs the smoke check and removes
    # the extracted tree. On a failure the attempt log and checkpoint remain.
    /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
        '/.wisteria-step/run-chroot-build-step.sh' "$package_id" "$package_archive" "$package_source" "${package_recipe##*/}" \
        2>&1 | tee -a -- "$attempt_log"
    note "Recipe $package_id finished in $((SECONDS - started_at)) seconds."
    clear_target_scripts
    verify_ownership 2>&1 | tee -a -- "$attempt_log"

    if (( completed_packages + 1 == ${#package_ids[@]} )); then
        # Recheck the entire temporary environment before publishing the
        # boundary that allows Chapter 7 cleanup and backup to begin later.
        verify_package_prefix "${#package_ids[@]}" 2>&1 | tee -a -- "$attempt_log"
        stage=packages-ready
    fi
    checkpoint_validate_context
    check_package_inputs_unchanged
    # Flush the package's installed files before publishing the new receipt.
    # The pre-step checkpoint remains usable if WSL stops before this point.
    sync -f -- "$LFS"
    package_records+=("completed=$package_id $recipe_hash")
    completed_packages=$((completed_packages + 1))
    active_step=none
    checkpoint_hash=none
    write_state
    checkpoint_discard 2>&1 | tee -a -- "$stage_log"
    note "Committed completed package $package_id ($completed_packages/${#package_ids[@]})."
done

if [[ $stage == packages-ready ]]; then
    note "Section 3 Phase 2 complete; ready for Chapter 7 cleanup and backup: $LFS"
else
    note "Section 3 Phase 2 paused at $completed_packages/${#package_ids[@]} packages; rerun build-chroot-tools.ps1 to continue."
fi

#!/bin/bash
# Shared by the Chapter 7 package and finalization runners. Read and verify
# the pinned package plan and completed receipt prefix before either runner
# uses its checkpoints or enters the target. This file performs no builds.
[[ ( ${mode:-} == packages || ${mode:-} == finalize ) && ${BASH_SOURCE[0]} != "$0" ]] || {
    printf '%s\n' 'Source the Chapter 7 package state from its runner.' >&2
    exit 1
}

# The same four fields used in Section 2 are explicit here. Read the plan
# as data and restrict every path component before using it to select a
# source archive or script. Python's archive has an uppercase initial P.
package_plan=$profile_dir/section3-steps.txt
package_plan_hash=$(file_digest "$package_plan")
package_runner=$script_dir/run-chroot-build-step.sh
package_verifier=$recipe_dir/verify-packages.sh
package_runner_hash=$(file_digest "$package_runner")
package_verifier_hash=$(file_digest "$package_verifier")
mapfile -t package_plan_rows < "$package_plan"
[[ ${#package_plan_rows[@]} == 8 ]] || fail 'Expected eight additional Chapter 7 package recipes.'
package_ids=() package_archives=() package_sources=() package_recipes=() package_recipe_hashes=()
declare -A known_packages=()
package_pattern='^(07-(0[789]|1[0-4])-[a-z0-9][a-z0-9+-]*)\|([A-Za-z0-9][A-Za-z0-9._+-]*)\|([A-Za-z0-9][A-Za-z0-9._+-]*)\|(chapter07/[a-z0-9][a-z0-9+-]*\.sh)$'
stop_after=${#package_plan_rows[@]}
for row in "${package_plan_rows[@]}"; do
    [[ $row =~ $package_pattern ]] || fail "Invalid Chapter 7 package plan entry: $row"
    package_id=${BASH_REMATCH[1]}
    package_archive=${BASH_REMATCH[3]}
    package_source=${BASH_REMATCH[4]}
    package_recipe=$profile_dir/${BASH_REMATCH[5]}
    [[ -z ${known_packages[$package_id]+x} ]] || fail "Duplicate Chapter 7 package step: $package_id"
    known_packages[$package_id]=1
    package_ids+=("$package_id")
    package_archives+=("$package_archive")
    package_sources+=("$package_source")
    package_recipes+=("$package_recipe")
    package_recipe_hash=$(file_digest "$package_recipe")
    package_recipe_hashes+=("$package_recipe_hash")
    if [[ $through == "$package_id" ]]; then
        stop_after=${#package_ids[@]}
    fi
done
if [[ -n $through ]]; then
    [[ -n ${known_packages[$through]+x} ]] || fail "Unknown Through step: $through"
fi

# A completed Phase 1 remains the first completion record. Phase 2 adds
# its plan hash followed by an ordered prefix of package records. Phase 3
# requires all eight and validates its own appended cleanup/backup fields.
# Neither stage may reinterpret a different completed recipe.
completed_packages=0
if [[ $stage != chroot-ready ]]; then
    package_record_limit=$((9 + ${#package_ids[@]}))
    if [[ $mode == finalize ]]; then
        package_record_end=$package_record_limit
        [[ ${#recorded[@]} -ge $package_record_end ]] || fail 'Phase 3 requires every Chapter 7 package to be complete.'
    else
        package_record_end=${#recorded[@]}
        [[ $package_record_end -ge 9 && $package_record_end -le $package_record_limit ]] || fail 'Unexpected Phase 2 receipt length.'
    fi
    [[ ${recorded[8]} == "package-plan-sha256=$package_plan_hash" ]] ||
        fail 'The recorded Chapter 7 package plan differs from this checkout.'
    for ((line=9; line<package_record_end; line++)); do
        expected="completed=${package_ids[completed_packages]} ${package_recipe_hashes[completed_packages]}"
        [[ ${recorded[line]} == "$expected" ]] ||
            fail "Completed package ${package_ids[completed_packages]} has a different recipe or receipt."
        package_records+=("$expected")
        completed_packages=$((completed_packages + 1))
    done
    if [[ $mode == finalize ]]; then
        [[ $completed_packages == "${#package_ids[@]}" ]] || fail 'Phase 3 requires every Chapter 7 package to be complete.'
    elif [[ $stage == packages-ready ]]; then
        [[ $completed_packages == "${#package_ids[@]}" && $active_step == none && $checkpoint_hash == none ]] ||
            fail 'Packages-ready receipt is inconsistent with completed recipes.'
    else
        (( completed_packages < ${#package_ids[@]} )) || fail 'All packages committed without a packages-ready receipt.'
        if [[ $active_step == none ]]; then
            [[ $checkpoint_hash == none ]] || fail 'An inactive package receipt contains a checkpoint hash.'
        else
            [[ $active_step == "${package_ids[completed_packages]}" && $checkpoint_hash =~ ^[0-9a-f]{64}$ ]] ||
                fail 'Active package receipt does not match the next planned step.'
        fi
    fi
fi

check_package_inputs_unchanged() {
    local index
    check_inputs_unchanged
    [[ $(file_digest "$package_plan") == "$package_plan_hash" &&
        $(file_digest "$package_runner") == "$package_runner_hash" &&
        $(file_digest "$package_verifier") == "$package_verifier_hash" ]] ||
        fail 'The Chapter 7 package plan, runner or verifier changed during execution.'
    for ((index=0; index<${#package_recipes[@]}; index++)); do
        [[ $(file_digest "${package_recipes[index]}") == "${package_recipe_hashes[index]}" ]] ||
            fail "Chapter 7 recipe changed during execution: ${package_ids[index]}"
    done
}

verify_staged_packages() {
    local count=$1
    if (( count > 0 )); then
        stage_target_file "$package_verifier" "$package_verifier_hash"
        /bin/bash --noprofile --norc "$script_dir/run-in-chroot.sh" "$build_name" "$jobs" "$workspace_lock" \
            '/.wisteria-step/verify-packages.sh' "${package_ids[@]:0:count}"
    fi
}

verify_package_prefix() {
    local count=$1
    # Before Chapter 7 cleanup, verify the original Phase 1 chroot and the
    # installed package prefix. All checks run with the same isolated kernel
    # mounts and native environment used by the package builds.
    verify_ownership
    clear_target_scripts
    mkdir -m 0700 -- "$staged_scripts"
    run_target_script verify-chroot.sh
    verify_staged_packages "$count"
    clear_target_scripts
    check_package_inputs_unchanged
}

#!/bin/bash
# Sourced by the Section 4 runner for explicit restoration of the verified
# Chapter 7 backup. The caller has acquired the workspace lock and preserved
# the previous Section 4 progress receipt in its external logs. This
# function owns the filesystem replacement; the caller owns receipt state.
[[ ${BASH_SOURCE[0]} != "$0" && ${checkpoint_section:-} == section4 ]] || {
    printf '%s\n' 'Source the bootstrap reset from the Section 4 runner.' >&2
    exit 1
}

restore_bootstrap_backup() {
    local reset_receipt=$build_dir/section4.state receipt_stage
    [[ $# == 0 && ${stage:-} == restoring-bootstrap && ${active_step:-} == none &&
        ${checkpoint_hash:-} == none ]] || fail 'Publish the inactive Section 4 reset state before restoring the bootstrap.'
    checkpoint_validate_context
    # Check the reset intent also exists in the actual receipt. The receipt
    # must be durable before this routine can displace the current rootfs.
    checkpoint_require_file "$reset_receipt"
    IFS= read -r receipt_stage < "$reset_receipt" || fail 'Could not read the durable Section 4 reset state.'
    [[ $receipt_stage == stage=restoring-bootstrap ]] || fail 'The Section 4 reset has not been recorded.'
    check_handoff_unchanged

    # Restore through the common staged-swap procedure. It verifies the
    # immutable backup digest and XZ stream, extracts all recorded metadata,
    # verifies the extracted tree and pinned release inputs, then renames it
    # to the original rootfs path. If either an older rolling restore or this
    # reset was interrupted between the two renames, the same reserved
    # Section 4 sibling directories allow recovery on the next invocation.
    printf 'Restoring the permanent Chapter 7 bootstrap: %s\n' "$bootstrap_backup"
    checkpoint_restore_archive "$bootstrap_backup" "$bootstrap_backup_hash" verify_bootstrap_tree
    check_handoff_unchanged
    printf 'Verified Chapter 7 bootstrap restored at %s.\n' "$LFS"

    # Any previous rolling archive is intentionally left alone here. Only
    # after the replacement is installed and verified may the caller discard
    # it and publish a new Section 4 receipt with no completed packages.
}

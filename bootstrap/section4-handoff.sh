#!/bin/bash
# Sourced by the Section 4 and 5 runner after it acquires the workspace lock.
# Verify the precise Section 3 handoff without invoking any earlier build
# command. Once Chapter 8 replaces temporary tools, their receipts describe
# historical progress and their old runtime checks no longer apply.
[[ ${BASH_SOURCE[0]} != "$0" && ( ${checkpoint_section:-} == section4 || ${checkpoint_section:-} == section5 ) &&
    ${release:-} == 13.1-systemd ]] || {
    printf '%s\n' 'Source the pinned Chapter 8 handoff from the system runner.' >&2
    exit 1
}

# Reconstruct the ordered completed records from a historical plan. The
# strict pattern admits only package filenames and pinned chapter recipe
# paths. Duplicate step IDs are invalid, even if a receipt repeated them.
handoff_plan_records() {
    local plan=$1 expected_count=$2 pattern=$3 row earlier_id recipe digest
    local rows=()
    local -A seen=()
    mapfile -t rows < "$plan"
    [[ ${#rows[@]} == "$expected_count" ]] || fail "Unexpected completed step count in $plan."
    for row in "${rows[@]}"; do
        [[ $row =~ $pattern ]] || fail "Unexpected completed step plan entry: $row"
        earlier_id=${BASH_REMATCH[1]}
        recipe=${BASH_REMATCH[2]}
        [[ -z ${seen[$earlier_id]+x} ]] || fail "Duplicate completed step in $plan: $earlier_id"
        seen[$earlier_id]=1
        digest=$(file_digest "$profile_dir/$recipe") || fail "Could not hash historical recipe: $recipe"
        printf 'completed=%s %s\n' "$earlier_id" "$digest"
    done
}

# Section 3 also has two aggregate recipe fingerprints: filesystem setup
# and cleanup. Reproduce the exact ordered basename/hash text hashed by the
# Section 3 runner, including its final newline.
handoff_recipe_digest() {
    local script digest records=''
    for script in "$@"; do
        digest=$(file_digest "$profile_dir/chapter07/$script") || fail "Could not hash historical recipe: $script"
        records+="$script $digest"$'\n'
    done
    digest=$(printf '%s' "$records" | sha256sum) || fail 'Could not fingerprint historical recipe set.'
    printf '%s\n' "${digest%% *}"
}

validate_handoff_receipts() {
    local section1=$build_dir/section1.state section2=$build_dir/section2.state section3=$build_dir/section3.state
    local url_hash checksum_hash section2_plan section2_plan_hash section2_pattern section2_records section2_expected section2_hash
    local package_plan package_plan_hash package_pattern package_records phase1_hash cleanup_hash section3_expected path
    local receipt=()
    checkpoint_validate_context
    # The immutable handoff has no active state or temporary archive from
    # any earlier section. A remaining artifact requires its own recovery.
    for path in "$build_dir/.section1.state.tmp" "$build_dir/.section2.state.tmp" "$build_dir/.section3.state.tmp" \
        "$build_dir/section2-checkpoint.tar" "$build_dir/.section2-checkpoint.tar.tmp" \
        "$build_dir/.section2-restore" "$build_dir/.section2-dirty" \
        "$build_dir/section3-checkpoint.tar" "$build_dir/.section3-checkpoint.tar.tmp" \
        "$build_dir/.section3-restore" "$build_dir/.section3-dirty" "$build_dir/.section3-ready.tar.xz.tmp"; do
        if checkpoint_exists "$path"; then fail "Unexpected earlier-stage temporary path: $path"; fi
    done
    for path in "$section1" "$section2" "$section3"; do checkpoint_require_file "$path"; done

    url_hash=$(file_digest "$profile_dir/wget-list-systemd")
    checksum_hash=$(file_digest "$profile_dir/md5sums")
    profile_record=$(printf 'release=%s\nwget-list-sha256=%s\nmd5sums-sha256=%s' "$release" "$url_hash" "$checksum_hash")
    # Compare complete expected receipt text, including its final newline,
    # without sourcing or evaluating any data from the receipt as commands.
    printf 'stage=ready\n%s\n' "$profile_record" | cmp -s - "$section1" ||
        fail 'The Section 1 source receipt differs from the pinned release.'

    section2_plan=$profile_dir/section2-steps.txt
    section2_plan_hash=$(file_digest "$section2_plan")
    section2_pattern='^(0[56]-[0-9]{2}-[a-z0-9][a-z0-9+-]*)\|[A-Za-z0-9][A-Za-z0-9._+-]*\|[A-Za-z0-9][A-Za-z0-9._+-]*\|(chapter0[56]/[a-z0-9][a-z0-9+-]*\.sh)$'
    section2_records=$(handoff_plan_records "$section2_plan" 22 "$section2_pattern")
    section2_expected=$(printf 'stage=ready\n%s\nplan-sha256=%s\nactive-step=none\ncheckpoint-sha256=none\n%s' \
        "$profile_record" "$section2_plan_hash" "$section2_records")
    printf '%s\n' "$section2_expected" | cmp -s - "$section2" ||
        fail 'The Section 2 receipt differs from the pinned plan or completed recipes.'
    section2_hash=$(checkpoint_digest "$section2")

    phase1_hash=$(handoff_recipe_digest changing-ownership.sh creating-directories.sh creating-essential-files.sh verify-chroot.sh)
    cleanup_hash=$(handoff_recipe_digest cleanup.sh verify-cleanup.sh)
    package_plan=$profile_dir/section3-steps.txt
    package_plan_hash=$(file_digest "$package_plan")
    package_pattern='^(07-[0-9]{2}-[a-z0-9][a-z0-9+-]*)\|[A-Za-z0-9][A-Za-z0-9._+-]*\|[A-Za-z0-9][A-Za-z0-9._+-]*\|(chapter07/[a-z0-9][a-z0-9+-]*\.sh)$'
    package_records=$(handoff_plan_records "$package_plan" 8 "$package_pattern")

    # Only the permanent backup digest comes from the historical ready
    # receipt; we independently verify the actual archive below. All other
    # expected fields are derived from this checkout's pinned inputs.
    mapfile -t receipt < "$section3"
    [[ ${#receipt[@]} == 19 && ${receipt[18]} == backup-sha256=* ]] || fail 'A completed Section 3 backup receipt is required.'
    bootstrap_backup_hash=${receipt[18]#backup-sha256=}
    [[ $bootstrap_backup_hash =~ ^[0-9a-f]{64}$ ]] || fail 'Invalid Section 3 backup fingerprint.'
    section3_expected=$(printf 'stage=ready\n%s\nsection2-sha256=%s\nactive-step=none\ncheckpoint-sha256=none\ncompleted=07-02-06-prepare-chroot %s\npackage-plan-sha256=%s\n%s\ncompleted=07-15-cleanup %s\nbackup-sha256=%s' \
        "$profile_record" "$section2_hash" "$phase1_hash" "$package_plan_hash" "$package_records" "$cleanup_hash" "$bootstrap_backup_hash")
    printf '%s\n' "$section3_expected" | cmp -s - "$section3" ||
        fail 'The Section 3 receipt differs from its pinned plan or completed recipes.'
    section3_hash=$(checkpoint_digest "$section3")
    bootstrap_backup=$build_dir/section3-ready.tar.xz
    checkpoint_require_file "$bootstrap_backup"
    [[ $(checkpoint_digest "$bootstrap_backup") == "$bootstrap_backup_hash" ]] ||
        fail 'The permanent Chapter 7 backup differs from its ready receipt.'
}

validate_handoff_receipts

check_handoff_unchanged() (
    # Recompute the historical receipts, recipe hashes and archive digest in
    # a subshell. That leaves the caller's handoff anchors intact and catches
    # changes to either the checkout or the immutable Section 3 handoff.
    local expected_profile=$profile_record expected_section3=$section3_hash expected_backup=$bootstrap_backup_hash
    validate_handoff_receipts
    [[ $profile_record == "$expected_profile" && $section3_hash == "$expected_section3" &&
        $bootstrap_backup_hash == "$expected_backup" ]] || fail 'The completed bootstrap handoff changed during Chapter 8.'
)

# Verify one exact copy of the cleaned Chapter 7 tree. A reset may call
# this with its private extraction directory, prior to installing rootfs.
# This does not execute any programs from the target, so it also works if
# Chapter 8 has broken the installed compiler or dynamic loader.
verify_bootstrap_tree() {
    local tree=${1:-} archive_members filesystem_members newline_path path
    checkpoint_validate_context
    [[ $# == 1 && ( $tree == "$LFS" || $tree == "$build_dir/.section4-restore" ) ]] ||
        fail "Unexpected Chapter 7 verification tree: $tree"
    checkpoint_require_directory "$tree" 755
    checkpoint_require_file "$bootstrap_backup"
    for path in "$tree/tools" "$tree/.wisteria-step"; do
        if checkpoint_exists "$path"; then fail "The Chapter 7 backup tree contains an unexpected path: $path"; fi
    done

    # GNU tar compares archived contents and ordinary metadata but ignores
    # files absent from the archive. Also compare all member names with a
    # physical filesystem traversal. Literal one-per-line names are exact
    # for the pinned target after ruling out embedded newlines.
    newline_path=$(cd -- "$tree" && find . -xdev -name $'*\n*' -print -quit) || fail 'Could not inspect bootstrap tree filenames.'
    [[ -z $newline_path ]] || fail 'A bootstrap tree filename contains a newline.'
    printf 'Comparing permanent Chapter 7 backup with %s\n' "$tree"
    if ! archive_members=$(env -u TAR_OPTIONS -u XZ_DEFAULTS -u XZ_OPT /usr/bin/tar \
        --compare --xz --verbose --quoting-style=literal --numeric-owner --atime-preserve=system \
        --file "$bootstrap_backup" --directory "$tree"); then
        printf '%s\n' "$archive_members" | grep -E ': .*differs|: .*does not exist' >&2 || :
        fail 'The tree differs from the permanent Chapter 7 backup.'
    fi
    archive_members=$(printf '%s\n' "$archive_members" | LC_ALL=C sort) || fail 'Could not sort backup member names.'
    filesystem_members=$(cd -- "$tree" && find . -xdev \
        \( -type d -printf '%p/\n' -o -printf '%p\n' \) | LC_ALL=C sort) || fail 'Could not list bootstrap tree files.'
    if [[ $archive_members != "$filesystem_members" ]]; then
        diff -u <(printf '%s\n' "$archive_members") <(printf '%s\n' "$filesystem_members") >&2 || :
        fail 'Bootstrap tree and archive member sets differ.'
    fi

    # Verify the restored copies of the release inputs before using this
    # tree. The normal source-cache verifier expects the live rootfs path,
    # so check the copied manifest plus every archive in this sibling too.
    checkpoint_require_directory "$tree/sources" 1777
    (
        shopt -s nullglob dotglob
        cd -- "$tree/sources" || fail 'Could not enter the bootstrap source directory.'
        local entries=(*) input
        [[ ${#entries[@]} == 95 ]] || fail 'Unexpected bootstrap source directory contents.'
        for input in "${entries[@]}"; do
            [[ -f $input && ! -L $input && $(stat -c '%a:%u:%g:%h' -- "$input") == 644:0:0:1 ]] ||
                fail "Unexpected bootstrap release input: $input"
        done
        cmp -s -- md5sums "$profile_dir/md5sums" || fail 'The bootstrap source checksum manifest differs from the pinned release.'
        md5sum --check --strict --quiet md5sums || fail 'The bootstrap source archive checksums do not match.'
    ) || fail 'The bootstrap source directory failed verification.'
    checkpoint_validate_context
    printf '%s\n' 'Verified complete backup member set, files, ordinary metadata, and all 94 bootstrap release inputs.'
}

verify_bootstrap_target() {
    # Compare against the live target only at the initial Chapter 8 handoff,
    # before any packages have been rebuilt or verification files staged.
    [[ $# == 0 ]] || fail 'The bootstrap handoff verification takes no arguments.'
    check_handoff_unchanged
    env -u XZ_DEFAULTS -u XZ_OPT /usr/bin/xz --test -- "$bootstrap_backup" || fail 'The permanent Chapter 7 backup failed its XZ integrity check.'
    verify_bootstrap_tree "$LFS"
}

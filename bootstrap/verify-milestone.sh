#!/bin/bash
# Coordinate the two first-milestone targets from the managed WSL guest.
# All mutable records live in the named builds' log directories.
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 077

fail() {
    printf 'Milestone verification: %s\n' "$*" >&2
    exit 1
}

[[ $# == 4 && $3 =~ ^[1-9][0-9]{0,9}$ && $3 -le 2147483647 && $4 =~ ^[0-9a-f]{40}$ ]] ||
    fail 'Expected OPERATION NAME JOBS COMMIT.'
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] || fail 'Expected the registered WisteriaBuild guest.'
operation=$1
name=$2
jobs=$3
acceptance_commit=$4
case $operation:$name in
    fresh:pair|check:pair|compare:pair|record:build-004|record:build-005) ;;
    *) fail 'Unexpected operation or build name.' ;;
esac

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
profile_dir=$script_dir/../profiles/lfs-13.1-systemd
workspace=/var/lib/wisteria
checkpoint_section=section5
source "$script_dir/section2-checkpoint.sh"
source "$script_dir/acceptance-inputs.sh"
for directory in /var /var/lib /var/lib/wisteria-bootstrap "$workspace" "$workspace/builds"; do
    checkpoint_require_directory "$directory" 755
done
exec {workspace_lock}<"$workspace"
flock -x "$workspace_lock"
checkpoint_require_file /var/lib/wisteria-bootstrap/ready

select_build() {
    build_name=$1
    build_dir=$workspace/builds/$build_name
    LFS=$build_dir/rootfs
    checkpoint_validate_context
    checkpoint_require_directory "$build_dir/logs" 755
}

case $operation in
    fresh)
        for build_name in build-004 build-005; do
            if checkpoint_exists "$workspace/builds/$build_name"; then
                fail "$build_name already exists. Use -ReportOnly for a completed pair."
            fi
        done
        acceptance_inputs
        ;;
    record)
        select_build "$name"
        checkpoint_require_file "$build_dir/section1.state"
        [[ $(head -n 1 "$build_dir/section1.state") == stage=ready ]] || fail 'Section 1 is incomplete.'
        for path in "$build_dir/logs/acceptance-inputs" "$build_dir/section2.state"; do
            if checkpoint_exists "$path"; then fail "Expected a newly prepared target: $path"; fi
        done
        # Noclobber prevents a second run from replacing the original
        # input record. It is evidence, separate from the build receipts.
        (set -C; acceptance_inputs > "$build_dir/logs/acceptance-inputs")
        check_acceptance_inputs
        ;;
    check|compare)
        for build_name in build-004 build-005; do
            select_build "$build_name"
            check_acceptance_inputs
            checkpoint_require_directory "$build_dir/logs/section5" 755
            checkpoint_require_file "$build_dir/section5-release.state"
            [[ $(head -n 1 "$build_dir/section5-release.state") == stage=ready ]] ||
                fail "Incomplete release metadata for $build_name."
        done
        if [[ $operation == check ]]; then exit 0; fi

        # Publish the report atomically. A comparison that finds a mismatch
        # still produces evidence and returns its failure status to Windows.
        report=$build_dir/logs/section5/acceptance-report.md
        if checkpoint_exists "$report"; then checkpoint_require_file "$report"; fi
        temporary=$(mktemp "$build_dir/logs/section5/.acceptance-report.XXXXXXXX")
        trap 'rm -f -- "$temporary"' EXIT
        result=0
        /usr/bin/python3 -I -B "$script_dir/acceptance-evidence.py" \
            "$workspace/builds/build-004" "$workspace/builds/build-005" "$profile_dir" > "$temporary" || result=$?
        [[ -s $temporary ]] || fail 'The comparison produced no report.'
        checkpoint_require_file "$temporary"
        mv -fT -- "$temporary" "$report"
        trap - EXIT
        printf 'Acceptance report: %s\n' "$report"
        exit "$result"
        ;;
esac

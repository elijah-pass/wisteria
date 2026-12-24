#!/bin/bash
# Shared by the pair helper and the locked system runner. The ready record
# contains the pinned APT snapshot, build account and installed packages.
# Include the live kernel and hostname because both influence the chroot.
acceptance_inputs() {
    local host
    checkpoint_require_file /var/lib/wisteria-bootstrap/ready
    host=$(
        {
            cat /var/lib/wisteria-bootstrap/ready
            uname -srm
            hostname
            nproc
        } | sha256sum
    ) || fail 'Could not fingerprint the build host.'
    printf 'ACCEPT commit=%s\nACCEPT jobs=%s\nACCEPT host=%s\n' "$acceptance_commit" "$jobs" "${host%% *}"
}

check_acceptance_inputs() {
    local record=$build_dir/logs/acceptance-inputs
    checkpoint_require_file "$record"
    acceptance_inputs | cmp -s - "$record" ||
        fail "The recorded commit, host or job count differs for $build_name."
}

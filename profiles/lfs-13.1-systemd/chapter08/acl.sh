#!/bin/bash
# LFS 13.1-systemd, section 8.27 — Acl-2.4.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/acl.html

# POSIX access control lists extend Unix file permissions with named users and
# groups. Build the shared ACL library and its command-line tools using the
# extended-attribute support installed by Attr in the preceding step.
./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/acl-2.4.0
make

# The suite includes an expected-to-fail NFS test which uses /test when run
# without an NFS export path. The chroot normally has no such directory; check
# the path before running the upstream test with its own recursive cleanup.
[[ ! -e /test && ! -L /test ]] || step_fail 'ACL tests require the temporary /test path to be free.'

# Keep the actual make exit code and all native result files. Automake treats
# the book's documented cp.run failure as a FAIL, so we need to examine the
# result statuses and the specific failed commands before deciding the outcome.
if make check 2>&1 | tee "$section4_test_results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$section4_test_results/status.txt"
mkdir -m 0700 -- "$section4_test_results/native-reports"
find -P test -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$section4_test_results/native-reports" -- {} +
if [[ -f test-suite.log && ! -L test-suite.log ]]; then
    cp -- test-suite.log "$section4_test_results/native-reports/"
fi
(( test_status[1] == 0 )) || step_fail 'ACL test log capture failed.'
[[ -s test-suite.log ]] || step_fail 'Missing ACL test summary.'
[[ ! -e /test && ! -L /test ]] || step_fail 'ACL test left the temporary /test path behind.'

# The two NFS tests are explicitly listed in XFAIL_TESTS by upstream because
# they require an NFS export. The locally applicable suites must pass. Configure
# adds three restore tests when unsafe-restore warnings are enabled.
expected_reports=(
    test/cp test/getfacl-lfs test/getfacl-noacl test/getfacl-recursive
    test/malformed-restore test/misc test/setfacl-X
    test/root/getfacl test/root/permissions test/root/restore test/root/setfacl
    test/nfs/nfsacl test/nfs/nfs-dir
)
if grep -Fxq '#define UNSAFE_RESTORE_WARNINGS 1' include/config.h; then
    expected_reports+=(test/restore test/sbits-restore test/utf8-filenames)
fi
cp_failure=0
for report in "${expected_reports[@]}"; do
    [[ -s $report.log && -f $report.trs && ! -L $report.trs ]] ||
        step_fail "Missing ACL test result: $report.run"
    result=$(sed -n 's/^:test-result: //p' "$report.trs")
    case $report:$result in
        test/nfs/nfsacl:XFAIL|test/nfs/nfs-dir:XFAIL)
            printf 'accepted=%s.run (upstream NFS expected failure)\n' "$report" >> "$section4_test_results/status.txt"
            ;;
        test/nfs/*:*) step_fail "Unexpected ACL NFS test result: $report.run ($result)" ;;
        test/cp:FAIL) cp_failure=1 ;;
        *:PASS) ;;
        *) step_fail "Unexpected ACL test result: $report.run ($result)" ;;
    esac
done
report_count=$(find -P test -xdev -type f -name '*.trs' -printf '.' | wc -c)
(( report_count == ${#expected_reports[@]} )) || step_fail 'Unexpected ACL test result count.'

# The Chapter 6 Coreutils tools were built before libacl was available. In the
# pinned cp.run case, only the source and copied files' ACL markers (lines 8
# and 17) or the missing ACL from recursive cp -p (line 37) may disagree.
# Require the recursive copy to have actually lost the named user ACL: the
# log must show its comparison against the expected user:bin:rwx entry.
# Count the command records and verify the final command summary as evidence
# that the whole test ran. A failure on any unrelated command requires review.
if (( cp_failure == 1 )); then
    (( test_status[0] == 2 )) || step_fail 'Unexpected status for the documented ACL cp.run failure.'
    expected_commands=$(grep -c '^[[:space:]]*[$] ' test/cp.run)
    if ! awk -v expected="$expected_commands" '
        /^\[[0-9]+\] \$ .* -- (ok|failed)$/ {
            commands++
            if ($0 ~ / -- failed$/) {
                failures++
                line = $1
                gsub(/[^0-9]/, "", line)
                if (line != 8 && line != 17 && line != 37) invalid = 1
                if (line == 37) recursive_copy_failed = 1
            }
        }
        / != user:bin:rwx[[:space:]]*$/ { lost_acl = 1 }
        /^[0-9]+ commands \([0-9]+ passed, [0-9]+ failed\)$/ { summary = $0 }
        END {
            if (invalid || !recursive_copy_failed || !lost_acl || commands != expected ||
                summary != sprintf("%d commands (%d passed, %d failed)", commands, commands - failures, failures)) exit 1
        }
    ' test/cp.log; then
        step_fail 'ACL cp.run failure is not explained by the temporary Coreutils ACL limitation.'
    fi

    # Automake's nonzero exit for an otherwise complete suite travels through
    # test-suite.log and the enclosing check targets. Reject make errors from
    # unrelated targets even if the individual .trs files look acceptable.
    if ! awk '
        /^make(\[[0-9]+\])?: \*\*\*/ {
            if ($0 ~ /\[[^]]+: test-suite\.log\] Error 1$/) summary_error = 1
            else if ($0 !~ /\[[^]]+: check(-TESTS|-am|-recursive)?\] Error [12]$/) invalid = 1
        }
        END { if (invalid || !summary_error) exit 1 }
    ' "$section4_test_results/make-check.log"; then
        step_fail 'ACL make-check reported an unrelated build error.'
    fi
    printf '%s\n' 'accepted=test/cp.run (book-documented temporary Coreutils ACL limitation)' >> "$section4_test_results/status.txt"
else
    (( test_status[0] == 0 )) || step_fail 'ACL test command failed despite passing test reports.'
fi
printf 'expected-tests=%d\ndecision=accepted\n' "${#expected_reports[@]}" >> "$section4_test_results/status.txt"

make install

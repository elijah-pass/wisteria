#!/bin/bash
# LFS 13.1-systemd, section 8.26 — Attr-2.6.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/attr.html

# Extended attributes provide named metadata attached to files and directories.
# The shared library and getfattr/setfattr tools installed here are prerequisites
# for the ACL package. Configure the standard LFS library, configuration and
# versioned documentation directories, then build.
./configure --prefix=/usr    \
            --disable-static \
            --sysconfdir=/etc \
            --docdir=/usr/share/doc/attr-2.6.0
make

# The upstream tests require a filesystem with extended attributes. The managed
# target uses ext4. Preserve Automake's per-test reports and console output so
# the results remain available after the extracted source tree is removed.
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
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Attr test suite or log capture failed.'

# The pinned test manifest always registers attr.run and root/getfattr.run.
# The restore test is registered when configure enables unsafe-restore warnings.
# Require each configured report to pass; this also detects missing tests.
expected_reports=(test/attr test/root/getfattr)
if grep -Fxq '#define UNSAFE_RESTORE_WARNINGS 1' include/config.h; then
    expected_reports+=(test/restore)
fi
[[ -s test-suite.log ]] || step_fail 'Missing Attr test summary.'
for report in "${expected_reports[@]}"; do
    [[ -s $report.log && -f $report.trs && ! -L $report.trs ]] &&
        grep -Fxq ':test-result: PASS' "$report.trs" ||
        step_fail "Attr required test did not pass: $report.run"
done
report_count=$(find -P test -xdev -type f -name '*.trs' -printf '.' | wc -c)
(( report_count == ${#expected_reports[@]} )) || step_fail 'Unexpected Attr test result count.'
printf 'expected-tests=%d\ndecision=accepted\n' "${#expected_reports[@]}" >> "$section4_test_results/status.txt"

make install

#!/bin/bash
# LFS 13.1-systemd, section 8.35 — Psmisc-23.7.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/psmisc.html

# Provide tools to inspect the running process tree, process state and
# file usage. The final build is linked against the native libraries.
./configure --prefix=/usr
make

# The prescribed DejaGNU suite exercises killall, pslog and fuser within
# the chroot's private PID namespace. Capture the harness output even if
# a test fails; the build wrapper also checks the namespace's teardown.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P testsuite -xdev -type f \( -name '*.sum' -o -name '*.log' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Psmisc test suite or log capture failed.'

# Automake can skip check-DEJAGNU if runtest is unavailable, so verify
# actual suite completion and counts against the release's reference run.
# No failing, unsupported or unresolved cases are expected in this chroot.
for suite in killall pslog fuser; do
    case $suite in
        killall) expected=66 ;;
        pslog) expected=2 ;;
        fuser) expected=9 ;;
    esac
    summary=testsuite/$suite.sum
    [[ -s $summary && ! -L $summary && -s testsuite/$suite.log ]] ||
        step_fail "Missing Psmisc report: $suite"
    grep -Eq "^[[:space:]]*=== $suite Summary ===[[:space:]]*$" "$summary" &&
        [[ $(grep -c '^PASS:' "$summary") == "$expected" &&
            $(awk '/^# of expected passes[[:space:]]/ {print $5}' "$summary") == "$expected" ]] ||
        step_fail "Incomplete Psmisc suite: $suite"
    if grep -Eq '^(FAIL|XFAIL|XPASS|KPASS|KFAIL|ERROR|UNRESOLVED|UNSUPPORTED|UNTESTED):' "$summary"; then
        step_fail "Unexpected Psmisc test result: $suite"
    fi
    printf '%s-passed=%s\n' "$suite" "$expected" >> "$results/status.txt"
done
printf '%s\n' 'decision=accepted' >> "$results/status.txt"

make install

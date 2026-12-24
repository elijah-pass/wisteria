#!/bin/bash
# LFS 13.1-systemd, section 8.37 — Bison-3.8.2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bison.html

# Install the final parser generator and the supporting grammar skeletons,
# Yacc compatibility library and documentation into the system prefix.
./configure --prefix=/usr --docdir=/usr/share/doc/bison-3.8.2
make

# Bison runs both Automake unit checks and a larger Autotest corpus of
# parser-generation cases. The managed TESTSUITEFLAGS already supplies
# the selected job count to the latter. Preserve both harnesses' reports.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P . -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Bison test suite or log capture failed.'

# All thirteen Automake unit checks must pass. The separate Autotest
# corpus has 776 registered cases in this release; some depend on optional
# language tooling or modes. Require the full test accounting and retain
# the explicit skip count, rather than treating those skips as failures.
[[ -s test-suite.log && -s tests/testsuite.log ]] || step_fail 'Missing Bison aggregate test reports.'
for result in 'TOTAL: 13' 'PASS:  13' 'SKIP:  0' 'XFAIL: 0' 'FAIL:  0' 'XPASS: 0' 'ERROR: 0'; do
    grep -Fxq "# $result" test-suite.log || step_fail "Unexpected Bison unit-test summary: $result"
done
unit_passes=0
while IFS= read -r -d '' report; do
    [[ -f ${report%.trs}.log && ! -L ${report%.trs}.log &&
        $(sed -n 's/^:test-result: //p' "$report") == PASS ]] ||
        step_fail "Unexpected Bison unit-test report: $report"
    unit_passes=$((unit_passes + 1))
done < <(find -P . -xdev -type f -name '*.trs' -print0)
(( unit_passes == 13 )) || step_fail 'Incomplete Bison unit-test reports.'
passed=$(awk '/^(All )?[0-9]+ tests were successful\.$/ {print $(NF-3)}' tests/testsuite.log)
skipped=$(awk '/^([0-9]+ tests were|1 test was) skipped\.$/ {print $1}' tests/testsuite.log)
skipped=${skipped:-0}
[[ $passed =~ ^[0-9]+$ && $skipped =~ ^[0-9]+$ ]] &&
    (( passed > 0 && passed + skipped == 776 )) || step_fail 'Incomplete Bison Autotest results.'
printf 'automake-passed=%s\nautotest-passed=%s\nautotest-skipped=%s\ndecision=accepted\n' \
    "$unit_passes" "$passed" "$skipped" >> "$results/status.txt"

make install

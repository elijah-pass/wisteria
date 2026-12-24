#!/bin/bash
# LFS 13.1-systemd, section 8.34 — Sed-4.10.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/sed.html

# Sed now builds with the final native compiler and C library. The HTML
# manual is generated separately from the executable and installed below.
./configure --prefix=/usr
make
make html

# The upstream checks include permissions and file replacement. Execute
# them as the temporary unprivileged test account, changing ownership only
# of this extracted source tree. The root-owned tee captures test output.
[[ $(id -u tester) == 101 && $(id -g tester) == 101 ]] ||
    step_fail 'The temporary tester account is missing or has changed.'
[[ $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
    step_fail 'Unexpected Sed source directory before test ownership change.'
chown -R tester .
results=$section4_test_results
if su tester -c "PATH=$PATH MAKEFLAGS=$MAKEFLAGS make check" 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"

# Sed and the bundled Gnulib portability library have separate Automake
# reports. Preserve every actual log and result file before checking either
# summary. cp --parents maintains the original report names and locations.
mkdir -m 0700 -- "$results/native-reports"
find -P . -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Sed test suite or log capture failed.'

# Require all configured tests in each suite to be accounted for. Automake
# reports exit-77 skips for disabled or unavailable test features, including
# optional SELinux and locale cases and platform-specific Gnulib tests.
# Skips remain visible; an unexpected failure or missing report stops Sed.
verify_sed_suite() {
    local summary=$1 report_dir=$2 expected_total=$3
    local count passed skipped report_passes=0 report_skips=0 report
    local -a reports
    [[ -s $summary && ! -L $summary ]] || step_fail "Missing Sed summary: $summary"
    read -r count passed skipped < <(awk '
        /^# TOTAL:/ {total=$3; rows++}
        /^# PASS:/  {pass=$3; rows++}
        /^# SKIP:/  {skip=$3; rows++}
        /^# (XFAIL|FAIL|XPASS|ERROR):/ {bad+=$3; rows++}
        END {if (rows != 7 || bad) exit 1; print total, pass, skip}
    ' "$summary") || step_fail "Unexpected Sed summary: $summary"
    [[ $count == "$expected_total" && $passed =~ ^[0-9]+$ && $skipped =~ ^[0-9]+$ ]] &&
        (( passed > 0 && passed + skipped == count )) || step_fail "Incomplete Sed summary: $summary"
    mapfile -d '' -t reports < <(find -P "$report_dir" -xdev -type f -name '*.trs' -print0)
    for report in "${reports[@]}"; do
        [[ -f ${report%.trs}.log && ! -L ${report%.trs}.log ]] || step_fail "Missing Sed test log: $report"
        case $(sed -n 's/^:test-result: //p' "$report") in
            PASS) report_passes=$((report_passes + 1)) ;;
            SKIP) report_skips=$((report_skips + 1)) ;;
            *) step_fail "Unexpected Sed test result: $report" ;;
        esac
    done
    (( report_passes == passed && report_skips == skipped )) || step_fail "Sed report totals do not match: $summary"
    printf '%s: total=%s passed=%s skipped=%s\n' "$report_dir" "$count" "$passed" "$skipped" >> "$results/status.txt"
}
# Counts from the pinned release's x86_64 Linux reference test run.
verify_sed_suite test-suite.log testsuite 75
verify_sed_suite gnulib-tests/test-suite.log gnulib-tests 287
printf '%s\n' 'decision=accepted' >> "$results/status.txt"

# Install serially. The manual-page rule invokes the existing sed while
# the binary rule replaces it. With parallel jobs the manual rule can
# encounter the new file before install has made it executable, silently
# omitting sed.1 despite a successful make exit status.
make -j1 install
# -D creates the manual directory if needed; -t names the destination.
install -vDm644 doc/sed.html -t /usr/share/doc/sed-4.10

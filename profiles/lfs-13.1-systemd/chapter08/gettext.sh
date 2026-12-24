#!/bin/bash
# LFS 13.1-systemd, section 8.36 — Gettext-1.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gettext.html

# Replace the three temporary translation utilities with the full
# localization toolset, libraries and development files. --disable-static
# keeps the shared interfaces selected by the release's system build.
./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/gettext-1.0
make

# Check translation tools, library behavior and the bundled portability
# code. Preserve Automake summaries and individual test logs from the
# recursive build before checking their outcomes.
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
(( test_status[0] == 0 && test_status[1] == 0 )) || step_fail 'Gettext test suite or log capture failed.'

# Check the five Automake suites against their configured report totals.
# The reference run registers no runtime tests because the system Glibc
# supplies libintl. Optional language runtimes, version-control helpers and
# unsupported platform features account for the harness's explicit skips.
# Require a .trs result and corresponding .log for every registered case;
# skipped features may differ, but failures or missing reports are errors.
verify_gettext_suite() {
    local report_dir=$1 expected_total=$2 summary=$1/test-suite.log
    local count passed skipped report_passes=0 report_skips=0 report
    local -a reports
    [[ -s $summary && ! -L $summary ]] || step_fail "Missing Gettext summary: $summary"
    read -r count passed skipped < <(awk '
        /^# TOTAL:/ {total=$3; rows++}
        /^# PASS:/  {pass=$3; rows++}
        /^# SKIP:/  {skip=$3; rows++}
        /^# (XFAIL|FAIL|XPASS|ERROR):/ {bad+=$3; rows++}
        END {if (rows != 7 || bad) exit 1; print total, pass, skip}
    ' "$summary") || step_fail "Unexpected Gettext summary: $summary"
    [[ $count == "$expected_total" && $passed =~ ^[0-9]+$ && $skipped =~ ^[0-9]+$ ]] &&
        (( passed + skipped == count && (count == 0 || passed > 0) )) || step_fail "Incomplete Gettext summary: $summary"
    mapfile -d '' -t reports < <(find -P "$report_dir" -xdev -type f -name '*.trs' -print0)
    for report in "${reports[@]}"; do
        [[ -f ${report%.trs}.log && ! -L ${report%.trs}.log ]] || step_fail "Missing Gettext test log: $report"
        case $(sed -n 's/^:test-result: //p' "$report") in
            PASS) report_passes=$((report_passes + 1)) ;;
            SKIP) report_skips=$((report_skips + 1)) ;;
            *) step_fail "Unexpected Gettext test result: $report" ;;
        esac
    done
    (( report_passes == passed && report_skips == skipped )) || step_fail "Gettext report totals do not match: $summary"
    printf '%s: total=%s passed=%s skipped=%s\n' "$report_dir" "$count" "$passed" "$skipped" >> "$results/status.txt"
}
# Counts from the pinned release's x86_64 Linux reference test run.
verify_gettext_suite gettext-runtime/tests 0
verify_gettext_suite libtextstyle/tests 4
verify_gettext_suite gettext-tools/tests 672
verify_gettext_suite gettext-tools/system-tests 14
verify_gettext_suite gettext-tools/gnulib-tests 479
printf '%s\n' 'decision=accepted' >> "$results/status.txt"

make install
# The preloadable diagnostic library reports untranslated messages. Match
# the book's permissions for this installed shared object.
chmod -v 0755 /usr/lib/preloadable_libintl.so

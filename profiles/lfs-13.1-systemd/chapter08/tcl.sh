#!/bin/bash
# LFS 13.1-systemd, section 8.17 — Tcl-8.6.18.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/tcl.html

# Tcl's Unix build system is in unix/. Save the source directory before
# entering it so the generated configuration files can be made independent
# of the extracted source tree. The standard library directory is already
# known to the dynamic loader, so avoid embedding an rpath in Tcl's binaries.
SRCDIR=$(pwd)
cd unix
./configure --prefix=/usr          \
            --mandir=/usr/share/man \
            --disable-rpath
make

# Downstream build systems source these configuration scripts to locate
# Tcl and its bundled extensions. Replace build-time paths with installed
# paths so the scripts still work after removal of the source directory.
sed -e "s|$SRCDIR/unix|/usr/lib|" \
    -e "s|$SRCDIR|/usr/include|"  \
    -i tclConfig.sh

sed -e "s|$SRCDIR/unix/pkgs/tdbc1.1.13|/usr/lib/tdbc1.1.13|" \
    -e "s|$SRCDIR/pkgs/tdbc1.1.13/generic|/usr/include|"     \
    -e "s|$SRCDIR/pkgs/tdbc1.1.13/library|/usr/lib/tcl8.6|"  \
    -e "s|$SRCDIR/pkgs/tdbc1.1.13|/usr/include|"             \
    -i pkgs/tdbc1.1.13/tdbcConfig.sh
sed -e "s|$SRCDIR/unix/pkgs/itcl4.3.7|/usr/lib/itcl4.3.7|" \
    -e "s|$SRCDIR/pkgs/itcl4.3.7/generic|/usr/include|"    \
    -e "s|$SRCDIR/pkgs/itcl4.3.7|/usr/include|"            \
    -i pkgs/itcl4.3.7/itclConfig.sh
unset SRCDIR

# Tcl's tests expect a UTF-8 locale. ERROR_ON_FAILURES is understood by
# Tcl 8.6.18's own tests/all.tcl and makes its failed assertions return a
# failing status. Some bundled extensions only report failures in their
# summaries. Use -j1 for the full suite so the core and bundled extension
# reports (including the three ODBC modes) cannot interleave, and retain
# the complete output before examining each group's results.
results=$section4_test_results/tcl
mkdir -m 0700 -- "$results"
printf 'make-test-started=yes\n' > "$results/status.txt"
if LC_ALL=C.UTF-8 ERROR_ON_FAILURES=1 make -j1 test 2>&1 | tee "$results/make-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-test-exit=%s\ntee-exit=%s\n' "${test_status[0]}" "${test_status[1]}" >> "$results/status.txt"

# tcltest prints Total, Passed, Skipped and Failed for each suite. The
# pinned source runs the core and eight bundled packages, with three runs
# for ODBC. The base-system plan intentionally does not include external
# MySQL, ODBC or PostgreSQL client libraries. Those five external backend
# runs can stop before any assertions with an exact missing-library error.
# Accept only the matching diagnostic, zero-test summary and named error
# file for each unavailable backend. All other failures or missing suite
# results stop installation, even if make itself returned success.
if ! awk '
    BEGIN {
        group = "core"
        seen[group] = 1
        expected[group] = 1
        n = split("itcl4.3.7 sqlite3.53.0 tdbc1.1.13 tdbcmysql1.1.13 tdbcodbc1.1.13 tdbcpostgres1.1.13 tdbcsqlite3-1.1.13 thread2.8.13", packages, " ")
        for (i = 1; i <= n; i++) expected[packages[i]] = 1
        expected["tdbcodbc1.1.13"] = 3
        library["tdbcmysql1.1.13"] = "libmysql.so.15"
        library["tdbcodbc1.1.13"] = "libiodbc.so"
        library["tdbcpostgres1.1.13"] = "libpq.so.5"
        error_file["tdbcmysql1.1.13"] = "tdbcmysql.test"
        error_file["tdbcodbc1.1.13"] = "tdbcodbc.test"
        error_file["tdbcpostgres1.1.13"] = "tdbcpostgres.test"
    }
    /^Testing package / {
        group = $3
        gsub(/\047/, "", group)
        seen[group]++
        if (!(group in expected) || group == "core") invalid = 1
        print
    }
    /^[^[:space:]]+:[[:space:]]+Total[[:space:]]+[0-9]+[[:space:]]+Passed[[:space:]]+[0-9]+[[:space:]]+Skipped[[:space:]]+[0-9]+[[:space:]]+Failed[[:space:]]+[0-9]+[[:space:]]*$/ {
        print
        if ($3 != $5 + $7 + $9 || $9 != 0) invalid = 1
        if ($1 == "all.tcl:") {
            summaries[group]++
            total += $3
            passed[group] += $5
            all_passed += $5
            skipped += $7
            if ($3 == 0) zero[group]++
            else if ($5 == 0) invalid = 1
        }
    }
    /Test file error:/ {
        print
        message = "Test file error: couldn\047t load file \"" library[group] "\": " library[group] ": cannot open shared object file: No such file or directory"
        if (!(group in error_file) || $0 != message) invalid = 1
        else missing[group]++
    }
    /^Test files exiting with errors:/ {
        print
        if (!(group in error_file)) invalid = 1
        else error_lists[group]++
    }
    /^[[:space:]]+/ && NF == 1 && group in error_file && $1 == error_file[group] {
        print
        listed_files[group]++
    }
    /^Files with failing tests:/ || /^make(\[[0-9]+\])?: \*\*\*/ {
        print
        invalid = 1
    }
    END {
        for (group in expected) {
            count = expected[group]
            all_summaries += summaries[group]
            if (seen[group] != 1 || summaries[group] != count) {
                printf "Incomplete suite: %s\n", group
                invalid = 1
            }
            if (missing[group] != 0) {
                if (!(group in error_file) || missing[group] != count || zero[group] != count ||
                    error_lists[group] != count || listed_files[group] != count) {
                    printf "Unaccounted backend errors: %s\n", group
                    invalid = 1
                } else {
                    printf "Unavailable backend: %s (%d runs), missing %s\n", group, count, library[group]
                    unavailable += count
                }
            } else if (zero[group] != 0 || passed[group] == 0 || error_lists[group] != 0 || listed_files[group] != 0) {
                printf "Incomplete or failing suite: %s\n", group
                invalid = 1
            }
        }
        printf "Aggregate test summaries: %d\nTotal assertions: %d\nPassing assertions: %d\nHarness-declared skips: %d\nUnavailable backend runs: %d\n", all_summaries, total, all_passed, skipped, unavailable
        if (all_summaries != 11 || all_passed == 0 || invalid) exit 1
    }
' "$results/make-test.log" | tee "$results/summary.txt" ||
    (( test_status[0] != 0 || test_status[1] != 0 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Tcl test suite failed or did not produce complete results.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

# Install Tcl and the private headers Expect will need. Keep the library
# writable as in the book and leave its debugging symbols intact. Rename
# Tcl's Thread manual page to avoid colliding with the later Perl package.
make install
chmod 644 /usr/lib/libtclstub8.6.a
chmod -v u+w /usr/lib/libtcl8.6.so
make install-private-headers
ln -sfv tclsh8.6 /usr/bin/tclsh
mv -v /usr/share/man/man3/{Thread,Tcl_Thread}.3

# Install the optional reference documentation from its own pinned archive.
# --strip-components=1 removes the outer release directory, leaving html/
# in the already-managed source tree for the wrapper to clean up.
cd ..
verify_source_input tcl8.6.18-html.tar.gz
tar --no-same-owner -xf ../tcl8.6.18-html.tar.gz --strip-components=1
mkdir -v -p /usr/share/doc/tcl-8.6.18
cp -v -r ./html/* /usr/share/doc/tcl-8.6.18

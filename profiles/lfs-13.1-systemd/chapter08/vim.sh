#!/bin/bash
# LFS 13.1-systemd, section 8.74 — Vim-9.2.1025.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/vim.html

# Set the system-wide configuration path at compile time. The later
# /etc/vimrc file supplies defaults for all users of the installed editor.
printf '%s\n' '#define SYS_VIMRC_FILE "/etc/vimrc"' >> src/feature.h
./configure --prefix=/usr
make

# The unprivileged test account needs to write temporary files in the
# source tree. Delete both the script and result entries for the plugin
# that requires curl or wget. The remaining tests run serially (-j1).
chown -R tester .
sed -i '/test_plugin_glvs/d' src/testdir/Make_all.mak

# The Windows launcher supplies no interactive terminal. When Vim polls
# that input it can see EOF and exit during a test. As in the Bash suite,
# Expect gives tester a private pseudo-terminal and waits for Make. Set
# SHELL back to Bash because su sets it to the selected Expect executable
# and Vim uses it to run commands in tests. Capture the raw terminal data
# outside the tester-owned source tree.
run_vim_tests() {
    local targets=$1
    env TERM=xterm-256color LANG=en_US.UTF-8 su -s /usr/bin/expect tester <<EXPECT
set timeout -1
set stty_init "rows 24 columns 80"
spawn env SHELL=/bin/bash make -j1 $targets
expect eof
set result [wait]
lassign \$result _ _ os_error value
if {\$os_error != 0 || [llength \$result] != 4} { exit 1 }
exit \$value
EXPECT
}

results=$section4_test_results
if run_vim_tests test > "$results/vim-test.log" 2>&1; then
    test_status=0
else
    test_status=$?
fi
printf 'make-test-exit=%s\ntest-jobs=1\n' "$test_status" > "$results/status.txt"
for report in src/testdir/{messages,test.log,test_result.log}; do
    if [[ -f $report && ! -L $report ]]; then
        cp -- "$report" "$results/"
    fi
done

# The reference log is for an earlier Vim patch level. Use the pinned
# harness's own summary and its error records instead of assuming a
# fixed test count. The harness spells zero failures "Failed" and a
# nonzero count "FAILED". Only the two book-listed cases can be accepted.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/872-vim-9.2.0954
if ! python3 - "$results" "$test_status" <<'PY' | tee "$results/summary.txt"
from pathlib import Path
import re
import sys

results = Path(sys.argv[1])
status = int(sys.argv[2])
report = (results / "test_result.log").read_text(errors="replace")
# The pseudo-terminal translates line feeds to CRLF. Normalize only
# this comparison, leaving the captured log untouched for inspection.
log = (results / "vim-test.log").read_bytes().replace(b"\r\n", b"\n")
summary = re.search(
    r"^Executed: +([1-9][0-9]*) Tests\n +Skipped: +(\d+) Tests\n +(?:Failed|FAILED): +(\d+) Tests$",
    report, re.M,
)
if not summary or report.encode() not in log:
    sys.exit("Missing or incomplete Vim test summary.")
executed, skipped, failed = map(int, summary.groups())
print(f"executed={executed} skipped={skipped} failed={failed}")
if failed == 0:
    if status or (results / "test.log").exists() or b"ALL DONE" not in log:
        sys.exit("Vim status disagrees with the summary.")
else:
    errors = (results / "test.log").read_text(errors="replace")
    names = re.findall(r"^Found errors in (Test_\w+\(\)):$", errors, re.M)
    allowed = {"Test_client_server_stopinsert()", "Test_popup_setbuf()"}
    if (status != 2 or b"TEST FAILURE" not in log or len(names) != failed
            or not set(names) <= allowed or len(set(names)) != failed
            or errors.count("Found errors in ") != failed
            or len(re.findall(r"^From .+:$", errors, re.M)) > failed):
        sys.exit("Unexpected Vim failure or incomplete diagnostics.")
    for name in names:
        print(f"Documented failure: {name}")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Vim tests failed or require review.'
fi

# The top-level test target runs indentation and syntax checks after the
# editor tests. A documented editor failure stops Make before those two
# targets, so complete them separately under the same test environment.
runtime_log=$results/vim-test.log
if (( test_status != 0 )); then
    runtime_log=$results/vim-runtime-test.log
    if ! run_vim_tests 'indenttest syntaxtest' \
        > "$runtime_log" 2>&1; then
        printf 'decision=review-required\n' >> "$results/status.txt"
        step_fail 'Vim indentation or syntax tests failed.'
    fi
fi
if [[ $(grep -ac '^FAILED: 0:' "$runtime_log") != 2 ]] ||
    grep -aq '^FAILED: [1-9]' "$runtime_log"; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Incomplete or unsuccessful Vim runtime tests.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

# Relative symlinks keep vi and its localized manual pages alongside
# their Vim counterparts. The documentation stays in the runtime tree.
ln -sv vim /usr/bin/vi
for manual in /usr/share/man/{,*/}man1/vim.1; do
    [[ -f $manual ]] || step_fail "Missing Vim manual: $manual"
    ln -sv vim.1 "${manual%/*}/vi.1"
done
ln -sv ../vim/vim92/doc /usr/share/doc/vim-9.2.1025

# A quoted here-document keeps $VIMRUNTIME literal for Vim to expand.
# Load defaults first, then select Vim behavior before applying overrides.
# The empty mouse option preserves terminal paste handling in the chroot.
cat > /etc/vimrc <<'EOF'
" Begin /etc/vimrc

" Ensure defaults are set before customizing settings, not after
source $VIMRUNTIME/defaults.vim
let skip_defaults_vim=1

set nocompatible
set backspace=2
set mouse=
syntax on
if (&term == "xterm") || (&term == "putty")
  set background=dark
endif

" End /etc/vimrc
EOF

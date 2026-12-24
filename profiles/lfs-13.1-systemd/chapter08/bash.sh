#!/bin/bash
# LFS 13.1-systemd, section 8.39 — Bash-5.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bash.html

# Use Glibc's allocator and the now-installed native Readline library.
# The release-specific docdir keeps the final shell documentation separate.
./configure --prefix=/usr             \
            --without-bash-malloc     \
            --with-installed-readline \
            --docdir=/usr/share/doc/bash-5.3
make

# Bash's run-all harness has no per-test status files and explicitly exits
# zero after iterating its run-* scripts, even if a diff found an anomaly.
# Record the exact list of registered scripts and their explanatory notes
# before ownership is transferred to the unprivileged tester account.
results=$section4_test_results
python3 - "$results" <<'PY'
import json
import pathlib
import re
import sys

tests = {}
for script in sorted(pathlib.Path('tests').glob('run-*')):
    if script.name in {'run-all', 'run-minimal', 'run-gprof'} or script.name.endswith(('.orig', '~')):
        continue
    notes = []
    for line in script.read_text(errors='replace').splitlines():
        match = re.fullmatch(r'\s*echo "(warning:.*?)"\s*(?:>&2)?\s*', line)
        if not match:
            match = re.fullmatch(r'\s*echo (warning:.*?)\s+>&2\s*', line)
        if match:
            # Shell echo removes the escape before a literal backtick.
            notes.append(match[1].replace('\\`', '`'))
    tests[script.name] = notes
if len(tests) != 86:
    sys.exit('Unexpected Bash run-all registration count.')
(pathlib.Path(sys.argv[1]) / 'test-manifest.json').write_text(json.dumps(tests, indent=2) + '\n')
PY

# These tests must run as a non-root user with a controlling terminal.
# Restrict the recursive ownership change to the verified source tree.
# The locale and inherited core-file limit explain specific known diffs.
[[ $(id -u tester) == 101 && $(id -g tester) == 101 &&
   $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
    step_fail 'Unexpected Bash source directory or temporary tester account.'
chown -R tester .
locale -a > "$results/locales.txt"
su -s /usr/bin/bash tester -c 'ulimit -Hc' > "$results/tester-core-limit.txt"

# Expect allocates a pseudo-terminal for the child make process as in the
# book. Wait indefinitely for the complete suite, then propagate its
# status. A signal or an operating-system wait error is a test failure.
# Root's external tee keeps the raw PTY transcript outside tester's tree.
# --print-directory supplies a final make marker even at recursion level 0.
#
# The launcher keeps the workspace lock open in the recipe shell. Bash's
# variable redirection tests expect the first free descriptor to be 10.
# Close only the inherited workspace directory descriptor in this child,
# leaving the recipe, namespace supervisor and host runner holding the lock.
# BASHPID identifies this subshell, whereas $$ still names the recipe shell.
if (
    for entry in /proc/"$BASHPID"/fd/[0-9]*; do
        if [[ -d $entry && $(readlink -- "$entry") == /var/lib/wisteria ]]; then
            test_fd=${entry##*/}
            printf 'Closing workspace descriptor %s in the test child only.\n' "$test_fd"
            exec {test_fd}<&-
        fi
    done
    exec env LC_ALL=C.UTF-8 su -s /usr/bin/expect tester
) 2>&1 <<'EXPECT' | tee "$results/make-tests.log"
set timeout -1
spawn make --print-directory tests
expect eof
set result [wait]
lassign $result _ _ os_error value
if {$os_error != 0 || [llength $result] != 4} { exit 1 }
exit $value
EXPECT
then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-tests-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"

# Match the observed run-* sections and diff payloads to the pinned book,
# test source and reference transcript. The standard book build lacks the
# BIG5 and SJIS locales, and some hosts restrict core-file limits. The
# reference additionally records particular exec, printf and tracing
# results. Never allow an arbitrary diff from one of those named tests.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/837-bash-5.3
if ! python3 - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
import collections
import json
import pathlib
import re
import sys

results = pathlib.Path(sys.argv[1])
manifest = json.loads((results / 'test-manifest.json').read_text())
locales = set((results / 'locales.txt').read_text().lower().splitlines())
missing_big5 = 'zh_tw.big5' not in locales
missing_sjis = 'ja_jp.sjis' not in locales
limited_core = (results / 'tester-core-limit.txt').read_text().strip() == '0'
valid = sys.argv[2:] == ['0', '0']

# Each tuple is one normal diff hunk's lines, excluding the numeric
# line-range header. Group warnings and the exact differing payloads
# separately; an unrelated error, extra hunk or incomplete run is fatal.
known = {
    'run-builtins': [
        ('< 0', '---', '> unlimited'),
        ('< ./builtins11.sub: line 28: ulimit: core file size: cannot modify limit: Invalid argument',),
    ] if limited_core else [],
    'run-execscript': [
        ("< trap -- 'echo USR1' SIGUSR1",), ("> trap -- 'echo USR1' SIGUSR1",),
        ("< trap -- 'echo USR1' SIGUSR1",), ("> trap -- 'echo USR1' SIGUSR1",),
        ('> ./exec17.sub: line 37: 4: Bad file descriptor',),
        ('> ./exec17.sub: line 61: 4: Bad file descriptor',),
    ],
    'run-glob-test': [
        ('< glob2.sub: warning: you do not have the zh_TW.big5 locale installed;',
         '< glob2.sub: warning: that may cause some of these tests to fail.'),
        ('< ./glob2.sub: line 44: warning: setlocale: LC_ALL: cannot change locale (zh_TW.big5): No such file or directory',),
        ('< argv[1] = <AαB>', '---', '> argv[1] = <A£\\B>'),
        ('< argv[1] = <aαb>', '< 0000000 141 316 261 142', '---',
         '> argv[1] = <a£\\b>', '> 0000000 141 243 134 142'),
        ('< ./glob2.sub: line 65: warning: setlocale: LC_ALL: cannot change locale (zh_TW.big5): No such file or directory',
         '< /sources/bash-5.3/bash: warning: setlocale: LC_ALL: cannot change locale (zh_TW.big5): No such file or directory'),
    ] if missing_big5 else [],
    'run-intl': [('< Passed all 1572 Unicode tests', '---', '> Passed all 1770 Unicode tests')]
               if missing_big5 and missing_sjis else [],
    'run-printf': [('< ./printf7.sub: line 88: printf: Value too large for defined data type', '< ', '---', '> XY')],
    'run-set-x': [('> ./set-x1.sub: line 18: BASH_XTRACEFD: 4: invalid value for trace file descriptor',)],
}
header = re.compile(r'\d+(?:,\d+)?[acd]\d+(?:,\d+)?')
footer = re.compile(r"make(?:\[\d+\])?: Leaving directory '/sources/bash-5\.3'")
lines = (results / 'make-tests.log').read_text(encoding='utf-8', errors='surrogateescape').splitlines()
sentinel = 'Any output from any test, unless otherwise noted, indicates a possible anomaly'
marker_positions = [i for i, line in enumerate(lines) if line == sentinel]
if len(marker_positions) != 1:
    print('Missing or repeated Bash run-all startup marker.')
    sys.exit(1)
position = marker_positions[0] + 1
sections = {}
current = None
ended = False
for line in lines[position:]:
    if footer.fullmatch(line):
        ended = True
        current = None
        continue
    if re.fullmatch(r'run-[\w-]+', line):
        if ended or line not in manifest or line in sections:
            print(f'Unexpected or duplicate Bash test group: {line}')
            valid = False
        current = line
        sections[current] = []
    elif current is not None:
        sections[current].append(line)
    elif line:
        print(f'Unexpected Bash test harness output: {line!r}')
        valid = False
if list(sections) != list(manifest) or not ended:
    print(f'Bash suite incomplete: {len(sections)} of {len(manifest)} registered groups.')
    valid = False

confirmed = 0
for run, section in sections.items():
    remaining = collections.Counter(known.get(run, []))
    permitted_notes = collections.Counter(manifest.get(run, []))
    if run == 'run-execscript':
        permitted_notes['foo'] = 2  # The reference's descriptor tests echo this value.
    if run == 'run-intl':
        for absent, locale in ((missing_big5, 'zh_TW.BIG5'), (missing_sjis, 'ja_JP.SJIS')):
            if absent:
                permitted_notes[f'unicode1.sub: warning: you do not have the {locale} locale installed;'] += 1
                permitted_notes['unicode1.sub: that will cause some of these tests to be skipped.'] += 1
    index = 0
    while index < len(section):
        line = section[index]
        index += 1
        if not line:
            continue
        if permitted_notes[line] > 0:
            permitted_notes[line] -= 1
            continue
        if header.fullmatch(line):
            payload = []
            while index < len(section) and (section[index].startswith(('< ', '> ')) or section[index] == '---'):
                # BIG5's byte A3 may appear as an undecodable raw byte in
                # the PTY transcript. Normalize only that expected glyph.
                actual_line = section[index]
                if run == 'run-glob-test':
                    actual_line = actual_line.replace('\udca3', '£')
                payload.append(actual_line)
                index += 1
            hunk = tuple(payload)
            if remaining[hunk] > 0:
                remaining[hunk] -= 1
                confirmed += 1
                print(f'{run}: accepted reference diff at {line}: {hunk!r}')
                continue
            print(f'{run}: unrecognized diff at {line}: {hunk!r}')
        else:
            print(f'{run}: unexpected output: {line!r}')
        valid = False
    # These locale and core-limit differences occur as linked groups.
    # Require their complete evidence if any of the known hunks appeared.
    if run in {'run-builtins', 'run-glob-test', 'run-intl'} and remaining:
        unused = sum(remaining.values())
        total = len(known.get(run, []))
        if unused not in (0, total):
            print(f'{run}: incomplete known diagnostic group.')
            valid = False
    if run == 'run-execscript':
        removed = remaining[("< trap -- 'echo USR1' SIGUSR1",)]
        inserted = remaining[("> trap -- 'echo USR1' SIGUSR1",)]
        if removed != inserted:
            print(f'{run}: signal output moved without a matching insertion or deletion.')
            valid = False
print(f'Completed Bash test groups: {len(sections)}')
print(f'Accepted reference diff hunks: {confirmed}')
sys.exit(0 if valid else 1)
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Bash test suite failed or contains unexplained output.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

# The book starts a newly installed login shell at this point. The native
# wrapper still needs its current process to preserve results and remove
# the extracted directory. After it exits, the host's separate verifier
# and subsequent package sessions exec the installed /usr/bin/bash in a
# fresh chroot with the managed environment, fulfilling that handoff.

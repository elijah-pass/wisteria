#!/bin/bash
# Sourced by the final Binutils recipe after compilation.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/binutils.html

run_binutils_tests() {
    local results=$section4_test_results/binutils
    local -a make_status
    mkdir -m 0700 -- "$results" "$results/native-reports"

    # -k lets make finish all independent test targets despite a failure.
    # Capture make's and tee's actual exit statuses separately, including
    # on a failed test. Copy details from the disposable build even if a
    # package check cannot proceed to installation.
    if make -k check 2>&1 | tee "$results/make-check.log"; then
        make_status=("${PIPESTATUS[@]}")
    else
        make_status=("${PIPESTATUS[@]}")
    fi
    printf 'make-check-exit=%s\ntee-exit=%s\n' "${make_status[@]}" > "$results/status.txt"
    find -P . -xdev -type f \( -name '*.sum' -o -name '*.log' -o -name '*.trs' \) \
        -exec cp --parents --target-directory="$results/native-reports" -- {} +

    # The pinned LFS reference run identifies gp-gmon as the one expected
    # failing profiler test. Preserve the conversion's mapping and the
    # profiled executable's ELF metadata so its precise cause can be
    # distinguished from a failure to build, execute, or convert a file.
    local gmon=gprofng/tmpdir/gp-gmon
    if [[ -f $gmon/a.out && ! -L $gmon/a.out && -s $gmon/gmon.out &&
          -f $gmon/gmontst.er/map.xml && ! -L $gmon/gmontst.er/map.xml &&
          -f $gmon/gmontst.er/log.xml && ! -L $gmon/gmontst.er/log.xml ]]; then
        mkdir -m 0700 -- "$results/gp-gmon"
        cp -- "$gmon/gmontst.er/map.xml" "$gmon/gmontst.er/log.xml" "$results/gp-gmon/"
        readelf -W -h -S "$gmon/a.out" > "$results/gp-gmon/elf.txt"
    fi

    # The makefiles for these six enabled tools invoke DejaGNU, and some
    # can return success even if runtest was missing. Require independent
    # summaries and detailed logs with matching final totals; a missing
    # suite must never be interpreted as a suite with no failures.
    if ! python3 - "$results" "${make_status[@]}" <<'PY' | tee "$results/summary.txt"
import collections
import pathlib
import re
import sys

results = pathlib.Path(sys.argv[1])
reports = results / 'native-reports'
make_status, tee_status = map(int, sys.argv[2:])
required = (
    'gas/testsuite/gas.sum', 'binutils/binutils.sum', 'ld/ld.sum',
    'libctf/libctf.sum', 'libsframe/libsframe.sum', 'gprofng/gprofng.sum',
)
status = re.compile(r'^(PASS|FAIL|XFAIL|XPASS|KFAIL|KPASS|UNRESOLVED|UNSUPPORTED|UNTESTED|ERROR):')
labels = {
    'expected passes': 'PASS', 'unexpected failures': 'FAIL',
    'expected failures': 'XFAIL', 'unexpected successes': 'XPASS',
    'known failures': 'KFAIL', 'known successes': 'KPASS', 'unknown successes': 'KPASS',
    'unresolved testcases': 'UNRESOLVED', 'unsupported tests': 'UNSUPPORTED',
    'untested testcases': 'UNTESTED', 'DejaGnu errors': 'ERROR',
}
bad_status = {'FAIL', 'XPASS', 'KPASS', 'UNRESOLVED', 'ERROR'}
valid = make_status in (0, 2) and tee_status == 0
total = collections.Counter()
classified = 0

def expected_profiler_failure(path, line, log):
    # LFS 13.1's published test log records precisely this test name:
    # https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/820-binutils-2.47
    # The pinned gp-gmon.cc maps PIE text at file offset zero; upstream PR
    # gprofng/34502 corrects the offset. Require the failed call-tree check
    # after conversion and corroborating ELF and mapping details.
    if str(path) != 'gprofng/gprofng.sum' or line != 'FAIL: tmpdir/gp-gmon':
        return False
    diagnostic = ("No calltree for '/sources/binutils-2.47/build/gprofng/gprofng_wrapper "
                  "display gmon -O tmpdir/gp-gmon/gmontst.er tmpdir/gp-gmon/a.out tmpdir/gp-gmon/gmon.out'")
    evidence = results / 'gp-gmon'
    try:
        elf = (evidence / 'elf.txt').read_text()
        mapping = (evidence / 'map.xml').read_text()
        conversion = (evidence / 'log.xml').read_text()
    except OSError:
        return False
    text = re.search(r'^\s*\[\s*\d+\]\s+\.text\s+PROGBITS\s+[0-9a-fA-F]+\s+([0-9a-fA-F]+)\s', elf, re.M)
    return (diagnostic in log.read_text(errors='replace').splitlines()
            and re.search(r'Type:\s+DYN \(Position-Independent Executable file\)', elf)
            and text and int(text[1], 16) > 0
            and 'foffset="+0x00000000"' in mapping
            and 'name="tmpdir/gp-gmon/a.out"' in mapping
            and '<profile name="profile"' in conversion)

for name in required:
    if not (reports / name).is_file():
        print(f'Missing required DejaGNU suite: {name}')
        valid = False

for summary in sorted(reports.rglob('*.sum')):
    path = summary.relative_to(reports)
    lines = summary.read_text(errors='replace').splitlines()
    # DejaGNU can display intermediate summaries for multiple boards. The
    # suite-wide final marker has exactly the tool name and Summary ===.
    marker = re.compile(r'^\s*===\s+' + re.escape(summary.stem) + r'\s+Summary\s+===\s*$')
    ends = [i for i, line in enumerate(lines) if marker.match(line)]
    counts = collections.Counter()
    anomalies = collections.Counter()
    for line in lines:
        match = status.match(line)
        if match:
            counts[match[1]] += 1
            if match[1] in bad_status:
                anomalies[line] += 1
    log = summary.with_suffix('.log')
    if not ends or not counts or not log.is_file() or not log.stat().st_size or (str(path) in required and not counts['PASS']):
        print(f'Incomplete DejaGNU results: {path}')
        valid = False
        continue
    declared = collections.Counter()
    for line in lines[ends[-1] + 1:]:
        match = re.match(r'^# of ([A-Za-z ]+?)\s+(\d+)\s*$', line)
        if match:
            if match[1] in ('paths in test names', 'duplicate test names'):
                print(f'{path}: {match[1]}={match[2]}')
            elif match[1] == 'unexpected core files':
                if int(match[2]):
                    print(f'{path}: unexpected core files={match[2]}')
                    valid = False
            elif match[1] not in labels:
                print(f'{path}: unknown summary counter {match[1]}')
                valid = False
            else:
                declared[labels[match[1]]] = int(match[2])
    if any(counts[label] != declared[label] for label in labels.values()):
        print(f'{path}: status rows do not match final counters')
        valid = False

    # Compare adverse records with the paired detailed log. Accept only
    # the named reference profiler result with its observed cause; reject
    # an unrelated failure even if it belongs to the same tool.
    log_anomalies = collections.Counter()
    with log.open(errors='replace') as details:
        for line in details:
            line = line.rstrip('\r\n')
            match = status.match(line)
            if match and match[1] in bad_status:
                log_anomalies[line] += 1
    if anomalies != log_anomalies:
        print(f'{path}: unmatched adverse result records in summary/log')
        for line in (log_anomalies - anomalies):
            print(f'  Log-only result: {line}')
        valid = False
    for line, count in anomalies.items():
        if count == 1 and expected_profiler_failure(path, line, log):
            print(f'{path}: accepted {line} (reference profiler PIE mapping failure)')
            classified += 1
        else:
            print(f'{path}: review required ({count} occurrence(s)): {line}')
            valid = False
    print(f'{path}: ' + ', '.join(f'{name}={count}' for name, count in sorted(counts.items())))
    total.update(counts)

# The official reference and pinned makefiles report only these five
# enclosing make target errors for gp-gmon. Any unrelated make error or a
# nonzero command status without that accounted failure blocks installation.
make_errors = collections.Counter()
with (results / 'make-check.log').open(errors='replace') as output:
    for line in output:
        if re.match(r'^make(?:\[\d+\])?: \*\*\*', line):
            match = re.search(r'\[[^]]+?: ([\w-]+)\] Error (\d+)\s*$', line)
            if match:
                make_errors[(match[1], int(match[2]))] += 1
            else:
                print('Unexpected make error:', line.rstrip())
                valid = False
expected_errors = collections.Counter({('check-small', 1): 1, ('check-am', 2): 1,
                                      ('check-recursive', 1): 1, ('check-gprofng', 2): 1,
                                      ('do-check', 2): 1})
if classified == 1:
    if make_status != 2 or make_errors != expected_errors:
        print('Unaccounted make errors:', dict(make_errors))
        valid = False
elif make_status != 0 or make_errors:
    print('Unaccounted make errors:', dict(make_errors))
    valid = False
if classified != total['FAIL'] or classified > 1 or any(total[key] for key in bad_status - {'FAIL'}):
    valid = False
print('Total DejaGNU records:', ' '.join(f'{name}={count}' for name, count in sorted(total.items())))
print(f'Accepted reference profiler failures: {classified}')
print(f'make-check-exit={make_status}; tee-exit={tee_status}')
sys.exit(0 if valid else 1)
PY
    then
        printf 'decision=review-required\n' >> "$results/status.txt"
        step_fail 'Final Binutils tests require review; inspect the saved suite reports.'
    fi
    printf 'decision=accepted\n' >> "$results/status.txt"
}

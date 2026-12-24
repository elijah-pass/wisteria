#!/bin/bash
# Sourced by the final GCC recipe in its dedicated build directory.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gcc.html

run_gcc_tests() {
    local results=$section4_test_results/gcc helper_jobs=${MAKEFLAGS#-j}
    local -a make_status summary_status
    mkdir -m 0700 -- "$results" "$results/native-reports"

    # The book changes ownership only of the generated build directory.
    # A canonical path check prevents recursively changing any other tree.
    # tester can write its reports there but cannot change the staging
    # scripts or root-owned attempt log outside the source directory.
    [[ $PWD == "$source_path/build" && $(readlink -e -- .) == "$PWD" &&
        $(id -un tester) == tester && $(id -u tester) == 101 && $(id -g tester) == 101 &&
        $helper_jobs =~ ^[1-9][0-9]*$ ]] || step_fail 'Unexpected GCC test directory, account or job count.'
    chown -R tester .

    # Keep the guest's native PATH explicit across the account switch and
    # use the selected parallel job count. make -k runs independent tests
    # even when an earlier target fails. DejaGNU's first verbosity level
    # includes the native child-process termination reason in its detailed
    # logs, which is needed to distinguish the documented AVX512 execution
    # case from unrelated failures. This changes logging, not test selection.
    if su tester -c "PATH=/usr/bin:/usr/sbin make -j$helper_jobs -k check RUNTESTFLAGS=--verbose" 2>&1 | tee "$results/make-check.log"; then
        make_status=("${PIPESTATUS[@]}")
    else
        make_status=("${PIPESTATUS[@]}")
    fi
    printf 'make-check-exit=%s\ntee-exit=%s\n' "${make_status[@]}" > "$results/status.txt"

    # GCC supplies an upstream summary generator. Save its output as text
    # only; it can format the report as a proposed mail command and must
    # not be executed as shell code. The -t option keeps the original logs.
    if ../contrib/test_summary -t 2>&1 | tee "$results/test_summary.txt"; then
        summary_status=("${PIPESTATUS[@]}")
    else
        summary_status=("${PIPESTATUS[@]}")
    fi
    printf 'test-summary-exit=%s\ntest-summary-tee-exit=%s\n' "${summary_status[@]}" >> "$results/status.txt"

    # GCC merges parallel DejaGNU runs into .sum/.log pairs, retaining the
    # individual .sep reports as well. cp creates root-owned copies rather
    # than preserving tester ownership. Preserve all reports even if tests
    # have failed, and independently record the platform used for tests
    # whose known behavior depends on available CPU instruction sets.
    find -P . -xdev -type f \( -name '*.sum' -o -name '*.log' -o -name '*.sum.sep' -o \
        -name '*.log.sep' -o -name '*.trs' \) \
        -exec cp --parents --target-directory="$results/native-reports" -- {} +
    cat /proc/cpuinfo > "$results/cpuinfo.txt"
    uname -a > "$results/platform.txt"

    classify_gcc_tests "$results" "${make_status[@]}" "${summary_status[@]}"
}

# Keep the decision separate from running the suite so the preserved
# reports can also be checked against the same rules during an audit.
classify_gcc_tests() {
    local results=$1
    shift
    # Classify the merged DejaGNU records once. The book documents specific
    # GCC regressions associated with the native hardening settings. It is
    # not sufficient for a failure to share one of those test names: match
    # the failed check and its detailed log evidence to the expected cause.
    if ! python3 - "$results" "$@" <<'PY' | tee "$results/summary.txt"
import collections
import pathlib
import re
import sys

results = pathlib.Path(sys.argv[1])
reports = results / 'native-reports'
make_status, tee_status, summary_status, summary_tee = map(int, sys.argv[2:])
required = {'gcc', 'g++', 'libstdc++', 'libatomic', 'libgomp', 'libitm'}
status = re.compile(r'^(PASS|FAIL|XFAIL|XPASS|KFAIL|KPASS|UNRESOLVED|UNSUPPORTED|UNTESTED|ERROR):')
labels = {
    'expected passes': 'PASS', 'unexpected failures': 'FAIL',
    'expected failures': 'XFAIL', 'unexpected successes': 'XPASS',
    'known failures': 'KFAIL', 'known successes': 'KPASS', 'unknown successes': 'KPASS',
    'unresolved testcases': 'UNRESOLVED', 'unsupported tests': 'UNSUPPORTED',
    'untested testcases': 'UNTESTED', 'DejaGnu errors': 'ERROR',
}
bad_status = {'FAIL', 'XPASS', 'KPASS', 'UNRESOLVED', 'ERROR'}
valid = tee_status == 0 and summary_status == 0 and summary_tee == 0 and make_status in (0, 2)
total = collections.Counter()
completed = set()
classified = collections.Counter()

# Restrict names to the exact test groups and patterns listed in §8.32.
# In the pinned source these i386 tests use the named assembly assertions.
known_i386_c = re.compile(
    r'gcc\.target/i386/(?:auto-init-padding-9|builtin-memmove-[\w-]+|'
    r'mem(?:cpy|set)-pr120683-[\w-]+|pr111657-1|pr115102|pr116896|'
    r'pr120881-2a|pr122343-4a)\.c$'
)
known_i386_cpp = re.compile(
    r'g\+\+\.target/i386/(?:memset-pr108585-1[ab]|mv(?:c)?-symbols[\w-]*|'
    r'pr112824-2|pr116896-1)\.C$'
)
# The release's reference test log records these additional exact checks.
# The default stack protector and PIE affect the tested assembly layouts.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/830-gcc-16.2.0
reference_i386 = {
    'gcc.target/i386/memset-pr70308-1a.c': {'check-function-bodies foo'},
    'gcc.target/i386/memset-pr70308-1b.c': {'check-function-bodies foo'},
    'gcc.target/i386/pr125355-2.c': {'check-function-bodies foo.cold'},
    'gcc.target/i386/pr125355.c': {'check-function-bodies foo'},
    'gcc.target/i386/xchg-4.c': {'scan-assembler rolw', 'scan-assembler-not mov'},
}
assembly_check = re.compile(
    r'(?<!\S)(?:scan-assembler(?:-not|-times)?|check-function-bodies|'
    r'scan-rtl-dump(?:-not|-times)?|scan-tree-dump(?:-not|-times)?)\b'
)
compile_check = '(test for excess errors)'
asan_test = 'c-c++-common/asan/rlimit-mmap-test-1.c'
asan_compile = (asan_test, '-O0 ' + compile_check)
asan_runtime = [(asan_test, '-O0 execution test'), (asan_test, '-O0 output pattern test')]
asan_diagnostic = re.compile(
    r'==\d+==ERROR: AddressSanitizer: out of memory: failed to allocate '
    r'0x[0-9a-f]+ \(\d+\) bytes of InternalMmapVector \(error code: 12\)'
)
plugin_tests = {
    'gcc.dg/plugin/crash-test-nested-ice.c',
    'gcc.dg/plugin/crash-test-nested-write-through-null.c',
}
plugin_option = '-fplugin=./crash_test_plugin.so '
plugin_cluster = collections.Counter({
    ('FAIL', plugin_option + '(test .sarif output for UTF-8-encoded parseable JSON)'): 1,
    ('FAIL', plugin_option + 'dg-regexp 13 not found: "during GIMPLE pass: crash_test"'): 1,
    ('XPASS', plugin_option + '(internal compiler error)'): 1,
    ('FAIL', plugin_option + compile_check): 1,
})
cpu_flags = [set(line.split(':', 1)[1].split()) for line in
             (results / 'cpuinfo.txt').read_text().splitlines() if line.startswith('flags') and ':' in line]
missing_avx512 = bool(cpu_flags) and not all(
    {'avx512f', 'avx512bw', 'avx512vl'}.issubset(flags) for flags in cpu_flags
)

def split_record(line):
    """Normalize test names and whitespace while preserving the check."""
    parts = line.split(maxsplit=2)
    if len(parts) != 3:
        return '', ''
    test = parts[1].removeprefix('/sources/gcc-16.2.0/gcc/testsuite/')
    return test, ' '.join(parts[2].split())

def known_codegen(test):
    return bool(known_i386_c.fullmatch(test) or known_i386_cpp.fullmatch(test))

def compilation_key(test, check):
    if (known_codegen(test) or test in reference_i386) and check.endswith(compile_check):
        return test, check.removesuffix(compile_check).strip()
    return None

def assertion_key(test, check):
    match = assembly_check.search(check)
    if match and (known_codegen(test) or check[match.start():] in reference_i386.get(test, ())):
        return test, check[:match.start()].strip()
    return None

def disposition(outcome, test, check, context):
    """Recognize named failure checks with the expected diagnostics."""
    if outcome != 'FAIL':
        return None
    if test == 'gcc.target/i386/shift-gf2p8affine-2.c':
        if missing_avx512 and 'execution test' in check and re.search(r'Illegal instruction|SIGILL', context, re.I):
            return 'book-listed AVX512-dependent execution test on CPU lacking AVX512'
    elif test == 'gcc.dg/ipa/pr122458.c' or test.removesuffix('.c') in (
            'gcc.dg/lto/toplevel-extended-asm-1', 'gcc.dg/lto/toplevel-simple-asm-1'):
        # The reference's paired-object LTO test names omit a .c suffix.
        # Absolute assembly labels can produce a text-relocation warning
        # or a rejected relocation when linked as a position-independent executable.
        name = test.removesuffix('.c').split('/')[-1]
        lto_prefix = f'c_lto_{name}_0.o-c_lto_{name}_1.o link, -O2 -flto'
        lto_options = {' -flto-partition=1to1'} if name == 'toplevel-extended-asm-1' else {
            f' -flto-toplevel-asm-heuristics -flto-partition={partition}'
            for partition in ('1to1', 'cache', 'max')
        }
        known_check = (test == 'gcc.dg/ipa/pr122458.c' and check == compile_check
                       or check in {lto_prefix + option for option in lto_options})
        if known_check and re.search(
                r'relocation[^\n]*can\s*not be used when making a PIE (?:object|executable)|'
                r'warning: creating DT_TEXTREL in a PIE', context, re.I):
            return 'book-listed link test using a relocation incompatible with default PIE'
    elif test == 'g++.dg/gomp/deprecate-1.C':
        if re.search(r'warning|multiline|diagnostic', check, re.I) and re.search(
                r'warning:[^\n]*deprecated[^\n]*OpenMP', context, re.I):
            return 'book-listed OpenMP deprecation diagnostic assertion'
    return None

for summary in sorted(reports.rglob('*.sum')):
    path = summary.relative_to(reports)
    lines = summary.read_text(errors='replace').splitlines()
    marker = re.compile(r'^\s*===\s+' + re.escape(summary.stem) + r'\s+Summary\s+===\s*$')
    ends = [i for i, line in enumerate(lines) if marker.match(line)]
    counts = collections.Counter()
    anomalies = collections.Counter()
    summary_passes = set()
    asan_summary_passes = set()
    for line in lines:
        match = status.match(line)
        if match:
            counts[match[1]] += 1
            if match[1] in bad_status:
                anomalies[line] += 1
            elif match[1] == 'PASS':
                test_record = split_record(line)
                if test_record[0] == asan_test:
                    asan_summary_passes.add(test_record)
                key = compilation_key(*test_record)
                if key is not None:
                    summary_passes.add(key)
    log = summary.with_suffix('.log')
    if not ends or not counts or not log.is_file() or not log.stat().st_size or (summary.stem in required and not counts['PASS']):
        print(f'Incomplete merged DejaGNU results: {path}')
        valid = False
        continue
    completed.add(summary.stem)
    declared = collections.Counter()
    for line in lines[ends[-1]+1:]:
        match = re.match(r'^# of ([A-Za-z ]+?)\s+(\d+)\s*$', line)
        if match:
            # Upstream also reports naming-quality counters, distinct from
            # test outcomes. Actual unexpected core files require review.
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

    # Keep recent command output around each exact adverse result in the
    # detailed merged log. This supplies evidence of the failed check and
    # avoids counting the same test once per preserved parallel shard.
    log_anomalies = collections.Counter()
    recent = collections.deque(maxlen=120)
    log_passes = set()
    required_passes = set()
    plugin_records = collections.defaultdict(collections.Counter)
    plugin_evidence = collections.defaultdict(set)
    asan_seen = False
    asan_pending = []
    with log.open(errors='replace') as log_file:
        for raw in log_file:
            line = raw.rstrip('\r\n')
            recent.append(line)
            # Release GCC omits nested ICE details after the deliberately
            # injected placeholder error. The upstream report supplies
            # the same missing-diagnostic cluster (including its XPASS).
            # https://www.mail-archive.com/gcc-patches%40gcc.gnu.org/msg413636.html
            if 'error: placeholder' in line or 'confused by earlier errors, bailing out' in line:
                for test in plugin_tests:
                    if test + ':' in line:
                        if 'error: placeholder' in line:
                            plugin_evidence[test].add('placeholder')
                        if 'confused by earlier errors, bailing out' in line:
                            plugin_evidence[test].add('bailout')
            match = status.match(line)
            if not match:
                continue
            outcome = match[1]
            if asan_pending:
                if outcome == 'PASS' and split_record(line) == asan_pending[0]:
                    asan_pending.pop(0)
                    if not asan_pending:
                        print(f'{path}: confirmed expected AddressSanitizer mmap failure output and passing test')
                else:
                    print(f'{path}: unexpected result after AddressSanitizer mmap failure output: {line}')
                    valid = False
                    asan_pending.clear()
            if outcome == 'PASS':
                key = compilation_key(*split_record(line))
                if key is not None:
                    log_passes.add(key)
            if outcome not in bad_status:
                continue
            # This pinned test deliberately sets RLIMIT_AS to zero, then
            # expects its allocation to fail and print this exact message.
            # The detailed log includes the program's output before the
            # harness marks the execution and output pattern as passing.
            # Exclude just this output, with matching compile/run/pattern
            # PASS records in both reports; other ERROR lines require review.
            if outcome == 'ERROR' and line == 'ERROR: Failed to mmap' and not asan_seen:
                previous = list(recent)
                if (summary.stem in ('gcc', 'g++') and len(previous) >= 7
                        and previous[-4].rstrip() == 'spawning command ./rlimit-mmap-test-1.exe'
                        and asan_diagnostic.fullmatch(previous[-2])
                        and any(entry.startswith('PASS:') and split_record(entry) == asan_compile
                                for entry in previous[-12:-4])
                        and {asan_compile, *asan_runtime} <= asan_summary_passes):
                    asan_seen = True
                    asan_pending = asan_runtime.copy()
                    continue
            log_anomalies[line] += 1
            test, check = split_record(line)
            if test in plugin_tests:
                plugin_records[test][(outcome, check)] += 1
                continue
            key = assertion_key(test, check) if outcome == 'FAIL' else None
            if key is not None and key in summary_passes:
                # Match the compilation result for the same test and
                # options, even when assembly output separates the records.
                required_passes.add(key)
                reason = 'documented code-generation assertion after successful compilation'
            else:
                reason = disposition(outcome, test, check, '\n'.join(recent))
            if reason:
                classified[outcome] += 1
                print(f'{path}: accepted {line} — {reason}')
            else:
                print(f'{path}: review required: {line}')
                valid = False
    if asan_pending:
        print(f'{path}: missing passing results after expected AddressSanitizer mmap failure output')
        valid = False
    if required_passes - log_passes:
        print(f'{path}: missing detailed log confirmation of successful compilation: {sorted(required_passes - log_passes)}')
        valid = False
    for test, records in plugin_records.items():
        if records == plugin_cluster and plugin_evidence[test] == {'placeholder', 'bailout'}:
            for (outcome, check), count in records.items():
                classified[outcome] += count
                print(f'{path}: accepted {outcome}: {test} {check} — documented release-mode nested ICE diagnostic')
        else:
            print(f'{path}: review required: {test}: incomplete or unexpected nested ICE diagnostic cluster: {dict(records)}')
            valid = False
    if log_anomalies != anomalies:
        print(f'{path}: unmatched adverse result records in summary/log')
        valid = False
    total.update(counts)
    print(f'{path}: ' + ', '.join(f'{name}={count}' for name, count in sorted(counts.items())))

if required - completed:
    print('Missing required completed suites:', ', '.join(sorted(required - completed)))
    valid = False

# An accepted named assertion can cause make -k to return 2. Distinguish
# test target errors from compilation, missing infrastructure or other
# failed commands. A nonzero status without an accounted failure is never
# sufficient evidence of a successfully completed suite.
make_errors = []
with (results / 'make-check.log').open(errors='replace') as output:
    for line in output:
        if re.match(r'^make(?:\[\d+\])?: \*\*\*', line):
            make_errors.append(line.rstrip())
for line in make_errors:
    if not re.search(r'\[[^\]]+?: check(?:[-\w+]+)?\] Error [12](?: \(ignored\))?$', line):
        print(f'Unexpected make error: {line}')
        valid = False
if make_status != 0 and (not make_errors or not classified):
    valid = False
if (classified['FAIL'] != total['FAIL'] or classified['XPASS'] != total['XPASS']
        or total['KPASS'] or total['UNRESOLVED'] or total['ERROR']):
    valid = False

print('Total DejaGNU records:', ' '.join(f'{name}={count}' for name, count in sorted(total.items())))
print(f'Accepted documented failures: {classified["FAIL"]}')
print(f'Accepted documented unexpected successes: {classified["XPASS"]}')
print(f'make-check-exit={make_status}; tee-exit={tee_status}; test-summary-exit={summary_status}; test-summary-tee-exit={summary_tee}')
sys.exit(0 if valid else 1)
PY
    then
        printf 'decision=review-required\n' >> "$results/status.txt"
        step_fail 'Final GCC tests require review; inspect the saved suite reports.'
    fi
    printf 'decision=accepted\n' >> "$results/status.txt"
}

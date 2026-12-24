#!/bin/bash
# Common test capture for the Phase 6 packages with a successful make
# check exit. Packages with documented failures use their own classifiers.
run_phase6_check() {
    local results=$section4_test_results
    local -a test_status

    # tee keeps the live console and a separate transcript. PIPESTATUS is
    # an array of individual exit codes. Save it before another command
    # overwrites it, even if the pipeline fails under Bash's errexit.
    if "$@" 2>&1 | tee "$results/make-check.log"; then
        test_status=("${PIPESTATUS[@]}")
    else
        test_status=("${PIPESTATUS[@]}")
    fi
    printf 'make-check-exit=%s\ntee-exit=%s\ntest-jobs=%s\n' \
        "${test_status[@]}" "${MAKEFLAGS#-j}" > "$results/status.txt"

    # Preserve the source-relative paths because multiple suites can use
    # the same report names. Physical traversal avoids following symlinks.
    mkdir -m 0700 -- "$results/native-reports"
    find -P . -xdev -type f \( -name '*.trs' -o -name '*.log' -o -path './tests/testsuite.dir/*' \) \
        -exec cp --parents -t "$results/native-reports" -- {} +
    if (( test_status[0] != 0 || test_status[1] != 0 )); then
        printf 'decision=review-required\n' >> "$results/status.txt"
        step_fail "$step_id test suite or log capture failed."
    fi

    # Read the saved reports, not interleaved console lines. The pinned
    # release's test logs give the group sizes for the default build.
    # Skips vary with the environment. Keep them distinct from passes.
    if ! python3 -I - "$step_id" "$results" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

step, directory = sys.argv[1:]
results = Path(directory)
reports = results / "native-reports"
if step == "08-68-kbd":
    # Autotest numbers its unit tests. Parallel workers finish out of
    # order, so compare the set of completed numbers with the full range.
    transcript = (results / "make-check.log").read_text(errors="replace")
    log = reports / "tests/testsuite.log"
    if not log.is_file() or not log.stat().st_size:
        sys.exit("Missing Kbd Autotest log")
    cases = re.findall(r"^\s*(\d+): .*?\s(ok|skipped)(?: \(.*\))?$", transcript, re.M)
    if sorted(int(number) for number, _ in cases) != list(range(1, 90)):
        sys.exit("Incomplete Kbd unit test results")
    counts = Counter(outcome for _, outcome in cases)
    for outcome, word in (("ok", "successful"), ("skipped", "skipped")):
        if counts[outcome] and f"{counts[outcome]} tests were {word}." not in transcript:
            sys.exit(f"Kbd summary disagrees with {outcome} results")
    if not counts["ok"]:
        sys.exit("No successful Kbd unit tests")
    print(f"PASS={counts['ok']} SKIP={counts['skipped']}")
else:
    # Automake writes one .trs file per script, possibly with several
    # TAP assertions. Only the initial summary block is authoritative.
    expected = {
        "08-62-diffutils": [33, 344],
        "08-66-gzip": [30],
        "08-71-patch": [49],
        "08-73-texinfo": [0, 1, 1, 11, 29, 60, 90, 127],
    }
    expected_xfails = {
        "08-62-diffutils": {"large-subopt"},
        "08-71-patch": {"context-format", "dash-o-append"},
    }
    # Assign each report to the nearest enclosing suite. In particular,
    # Texinfo's many_input_files suite sits inside another test directory.
    suites = {suite.parent: [] for suite in reports.rglob("test-suite.log")}
    for report in reports.rglob("*.trs"):
        owner = next((parent for parent in report.parents if parent in suites), None)
        if owner is None:
            sys.exit(f"Report outside a suite: {report}")
        suites[owner].append(report)
    totals = []
    for directory, scripts in sorted(suites.items()):
        suite = directory / "test-suite.log"
        counts = Counter()
        for report in scripts:
            log = report.with_suffix(".log")
            entries = re.findall(r"^:test-result: (\w+)$", report.read_text(), re.M)
            if not log.is_file() or not entries or set(entries) - {"PASS", "SKIP", "XFAIL"}:
                sys.exit(f"Missing or unexpected results for {report}")
            if "XFAIL" in entries and report.stem not in expected_xfails.get(step, set()):
                sys.exit(f"Unrecognized XFAIL in {report}")
            counts.update(entries)
        header = suite.read_text(errors="replace").split("\n\n", 2)
        if len(header) < 2:
            sys.exit(f"Missing suite summary in {suite}")
        summary = dict(re.findall(r"^# (\w+):\s*(\d+)$", header[1], re.M))
        counts["TOTAL"] = counts.total()
        labels = ("TOTAL", "PASS", "SKIP", "XFAIL", "FAIL", "XPASS", "ERROR")
        if summary != {key: str(counts[key]) for key in labels}:
            sys.exit(f"Suite totals disagree with individual reports in {suite}")
        if counts["TOTAL"] and not counts["PASS"]:
            sys.exit(f"No passing tests in {suite}")
        totals.append(counts["TOTAL"])
        print(suite.parent.relative_to(reports), *(f"{key}={counts[key]}" for key in labels))
    if sorted(totals) != expected[step]:
        sys.exit(f"Unexpected suite sizes for {step}: {totals}")
PY
    then
        printf 'decision=review-required\n' >> "$results/status.txt"
        step_fail "$step_id test results require review."
    fi
    printf 'decision=accepted\n' >> "$results/status.txt"
}

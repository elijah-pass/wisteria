#!/bin/bash
# LFS 13.1-systemd, section 8.80 — Procps-ng-4.0.7.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/procps-ng.html

# Build the process tools against the installed Systemd libraries and
# use wide-character Ncurses for watch. Util-linux supplies kill in the
# next step. Keep only the shared Libproc2 library.
./configure --prefix=/usr                           \
            --docdir=/usr/share/doc/procps-ng-4.0.7 \
            --disable-static                        \
            --disable-kill                          \
            --enable-watch8bit                      \
            --with-systemd
make

# The tests inspect running processes and use the unprivileged Chapter 7
# account. Limit the ownership change to the freshly extracted tree.
[[ $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
    step_fail 'Unexpected Procps-ng source directory.'
chown -R tester .
results=$section4_test_results
# An inherited session outside the private PID namespace appears as SID
# zero. The pgrep suite needs a visible session for its test processes.
# setsid starts one and --wait returns the exit status of the child.
if su tester -c "PATH=$PATH setsid --wait make check" 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"

# A DejaGNU failure stops recursive Make before the separate standalone
# suite. Run the omitted target as tester so the ps exception can never
# hide missing tests. The classifier still checks the original failure.
if (( test_status[0] == 2 && test_status[1] == 0 )) && [[ ! -e test-suite.log ]] &&
    grep -Fxq 'FAIL: ps with output flag bsdtime,cputime,etime,etimes' testsuite/ps.sum; then
    su tester -c "PATH=$PATH setsid --wait make check-TESTS" 2>&1 | tee "$results/standalone-check.log"
fi

# DejaGNU writes a separate summary and detailed log for each tool.
# Automake handles the eight standalone programs in a separate suite.
mkdir -m 0700 -- "$results/native-reports"
find -P testsuite library/tests src/tests -xdev -type f \
    \( -name '*.log' -o -name '*.sum' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +
if [[ -f test-suite.log && ! -L test-suite.log ]]; then
    cp -- test-suite.log "$results/native-reports/"
fi

# Compare the named verdicts with the summary for each registered tool.
# The kernel accounting option can affect exactly one ps output test.
# An unrelated failure or a truncated suite must still stop installation.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/878-procps-ng-4.0.7
if ! python3 -I - "$results/native-reports" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
expected = {
    "pmap": 17, "slabtop": 4, "hugetop": 3, "sysctl": 8, "w": 11,
    "free": 15, "lib": 8, "pgrep": 38, "pkill": 7, "ps": 26,
    "pwdx": 3, "uptime": 4, "vmstat": 6,
}
known = "FAIL: ps with output flag bsdtime,cputime,etime,etimes"
failures = []
for tool, total in expected.items():
    reports = []
    for ext in ("sum", "log"):
        report = (root / "testsuite" / f"{tool}.{ext}").read_text(errors="replace")
        if f"=== {tool} Summary ===" not in report:
            sys.exit(f"Missing DejaGNU summary: {tool}.{ext}")
        # The summary has one result per line. In the detailed log a
        # command can print without a newline, attaching the verdict to
        # the preceding output. Require the same ordered records in both.
        start = "^" if ext == "sum" else ""
        outcomes = re.findall(start + r"(?:PASS|FAIL|UNSUPPORTED|UNTESTED|XPASS|XFAIL|UNRESOLVED|ERROR): .+$",
                              report, re.M)
        counts = Counter(line.split(":", 1)[0] for line in outcomes)
        if (len(outcomes) != total or not counts["PASS"] or
                set(counts) - {"PASS", "FAIL", "UNSUPPORTED", "UNTESTED"}):
            sys.exit(f"Unexpected Procps-ng outcome: {tool} {counts}")
        for label, keyword in (("expected passes", "PASS"), ("unexpected failures", "FAIL"),
                               ("unsupported tests", "UNSUPPORTED"), ("untested testcases", "UNTESTED")):
            matches = re.findall(rf"^# of {label}\s+(\d+)$", report, re.M)
            if matches != ([str(counts[keyword])] if counts[keyword] else []):
                sys.exit(f"DejaGNU totals disagree for {tool}: {label}")
        reports.append(outcomes)
    if reports[0] != reports[1]:
        sys.exit(f"DejaGNU reports disagree: {tool}")
    failures.extend((tool, line) for line in reports[0] if line.startswith("FAIL:"))
    print(tool, dict(counts))

if failures not in ([], [("ps", known)]):
    sys.exit(f"Unexpected Procps-ng failures: {failures}")
if failures:
    print(f"Documented kernel accounting case: {known}")

# Require the complete Automake suite even when the ps exception occurs.
scripts = list(root.rglob("*.trs"))
if len(scripts) != 8:
    sys.exit("Expected all eight Procps-ng standalone tests.")
for script in scripts:
    if (re.findall(r"^:test-result: (\w+)$", script.read_text(), re.M) != ["PASS"]
            or not script.with_suffix(".log").is_file()):
        sys.exit(f"Unexpected standalone result: {script}")
aggregate = (root / "test-suite.log").read_text(errors="replace").split("\n\n")[1]
if not re.search(r"^# PASS:\s+8$", aggregate, re.M):
    sys.exit("Incomplete Procps-ng standalone suite.")
if sys.argv[2:] != ["2" if failures else "0", "0"]:
    sys.exit("Procps-ng exit codes disagree with the reports.")
print("Standalone suite: 8 PASS")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Procps-ng test results require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"
make install

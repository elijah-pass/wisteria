#!/bin/bash
# LFS 13.1-systemd, section 8.64 — Groff-1.24.1.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/groff.html

# Select US letter as the default for printed output. A later system
# setting in /etc/papersize can override this build-time choice.
PAGE=letter ./configure --prefix=/usr

# The book specifies a serial build. -j1 overrides MAKEFLAGS for this
# invocation. The subsequent test run can use the runner's worker count.
make -j1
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

# The known neqn smoke test checks for a register in eqn output. Allow
# that test alone to fail with status 1. Require the complete suite and
# a matching log for each verdict, even if the known failure disappears.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/862-groff-1.24.1
if ! python3 - "$results/native-reports" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
known_failure = "src/preproc/eqn/tests/neqn-smoke-test.sh"
expected_failures = {
    "tmac/tests/pdf_bookmark-starting-with-control-char-works.sh",
    "src/roff/groff/tests/current-language-and-environment-in-sync.sh",
    "src/roff/groff/tests/stringup-request-transforms-non-basic-latin.sh",
    "tmac/tests/e_footnotes-work-with-columns.sh",
}
counts = Counter()
for report in root.rglob("*.trs"):
    name = report.relative_to(root).as_posix().removesuffix(".trs")
    verdict, = re.findall(r"^:test-result: (\w+)$", report.read_text(), re.M)
    if verdict == "PASS":
        code = 0
    elif verdict == "SKIP":
        code = 77
    elif verdict == "XFAIL" and name in expected_failures:
        code = 1
    elif verdict == "FAIL" and name == known_failure:
        code = 1
        print(f"Documented failure: {name}")
    else:
        sys.exit(f"Unexpected Groff outcome: {verdict} {name}")
    log = report.with_suffix(".log").read_text(errors="replace").splitlines()
    if log[-1] != f"{verdict} {name} (exit status: {code})":
        sys.exit(f"Unexpected Groff diagnostic: {name}")
    counts[verdict] += 1

aggregate = (root / "test-suite.log").read_text(errors="replace").split("\n\n")[1]
totals = dict(re.findall(r"^# (\w+):\s*(\d+)$", aggregate, re.M))
actual = {label: str(counts[label]) for label in ("PASS", "SKIP", "FAIL", "ERROR", "XFAIL", "XPASS")}
actual["TOTAL"] = str(counts.total())
print(actual)
if counts.total() != 316 or not counts["PASS"] or totals != actual:
    sys.exit("Incomplete or inconsistent Groff suite.")
if sys.argv[2:] != ["2" if counts["FAIL"] else "0", "0"]:
    sys.exit("Groff test status disagrees with the saved reports.")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Groff test results require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"
make install

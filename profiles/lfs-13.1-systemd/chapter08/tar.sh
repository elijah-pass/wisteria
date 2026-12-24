#!/bin/bash
# LFS 13.1-systemd, section 8.72 — Tar-1.35.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/tar.html

# ACL 2.4.0 requires this compatibility fix. Verify the patch against
# the pinned source manifest before applying it. -N rejects a reversed
# patch and -p1 strips the first path component from its filenames.
verify_source_input tar-1.35-acl_fix-1.patch
patch -Np1 -i ../tar-1.35-acl_fix-1.patch

# The book allows configure's root-only mknod probe inside the partially
# built system. Limit the override to this configure invocation.
FORCE_UNSAFE_CONFIGURE=1 ./configure --prefix=/usr
make

# Capture the Autotest transcript even if make returns 2. Keep the
# detailed report separately so the exact failing test can be inspected.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
if [[ -f tests/testsuite.log && ! -L tests/testsuite.log ]]; then
    cp -- tests/testsuite.log "$results/"
fi

# The release reference skips 20 groups and fails only group 233. The
# capability test can also pass or skip depending on filesystem support.
# Account for the complete numbered suite before accepting that exception.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/870-tar-1.35
if ! python3 - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from pathlib import Path
import re
import sys

results = Path(sys.argv[1])
make, capture = map(int, sys.argv[2:])
report = (results / "testsuite.log").read_text(errors="replace")
console = (results / "make-check.log").read_text(errors="replace")
groups = {}
for number, description, outcome in re.findall(
    r"^\s*(\d+): (.*?)\s+(ok|skipped|FAILED|expected failure|UNEXPECTED PASS)(?: \(.*\))?$",
    console, re.M,
):
    number = int(number)
    if number in groups:
        sys.exit(f"Duplicate Tar group: {number}")
    groups[number] = (description, outcome)
if capture or set(groups) != set(range(1, 245)):
    sys.exit("Incomplete Tar suite or failed transcript capture.")

skips = {20, 21, 90, 92, 98, 104, 105, 121, 144, 163, 190, 198,
         231, 232, 239, 240, 241, 242, 243, 244}
for number, (description, outcome) in sorted(groups.items()):
    if number == 233:
        if description != "capabilities: binary store/restore" or outcome not in {"ok", "skipped", "FAILED"}:
            sys.exit("Unexpected Tar capability test result.")
    elif outcome != ("skipped" if number in skips else "ok"):
        sys.exit(f"Unexpected Tar group {number}: {description} ({outcome})")
    if outcome != "ok":
        print(f"{number}: {description} ({outcome})")

capability = groups[233][1]
skipped = len(skips) + (capability == "skipped")
ran = len(groups) - skipped
if f"{skipped} tests were skipped." not in report:
    sys.exit("Tar skip counts disagree.")
if capability == "FAILED":
    if (make != 2 or f"ERROR: {ran} tests were run,\n1 failed unexpectedly." not in report
            or "capabs_raw01.at:28" not in report or "check-local] Error 1" not in console):
        sys.exit("Tar failure did not match the documented capability case.")
elif make or f"{ran} tests were successful." not in report:
    sys.exit("Tar success report or exit status disagrees with the group results.")
print(f"groups={len(groups)} skipped={skipped} capability={capability}")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Tar tests failed or require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install
# -C switches to the documentation subdirectory. Override docdir so
# the generated HTML manual is installed under the versioned location.
make -C doc install-html docdir=/usr/share/doc/tar-1.35

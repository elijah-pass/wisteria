#!/bin/bash
# LFS 13.1-systemd, section 8.61 — Coreutils-9.11.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/coreutils.html

# Check the pinned multibyte character patch like the source archive.
# -N skips already-applied hunks, -p1 strips the leading directory and
# -i reads the patch from the parent sources directory.
verify_source_input coreutils-9.11-i18n-1.patch
patch -Np1 -i ../coreutils-9.11-i18n-1.patch

# Regenerate the patched build system. -f forces regeneration and -v
# shows each tool. The old Gettext declaration prevents autoreconf -i,
# so ask Automake separately to add (-a) and refresh (-f) auxiliary files.
autoreconf -fv
automake -af
# Allow root only for this configure invocation, as required in chroot.
FORCE_UNSAFE_CONFIGURE=1 ./configure --prefix=/usr
make

# The launcher supplies a private device directory for this recipe.
# Confirm the test environment before the root suite can open a disk.
[[ $(findmnt -rn -o FSTYPE --mountpoint /dev) == tmpfs &&
    $(stat -c '%t:%T' /dev/null) == 1:3 && -c /dev/null &&
    -z $(find -P /dev -type b -print -quit) && ! -e /dev/loop-control ]] ||
    step_fail 'Expected private Coreutils test devices without block or loop devices.'

# The root and tester runs reuse report names. Save the first run before
# the second overwrites its results. PIPESTATUS separates the suite's
# exit code from tee's, even when a test has failed.
results=$section4_test_results
if make NON_ROOT_USERNAME=tester check-root 2>&1 | tee "$results/check-root.log"; then
    root_status=("${PIPESTATUS[@]}")
else
    root_status=("${PIPESTATUS[@]}")
fi
printf 'check-root-exit=%s\nroot-tee-exit=%s\n' "${root_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/root-reports"
find -P tests -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/root-reports" -- {} +
if (( root_status[0] != 0 || root_status[1] != 0 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Coreutils root tests or log capture failed.'
fi

# A second group enables tests of supplementary group membership. A
# subshell scopes the cleanup trap to the tester run. On an early exit
# it removes only the group just created in the target's account database.
(
    groupadd -g 102 dummy -U tester
    trap 'groupdel dummy' EXIT
    [[ $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
        step_fail 'Unexpected Coreutils source directory.'
    chown -R tester .
    # -k finishes the remaining tests after an error. Redirect stdin
    # away from the launcher terminal, whose PTY is outside the chroot.
    if su tester -c "PATH=$PATH MAKEFLAGS=$MAKEFLAGS make -k RUN_EXPENSIVE_TESTS=yes check" \
        < /dev/null 2>&1 | tee "$results/make-check.log"; then
        test_status=("${PIPESTATUS[@]}")
    else
        test_status=("${PIPESTATUS[@]}")
    fi
    printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" >> "$results/status.txt"
)
mkdir -m 0700 -- "$results/native-reports"
find -P tests gnulib-tests -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# Check the complete counts against the pinned x86_64 release. The
# tester run includes the root cases again, with privilege-based skips.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/859-coreutils-9.11
if ! python3 - "$results" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import re
import sys

results = Path(sys.argv[1])
if "make-check-exit=0\ntee-exit=0\n" not in (results / "status.txt").read_text():
    sys.exit("Coreutils tester run or log capture failed.")
for directory, expected in (("root-reports/tests", 41), ("native-reports/tests", 735),
                            ("native-reports/gnulib-tests", 577)):
    root = results / directory
    counts = Counter()
    for report in root.rglob("*.trs"):
        verdict, = re.findall(r"^:test-result: (\w+)$", report.read_text(), re.M)
        if verdict not in {"PASS", "SKIP"}:
            sys.exit(f"Unexpected Coreutils outcome in {report}: {verdict}")
        footer = report.with_suffix(".log").read_text(errors="replace").splitlines()[-1]
        code = 0 if verdict == "PASS" else 77
        if not footer.startswith(verdict + " ") or not footer.endswith(f" (exit status: {code})"):
            sys.exit(f"Missing matching Coreutils log: {report}")
        counts[verdict] += 1
    aggregate = (root / "test-suite.log").read_text(errors="replace").split("\n\n")[1]
    totals = dict(re.findall(r"^# (\w+):\s*(\d+)$", aggregate, re.M))
    actual = {label: str(counts[label]) for label in ("PASS", "SKIP", "FAIL", "ERROR", "XFAIL", "XPASS")}
    actual["TOTAL"] = str(counts.total())
    print(directory, actual)
    if counts.total() != expected or not counts["PASS"] or totals != actual:
        sys.exit(f"Incomplete Coreutils test results: {directory}")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Coreutils test results require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

# The book places chroot with system administration commands. Move the
# manual along with it and update the quoted section number in its header.
make install
mv -v /usr/bin/chroot /usr/sbin/
mv -v /usr/share/man/man1/chroot.1 /usr/share/man/man8/chroot.8
sed -i 's/"1"/"8"/' /usr/share/man/man8/chroot.8

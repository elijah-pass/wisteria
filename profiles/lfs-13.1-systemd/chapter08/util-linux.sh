#!/bin/bash
# LFS 13.1-systemd, section 8.81 — Util-linux-2.42.2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/util-linux.html

# Keep binaries and libraries in the merged /usr tree. Runtime state
# belongs in /run and the hardware clock's drift file under /var/lib.
# Shadow provides account tools. Other disabled programs and bindings
# need dependencies outside the base system. This build supplies kill.
./configure --bindir=/usr/bin     \
            --libdir=/usr/lib     \
            --runstatedir=/run    \
            --sbindir=/usr/sbin   \
            --disable-chfn-chsh   \
            --disable-login       \
            --disable-nologin     \
            --disable-su          \
            --disable-setpriv     \
            --disable-runuser     \
            --disable-pylibmount  \
            --disable-liblastlog2 \
            --disable-static      \
            --without-python      \
            ADJTIME_PATH=/var/lib/hwclock/adjtime \
            --docdir=/usr/share/doc/util-linux-2.42.2
make

# The book warns that root tests can alter devices. Use only the
# non-root make check target, never the standalone root harness. The
# launcher gives this package a private /dev without disk or loop nodes.
[[ $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
    step_fail 'Unexpected Util-linux source directory.'
[[ $(findmnt -rn -o FSTYPE --mountpoint /dev) == tmpfs &&
    -c /dev/null && $(stat -c '%t:%T' /dev/null) == 1:3 &&
    -z $(find -P /dev -type b -print -quit) && ! -e /dev/loop-control ]] ||
    step_fail 'Expected private Util-linux test devices without block or loop devices.'

results=$section4_test_results
(
    # Two tests require an fstab. Create a placeholder only if absent.
    # Noclobber prevents replacing a file. The subshell's EXIT trap
    # removes only our empty placeholder, even if the suite fails.
    [[ -d /etc && ! -L /etc && $(realpath -e /etc) == /etc ]] ||
        step_fail 'Unexpected configuration directory.'
    if [[ ! -e /etc/fstab && ! -L /etc/fstab ]]; then
        (set -C; : > /etc/fstab)
        placeholder=$(stat -c '%d:%i' /etc/fstab)
        trap '[[ -f /etc/fstab && ! -L /etc/fstab && ! -s /etc/fstab &&
            $(stat -c "%d:%i" /etc/fstab) == "$placeholder" ]] ||
            step_fail "Unexpected test fstab."
            rm -- /etc/fstab' EXIT
    elif [[ ! -f /etc/fstab || -L /etc/fstab ]]; then
        step_fail 'Unexpected fstab file type.'
    fi

    chown -R tester .
    # Check the actual identity before starting the suite. -k lets Make
    # finish independent checks after a failure. The root shell owns
    # the transcript, so the tester cannot overwrite the saved evidence.
    if su tester -c 'test "$(id -u)" = 101 && echo "test-uid=101" && make -k check' 2>&1 |
        tee "$results/make-check.log"; then
        test_status=("${PIPESTATUS[@]}")
    else
        test_status=("${PIPESTATUS[@]}")
    fi
    printf 'make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
)

# Preserve the test outputs and diffs as ordinary files. Physical find
# traversal excludes symlinks and avoids crossing nested mount points.
mkdir -m 0700 -- "$results/native-reports"
find -P tests/output tests/diff -xdev -type f \
    -exec cp --parents -t "$results/native-reports" -- {} +

# The harness counts executable test scripts, including skips and
# known failures. Its banner contains the full count even when a
# sub-test prints several lines. Permit only the documented inotify
# case, with a matching failure report and a saved inode-output diff.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/879-util-linux-2.42.2
if ! python3 -I - "$results" <<'PY' | tee "$results/summary.txt"
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
status = (root / "status.txt").read_text().splitlines()
log = (root / "make-check.log").read_text(errors="replace")
banner = re.findall(r"^  (All \d+ tests PASSED|\d+ tests of \d+ FAILED)$", log, re.M)
if "tee-exit=0" not in status or len(banner) != 1 or "test-uid=101" not in log.splitlines():
    sys.exit("Incomplete Util-linux test run or missing non-root guard.")
if banner == ["All 367 tests PASSED"] and "make-check-exit=0" in status:
    if re.search(r"\.\.\. FAILED\b", log):
        sys.exit("Util-linux verdicts disagree with the successful summary.")
elif banner == ["1 tests of 367 FAILED"] and "make-check-exit=2" in status:
    failed = re.findall(r"^\s*(\S+):\s+(.+?)\s+\.\.\. FAILED \(([^)]+)\)$", log, re.M)
    diff = root / "native-reports/tests/diff/lsfd/mkfds-inotify"
    if (failed != [("lsfd", "inotify", "lsfd/mkfds-inotify")]
            or not re.search(r"^      lsfd/mkfds-inotify$", log, re.M)
            or not diff.is_file() or "INOTIFY.INODES.RAW" not in diff.read_text(errors="replace")):
        sys.exit("Unexpected Util-linux failure.")
    print("Documented inotify case: lsfd/mkfds-inotify")
else:
    sys.exit(f"Unexpected Util-linux summary or exit status: {banner}")
print(banner[0])
for line in log.splitlines():
    if "... KNOWN FAILED" in line or "... SKIPPED" in line:
        print(line)
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Util-linux test results require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"
make install

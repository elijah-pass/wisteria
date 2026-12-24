#!/bin/bash
# LFS 13.1-systemd, section 8.82 — E2fsprogs-1.47.4.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/e2fsprogs.html

# Keep generated Makefiles and test images separate from the source.
# Use the shared ELF libraries and keep Util-linux's existing UUID,
# block identification, UUID daemon and filesystem-checking wrapper.
mkdir -v build
cd build
../configure --prefix=/usr       \
             --sysconfdir=/etc   \
             --enable-elf-shlibs \
             --disable-libblkid  \
             --disable-libuuid   \
             --disable-uuidd     \
             --disable-fsck
make

# The root suite attempts to allocate loop devices and create a device
# mapper target. Require the launcher's private tmpfs and the absence of
# block devices, loop control and dmsetup before starting those tests.
# The upstream scripts can then report unavailable devices as skips.
[[ $PWD == "$source_path/build" && $(pwd -P) == "$PWD" &&
    $(findmnt -rn -o FSTYPE --mountpoint /dev) == tmpfs &&
    -c /dev/null && $(stat -c '%t:%T' /dev/null) == 1:3 &&
    ! -e /dev/loop-control && ! -e /dev/mapper/control ]] ||
    step_fail 'Expected the private E2fsprogs build and device directories.'
block_device=$(find -P /dev -type b -print -quit)
[[ -z $block_device ]] && ! command -v dmsetup >/dev/null ||
    step_fail 'Unexpected block device or device-mapper tool in the test environment.'

# Use the book's default check target, including the library checks.
# Save the two pipeline statuses immediately because any later command
# overwrites PIPESTATUS. Capture the per-test logs before source cleanup.
results=$section4_test_results
if make check 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-check-exit=%s\ntee-exit=%s\ntest-jobs=%s\n' \
    "${test_status[@]}" "${MAKEFLAGS#-j}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P tests -maxdepth 1 -type f \
    \( -name '*.ok' -o -name '*.failed' -o -name '*.log' -o -name '*.slow' -o -name '*.out' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# test_post counts marker files. One skipped device-mapper case writes
# an .ok marker, while other skips write no marker. Reconcile the console
# with the actual source directories and markers to distinguish these cases.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/880-e2fsprogs-1.47.4
if ! python3 -I - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from pathlib import Path
import re
import sys

results = Path(sys.argv[1])
reports = results / "native-reports/tests"
console = (results / "make-check.log").read_text(errors="replace")
if sys.argv[2:] != ["0", "0"]:
    # The known prezeroed failure requires real loop devices. Here it
    # must skip. The rootdir ACL exception does not apply on target ext4.
    sys.exit("E2fsprogs suite or log capture failed in the private device environment.")

cases = {path.name for path in Path("../tests").glob("[a-z]_*") if path.is_dir()}
outcomes = {}
extent_setup = False
for line in console.splitlines():
    # f_extent_htree calls run_e2fsck once to prepare its fixture and
    # again after deleting directory entries. Require both successes
    # in order, but count only the final result as the case verdict.
    if line == "f_extent_htree: htree extent compression setup: ok":
        if extent_setup or "f_extent_htree" in outcomes:
            sys.exit("Duplicate or out-of-order extent setup result.")
        extent_setup = True
        continue
    match = re.fullmatch(r"([a-z]_[\w-]+): (?:.*: )?(ok|failed|skip|skipped(?: \(.*\)| for .*)?)", line)
    if not match:
        continue
    name, verdict = match.groups()
    if name == "f_extent_htree" and (not extent_setup or line != "f_extent_htree: htree extent compression: ok"):
        sys.exit("Missing extent setup or unexpected final extent result.")
    if name in outcomes:
        sys.exit(f"Duplicate verdict: {name}")
    outcomes[name] = verdict
if len(cases) != 407 or set(outcomes) != cases:
    sys.exit(f"Incomplete E2fsprogs results: {sorted(cases ^ outcomes.keys())}")

# The book's make check defers the slow cases. The two loop tests
# explicitly report unavailable devices under Wisteria's private /dev.
skips = {name: "skipped (slow test)" for name in cases
         if (Path("../tests") / name / "is_slow_test").is_file()}
skips.update({
    "e_brel_bma": "skipped",
    "e_irel_ima": "skipped",
    "f_mke2fs_baddisk": "skip",
    "m_assume_storage_prezeroed": "skipped (no loop devices)",
    "m_rootgnutar": "skipped (no libarchive)",
    "m_rootpaxtar": "skipped (no libarchive)",
    "m_roottar": "skipped (no libarchive)",
    "t_uninit_bg_rm": "skipped for Linux",
    "u_direct_io": "skipped (no loop devices)",
})
# The image of /dev can fit in its fixed-size fixture on a small tmpfs.
if outcomes["m_devdir"] == "skipped":
    skips["m_devdir"] = "skipped"
for name, verdict in sorted(outcomes.items()):
    if verdict != skips.get(name, "ok"):
        sys.exit(f"Unexpected E2fsprogs outcome: {name}: {verdict}")
    if name in skips:
        print(f"{name}: {verdict}")

passed = {name for name, verdict in outcomes.items() if verdict == "ok"}
markers = {path.stem for path in reports.glob("*.ok")}
if markers != passed | {"f_mke2fs_baddisk"} or any(reports.glob("*.failed")):
    sys.exit("E2fsprogs marker files disagree with the test transcript.")
totals = re.findall(r"^(\d+) tests succeeded\s+(\d+) tests failed$", console, re.M)
if totals != [(str(len(markers)), "0")]:
    sys.exit("E2fsprogs aggregate results disagree with the marker files.")
print(f"cases={len(cases)} passed={len(passed)} skipped={len(skips)} failed=0")
print(f"ok-markers={len(markers)}")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'E2fsprogs test results require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install
# The book removes only the four static archives. Keep the shared
# libraries and headers for programs that use the filesystem API.
rm -fv -- /usr/lib/{libcom_err,libe2p,libext2fs,libss}.a

# The installer compresses the Info manual but omits the menu entry.
# Uncompress it and register both the filesystem and error-table manuals.
gunzip -v /usr/share/info/libext2fs.info.gz
install-info --dir-file=/usr/share/info/dir /usr/share/info/libext2fs.info
makeinfo -o doc/com_err.info ../lib/et/com_err.texinfo
install -v -m644 doc/com_err.info /usr/share/info
install-info --dir-file=/usr/share/info/dir /usr/share/info/com_err.info

# Keep the release's default /etc/mke2fs.conf. The optional removal of
# metadata_csum_seed is only for external tools that lack support for it.

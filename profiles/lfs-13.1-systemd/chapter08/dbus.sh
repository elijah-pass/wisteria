#!/bin/bash
# LFS 13.1-systemd, section 8.78 — D-Bus-1.16.2.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/dbus.html

# D-Bus uses the installed Libsystemd and the messagebus account from
# Chapter 7. The nofallback setting keeps Meson from fetching Glib
# for optional tests. The base system runs the six available suites.
mkdir build
cd build
meson setup --prefix=/usr --buildtype=release --wrap-mode=nofallback ..
export NINJAJOBS="${MAKEFLAGS#-j}" MESON_TESTTHREADS="${MAKEFLAGS#-j}"
ninja

# Save the actual registered suite and each result before the runner
# removes the extracted source. PIPESTATUS distinguishes a failed test
# from a failed write to the transcript.
results=$section4_test_results
meson test --list > "$results/registered-tests.txt"
if ninja test 2>&1 | tee "$results/ninja-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'ninja-test-exit=%s\ntee-exit=%s\ntest-jobs=%s\n' \
    "${test_status[@]}" "$MESON_TESTTHREADS" > "$results/status.txt"
cp -- meson-logs/testlog.{txt,json,junit.xml} meson-info/intro-tests.json "$results/"

# Compare all six names against the pinned release, then require an
# individual passing result for each one. The larger suite needs BLFS.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/876-dbus-1.16.2
if (( test_status[0] != 0 || test_status[1] != 0 )) ||
    ! python3 -I - "$results" <<'PY' | tee "$results/summary.txt"
from pathlib import Path
import json
import sys

results = Path(sys.argv[1])
expected = sorted("dbus - dbus:" + name for name in
                  ("atomic", "strings", "shell", "printf", "misc-internals", "hash"))
registered = (results / "registered-tests.txt").read_text().splitlines()
reports = [json.loads(row) for row in (results / "testlog.json").read_text().splitlines()]
if sorted(registered) != expected or sorted(row["name"] for row in reports) != expected:
    sys.exit("Unexpected D-Bus test registration or incomplete results.")
for row in reports:
    if row["result"] != "OK" or row["is_fail"] or row["returncode"] != 0:
        sys.exit(f"D-Bus test failed: {row['name']}")
    print(f"PASS: {row['name']}")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'D-Bus test results require review.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"
ninja install

# Both services must use the same machine ID. Check the directory and
# refuse to replace an unrelated file. -s creates a symbolic link and
# -T treats its last argument as a single path, even if it is a directory.
[[ -f /etc/machine-id && ! -L /etc/machine-id &&
    $(realpath -e /var/lib/dbus) == /var/lib/dbus &&
    ! -e /var/lib/dbus/machine-id && ! -L /var/lib/dbus/machine-id ]] ||
    step_fail 'Unexpected D-Bus machine ID location.'
ln -svT /etc/machine-id /var/lib/dbus/machine-id

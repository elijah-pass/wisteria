#!/bin/bash
# LFS 13.1-systemd, section 8.77 — Systemd-261.2.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/systemd.html

# The manual pages come from the separate release archive. Validate it
# before beginning the build, just like the primary source archive.
verify_source_input systemd-man-pages-261.2.tar.xz

# LFS has a video group but no render or sgx group. Change the source
# template so the generated rules use existing accounts. The two -e
# expressions edit the same file in place (-i).
sed -e 's/GROUP="render"/GROUP="video"/' \
    -e 's/GROUP="sgx", //' \
    -i rules.d/50-udev-default.rules.in

# Meson keeps generated files in build/. Release mode selects optimized
# binaries and excludes upstream experimental features. The options
# below also leave local account setup and the loader cache to LFS,
# omit unavailable integration tools and restrict KVM device access.
mkdir -p build
cd build
meson setup .. \
    --prefix=/usr \
    --buildtype=release \
    -D default-dnssec=no \
    -D firstboot=false \
    -D install-tests=false \
    -D ldconfig=false \
    -D sysusers=false \
    -D rpmmacrosdir=no \
    -D homed=disabled \
    -D man=disabled \
    -D mode=release \
    -D pamconfdir=no \
    -D dev-kvm-mode=0660 \
    -D nobody-group=nogroup \
    -D sysupdate=disabled \
    -D ukify=disabled \
    -D docdir=/usr/share/doc/systemd-261.2

# Ninja and Meson's test runner each have their own worker setting.
# The native runner supplies MAKEFLAGS in the form -jN.
export NINJAJOBS="${MAKEFLAGS#-j}" MESON_TESTTHREADS="${MAKEFLAGS#-j}"
ninja

# Require the private device tree and read-only kernel interface before
# running privileged tests. A nested mount namespace keeps temporary
# mounts made by the suite out of the installer's namespace too.
[[ $(findmnt -rn -o FSTYPE --mountpoint /dev) == tmpfs &&
    -c /dev/null && $(stat -c '%t:%T' /dev/null) == 1:3 &&
    -z $(find -P /dev -type b -print -quit) && ! -e /dev/loop-control && ! -e /dev/kmsg &&
    ,$(findmnt -rn -o VFS-OPTIONS --mountpoint /sys), == *,ro,* ]] ||
    step_fail 'Expected private Systemd test devices and read-only sysfs.'
[[ $(realpath -e /etc) == /etc && ! -e /etc/os-release && ! -L /etc/os-release ]] ||
    step_fail 'Expected the new target to have no existing os-release file.'
printf '%s\n' 'NAME="Linux From Scratch"' > /etc/os-release

# LFS uses a fresh mount namespace for the suite. Systemd also tests
# kernel hostname settings, interface creation and network routes.
# Isolate those operations with new UTS and network namespaces. Mount
# sysfs again so /sys/class/net describes the new network namespace,
# then raise its loopback interface. The mount disappears with the
# namespace. The shell's "$@" passes only the selected test command.
run_systemd_tests() {
    # The outer launcher already makes the entire mount tree private.
    # Inside a chroot, / need not be a mount point. Asking unshare to
    # change propagation on it again can fail with EINVAL. Inherit the
    # private settings and check them before making any test mounts.
    [[ $(findmnt -nro PROPAGATION -T /sys) == private ]] ||
        step_fail 'Expected private mount propagation for Systemd tests.'
    unshare -m -n -u --propagation unchanged /bin/bash -ec '
        mount -t sysfs -o ro sysfs /sys
        # The new sysfs covers the outer one. Ask for only the visible
        # mount so findmnt does not return two private entries.
        [[ $(findmnt -nro PROPAGATION --uniq --mountpoint /sys) == private ]] ||
            { echo "Expected a private sysfs mount." >&2; exit 1; }
        ip link set dev lo up
        exec "$@"
    ' systemd-tests "$@"
}

results=$section4_test_results
meson test --list > "$results/registered-tests.txt"
if run_systemd_tests ninja test 2>&1 | tee "$results/ninja-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'ninja-test-exit=%s\ntee-exit=%s\ntest-jobs=%s\n' \
    "${test_status[@]}" "$MESON_TESTTHREADS" > "$results/status.txt"
(( test_status[1] == 0 )) || step_fail 'Systemd test transcript capture failed.'
[[ -s meson-logs/testlog.json ]] || step_fail 'Systemd tests did not produce a Meson report.'

# A subsequent Meson run replaces testlog.json. Save the full suite
# before any retry, including the original machine-readable verdicts.
cp -- meson-logs/testlog.{txt,json,junit.xml} meson-info/intro-tests.json "$results/"
if ! python3 -I - "$results" "${test_status[0]}" <<'PY' | tee "$results/summary.txt"
from collections import Counter
from pathlib import Path
import json
import sys

results = Path(sys.argv[1])
registered = (results / "registered-tests.txt").read_text().splitlines()
reports = [json.loads(row) for row in (results / "testlog.json").read_text().splitlines()]
if not registered or len(set(registered)) != len(registered) or Counter(registered) != Counter(row["name"] for row in reports):
    sys.exit("Missing or unexpected Systemd test results.")

# The release reference reports three chroot-dependent failures.
# Require the names and the diagnostics, since an unrelated assertion
# in one of these large test programs also needs investigation.
# https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/875-systemd-261.2
known = {
    "core - systemd:test-namespace": ("test-namespace.c:391:", "EPERM"),
    "test - systemd:test-chase": ("test-chase.c:293:", "ENOLINK"),
    "tmpfiles - systemd:test-systemd-tmpfiles": ("Detected unsafe path transition", "returncode=73"),
}
counts = Counter()
for row in reports:
    name, result = row["name"], row["result"]
    counts[result] += 1
    if result == "OK" and not row["is_fail"] and row["returncode"] == 0:
        continue
    if result == "SKIP" and not row["is_fail"] and row["returncode"] == 77:
        print("Skipped:", name)
        continue
    if result == "TIMEOUT" and name == "test - systemd:test-copy" and row["is_fail"]:
        print("Retry in isolation:", name)
        continue
    output = (row["stdout"] or "") + row.get("stderr", "")
    # The private /dev deliberately excludes the kernel log. Some
    # kernels run the log-protection check before the user namespace
    # case. Require the exact missing-device assertion from that check.
    missing_kmsg = ('test-namespace.c:230: Assertion failed: Expected '
                    '"fd = open("/dev/kmsg", O_RDONLY | O_CLOEXEC)" '
                    'to succeed, but got errno: 2/ENOENT')
    if (name == "core - systemd:test-namespace" and result == "FAIL"
            and row["is_fail"] and missing_kmsg in output):
        print("Private device directory excludes /dev/kmsg:", name)
        continue
    if (result == "FAIL" and row["is_fail"] and name in known
            and all(marker in output for marker in known[name])):
        print("Documented chroot failure:", name)
        continue
    sys.exit(f"Unexpected Systemd result: {name}: {result}")
print(f"Registered tests: {len(registered)}")
for label, number in sorted(counts.items()):
    print(f"{label}: {number}")
if not counts["OK"] or int(sys.argv[2]) != int(bool(counts["FAIL"] or counts["TIMEOUT"])):
    sys.exit("Systemd test exit status disagrees with the recorded results.")
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Systemd results require review.'
fi

# The book identifies I/O contention as a possible cause of a timeout
# in test-copy. Retry just that test in a fresh private mount namespace.
if grep -Fxq 'Retry in isolation: test - systemd:test-copy' "$results/summary.txt"; then
    if run_systemd_tests meson test test-copy 2>&1 | tee "$results/test-copy.log"; then
        retry_status=("${PIPESTATUS[@]}")
    else
        retry_status=("${PIPESTATUS[@]}")
    fi
    printf 'retry-exit=%s\nretry-tee-exit=%s\n' "${retry_status[@]}" >> "$results/status.txt"
    cp -- meson-logs/testlog.json "$results/test-copy.json"
    if (( retry_status[0] != 0 || retry_status[1] != 0 )) ||
        ! python3 -I - "$results/test-copy.json" <<'PY'
import json
import sys

with open(sys.argv[1]) as file:
    row, = map(json.loads, file)
if (row["name"] != "test - systemd:test-copy" or row["result"] != "OK"
        or row["is_fail"] or row["returncode"] != 0):
    sys.exit("Systemd test-copy did not pass on its isolated retry.")
PY
    then
        printf 'decision=review-required\n' >> "$results/status.txt"
        step_fail 'Systemd test-copy retry failed.'
    fi
fi
printf 'decision=accepted\n' >> "$results/status.txt"

# Install the programs, then unpack the pre-generated manual pages.
# Strip only the archive's top directory and keep target root ownership.
ninja install
[[ $(realpath -e /usr/share/man) == /usr/share/man ]] ||
    step_fail 'Unexpected Systemd manual destination.'
tar -xf ../../systemd-man-pages-261.2.tar.xz \
    --no-same-owner --strip-components=1 -C /usr/share/man

# Initialize the target identity without printing it. --root=/ directs
# both operations to this chroot's filesystem. Apply the default unit
# links offline, without contacting a running system manager.
[[ ! -L /etc/machine-id && ! -e /etc/machine-id ]] ||
    step_fail 'Unexpected existing machine ID in the target.'
systemd-machine-id-setup --root=/
systemctl --root=/ preset-all

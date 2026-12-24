#!/bin/bash
# LFS 13.1-systemd, section 8.21 — Pkgconf-3.0.5.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/pkgconf.html

# Pkgconf needs Meson, while the later Meson installation needs Pkgconf.
# Break that dependency cycle by extracting the pinned Meson archive into
# this package's own source tree and running its Python entry point
# directly. The wrapper later removes the temporary copy with Pkgconf.
verify_source_input meson-1.12.0.tar.gz
tar --no-same-owner -xf ../meson-1.12.0.tar.gz
mkdir build
cd build
python3 ../meson-1.12.0/meson.py setup --prefix=/usr --buildtype=release ..

# Use Ninja's NINJAJOBS setting from §8.20 and Meson 1.12's own
# MESON_TESTTHREADS setting so both compilation and the test runner obey
# the selected Wisteria job count. Meson's workers are separate from
# Ninja's worker pool, so limiting Ninja alone is not sufficient.
export NINJAJOBS="${MAKEFLAGS#-j}"
export MESON_TESTTHREADS=$NINJAJOBS
ninja

# Preserve Meson's human-readable and machine-readable test reports and
# its registered test list, even if the suite fails. The latter lets us
# check that the entire configured suite ran before the build is erased.
results=$section4_test_results/pkgconf
mkdir -m 0700 -- "$results"
printf 'ninja-test-started=yes\n' > "$results/status.txt"
if ninja test 2>&1 | tee "$results/ninja-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'ninja-test-exit=%s\ntee-exit=%s\n' "${test_status[0]}" "${test_status[1]}" >> "$results/status.txt"
for report in meson-logs/testlog* meson-logs/meson-log.txt meson-info/intro-tests.json; do
    if [[ -f $report && ! -L $report ]]; then
        cp -- "$report" "$results/"
    fi
done

# Meson writes one JSON record per executed test. Compare names with the
# introspected registration list and reject missing, duplicate, unfinished
# or bad results. The release registers 32 tests with the native Linux
# linker and Glibc's reallocarray, including its allocation-failure tests.
if ! python3 - "$results" <<'PY' | tee "$results/summary.txt"
import collections
import json
import pathlib
import sys

results = pathlib.Path(sys.argv[1])
with (results / "intro-tests.json").open(encoding="utf-8") as source:
    expected = collections.Counter(item["name"] for item in json.load(source))
observed = collections.Counter()
counts = collections.Counter()
good = True
with (results / "testlog.json").open(encoding="utf-8") as source:
    for line in source:
        record = json.loads(line)
        name = record["name"].rsplit(":", 1)[-1].strip()
        result = record["result"]
        observed[name] += 1
        counts[result] += 1
        if record["is_fail"] or result not in {"OK", "SKIP", "EXPECTEDFAIL"}:
            print(f"Test requires review: {name}: {result}")
            good = False

for result, count in sorted(counts.items()):
    print(f"{result}: {count}")
print(f"Registered tests: {sum(expected.values())}")
if len(expected) != 32 or expected != observed or counts["OK"] == 0:
    print(f"Missing registered tests: {dict(expected - observed)}")
    print(f"Unexpected or duplicate results: {dict(observed - expected)}")
    good = False
sys.exit(0 if good else 1)
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Pkgconf test results are incomplete or include an unexpected failure.'
fi
if (( test_status[0] != 0 || test_status[1] != 0 )); then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Pkgconf ninja test did not succeed.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

# Install the release, version its documentation directory, and make
# pkg-config a compatibility name for pkgconf (executable and manual).
ninja install
unset NINJAJOBS MESON_TESTTHREADS
mv /usr/share/doc/pkgconf{,-3.0.5}
ln -sv pkgconf   /usr/bin/pkg-config
ln -sv pkgconf.1 /usr/share/man/man1/pkg-config.1

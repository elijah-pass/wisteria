"""Compare two locked Wisteria targets. The caller owns the report file."""

import hashlib
import os
from pathlib import Path
import re
import stat
import sys


PROBE_KEYS = (
    "commit", "jobs", "host", "shell", "compiler", "target",
    "interpreter", "library", "output", "exit",
)
RECEIPTS = ("section1", "section2", "section3", "section4", "section5", "section5-release")
RELEASE_FILES = ("lfs-release", "lsb-release", "os-release")


def digest(path):
    # Hash the bytes on disk, not the file's timestamp or its absolute path.
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read_probe(build):
    # Each invocation creates a fresh log. An interrupted latest attempt must
    # never fall back to a successful probe from a previous invocation.
    logs = (build / "logs/section5").glob("acceptance.*.log")
    log = max(logs, key=lambda p: p.stat().st_mtime_ns, default=None)
    if log is None:
        raise ValueError(f"Missing acceptance log for {build.name}")
    fields = {}
    complete = False
    for line in log.read_text().splitlines():
        if line == f"Verified acceptance for {build.name}.":
            complete = True
        if line.startswith("ACCEPT "):
            key, separator, value = line[7:].partition("=")
            if not separator or not value or key in fields:
                raise ValueError(f"Invalid or repeated probe field in {log}: {key}")
            fields[key] = value
    if not complete or any(key not in fields for key in PROBE_KEYS):
        raise ValueError(f"Incomplete acceptance probe: {log}")
    recorded = (build / "logs/acceptance-inputs").read_text().splitlines()
    if recorded != [f"ACCEPT {key}={fields[key]}" for key in ("commit", "jobs", "host")]:
        raise ValueError(f"Probe inputs do not match the build record: {log}")
    expected = {
        "compiler": "16.2.0", "target": "x86_64-pc-linux-gnu",
        "interpreter": "/lib64/ld-linux-x86-64.so.2", "library": "libc.so.6",
        "output": "wisteria-c-ok", "exit": "0",
    }
    if any(fields[key] != value for key, value in expected.items()):
        raise ValueError(f"Unexpected native toolchain or C program result: {log}")
    return fields, log.name


def read_receipts(build, plans):
    # The existing locked runner verifies the links between receipts. Compare
    # the ordered package records separately from hashes of per-build backups.
    records = {}
    inputs = {}
    for section in RECEIPTS:
        path = build / f"{section}.state"
        rows = path.read_text().splitlines()
        if rows[:2] != ["stage=ready", "release=13.1-systemd"]:
            raise ValueError(f"Expected a ready LFS 13.1-systemd receipt: {path}")
        if any(line.startswith(("active-step=", "checkpoint-sha256=")) and
               not line.endswith("=none") for line in rows):
            raise ValueError(f"Active transaction in {path}")
        for line in rows:
            key, _, value = line.partition("=")
            if key == "completed":
                step, fingerprint = value.split()
                if step in records or not re.fullmatch("[0-9a-f]{64}", fingerprint):
                    raise ValueError(f"Invalid package record: {step} in {path}")
                records[step] = fingerprint
            elif key in ("wget-list-sha256", "md5sums-sha256", "plan-sha256",
                         "package-plan-sha256", "inputs-sha256", "recipe-sha256", "codename"):
                inputs[f"{section}/{key}"] = value
    expected = [*plans[2], "07-02-06-prepare-chroot", *plans[3],
                "07-15-cleanup", *plans[4], "08-85-cleanup"]
    if list(records) != expected or inputs.get("section5-release/codename") != "wisteria":
        raise ValueError(f"Unexpected package order or codename in {build.name}")
    return records, inputs


def native_tests(build, packages):
    # A stage log associates a package with a random attempt directory. Only
    # the attempt followed by its commit is evidence of the installed package.
    # Earlier failed attempts and recovery logs remain available for review.
    logs = build / "logs/section4"
    attempts = {}
    for log in sorted(logs.glob("section4.*.log"), key=lambda p: p.stat().st_mtime_ns):
        pending = None
        for line in log.read_text(errors="replace").splitlines():
            if line.startswith("Recipe and test log directory: "):
                pending = Path(line.partition(": ")[2])
            elif line.startswith("Committed completed package "):
                step = line.split()[3]
                if (pending is None or pending.parent != logs or
                        not pending.name.startswith((step + ".", step + "-resume."))):
                    raise ValueError(f"Missing matching attempt for {step} in {log}")
                attempts[step] = pending
                pending = None
    if set(attempts) != set(packages):
        raise ValueError(f"Missing native package commits in {logs}")

    outcomes = {}
    for step, attempt in attempts.items():
        # Each package runner enforces its own test policy before committing.
        # Preserve the recorded disposition and exit codes, not volatile
        # timing, job ordering or a raw count of the word FAIL in diagnostics.
        if not (attempt / "test-results").is_dir():
            raise ValueError(f"Missing test evidence directory for {step}: {attempt}")
        with (attempt / "build.log").open("rb") as stream:
            if not any(line.rstrip() == f"Native package verification passed: {step}".encode()
                       for line in stream):
                raise ValueError(f"Missing native verification for {step}: {attempt}")
        evidence = []
        results = attempt / "test-results"
        for status in sorted(results.rglob("status.txt")):
            for line in status.read_text(errors="replace").splitlines():
                key, _, value = line.partition("=")
                if key == "decision" and value == "review-required":
                    raise ValueError(f"Unresolved test decision for {step}: {status}")
                if key.endswith("-exit") or key in ("decision", "accepted", "test-suite", "upstream-suite"):
                    evidence.append(f"{status.relative_to(results)} {key}={value}")
        outcomes[step] = tuple(evidence)
    return outcomes


def inventory(root):
    # Do not descend into symlinks or open special files. Ignore timestamps,
    # inode numbers and directory order. Compare bytes separately from layout
    # because build IDs and generated files can differ across clean builds.
    entries = {}
    for directory, dirs, files in os.walk(root, followlinks=False, onerror=raise_error):
        for name in dirs + files:
            path = Path(directory) / name
            info = path.lstat()
            layout = (info.st_mode, info.st_uid, info.st_gid, info.st_rdev)
            content = None
            if stat.S_ISLNK(info.st_mode):
                layout += (os.readlink(path),)
            elif stat.S_ISREG(info.st_mode):
                content = digest(path)
            entries[str(path.relative_to(root))] = (layout, content)
    return entries


def raise_error(error):
    raise error


def compare_inventory(left, right):
    common = left.keys() & right.keys()
    layout = sorted(key for key in common if left[key][0] != right[key][0])
    content = sorted(key for key in common if left[key][1] != right[key][1])
    return (sorted(left.keys() - right.keys()), sorted(right.keys() - left.keys()), layout, content)


def report(first, second, profile):
    plans = {}
    for number in (2, 3, 4):
        plan = profile / f"section{number}-steps.txt"
        # The source directory in the pinned plan includes the package version.
        plans[number] = {}
        for row in plan.read_text().splitlines():
            step, _, source, _ = row.split("|")
            plans[number][step] = source
    pair = (first, second)
    probes, logs = zip(*(read_probe(build) for build in pair))
    records, inputs = zip(*(read_receipts(build, plans) for build in pair))
    outcomes = [native_tests(build, plans[4]) for build in pair]
    roots = [build / "rootfs" for build in pair]
    releases = [{name: digest(root / "etc" / name) for name in RELEASE_FILES} for root in roots]
    inventories = [inventory(root) for root in roots]
    differences = compare_inventory(*inventories)
    rows = []
    for key in PROBE_KEYS:
        rows.append((key, probes[0][key], probes[1][key]))
    for name in RELEASE_FILES:
        rows.append((f"/etc/{name} SHA-256", releases[0][name], releases[1][name]))
    rows.extend([
        ("Ready receipts", str(len(RECEIPTS)), str(len(RECEIPTS))),
        ("Ordered recipe records", str(len(records[0])), str(len(records[1]))),
        ("Native packages verified", str(len(outcomes[0])), str(len(outcomes[1]))),
        ("Packages with test status files", *(str(sum(bool(v) for v in item.values())) for item in outcomes)),
    ])
    failed = [name for name, a, b in rows if a != b]
    if inputs[0] != inputs[1]:
        failed.append("Pinned inputs")
    if records[0] != records[1]:
        failed.append("Recipe fingerprints")
    if outcomes[0] != outcomes[1]:
        failed.append("Native test dispositions")
    print("# Wisteria repeatability report\n")
    print("**FAIL**" if failed else "**PASS**", "— LFS 13.1-systemd, codename `wisteria`.\n")
    print(f"| Evidence | {first.name} | {second.name} |")
    print("| --- | --- | --- |")
    for name, a, b in rows:
        print(f"| {name} | `{a}` | `{b}` |")
    print(f"| Probe log | `{logs[0]}` | `{logs[1]}` |")
    print(f"| Target entries | {len(inventories[0])} | {len(inventories[1])} |")
    print("\n## Package evidence\n")
    print("The package versions below come from the pinned plan. Both runners checked the installed packages.")
    for label, left, right in (("Pinned inputs", *inputs), ("Recipe fingerprints", *records),
                              ("Native test dispositions", *outcomes)):
        print(f"- {label} — {'match' if left == right else 'different'}")
        for step in sorted(left.keys() | right.keys()):
            if left.get(step) != right.get(step):
                print(f"  - `{step}` — `{left.get(step)}` / `{right.get(step)}`")
    print("\n<details><summary>Chapter 8 packages and recorded test decisions</summary>\n")
    print("| Step | Pinned source | " + first.name + " | " + second.name + " |")
    print("| --- | --- | --- | --- |")
    for step, source in plans[4].items():
        decisions = []
        for item in outcomes:
            values = [line.split(" ", 1)[1] for line in item[step]]
            decisions.append("<br>".join(values) or "Native check passed")
        print(f"| {step} | {source} | {decisions[0]} | {decisions[1]} |")
    print("\n</details>\n")
    print("## Filesystem differences for review\n")
    print("Generated machine IDs, binaries and other build-specific files can differ. "
          "The inventory is informational for this milestone. Each list shows up to ten examples.\n")
    for label, paths in zip((f"Only in {first.name}", f"Only in {second.name}",
                             "Type, mode, owner or symlink target", "File contents"), differences):
        print(f"- {label} — {len(paths)}")
        for path in paths[:10]:
            print(f"  - `{path}`")
    if failed:
        print("\n**Mismatches** — " + ", ".join(failed))
    return int(bool(failed))


if __name__ == "__main__":
    try:
        if len(sys.argv) != 4:
            raise ValueError("Expected two build directories and the pinned profile directory.")
        sys.exit(report(*(Path(argument) for argument in sys.argv[1:])))
    except (OSError, ValueError, IndexError) as error:
        print(f"# Wisteria repeatability report\n\n**FAIL** — {error}")
        sys.exit(1)

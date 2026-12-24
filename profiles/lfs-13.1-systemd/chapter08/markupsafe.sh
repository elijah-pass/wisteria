#!/bin/bash
# LFS 13.1-systemd, section 8.75 — MarkupSafe-3.0.3.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/markupsafe.html

# MarkupSafe escapes HTML for Jinja2. Its Setuptools build can silently
# fall back to pure Python when the C extension fails. Require the native
# CPython 3.14 wheel built for this x86_64 target, as in the release log.
results=$section4_test_results
export PIP_NO_INDEX=1 PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1
[[ $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
    step_fail 'Unexpected MarkupSafe build directory.'

# Use the installed backend and local source. Disable dependency downloads,
# build isolation and the wheel cache. Save the individual exit codes of
# pip and tee before another command replaces Bash's PIPESTATUS array.
if pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps "$PWD" 2>&1 |
    tee "$results/pip-wheel.log"; then
    wheel_status=("${PIPESTATUS[@]}")
else
    wheel_status=("${PIPESTATUS[@]}")
fi
printf 'pip-wheel-exit=%s\nwheel-tee-exit=%s\n' "${wheel_status[@]}" > "$results/status.txt"
(( wheel_status[0] == 0 && wheel_status[1] == 0 )) || step_fail 'MarkupSafe wheel build or capture failed.'

# Match the normalized distribution name and both Python ABI tags. Keep
# the built wheel with the attempt logs after the source tree disappears.
wheel=markupsafe-3.0.3-cp314-cp314-linux_x86_64.whl
wheels=(dist/*.whl)
[[ ${#wheels[@]} == 1 && ${wheels[0]} == "dist/$wheel" && -s dist/$wheel &&
    ! -L dist && ! -L dist/$wheel ]] || step_fail 'Expected one native MarkupSafe wheel.'
cp -- "dist/$wheel" "$results/"
printf 'wheel=%s\n' "$wheel" >> "$results/status.txt"

# The book installs from dist alone. Its procedure has no separate test
# suite. The fresh verifier checks the compiled extension and escaping.
if pip3 install --no-index --find-links dist Markupsafe 2>&1 | tee "$results/pip-install.log"; then
    install_status=("${PIPESTATUS[@]}")
else
    install_status=("${PIPESTATUS[@]}")
fi
printf 'pip-install-exit=%s\ninstall-tee-exit=%s\n' "${install_status[@]}" >> "$results/status.txt"
(( install_status[0] == 0 && install_status[1] == 0 )) || step_fail 'MarkupSafe installation or capture failed.'
printf '%s\n' 'upstream-suite=not-run' 'reason=no-book-suite' 'decision=accepted' >> "$results/status.txt"

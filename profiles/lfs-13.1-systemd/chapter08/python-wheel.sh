#!/bin/bash
# Shared by the five local wheel recipes in LFS 13.1-systemd §§8.55–8.59.
# Each caller names the exact distribution and version in its own recipe.

install_local_wheel() {
    local package=$1 version=$2 results=$section4_test_results
    local wheel_file="dist/$1-$2-py3-none-any.whl"
    local -a wheel_status install_status

    # Keep both commands offline. The wheel build uses the installed
    # backend or the source tree's in-tree backend. It must never fetch
    # dependencies, create an isolated build environment or use cached
    # wheels. -w chooses the source-local directory for the result.
    export PIP_NO_INDEX=1 PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_CACHE_DIR=1
    [[ $PWD == "$source_path" && $(pwd -P) == "$source_path" ]] ||
        step_fail 'Unexpected wheel build directory.'
    if pip3 wheel -w dist --no-cache-dir --no-build-isolation --no-deps "$PWD" 2>&1 |
        tee "$results/pip-wheel.log"; then
        wheel_status=("${PIPESTATUS[@]}")
    else
        wheel_status=("${PIPESTATUS[@]}")
    fi
    printf 'pip-wheel-exit=%s\nwheel-tee-exit=%s\n' "${wheel_status[@]}" > "$results/status.txt"
    (( wheel_status[0] == 0 && wheel_status[1] == 0 )) || step_fail "Wheel build or capture failed: $package"

    # A single, exactly named wheel prevents pip from choosing a different
    # version in dist. Save it outside the extracted tree for later review.
    local -a wheels=(dist/*.whl)
    [[ ${#wheels[@]} == 1 && ${wheels[0]} == "$wheel_file" &&
        -s $wheel_file && ! -L $wheel_file && ! -L dist ]] ||
        step_fail "Expected one local wheel for $package $version."
    cp -- "$wheel_file" "$results/"
    printf 'wheel=%s\n' "${wheel_file##*/}" >> "$results/status.txt"

    # --find-links points pip at the verified wheel. Dependencies must
    # already be available locally. Capture both exit codes so a failed
    # installation or failed log write leaves the rolling checkpoint active.
    if pip3 install --no-index --find-links dist "$package" 2>&1 |
        tee "$results/pip-install.log"; then
        install_status=("${PIPESTATUS[@]}")
    else
        install_status=("${PIPESTATUS[@]}")
    fi
    printf 'pip-install-exit=%s\ninstall-tee-exit=%s\n' "${install_status[@]}" >> "$results/status.txt"
    (( install_status[0] == 0 && install_status[1] == 0 )) || step_fail "Wheel installation or capture failed: $package"
}

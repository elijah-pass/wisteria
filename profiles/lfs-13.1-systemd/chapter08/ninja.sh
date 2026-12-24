#!/bin/bash
# LFS 13.1-systemd, section 8.20 — Ninja-1.13.2.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/ninja.html

# Ninja normally chooses more parallel workers than the number of CPUs.
# Apply the book's optional NINJAJOBS support so later build systems can
# respect the managed job count even when they invoke Ninja indirectly.
sed -i '/int Guess/a \
  int   j = 0;\
  char* jobs = getenv( "NINJAJOBS" );\
  if ( jobs != NULL ) j = atoi( jobs );\
  if ( j > 0 ) return j;\
' src/ninja.cc

# The bootstrap script initially compiles Ninja with the native C++
# compiler, then uses that executable to rebuild itself. Preserve this
# self-build as the book's validation step: the full upstream test suite
# requires CMake, which is outside this LFS package sequence.
results=$section4_test_results/ninja
mkdir -m 0700 -- "$results"
printf 'bootstrap-started=yes\n' > "$results/status.txt"
if NINJAJOBS="${MAKEFLAGS#-j}" python3 configure.py --bootstrap --verbose 2>&1 | tee "$results/bootstrap.log"; then
    bootstrap_status=("${PIPESTATUS[@]}")
else
    bootstrap_status=("${PIPESTATUS[@]}")
fi
printf 'bootstrap-exit=%s\ntee-exit=%s\n' "${bootstrap_status[0]}" "${bootstrap_status[1]}" >> "$results/status.txt"
if (( bootstrap_status[0] != 0 || bootstrap_status[1] != 0 )) ||
    ! grep -Fxq 'bootstrap complete.  rebuilding...' "$results/bootstrap.log" ||
    [[ ! -x ninja ]]; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Ninja did not complete its bootstrap self-build.'
fi
printf 'test-policy=bootstrap-self-build (upstream suite requires CMake)\ndecision=accepted\n' >> "$results/status.txt"

# Install the build executable and shell completion definitions. -D
# creates any missing parent directories for the destination files.
install -vm755 ninja /usr/bin/
install -vDm644 misc/bash-completion /usr/share/bash-completion/completions/ninja
install -vDm644 misc/zsh-completion  /usr/share/zsh/site-functions/_ninja

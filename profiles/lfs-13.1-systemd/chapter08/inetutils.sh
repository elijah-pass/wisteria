#!/bin/bash
# LFS 13.1-systemd, section 8.44 — Inetutils-2.8.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/inetutils.html

# Compile the termcap compatibility declaration with GCC 14.1 and later.
# The book's substitution changes the preprocessor guard to an always-on
# condition. Keep the base-system clients and omit the daemons, obsolete
# remote-shell programs, and utilities supplied by other packages.
sed -i 's/def HAVE_TERMCAP_TGETENT/ 1/' telnet/telnet.c
./configure --prefix=/usr        \
            --bindir=/usr/bin    \
            --localstatedir=/var \
            --disable-logger     \
            --disable-whois      \
            --disable-rcp        \
            --disable-rexec      \
            --disable-rlogin     \
            --disable-rsh        \
            --disable-servers
make

# The hostname and interface tests make privileged system calls. A chroot
# alone shares those kernel settings with its host. Give this suite its own
# UTS namespace (hostname) and network namespace, using the native unshare
# from Chapter 7. A new network namespace starts with loopback down. The
# freshly built ifconfig brings up that private interface for the suite.
# If namespace or loopback setup fails, the shell exits before make check.
results=$section4_test_results
outer_uts=$(readlink /proc/self/ns/uts)
outer_net=$(readlink /proc/self/ns/net)
if unshare --uts --net -- /bin/bash --noprofile --norc -e -c '
    inner_uts=$(readlink /proc/self/ns/uts)
    inner_net=$(readlink /proc/self/ns/net)
    if [[ $inner_uts == "$1" || $inner_net == "$2" ]]; then
        printf "%s\n" "Inetutils tests require private UTS and network namespaces." >&2
        exit 1
    fi
    printf "Isolated Inetutils UTS namespace: %s (parent %s)\n" "$inner_uts" "$1"
    printf "Isolated Inetutils network namespace: %s (parent %s)\n" "$inner_net" "$2"
    ./ifconfig/ifconfig -i lo -A 127.0.0.1/8 --up

    # The upstream auto-detection helper uses AI_ADDRCONFIG. Glibc ignores
    # 127.0.0.1 and ::1 for that flag, so a namespace containing only lo
    # would skip the ping, traceroute and ifconfig tests. Prove both local
    # addresses work using the just-built clients before explicitly enabling
    # the harness family switches. Keep every test inside this namespace.
    ./ping/ping -n -c 1 127.0.0.1
    ./ping/ping6 -n -c 1 ::1
    exec make check TEST_IPV4=yes TEST_IPV6=yes
' bash "$outer_uts" "$outer_net" 2>&1 | tee "$results/make-check.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'namespaced-make-check-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
mkdir -m 0700 -- "$results/native-reports"
find -P tests -xdev -type f \( -name '*.log' -o -name '*.trs' \) \
    -exec cp --parents -t "$results/native-reports" -- {} +

# The book's client selection registers these eleven tests. test-snprintf
# deliberately aliases its destination with an input. Its source returns
# 77 (Automake's skip status) and prints a portability warning when Glibc
# does not preserve the input. Require that exact result and explanation
# for the skip, and a successful report for every other configured check.
expected_tests=(localhost test-snprintf waitdaemon libls.sh ping-localhost.sh
    traceroute-localhost.sh ftp-parser.sh ftp-regressions.sh hostname.sh
    dnsdomainname.sh ifconfig.sh)
passed=0
skipped=0
invalid=0
for test_name in "${expected_tests[@]}"; do
    report=tests/$test_name.trs
    log=tests/$test_name.log
    if [[ ! -f $report || -L $report || ! -s $log || -L $log ]]; then
        printf 'Missing Inetutils result: %s\n' "$test_name" >&2
        invalid=1
        continue
    fi
    outcome=$(sed -n 's/^:test-result: //p' "$report")
    last_line=$(tail -n 1 "$log")
    if [[ $outcome == PASS && $last_line == "PASS $test_name (exit status: 0)" ]]; then
        ((passed += 1))
    elif [[ $test_name == test-snprintf && $outcome == SKIP &&
        $last_line == 'SKIP test-snprintf (exit status: 77)' ]] &&
        grep -Fq 'Warning! This implementation of snprintf() is not able' "$log" &&
        grep -Fq 'same time as source. This might be a portability issue!' "$log"; then
        ((skipped += 1))
    else
        printf 'Inetutils test requires review: %s (%s)\n' "$test_name" "$outcome" >&2
        invalid=1
    fi
done
report_count=$(find -P tests -xdev -maxdepth 1 -type f -name '*.trs' -printf '.' | wc -c)
printf 'expected-tests=%s\npassed=%s\nskipped=%s\n' "${#expected_tests[@]}" "$passed" "$skipped" |
    tee "$results/summary.txt"
if (( test_status[0] != 0 || test_status[1] != 0 || invalid != 0 ||
    report_count != ${#expected_tests[@]} || passed + skipped != report_count )) ||
    [[ ! -s tests/test-suite.log ]]; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Inetutils isolated tests failed or their reports are incomplete.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"

make install

# ifconfig administers interfaces, so put it in the system binary directory.
mv -v /usr/{,s}bin/ifconfig

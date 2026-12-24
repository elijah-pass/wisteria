#!/bin/bash
# LFS 13.1-systemd, section 8.54 — Python-3.14.7.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/Python.html

# Check both extra inputs before modifying the source tree. -N refuses a
# reversed or already applied patch. -p1 strips the archive's first path
# component so each hunk applies relative to the current Python tree.
verify_source_input Python-3.14.7-openssl_4-1.patch
verify_source_input python-3.14.7-docs-html.tar.bz2
patch -Np1 -i ../Python-3.14.7-openssl_4-1.patch

# The final interpreter uses the installed Expat library and supports
# embedding through shared libpython. Profile-guided optimization builds
# an instrumented interpreter, collects usage data, then rebuilds with it.
# The default ensurepip step installs pip from the bundled wheel.
./configure --prefix=/usr          \
            --enable-shared        \
            --with-system-expat    \
            --enable-optimizations \
            --without-static-libpython
make

# Python's fast CI mode enables tests that can try external addresses.
# Give the test command its own network namespace, with only loopback
# enabled for local socket tests. Keep the book's 120-second timeout per
# test and use the selected job count instead of the harness's automatic
# CPU count. JUnit XML retains individual tests and diagnostic messages.
results=$section4_test_results
jobs=${MAKEFLAGS#-j}
parent_net=$(readlink /proc/self/ns/net)
if unshare --net -- /bin/bash --noprofile --norc -e -c '
    inner_net=$(readlink /proc/self/ns/net)
    [[ $inner_net != "$1" ]] || exit 1
    printf "Private Python test network: %s (parent %s)\n" "$inner_net" "$1"
    /usr/sbin/ifconfig -i lo -A 127.0.0.1/8 --up
    exec make test TESTOPTS="--timeout 120 -j$2 --junit-xml=$3"
' bash "$parent_net" "$jobs" "$results/python.xml" 2>&1 | tee "$results/make-test.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'make-test-exit=%s\ntee-exit=%s\ntest-jobs=%s\n' "${test_status[@]}" "$jobs" > "$results/status.txt"

# CPython's harness retries failed tests. Use its final decision, keeping
# the first run's diagnostics in the XML. The only persistent failures
# the book identifies are two urllib suites with absent DNS resolution.
# Require the exact failed modules, matching per-case resolver errors and
# a complete run before allowing those exceptions.
if ! python3 -I -B - "$results" "${test_status[@]}" <<'PY' | tee "$results/summary.txt"
from pathlib import Path
import re
import sys
import xml.etree.ElementTree as ET

results = Path(sys.argv[1])
make, capture = map(int, sys.argv[2:])
log = (results / 'make-test.log').read_text(errors='replace')
if capture or make not in (0, 2):
    sys.exit('Python test execution or log capture failed.')
totals = re.findall(r'^Total tests: run=([\d,]+).*$' , log, re.M)
files = re.findall(r'^Total test files: run=(\d+)/(\d+)(.*)$', log, re.M)
states = re.findall(r'^Result: (.+)$', log, re.M)
if len(totals) != 1 or len(files) != 1 or len(states) != 1:
    sys.exit('Missing or repeated Python test summary.')
run, total, tail = files[0]
counts = dict(re.findall(r'(\w+)=(\d+)', tail))
if (int(total) != 492 or int(totals[0].replace(',', '')) <= 0
        or int(run) + int(counts.get('resource_denied', 0)) - int(counts.get('rerun', 0)) != int(total)
        or set(counts) - {'skipped', 'resource_denied', 'rerun', 'failed'}):
    sys.exit('Python suite incomplete or reported unexpected outcomes.')
root = ET.parse(results / 'python.xml').getroot()
if root.tag != 'testsuites' or int(root.get('tests', '0')) <= 0:
    sys.exit('Missing Python JUnit results.')
print(f'Test files: {run}/{total}{tail}')
print(f'Test cases: {totals[0]}; result: {states[0]}')
if make == 0 and states[0] in ('SUCCESS', 'FAILURE then SUCCESS', 'ENV CHANGED then SUCCESS'):
    if 'failed' in counts:
        sys.exit('Python failed-file count contradicts successful status.')
    sys.exit(0)

# The final failure list must agree with the JUnit cases that still fail
# after reruns. A passing rerun supersedes its own initial failure only.
failed = re.findall(r'^\d+ tests? failed:\n((?:[ \t]+[^\n]+\n)+)', log, re.M)
if make != 2 or states[0] != 'FAILURE then FAILURE' or not failed:
    sys.exit('Unexpected Python test failure.')
names = set(failed[-1].split())
if not names or names - {'test_urllib2', 'test_urllibnet'} or len(names) != int(counts.get('failed', 0)):
    sys.exit('Unexpected failed Python test modules.')
unresolved = {}
for case in root.iter('testcase'):
    name = case.get('name', '')
    error = case.find('error')
    if error is None:
        error = case.find('failure')
    if error is not None:
        unresolved[name] = error.get('message', '') + '\n' + (error.text or '')
    elif case.find('skipped') is None:
        unresolved.pop(name, None)
modules = set()
dns_error = r'\[Errno -[23]\] (?:Temporary failure in name resolution|Name or service not known)'
# test_getcode catches URLError and then expects an HTTP 404 status.
# A resolver failure has no HTTP status, so this case reports AttributeError
# instead of the underlying gaierror. Require the exact assertion and the
# same host's unavailability in a sibling case, plus independent resolver
# evidence from the FTP test that targets www.pythontest.net as well.
ftp = 'test.test_urllib2.HandlerTests.test_ftp_error'
http = 'test.test_urllibnet.urlopenNetworkTests.test_getcode'
unavailable = any(
    case.get('name') == 'test.test_urllibnet.urlopenNetworkTests.test_basic'
    and case.findtext('skipped') == "Resource 'http://www.pythontest.net/' is not available"
    for case in root.iter('testcase')
)
for name, diagnostic in unresolved.items():
    match = re.match(r'^(?:test\.)?(test_urllib2|test_urllibnet)\.', name)
    missing_http_code = (
        name == http and unavailable
        and "AttributeError: 'URLError' object has no attribute 'code'" in diagnostic
        and 'self.assertEqual(e.exception.code, 404)' in diagnostic
        and re.search(dns_error, unresolved.get(ftp, ''))
        and 'host = socket.gethostbyname(host)' in unresolved[ftp]
    )
    if not match or not (re.search(dns_error, diagnostic) or missing_http_code):
        sys.exit(f'Unexpected Python diagnostic for {name}')
    modules.add(match[1])
    print(f'Accepted isolated DNS failure: {name}')
if modules != names:
    sys.exit('Python failure list disagrees with the XML evidence.')
PY
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Python tests require review. Inspect the harness log and JUnit report.'
fi
printf 'decision=accepted\n' >> "$results/status.txt"
make install

# Configure the system pip used by later source builds. The chroot uses
# root for system installations. Disable the periodic version lookup so
# pip does not try to contact a package index independently of a build.
[[ ! -e /etc/pip.conf && ! -L /etc/pip.conf ]] || step_fail 'Unexpected existing pip configuration.'
cat > /etc/pip.conf <<'EOF'
[global]
root-user-action = ignore
disable-pip-version-check = true
EOF

# Install the optional HTML manuals for offline study. Strip the archive's
# enclosing directory and use the local ownership and permission defaults.
install -v -dm755 /usr/share/doc/python-3.14.7/html
tar --strip-components=1  \
    --no-same-owner       \
    --no-same-permissions \
    -C /usr/share/doc/python-3.14.7/html \
    -xvf ../python-3.14.7-docs-html.tar.bz2

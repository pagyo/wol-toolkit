#!/bin/sh
# Characterization tests for WOL backend selection and packet sending.
# Fake network/WOL commands are injected through PATH; no real packet is sent.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
WOL="$BASE/bin/wol.sh"
HOSTS="$BASE/tests/fixtures/hosts"
TMP_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/wol-toolkit-send-test-XXXXXX")
HOSTS_NO_MAC="$TMP_ROOT/hosts-no-mac"
HOSTS_MISMATCH="$TMP_ROOT/hosts-mismatch"
FAKE_BIN="$TMP_ROOT/bin"
CALLS="$TMP_ROOT/calls"

PASS=0
FAIL=0

##
# Removes all temporary fake commands, fixtures and call logs created by this suite.
#
# Side effects:
#   Deletes TMP_ROOT on exit or interruption.
# Returns:
#   Exit status of rm; trap callers do not depend on it.
#
cleanup()
{
    rm -rf "$TMP_ROOT"
}
trap cleanup EXIT HUP INT TERM

pass()
{
    PASS=$((PASS + 1))
    printf 'PASS: %s\n' "$1"
}

fail()
{
    FAIL=$((FAIL + 1))
    printf '%sFAIL: %s%s\n' "${WOL_TEST_RED:-}" "$1" "${WOL_TEST_RESET:-}" >&2
}

##
# Records a test assertion comparing two strings exactly.
#
# Parameters:
#   $1  Test name.
#   $2  Expected value.
#   $3  Actual value.
# Side effects:
#   Updates PASS or FAIL and prints diagnostics.
# Returns:
#   0; failures are accumulated rather than terminating the suite.
#
expect_eq()
{
    test_name="$1"
    expected="$2"
    actual="$3"

    if [ "$actual" = "$expected" ]; then
        pass "$test_name"
    else
        fail "$test_name"
        printf '  expected: <%s>\n' "$expected" >&2
        printf '  actual  : <%s>\n' "$actual" >&2
    fi
}

##
# Creates one executable fake command used to isolate network/WOL behavior.
#
# Parameters:
#   $1  Command name.
#   $2  POSIX shell body written after the shebang.
# Side effects:
#   Writes an executable file under FAKE_BIN.
# Returns:
#   Exit status of chmod.
#
make_fake()
{
    command_name="$1"
    body="$2"

    {
        printf '%s\n' '#!/bin/sh'
        printf '%s\n' "$body"
    } > "$FAKE_BIN/$command_name"
    chmod +x "$FAKE_BIN/$command_name"
}

##
# Recreates a deterministic fake PATH with neutral network commands.
#
# Side effects:
#   Rebuilds FAKE_BIN and truncates the backend call log.
# Returns:
#   0 on success.
#
reset_fakes()
{
    rm -rf "$FAKE_BIN"
    mkdir -p "$FAKE_BIN"
    : > "$CALLS"

    make_fake getent 'exit 1'
    make_fake ip 'case "$1 $2 $3" in
"neigh show 192.0.2.10") exit 0 ;;
"route get 192.0.2.10") echo "192.0.2.10 via 192.0.2.1 dev eth0 src 192.0.2.2" ;;
"-4 addr show") echo "inet 192.0.2.2/24 brd 192.0.2.255 scope global eth0" ;;
esac'
    make_fake arp 'exit 0'
    make_fake sleep 'exit 0'

    ln -s "$(command -v awk)" "$FAKE_BIN/awk"
    ln -s "$(command -v dirname)" "$FAKE_BIN/dirname"
    ln -s "$(command -v readlink)" "$FAKE_BIN/readlink"
    ln -s "$(command -v tr)" "$FAKE_BIN/tr"
}

##
# Runs the desktop wake workflow against the fake command environment.
#
# Parameters:
#   $1  Optional hosts fixture; defaults to the standard HOSTS fixture.
# Side effects:
#   Executes bin/wol.sh with fake PATH and suppresses user output.
# Returns:
#   Exit status of wol.sh.
#
run_wol()
{
    test_hosts="${1:-$HOSTS}"
    PATH="$FAKE_BIN" CALLS="$CALLS" HOSTS_FILE="$test_hosts" "$WOL" desktop >/dev/null 2>&1
}

##
# Runs the machine-readable version command in the restricted fake PATH.
#
# Returns:
#   Exit status of wol.sh; version text is written to stdout.
#
run_version()
{
    PATH="$FAKE_BIN" "$WOL" --version
}

mkdir -p "$FAKE_BIN"

reset_fakes
expected_version="v$(IFS= read -r value < "$BASE/VERSION"; printf '%s' "$value") r$(IFS= read -r value < "$BASE/RELEASE"; printf '%s' "$value")"
actual_version=$(run_version)
status=$?
expect_eq "version: restricted PATH exit status" "0" "$status"
expect_eq "version: restricted PATH uses shell metadata reader" "$expected_version" "$actual_version"

reset_fakes
make_fake wakeonlan 'printf "wakeonlan %s\n" "$*" >> "$CALLS"'
run_wol
status=$?
expect_eq "wakeonlan: exit status" "0" "$status"
expected=$(cat <<'EOF'
wakeonlan -i 192.0.2.255 -p 9 AA:BB:CC:DD:EE:01
wakeonlan -i 192.0.2.255 -p 9 AA:BB:CC:DD:EE:01
wakeonlan -i 255.255.255.255 -p 9 AA:BB:CC:DD:EE:01
EOF
)
expect_eq "wakeonlan: specific and fallback broadcasts" "$expected" "$(cat "$CALLS")"

reset_fakes
make_fake etherwake 'printf "etherwake %s\n" "$*" >> "$CALLS"'
run_wol
status=$?
expect_eq "etherwake: exit status" "0" "$status"
expected=$(cat <<'EOF'
etherwake -i eth0 AA:BB:CC:DD:EE:01
etherwake -i eth0 AA:BB:CC:DD:EE:01
EOF
)
expect_eq "etherwake: interface and duplicate send" "$expected" "$(cat "$CALLS")"

reset_fakes
make_fake ether-wake 'printf "ether-wake %s\\n" "$*" >> "$CALLS"'
run_wol
status=$?
expect_eq "ether-wake: exit status" "0" "$status"
expected=$(cat <<'EOF'
ether-wake -i eth0 AA:BB:CC:DD:EE:01
ether-wake -i eth0 AA:BB:CC:DD:EE:01
EOF
)
expect_eq "ether-wake: BusyBox interface and duplicate send" "$expected" "$(cat "$CALLS")"

reset_fakes
make_fake wakelan 'printf "wakelan %s\n" "$*" >> "$CALLS"'
run_wol
status=$?
expect_eq "wakelan: exit status" "0" "$status"
expected=$(cat <<'EOF'
wakelan -m AA:BB:CC:DD:EE:01
wakelan -m AA:BB:CC:DD:EE:01
EOF
)
expect_eq "wakelan: duplicate send" "$expected" "$(cat "$CALLS")"


reset_fakes
run_wol
status=$?
expect_eq "no backend: exit status" "1" "$status"


# No saved MAC and no neighbour MAC: sending must fail before the backend is used.
printf '%s\n' '192.0.2.10 desktop' > "$HOSTS_NO_MAC"
reset_fakes
make_fake wakeonlan 'printf "wakeonlan %s\n" "$*" >> "$CALLS"'
run_wol "$HOSTS_NO_MAC"
status=$?
expect_eq "no MAC: exit status" "1" "$status"
expect_eq "no MAC: backend is not called" "" "$(cat "$CALLS")"

# A live neighbour MAC that differs from /etc/hosts must block sending.
printf '%s\n' '192.0.2.10 desktop # AA:BB:CC:DD:EE:01' > "$HOSTS_MISMATCH"
reset_fakes
make_fake ip 'case "$1 $2 $3" in
"neigh show 192.0.2.10") echo "192.0.2.10 dev eth0 lladdr 11:22:33:44:55:66 REACHABLE" ;;
"route get 192.0.2.10") echo "192.0.2.10 via 192.0.2.1 dev eth0 src 192.0.2.2" ;;
"-4 addr show") echo "inet 192.0.2.2/24 brd 192.0.2.255 scope global eth0" ;;
esac'
make_fake wakeonlan 'printf "wakeonlan %s\n" "$*" >> "$CALLS"'
run_wol "$HOSTS_MISMATCH"
status=$?
expect_eq "MAC mismatch: exit status" "2" "$status"
expect_eq "MAC mismatch: backend is not called" "" "$(cat "$CALLS")"

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

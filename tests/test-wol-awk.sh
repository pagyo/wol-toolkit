#!/bin/sh
# Unit tests for the public mode-based interface of lib/wol.awk.
#
# This test is intentionally added before lib/wol.awk. Until the AWK module
# exists, this suite fails. That is the expected test-first starting point.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
AWK_LIB="$BASE/lib/wol.awk"
HOSTS="$BASE/tests/fixtures/hosts"

PASS=0
FAIL=0

##
# Records one successful AWK parser assertion.
#
# Parameters:
#   $1  Assertion name.
#
pass()
{
    PASS=$((PASS + 1))
    printf 'PASS: %s\n' "$1"
}

##
# Records one failed AWK parser assertion.
#
# Parameters:
#   $1  Assertion name.
#
fail()
{
    FAIL=$((FAIL + 1))
    printf '%sFAIL: %s%s\n' "${WOL_TEST_RED:-}" "$1" "${WOL_TEST_RESET:-}" >&2
}

##
# Asserts exact output from one public AWK mode.
#
# Parameters:
#   $1  Test name.
#   $2  Expected output.
#   $3  Actual output.
#
expect_eq()
{
    name="$1"
    expected="$2"
    actual="$3"

    if [ "$actual" = "$expected" ]; then
        pass "$name"
    else
        fail "$name"
        printf '  expected: <%s>\n' "$expected" >&2
        printf '  actual  : <%s>\n' "$actual" >&2
    fi
}
expected_help=$(cat <<'EOF'
wol.awk - WOL Toolkit hosts parser

Reads WOL host information from a hosts file.
Modes: host_ip, saved_mac, list, complete

Usage:
  wol.awk -v mode=host_ip -v host_name=HOST HOSTS_FILE
  wol.awk -v mode=saved_mac -v host_name=HOST HOSTS_FILE
  wol.awk -v mode=list HOSTS_FILE
  wol.awk -v mode=complete HOSTS_FILE
EOF
)

expect_eq "no mode: show short help" \
    "$expected_help" \
    "$(awk -f "$AWK_LIB" </dev/null)"

if [ ! -f "$AWK_LIB" ]; then
    printf '%sFAIL: AWK module not found: $AWK_LIB%s\n' "${WOL_TEST_RED:-}" "${WOL_TEST_RESET:-}" >&2
    echo "This is expected until lib/wol.awk is implemented." >&2
    exit 1
fi

##
# Runs wol.awk in host_ip mode against the standard fixture.
#
# Parameters:
#   $1  Host name or alias.
#
host_ip()
{
    awk -v mode=host_ip -v host_name="$1" -f "$AWK_LIB" "$HOSTS"
}

##
# Runs wol.awk in saved_mac mode against the standard fixture.
#
# Parameters:
#   $1  Host name or alias.
#
saved_mac()
{
    awk -v mode=saved_mac -v host_name="$1" -f "$AWK_LIB" "$HOSTS"
}

##
# Runs wol.awk in completion mode against the standard fixture.
#
#
run_complete()
{
    awk -v mode=complete -f "$AWK_LIB" "$HOSTS"
}

##
# Runs wol.awk in formatted list mode against the standard fixture.
#
#
list_hosts()
{
    awk -v mode=list -f "$AWK_LIB" "$HOSTS"
}

expect_eq "host_ip: alias resolves" "192.0.2.12" "$(host_ip aliasnas)"

expect_eq "saved_mac: plain Ethernet"     "AA:BB:CC:DD:EE:01"     "$(saved_mac desktop)"

expect_eq "saved_mac: skip Wi-Fi MAC"     "BB:CC:DD:EE:FF:03"     "$(saved_mac laptop)"

expect_eq "saved_mac: alias resolves same hosts line"     "BB:CC:DD:EE:FF:04"     "$(saved_mac aliasnas)"

expect_eq "saved_mac: Wi-Fi-only host has no Ethernet MAC"     ""     "$(saved_mac wifi-only)"

expect_eq "saved_mac: mixed-case WiFi marker"     "CC:DD:EE:FF:00:07"     "$(saved_mac mixedcase)"

expect_eq "saved_mac: first Ethernet MAC wins"     "FF:00:11:22:33:0C"     "$(saved_mac ethernet-first)"

expected_completion=$(cat <<'EOF'
desktop
laptop
nas
mixedcase
comma-prefix
semicolon-prefix
ethernet-first
EOF
)
expect_eq "complete mode preserves current public behavior"     "$expected_completion"     "$(run_complete)"

expected_list=$(cat <<'EOF'
GEP                IP               ETHERNET MAC
------------------ ---------------- -----------------
desktop            192.0.2.10       AA:BB:CC:DD:EE:01
laptop             192.0.2.11       BB:CC:DD:EE:FF:03
nas                192.0.2.12       BB:CC:DD:EE:FF:04
mixedcase          192.0.2.14       CC:DD:EE:FF:00:07
comma-prefix       192.0.2.15       DD:EE:FF:00:11:09
semicolon-prefix   192.0.2.16       EE:FF:00:11:22:0B
ethernet-first     192.0.2.17       FF:00:11:22:33:0C
EOF
)
expect_eq "list mode preserves current formatted output"     "$expected_list"     "$(list_hosts)"

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"

[ "$FAIL" -eq 0 ]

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
GEP               IP            ETHERNET MAC
----------------  ------------  -----------------
desktop           192.0.2.10    AA:BB:CC:DD:EE:01
laptop            192.0.2.11    BB:CC:DD:EE:FF:03
nas               192.0.2.12    BB:CC:DD:EE:FF:04
mixedcase         192.0.2.14    CC:DD:EE:FF:00:07
comma-prefix      192.0.2.15    DD:EE:FF:00:11:09
semicolon-prefix  192.0.2.16    EE:FF:00:11:22:0B
ethernet-first    192.0.2.17    FF:00:11:22:33:0C
EOF
)
expect_eq "list mode uses dynamic column widths" "$expected_list" "$(list_hosts)"

# Exercise numeric ordering, subnet grouping, stable ties, and header minimums.
sorted_fixture=$(cat <<'EOF'
192.168.2.10 ten # AA:00:00:00:00:10
10.0.0.100 hundred # AA:00:00:00:00:64
192.168.1.9 nine # AA:00:00:00:00:09
10.0.0.9 first-nine # AA:00:00:00:00:09
10.0.0.9 second-nine # AA:00:00:00:00:19
192.168.1.100 long-hostname # AA:00:00:00:00:65
192.168.2.2 two # AA:00:00:00:00:02
EOF
)
sorted_actual=$(printf '%s\n' "$sorted_fixture" | awk -v mode=list -f "$AWK_LIB")
sorted_ips=$(printf '%s\n' "$sorted_actual" | awk 'NR > 2 { print $2 }')
expected_ips=$(cat <<'EOF'
10.0.0.9
10.0.0.9
10.0.0.100
192.168.1.9
192.168.1.100
192.168.2.2
192.168.2.10
EOF
)
expect_eq "list: numeric IPv4 sorting across address ranges" "$expected_ips" "$sorted_ips"
sorted_names=$(printf '%s\n' "$sorted_actual" | awk 'NR > 2 { print $1 }')
expected_names=$(cat <<'EOF'
first-nine
second-nine
hundred
nine
long-hostname
two
ten
EOF
)
expect_eq "list: equal IPs retain input order" "$expected_names" "$sorted_names"
expected_separators="--------------  -------------  -----------------"
actual_separators=$(printf '%s\n' "$sorted_actual" | sed -n '2p')
expect_eq "list: separators match longest values and headers" "$expected_separators" "$actual_separators"

single_actual=$(printf '%s\n' '1.2.3.4 a # AA:BB:CC:DD:EE:FF' | awk -v mode=list -f "$AWK_LIB")
single_separator=$(printf '%s\n' "$single_actual" | sed -n '2p')
expect_eq "list: column widths never smaller than headers" "----  -------  -----------------" "$single_separator"

empty_actual=$(printf '%s\n' '1.2.3.4 no-mac' | awk -v mode=list -f "$AWK_LIB")
empty_lines=$(printf '%s\n' "$empty_actual" | wc -l | tr -d ' ')
expect_eq "list: empty fixture produces only headers" "2" "$empty_lines"

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"

[ "$FAIL" -eq 0 ]

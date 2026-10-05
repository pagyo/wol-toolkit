#!/bin/sh
# Characterization/regression tests for the current WOL Toolkit CLI.
# These tests intentionally exercise the program from the outside so that
# internal refactoring does not make the safety net obsolete.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
WOL="$BASE/bin/wol.sh"
HOSTS="$BASE/tests/fixtures/hosts"
HOSTS_NO_WOL="$BASE/tests/fixtures/hosts-no-wol"
VERSION_FILE="$BASE/VERSION"
RELEASE_FILE="$BASE/RELEASE"

PROGRAM_VERSION=$(IFS= read -r value < "$VERSION_FILE"; printf '%s' "$value")
PROGRAM_RELEASE=$(IFS= read -r value < "$RELEASE_FILE"; printf '%s' "$value")
PROGRAM_VERSION_STRING="v$PROGRAM_VERSION r$PROGRAM_RELEASE"
PROGRAM_BANNER="WOL Toolkit $PROGRAM_VERSION_STRING - pagyo & ChatGPT"

PASS=0
FAIL=0

##
# Records one successful regression assertion.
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
# Records one failed regression assertion without aborting the suite.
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
# Asserts exact string equality.
#
# Parameters:
#   $1  Test name.
#   $2  Expected string.
#   $3  Actual string.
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

##
# Asserts that a string contains an expected fragment.
#
# Parameters:
#   $1  Test name.
#   $2  String to search.
#   $3  Required fragment.
#
expect_contains()
{
    name="$1"
    haystack="$2"
    needle="$3"

    case "$haystack" in
        *"$needle"*) pass "$name" ;;
        *)
            fail "$name"
            printf '  missing : <%s>\n' "$needle" >&2
            ;;
    esac
}

##
# Asserts that a string does not contain a forbidden fragment.
#
# Parameters:
#   $1  Test name.
#   $2  String to search.
#   $3  Forbidden fragment.
#
expect_not_contains()
{
    name="$1"
    haystack="$2"
    needle="$3"

    case "$haystack" in
        *"$needle"*)
            fail "$name"
            printf '  unexpected: <%s>\n' "$needle" >&2
            ;;
        *) pass "$name" ;;
    esac
}

[ -f "$WOL" ] || {
    printf '%sFAIL: program not found: $WOL%s\n' "${WOL_TEST_RED:-}" "${WOL_TEST_RESET:-}" >&2
    exit 1
}

[ -f "$HOSTS" ] || {
    printf '%sFAIL: fixture not found: $HOSTS%s\n' "${WOL_TEST_RED:-}" "${WOL_TEST_RESET:-}" >&2
    exit 1
}

version_output=$("$WOL" --version)
status=$?
expect_eq "--version exit status" "0" "$status"
expect_eq "--version machine-readable output" "$PROGRAM_VERSION_STRING" "$version_output"

# --complete is the safest public parser interface: it does not resolve hosts
# and never sends a magic packet.
completion=$(HOSTS_FILE="$HOSTS" "$WOL" --complete)
status=$?
expect_eq "--complete exit status" "0" "$status"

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
expect_eq "--complete host set and order" "$expected_completion" "$completion"
expect_contains "alias line exposes primary host" "$completion" "nas"
expect_not_contains "alias is not currently a completion entry" "$completion" "aliasnas"
expect_not_contains "Wi-Fi-only host is excluded" "$completion" "wifi-only"
expect_not_contains "line without comment/MAC is excluded" "$completion" "no-comment"
expect_not_contains "commented-out host is excluded" "$completion" "commented-out"

# Listing uses the same current parser rules and records the first Ethernet MAC.
listing=$(HOSTS_FILE="$HOSTS" "$WOL")
status=$?
expect_eq "host listing exit status" "0" "$status"
expect_contains "normal run shows banner" "$listing" "$PROGRAM_BANNER"
expect_contains "plain Ethernet MAC" "$listing" "AA:BB:CC:DD:EE:01"
expect_contains "MAC after Wi-Fi MAC" "$listing" "BB:CC:DD:EE:FF:03"
expect_contains "mixed-case WiFi marker" "$listing" "CC:DD:EE:FF:00:07"
expect_contains "comma before wifi marker" "$listing" "DD:EE:FF:00:11:09"
expect_contains "semicolon/tab wifi marker" "$listing" "EE:FF:00:11:22:0B"
expect_contains "first Ethernet MAC wins" "$listing" "FF:00:11:22:33:0C"
expect_not_contains "Wi-Fi MAC is not selected" "$listing" "AA:BB:CC:DD:EE:02"
expect_not_contains "Wi-Fi-only MAC is not listed" "$listing" "AA:BB:CC:DD:EE:05"

no_wol_output=$(HOSTS_FILE="$HOSTS_NO_WOL" "$WOL")
status=$?
expect_eq "no WOL entries exit status" "0" "$status"
expected_no_wol_output=$(cat <<EOF
$PROGRAM_BANNER

Nincs WOL-ra konfiguralt gep az alabbi fajlban: $HOSTS_NO_WOL
EOF
)
expect_eq "no WOL entries includes banner and message" "$expected_no_wol_output" "$no_wol_output"

no_wol_completion=$(HOSTS_FILE="$HOSTS_NO_WOL" "$WOL" --complete)
status=$?
expect_eq "empty completion exit status" "0" "$status"
expect_eq "empty completion stays silent" "" "$no_wol_completion"

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"

[ "$FAIL" -eq 0 ]

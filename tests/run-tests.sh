#!/bin/sh
# Common test runner for WOL Toolkit.
# Runs every test suite and returns non-zero if any suite fails.

BASE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

PASS=0
FAIL=0

if [ -t 1 ] || [ -t 2 ]; then
    RED=$(printf '\033[31m')
    GREEN=$(printf '\033[32m')
    RESET=$(printf '\033[0m')
else
    RED=''
    GREEN=''
    RESET=''
fi

export WOL_TEST_RED="$RED"
export WOL_TEST_RESET="$RESET"

START_TIME=$(date '+%Y-%m-%d %H:%M:%S %z')
printf 'WOL Toolkit test run: %s\n' "$START_TIME"

##
# Runs one test suite and records its aggregate result.
#
# Parameters:
#   $1  Human-readable suite name.
#   $2  Test script path.
# Side effects:
#   Executes the suite with /bin/sh and updates PASS/FAIL.
# Returns:
#   0 so later suites still run even after a failure.
#
run_test()
{
    test_name="$1"
    test_file="$2"

    printf '\n=== %s ===\n' "$test_name"

    if sh "$test_file"; then
        PASS=$((PASS + 1))
        printf '=== PASS: %s ===\n' "$test_name"
    else
        FAIL=$((FAIL + 1))
        printf '=== FAIL: %s ===\n' "$test_name" >&2
    fi
}

run_test "Regression tests" "$BASE/regression.sh"
run_test "AWK module tests" "$BASE/test-wol-awk.sh"
run_test "Network AWK tests" "$BASE/test-network-awk.sh"
run_test "Install/uninstall tests" "$BASE/test-install.sh"
run_test "Install compatibility tests" "$BASE/test-install-compat.sh"
run_test "Legacy install tests" "$BASE/test-legacy-install.sh"
run_test "WOL backend tests" "$BASE/test-send-wol.sh"
run_test "GitHub publisher tests" "$BASE/test-publish-package.sh"
if [ "${WOL_SKIP_PACKAGE_TEST:-0}" != 1 ]; then
    run_test "Package build tests" "$BASE/test-package.sh"
fi

printf '\n========================================\n'
if [ "$FAIL" -gt 0 ]; then
    printf '%sTest suites: %s passed, %s failed%s\n' "$RED" "$PASS" "$FAIL" "$RESET"
else
    printf '%sTest suites: %s passed, %s failed%s\n' "$GREEN" "$PASS" "$FAIL" "$RESET"
fi
printf '========================================\n'
printf 'Started : %s\n' "$START_TIME"
printf 'Finished: %s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"

if [ "$FAIL" -eq 0 ] && [ "${WOL_SKIP_PACKAGE_TEST:-0}" != 1 ] && git -C "$BASE/.." rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    git_dir=$(git -C "$BASE/.." rev-parse --git-dir)
    case "$git_dir" in
        /*) ;;
        *) git_dir="$BASE/../$git_dir" ;;
    esac
    git -C "$BASE/.." rev-parse HEAD > "$git_dir/wol-last-full-test"
fi

[ "$FAIL" -eq 0 ]

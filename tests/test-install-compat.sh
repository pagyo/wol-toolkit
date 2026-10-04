#!/bin/sh
# Unit tests for installation compatibility helpers.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
APP_DIR="/unused/app"
COMMAND_LINK="/unused/wol"
COMPLETION_FILE="/unused/completion"

. "$BASE/lib/install-common.sh"

PASS=0
FAIL=0

check_equal()
{
    check_equal_name="$1"
    check_equal_expected="$2"
    check_equal_actual="$3"

    if [ "$check_equal_expected" = "$check_equal_actual" ]; then
        PASS=$((PASS + 1))
        printf 'PASS: %s\n' "$check_equal_name"
    else
        FAIL=$((FAIL + 1))
        printf 'FAIL: %s expected <%s>, got <%s>\n'             "$check_equal_name" "$check_equal_expected" "$check_equal_actual" >&2
    fi
}

calculate_sha256()
{
    printf '%s\n' "$TEST_HASH"
}

TEST_HASH="$LEGACY_V1_0_SHA256"
check_equal "legacy hash: v1.0" "1.0" "$(identify_legacy_version ignored)"
TEST_HASH="$LEGACY_V1_1_SHA256"
check_equal "legacy hash: v1.1" "1.1" "$(identify_legacy_version ignored)"
TEST_HASH="$LEGACY_V1_2_SHA256"
check_equal "legacy hash: v1.2" "1.2" "$(identify_legacy_version ignored)"
TEST_HASH="$LEGACY_V1_3_SHA256"
check_equal "legacy hash: v1.3" "1.3" "$(identify_legacy_version ignored)"

TEST_HASH="0000000000000000000000000000000000000000000000000000000000000000"
if identify_legacy_version ignored >/dev/null 2>&1; then
    FAIL=$((FAIL + 1))
    echo "FAIL: unknown legacy hash is rejected" >&2
else
    PASS=$((PASS + 1))
    echo "PASS: unknown legacy hash is rejected"
fi

check_equal "version compare: older" "-1" "$(compare_versions 1.3 1.4)"
check_equal "version compare: equal" "0" "$(compare_versions 1.3 1.3)"
check_equal "version compare: newer" "1" "$(compare_versions 2.0 1.9)"

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

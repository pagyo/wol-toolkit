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

# Records one successful compatibility assertion. Parameter $1 is its name.
pass()
{
    PASS=$((PASS + 1))
    printf 'PASS: %s\n' "$1"
}

# Records one failed compatibility assertion. Parameter $1 is its name.
fail()
{
    FAIL=$((FAIL + 1))
    printf '%sFAIL: %s%s\n' "${WOL_TEST_RED:-}" "$1" "${WOL_TEST_RESET:-}" >&2
}

# Compares expected $2 with actual $3; $1 is the assertion name.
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
        printf '%sFAIL: %s expected <%s>, got <%s>%s\n' "${WOL_TEST_RED:-}" "$check_equal_name" "$check_equal_expected" "$check_equal_actual" "${WOL_TEST_RESET:-}" >&2
    fi
}

# Test double: returns TEST_HASH instead of hashing a real file.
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
    printf '%sFAIL: unknown legacy hash is rejected%s\n' "${WOL_TEST_RED:-}" "${WOL_TEST_RESET:-}" >&2
else
    PASS=$((PASS + 1))
    echo "PASS: unknown legacy hash is rejected"
fi

calculate_sha256()
{
    return 1
}

if identify_legacy_version ignored >/dev/null 2>&1; then
    fail "legacy hash: unavailable hash tool rejects identification"
else
    pass "legacy hash: unavailable hash tool rejects identification"
fi

check_equal "version compare: older" "-1" "$(compare_versions 1.3 1.4)"
check_equal "version compare: equal" "0" "$(compare_versions 1.3 1.3)"
check_equal "version compare: newer" "1" "$(compare_versions 2.0 1.9)"
check_equal "version compare: numeric components" "1" "$(compare_versions 1.10 1.9)"

for valid_version in 1.0 1.3 1.10 2.0.1; do
    if is_valid_version "$valid_version"; then
        PASS=$((PASS + 1))
        printf 'PASS: valid version accepted: %s\n' "$valid_version"
    else
        FAIL=$((FAIL + 1))
        printf '%sFAIL: valid version accepted: %s%s\n' "${WOL_TEST_RED:-}" "$valid_version" "${WOL_TEST_RESET:-}" >&2
    fi
done

for invalid_version in "" ".1" "1." "1..3" "v1.3" "1.x"; do
    if is_valid_version "$invalid_version"; then
        FAIL=$((FAIL + 1))
        printf '%sFAIL: invalid version rejected: <%s>%s\n' "${WOL_TEST_RED:-}" "$invalid_version" "${WOL_TEST_RESET:-}" >&2
    else
        PASS=$((PASS + 1))
        printf 'PASS: invalid version rejected: <%s>\n' "$invalid_version"
    fi
done

for valid_release in 20261004 19991231; do
    if is_valid_release "$valid_release"; then
        PASS=$((PASS + 1))
        printf 'PASS: valid release accepted: %s\n' "$valid_release"
    else
        FAIL=$((FAIL + 1))
        printf '%sFAIL: valid release accepted: %s%s\n' "${WOL_TEST_RED:-}" "$valid_release" "${WOL_TEST_RESET:-}" >&2
    fi
done

for invalid_release in "" 2026104 202610040 abcdefgh 2026x004; do
    if is_valid_release "$invalid_release"; then
        FAIL=$((FAIL + 1))
        printf '%sFAIL: invalid release rejected: <%s>%s\n' "${WOL_TEST_RED:-}" "$invalid_release" "${WOL_TEST_RESET:-}" >&2
    else
        PASS=$((PASS + 1))
        printf 'PASS: invalid release rejected: <%s>\n' "$invalid_release"
    fi
done

TARGET_VERSION="1.3"
TARGET_RELEASE="20261004"

WOL_INSTALLED_VERSION="1.3"
WOL_INSTALLED_RELEASE="20261004"
if installed_is_same_or_newer; then pass "upgrade decision: same release is protected"; else fail "upgrade decision: same release is protected"; fi

WOL_INSTALLED_VERSION="1.3"
WOL_INSTALLED_RELEASE="20261005"
if installed_is_same_or_newer; then pass "upgrade decision: newer release is protected"; else fail "upgrade decision: newer release is protected"; fi

WOL_INSTALLED_VERSION="1.3"
WOL_INSTALLED_RELEASE="20261003"
if installed_is_same_or_newer; then fail "upgrade decision: older release is upgradeable"; else pass "upgrade decision: older release is upgradeable"; fi

WOL_INSTALLED_VERSION="1.2"
WOL_INSTALLED_RELEASE="20991231"
if installed_is_same_or_newer; then fail "upgrade decision: older version wins over newer release"; else pass "upgrade decision: older version wins over newer release"; fi

WOL_INSTALLED_VERSION="1.4"
WOL_INSTALLED_RELEASE="20000101"
if installed_is_same_or_newer; then pass "upgrade decision: newer version wins over older release"; else fail "upgrade decision: newer version wins over older release"; fi

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

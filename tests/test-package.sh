#!/bin/sh
# Integration test for the release package builder.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VERSION=$(IFS= read -r value < "$BASE/VERSION"; printf '%s' "$value")
RELEASE=$(IFS= read -r value < "$BASE/RELEASE"; printf '%s' "$value")
PACKAGE_NAME="wol-toolkit-$VERSION-rc1-r$RELEASE"
ARCHIVE="$BASE/dist/$PACKAGE_NAME.tar.gz"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }

rm -f "$ARCHIVE"

WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" rc1 >/dev/null

[ -f "$ARCHIVE" ] && pass "package archive created" || fail "package archive created"

contents=$(tar -tzf "$ARCHIVE")
for required in \
    "$PACKAGE_NAME/bin/wol.sh" \
    "$PACKAGE_NAME/lib/wol.awk" \
    "$PACKAGE_NAME/lib/network.awk" \
    "$PACKAGE_NAME/lib/install-common.sh" \
    "$PACKAGE_NAME/bash_completion/wol" \
    "$PACKAGE_NAME/install.sh" \
    "$PACKAGE_NAME/uninstall.sh" \
    "$PACKAGE_NAME/VERSION" \
    "$PACKAGE_NAME/RELEASE" \
    "$PACKAGE_NAME/README.md"
do
    case "$contents" in
        *"$required"*) pass "package contains: $required" ;;
        *) fail "package contains: $required" ;;
    esac
done

case "$contents" in
    *"/tests/"*|*"/.idea/"*|*"/docs/"*|*"/.git/"*) fail "package excludes development files" ;;
    *) pass "package excludes development files" ;;
esac

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

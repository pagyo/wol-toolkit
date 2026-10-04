#!/bin/sh
# Integration test for the release package builder.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VERSION=$(IFS= read -r value < "$BASE/VERSION"; printf '%s' "$value")
TODAY=$(date '+%Y%m%d')
PASS=0
FAIL=0
ORIGINAL_RELEASE=$(IFS= read -r value < "$BASE/RELEASE"; printf '%s' "$value")
ARCHIVE=""

pass() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }

cleanup()
{
    printf '%s\n' "$ORIGINAL_RELEASE" > "$BASE/RELEASE"
    [ -z "$ARCHIVE" ] || rm -f "$ARCHIVE"
}
trap cleanup EXIT HUP INT TERM

rc_max=0
for rc_tag in $(git -C "$BASE" tag --list "v$VERSION-rc*"); do
    rc_number=${rc_tag#v$VERSION-rc}
    case "$rc_number" in
        ''|*[!0-9]*) continue ;;
    esac
    [ "$rc_number" -gt "$rc_max" ] && rc_max="$rc_number"
done
RC_NUMBER=$((rc_max + 1))
PACKAGE_NAME="wol-toolkit-$VERSION-rc$RC_NUMBER-r$TODAY"
ARCHIVE="$BASE/dist/$PACKAGE_NAME.tar.gz"

rm -f "$ARCHIVE"
WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" --rc >/dev/null

[ -f "$ARCHIVE" ] && pass "package archive created" || fail "package archive created"

CURRENT_RELEASE=$(IFS= read -r value < "$BASE/RELEASE"; printf '%s' "$value")
[ "$CURRENT_RELEASE" = "$TODAY" ] && pass "RELEASE updated to build date" || fail "RELEASE updated to build date"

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

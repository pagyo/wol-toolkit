#!/bin/sh
# Integration tests for upgrading and uninstalling real legacy WOL Toolkit files.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP_ROOT="${TMPDIR:-/tmp}/wol-toolkit-legacy-install-test-$$"
PREFIX="$TMP_ROOT/usr/local"
SYSCONFDIR="$TMP_ROOT/etc"
PASS=0
FAIL=0

# Removes the temporary legacy installation tree used by this suite.
cleanup() { rm -rf "$TMP_ROOT"; }
trap cleanup EXIT HUP INT TERM
# Records one successful legacy-install assertion. Parameter $1 is its name.
pass() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
# Records one failed legacy-install assertion. Parameter $1 is its name.
fail() { FAIL=$((FAIL + 1)); printf '%sFAIL: %s%s\n' "${WOL_TEST_RED:-}" "$1" "${WOL_TEST_RESET:-}" >&2; }

# Creates an exact historical installation fixture for legacy version $1.
prepare_legacy()
{
    legacy_version="$1"
    rm -rf "$PREFIX" "$SYSCONFDIR"
    mkdir -p "$PREFIX/bin" "$SYSCONFDIR/bash_completion.d"
    cp "$BASE/tests/fixtures/legacy/wol-$legacy_version" "$PREFIX/bin/wol"
    chmod 755 "$PREFIX/bin/wol"
    printf '%s\n' "legacy completion $legacy_version" > "$SYSCONFDIR/bash_completion.d/wol"
}

for legacy_version in 1.0 1.1 1.2 1.3; do
    prepare_legacy "$legacy_version"
    upgrade_output=$(WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh")

    case "$upgrade_output" in
        *"Korabbi WOL Toolkit azonositva: v$legacy_version (legacy telepites)"*)
            pass "legacy v$legacy_version: installer identifies exact version"
            ;;
        *)
            fail "legacy v$legacy_version: installer identifies exact version"
            ;;
    esac

    if [ -L "$PREFIX/bin/wol" ] &&
       [ -f "$PREFIX/share/wol-toolkit/VERSION" ] &&
       [ -f "$PREFIX/share/wol-toolkit/RELEASE" ]; then
        pass "legacy v$legacy_version: upgraded to current layout"
    else
        fail "legacy v$legacy_version: upgraded to current layout"
    fi

    prepare_legacy "$legacy_version"
    uninstall_output=$(WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/uninstall.sh")

    case "$uninstall_output" in
        *"Korabbi WOL Toolkit azonositva: v$legacy_version (legacy)"*)
            pass "legacy v$legacy_version: uninstaller identifies exact version"
            ;;
        *)
            fail "legacy v$legacy_version: uninstaller identifies exact version"
            ;;
    esac

    if [ ! -e "$PREFIX/bin/wol" ] &&
       [ ! -e "$SYSCONFDIR/bash_completion.d/wol" ]; then
        pass "legacy v$legacy_version: uninstaller removes legacy files"
    else
        fail "legacy v$legacy_version: uninstaller removes legacy files"
    fi
done

# A modified legacy file must no longer match its historical SHA-256.
prepare_legacy "1.3"
printf '\n# locally modified\n' >> "$PREFIX/bin/wol"
if WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null 2>&1; then
    fail "modified legacy: installer rejects modified file"
else
    pass "modified legacy: installer rejects modified file"
fi
if grep -q "locally modified" "$PREFIX/bin/wol"; then
    pass "modified legacy: installer leaves file untouched"
else
    fail "modified legacy: installer leaves file untouched"
fi
if WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/uninstall.sh" >/dev/null 2>&1; then
    fail "modified legacy: uninstaller rejects modified file"
else
    pass "modified legacy: uninstaller rejects modified file"
fi
if grep -q "locally modified" "$PREFIX/bin/wol"; then
    pass "modified legacy: uninstaller leaves file untouched"
else
    fail "modified legacy: uninstaller leaves file untouched"
fi

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

#!/bin/sh
# Safety tests for unknown files occupying the WOL command path.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP_ROOT="${TMPDIR:-/tmp}/wol-toolkit-legacy-install-test-$$"
PREFIX="$TMP_ROOT/usr/local"
SYSCONFDIR="$TMP_ROOT/etc"
PASS=0
FAIL=0

cleanup() { rm -rf "$TMP_ROOT"; }
trap cleanup EXIT HUP INT TERM
pass() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf '%sFAIL: %s%s\n' "${WOL_TEST_RED:-}" "$1" "${WOL_TEST_RESET:-}" >&2; }

prepare_unknown_wol()
{
    rm -rf "$PREFIX" "$SYSCONFDIR"
    mkdir -p "$PREFIX/bin" "$SYSCONFDIR/bash_completion.d"

    cat > "$PREFIX/bin/wol" <<'EOF'
#!/bin/sh
# Deliberately not a known WOL Toolkit legacy executable.
printf '%s\n' "foreign wol command"
EOF
    chmod 755 "$PREFIX/bin/wol"
    printf '%s\n' "foreign completion" > "$SYSCONFDIR/bash_completion.d/wol"
}

prepare_unknown_wol
before_wol=$(cat "$PREFIX/bin/wol")
before_completion=$(cat "$SYSCONFDIR/bash_completion.d/wol")

if WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null 2>&1; then
    fail "unknown wol: installer rejects existing foreign file"
else
    pass "unknown wol: installer rejects existing foreign file"
fi

if [ "$(cat "$PREFIX/bin/wol")" = "$before_wol" ] &&
   [ "$(cat "$SYSCONFDIR/bash_completion.d/wol")" = "$before_completion" ]; then
    pass "unknown wol: installer leaves existing files untouched"
else
    fail "unknown wol: installer leaves existing files untouched"
fi

if WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/uninstall.sh" >/dev/null 2>&1; then
    fail "unknown wol: uninstaller rejects existing foreign file"
else
    pass "unknown wol: uninstaller rejects existing foreign file"
fi

if [ "$(cat "$PREFIX/bin/wol")" = "$before_wol" ] &&
   [ "$(cat "$SYSCONFDIR/bash_completion.d/wol")" = "$before_completion" ]; then
    pass "unknown wol: uninstaller leaves existing files untouched"
else
    fail "unknown wol: uninstaller leaves existing files untouched"
fi

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

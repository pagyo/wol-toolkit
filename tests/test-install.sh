#!/bin/sh
# Integration test for install.sh and uninstall.sh using temporary directories.

set -u

BASE=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
TMP_ROOT="${TMPDIR:-/tmp}/wol-toolkit-install-test-$$"
PREFIX="$TMP_ROOT/usr/local"
SYSCONFDIR="$TMP_ROOT/etc"

PROGRAM_VERSION=$(IFS= read -r value < "$BASE/VERSION"; printf '%s' "$value")
PROGRAM_RELEASE=$(IFS= read -r value < "$BASE/RELEASE"; printf '%s' "$value")
NEWER_VERSION=$(printf '%s\n' "$PROGRAM_VERSION" | awk -F. '{ print ($1 + 1) ".0.0" }')
OLDER_RELEASE=$((PROGRAM_RELEASE - 1))
NEWER_RELEASE=$((PROGRAM_RELEASE + 1))

PASS=0
FAIL=0

# Removes the temporary installation tree used by this suite.
cleanup()
{
    rm -rf "$TMP_ROOT"
}
trap cleanup EXIT HUP INT TERM

# Records one successful installer assertion. Parameter $1 is the assertion name.
pass()
{
    PASS=$((PASS + 1))
    printf 'PASS: %s\n' "$1"
}

# Records one failed installer assertion. Parameter $1 is the assertion name.
fail()
{
    FAIL=$((FAIL + 1))
    printf '%sFAIL: %s%s\n' "${WOL_TEST_RED:-}" "$1" "${WOL_TEST_RESET:-}" >&2
}

# Asserts that path $2 is a regular file; $1 is the assertion name.
expect_file()
{
    if [ -f "$2" ]; then pass "$1"; else fail "$1"; fi
}

# Asserts that symlink $2 points exactly to target $3; $1 is the assertion name.
expect_symlink()
{
    if [ -L "$2" ] && [ "$(readlink "$2")" = "$3" ]; then
        pass "$1"
    else
        fail "$1"
    fi
}

# Asserts that path $2 is absent, including dangling symlinks; $1 is the assertion name.
expect_absent()
{
    if [ ! -e "$2" ] && [ ! -L "$2" ]; then pass "$1"; else fail "$1"; fi
}

mkdir -p "$SYSCONFDIR/bash_completion.d"

# Runtime and installer scripts must remain compatible with the old BusyBox
# dirname implementation used by Synology DSM 5.2, which has no "--" option.
if grep -F 'dirname --' "$BASE/bin/wol.sh" "$BASE/install.sh" "$BASE/uninstall.sh" >/dev/null 2>&1; then
    fail "compat: runtime scripts avoid dirname --"
else
    pass "compat: runtime scripts avoid dirname --"
fi

WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null

expect_file "install: main program" "$PREFIX/share/wol-toolkit/bin/wol.sh"
expect_file "install: hosts awk module" "$PREFIX/share/wol-toolkit/lib/wol.awk"
expect_file "install: network awk module" "$PREFIX/share/wol-toolkit/lib/network.awk"
expect_file "install: VERSION" "$PREFIX/share/wol-toolkit/VERSION"
expect_file "install: RELEASE" "$PREFIX/share/wol-toolkit/RELEASE"
expect_file "install: Bash completion" "$SYSCONFDIR/bash_completion.d/wol"
expect_symlink "install: wol command symlink" "$PREFIX/bin/wol" "../share/wol-toolkit/bin/wol.sh"

# Installer reports the backend that runtime selection would prefer.
BACKEND_BIN="$TMP_ROOT/backend-bin"
mkdir -p "$BACKEND_BIN"
for backend in wakeonlan etherwake ether-wake wakelan; do
    printf '%s\n' '#!/bin/sh' 'exit 0' > "$BACKEND_BIN/$backend"
    chmod +x "$BACKEND_BIN/$backend"
done
backend_output=$(PATH="$BACKEND_BIN:$PATH" WOL_INSTALL_PREFIX="$TMP_ROOT/backend-prefix" WOL_SYSCONFDIR="$TMP_ROOT/backend-etc" sh "$BASE/install.sh")
case "$backend_output" in
    *"Magic packet kuldo: wakeonlan"*) pass "install: reports preferred WOL backend" ;;
    *) fail "install: reports preferred WOL backend" ;;
esac

# A restrictive root umask must not make the installed command root-only.
WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/uninstall.sh" >/dev/null
(
    umask 077
    WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null
)
if [ -x "$PREFIX/share/wol-toolkit" ] &&
   [ -x "$PREFIX/share/wol-toolkit/bin" ] &&
   [ -x "$PREFIX/share/wol-toolkit/lib" ] &&
   "$PREFIX/bin/wol" --version >/dev/null 2>&1; then
    pass "install: restrictive umask keeps command usable"
else
    fail "install: restrictive umask keeps command usable"
fi

installed_version=$("$PREFIX/bin/wol" --version)
if [ "$installed_version" = "v$PROGRAM_VERSION r$PROGRAM_RELEASE" ]; then
    pass "install: version metadata is usable"
else
    fail "install: version metadata is usable"
    printf '  actual: <%s>\n' "$installed_version" >&2
fi

completion=$(HOSTS_FILE="$BASE/tests/fixtures/hosts" "$PREFIX/bin/wol" --complete)
case "$completion" in
    *desktop*nas*ethernet-first*) pass "install: symlinked command finds AWK modules" ;;
    *) fail "install: symlinked command finds AWK modules" ;;
esac

same_output=$(WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh")
case "$same_output" in
    *"Azonos vagy ujabb WOL Toolkit van telepitve. Nincs teendo."*) pass "install: same release is a no-op" ;;
    *) fail "install: same release is a no-op" ;;
esac

printf '%s\n' "$OLDER_RELEASE" > "$PREFIX/share/wol-toolkit/RELEASE"
upgrade_output=$(WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh")
case "$upgrade_output" in
    *"WOL Toolkit v$PROGRAM_VERSION r$OLDER_RELEASE eltavolitasa..."*) pass "install: older release is removed before upgrade" ;;
    *) fail "install: older release is removed before upgrade" ;;
esac

WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/uninstall.sh" >/dev/null

expect_absent "uninstall: command removed" "$PREFIX/bin/wol"
expect_absent "uninstall: application directory removed" "$PREFIX/share/wol-toolkit"
expect_absent "uninstall: completion removed" "$SYSCONFDIR/bash_completion.d/wol"

mkdir -p "$PREFIX/bin"
printf '%s\n' "not-wol-toolkit" > "$PREFIX/bin/wol"
if WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null 2>&1; then
    fail "install: unknown wol blocks installation"
else
    pass "install: unknown wol blocks installation"
fi
if [ "$(cat "$PREFIX/bin/wol")" = "not-wol-toolkit" ]; then
    pass "install: unknown wol remains untouched"
else
    fail "install: unknown wol remains untouched"
fi
rm -f "$PREFIX/bin/wol"

WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null
printf '%s\n' "$NEWER_VERSION" > "$PREFIX/share/wol-toolkit/VERSION"
printf '%s\n' "20990101" > "$PREFIX/share/wol-toolkit/RELEASE"
newer_output=$(WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh")
case "$newer_output" in
    *"Azonos vagy ujabb WOL Toolkit van telepitve. Nincs teendo."*) pass "install: newer version is a no-op" ;;
    *) fail "install: newer version is a no-op" ;;
esac
expect_symlink "install: newer installation remains untouched" "$PREFIX/bin/wol" "../share/wol-toolkit/bin/wol.sh"
WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/uninstall.sh" >/dev/null

# Same VERSION with a newer RELEASE must remain untouched.
WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null
printf '%s\n' "$NEWER_RELEASE" > "$PREFIX/share/wol-toolkit/RELEASE"
newer_release_output=$(WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh")
case "$newer_release_output" in
    *"Azonos vagy ujabb WOL Toolkit van telepitve. Nincs teendo."*)
        pass "install: newer release is a no-op"
        ;;
    *)
        fail "install: newer release is a no-op"
        ;;
esac
expect_symlink "install: newer release remains untouched" "$PREFIX/bin/wol" "../share/wol-toolkit/bin/wol.sh"
WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/uninstall.sh" >/dev/null

# A lower VERSION must be upgraded even if its RELEASE number is larger.
WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null
printf '%s\n' "1.2" > "$PREFIX/share/wol-toolkit/VERSION"
printf '%s\n' "20991231" > "$PREFIX/share/wol-toolkit/RELEASE"
older_version_output=$(WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh")
case "$older_version_output" in
    *"WOL Toolkit v1.2 r20991231 eltavolitasa..."*)
        pass "install: VERSION takes precedence over RELEASE"
        ;;
    *)
        fail "install: VERSION takes precedence over RELEASE"
        ;;
esac
expect_symlink "install: older VERSION is upgraded" "$PREFIX/bin/wol" "../share/wol-toolkit/bin/wol.sh"

# RC/final ordering belongs to VERSION. RELEASE decides only when the complete
# VERSION, including its RC suffix, is identical.
printf '%s\n' "$PROGRAM_VERSION-rc1" > "$PREFIX/share/wol-toolkit/VERSION"
printf '%s\n' "20991231" > "$PREFIX/share/wol-toolkit/RELEASE"
rc1_to_final_output=$(WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh")
case "$rc1_to_final_output" in
    *"WOL Toolkit v$PROGRAM_VERSION-rc1 r20991231 eltavolitasa..."*)
        pass "install: final VERSION is newer than RC regardless of RELEASE"
        ;;
    *)
        fail "install: final VERSION is newer than RC regardless of RELEASE"
        ;;
esac

printf '%s\n' "$PROGRAM_VERSION-rc2" > "$PREFIX/share/wol-toolkit/VERSION"
printf '%s\n' "19000101" > "$PREFIX/share/wol-toolkit/RELEASE"
final_to_rc_output=$(TARGET_VERSION="$PROGRAM_VERSION-rc2" TARGET_RELEASE="$PROGRAM_RELEASE" sh -c '
    . "$1/lib/install-common.sh"
    WOL_INSTALLED_VERSION="$2"
    WOL_INSTALLED_RELEASE="$3"
    installed_is_same_or_newer
' sh "$BASE" "$PROGRAM_VERSION" "$PROGRAM_RELEASE" 2>/dev/null)
if [ "$final_to_rc_output" = "" ]; then
    pass "install: final VERSION is newer than RC"
else
    fail "install: final VERSION is newer than RC"
fi

rc_compare_result=$(sh -c '
    . "$1/lib/install-common.sh"
    compare_versions "$2-rc1" "$2-rc2"
' sh "$BASE" "$PROGRAM_VERSION")
[ "$rc_compare_result" = "-1" ] &&
    pass "install: rc2 is newer than rc1" ||
    fail "install: rc2 is newer than rc1"

rc_compare_result=$(sh -c '
    . "$1/lib/install-common.sh"
    compare_versions "$2-rc2" "$2"
' sh "$BASE" "$PROGRAM_VERSION")
[ "$rc_compare_result" = "-1" ] &&
    pass "install: final is newer than rc2" ||
    fail "install: final is newer than rc2"

# Numeric VERSION ordering must not depend on lexical string ordering.
# This matrix deliberately crosses single/double-digit RC numbers and version
# component boundaries so BusyBox/POSIX AWK behavior is exercised explicitly.
check_version_order()
{
    check_name="$1"
    check_left="$2"
    check_right="$3"
    check_expected="$4"

    check_actual=$(sh -c '
        . "$1/lib/install-common.sh"
        compare_versions "$2" "$3"
    ' sh "$BASE" "$check_left" "$check_right")

    [ "$check_actual" = "$check_expected" ] &&
        pass "install: version order $check_name" ||
        fail "install: version order $check_name"
}

check_version_order "rc7 < rc12" "1.4.0-rc7" "1.4.0-rc12" "-1"
check_version_order "rc9 < rc10" "1.4.0-rc9" "1.4.0-rc10" "-1"
check_version_order "rc10 < rc11" "1.4.0-rc10" "1.4.0-rc11" "-1"
check_version_order "rc12 > rc7" "1.4.0-rc12" "1.4.0-rc7" "1"
check_version_order "rc12 = rc12" "1.4.0-rc12" "1.4.0-rc12" "0"
check_version_order "rc12 < final" "1.4.0-rc12" "1.4.0" "-1"
check_version_order "final > rc12" "1.4.0" "1.4.0-rc12" "1"
check_version_order "patch 9 < 10" "1.4.9" "1.4.10" "-1"
check_version_order "minor 9 < 10" "1.9.0" "1.10.0" "-1"
check_version_order "major 9 < 10" "9.0.0" "10.0.0" "-1"
check_version_order "missing patch equals zero" "1.4" "1.4.0" "0"
check_version_order "newer patch beats RC state" "1.4.1-rc1" "1.4.0" "1"
check_version_order "older patch loses despite final" "1.4.0" "1.4.1-rc1" "-1"

# Reproduce the real installer decision that exposed the rc7 -> rc12 bug.
rc7_to_rc12_result=$(TARGET_VERSION="1.4.0-rc12" TARGET_RELEASE="20261005" sh -c '
    . "$1/lib/install-common.sh"
    WOL_INSTALLED_VERSION="1.4.0-rc7"
    WOL_INSTALLED_RELEASE="20261005"
    installed_is_same_or_newer
' sh "$BASE"; printf '%s' "$?")
[ "$rc7_to_rc12_result" = "1" ] &&
    pass "install: installed rc7 does not block rc12 upgrade" ||
    fail "install: installed rc7 does not block rc12 upgrade"

rc12_to_rc7_result=$(TARGET_VERSION="1.4.0-rc7" TARGET_RELEASE="20991231" sh -c '
    . "$1/lib/install-common.sh"
    WOL_INSTALLED_VERSION="1.4.0-rc12"
    WOL_INSTALLED_RELEASE="19000101"
    installed_is_same_or_newer
' sh "$BASE"; printf '%s' "$?")
[ "$rc12_to_rc7_result" = "0" ] &&
    pass "install: installed rc12 blocks rc7 downgrade regardless of RELEASE" ||
    fail "install: installed rc12 blocks rc7 downgrade regardless of RELEASE"

release_precedence_result=$(TARGET_VERSION="$PROGRAM_VERSION-rc2" TARGET_RELEASE="19000101" sh -c '
    . "$1/lib/install-common.sh"
    WOL_INSTALLED_VERSION="$2-rc1"
    WOL_INSTALLED_RELEASE="20991231"
    installed_is_same_or_newer
' sh "$BASE" "$PROGRAM_VERSION"; printf '%s' "$?")
[ "$release_precedence_result" = "1" ] &&
    pass "install: RC ordering takes precedence over RELEASE" ||
    fail "install: RC ordering takes precedence over RELEASE"

same_rc_release_result=$(TARGET_VERSION="$PROGRAM_VERSION-rc2" TARGET_RELEASE="20261005" sh -c '
    . "$1/lib/install-common.sh"
    WOL_INSTALLED_VERSION="$2-rc2"
    WOL_INSTALLED_RELEASE="20261004"
    installed_is_same_or_newer
' sh "$BASE" "$PROGRAM_VERSION"; printf '%s' "$?")
[ "$same_rc_release_result" = "1" ] &&
    pass "install: RELEASE decides between identical RC versions" ||
    fail "install: RELEASE decides between identical RC versions"

WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/uninstall.sh" >/dev/null

# Valid-looking metadata alone must not prove ownership.
for structure_case in missing-main missing-wol-awk missing-network-awk missing-link wrong-link; do
    rm -rf "$PREFIX/share/wol-toolkit"
    rm -f "$PREFIX/bin/wol"
    mkdir -p "$PREFIX/share/wol-toolkit/bin" "$PREFIX/share/wol-toolkit/lib" "$PREFIX/bin"
    printf '%s\n' "$PROGRAM_VERSION" > "$PREFIX/share/wol-toolkit/VERSION"
    printf '%s\n' "$OLDER_RELEASE" > "$PREFIX/share/wol-toolkit/RELEASE"
    cp "$BASE/bin/wol.sh" "$PREFIX/share/wol-toolkit/bin/wol.sh"
    cp "$BASE/lib/wol.awk" "$PREFIX/share/wol-toolkit/lib/wol.awk"
    cp "$BASE/lib/network.awk" "$PREFIX/share/wol-toolkit/lib/network.awk"
    ln -s "../share/wol-toolkit/bin/wol.sh" "$PREFIX/bin/wol"

    case "$structure_case" in
        missing-main) rm -f "$PREFIX/share/wol-toolkit/bin/wol.sh" ;;
        missing-wol-awk) rm -f "$PREFIX/share/wol-toolkit/lib/wol.awk" ;;
        missing-network-awk) rm -f "$PREFIX/share/wol-toolkit/lib/network.awk" ;;
        missing-link) rm -f "$PREFIX/bin/wol" ;;
        wrong-link)
            rm -f "$PREFIX/bin/wol"
            ln -s "../share/something-else/wol.sh" "$PREFIX/bin/wol"
            ;;
    esac

    if WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null 2>&1; then
        fail "install: $structure_case structure blocks installation"
    else
        pass "install: $structure_case structure blocks installation"
    fi

    if [ -f "$PREFIX/share/wol-toolkit/VERSION" ]; then
        pass "install: $structure_case structure remains untouched"
    else
        fail "install: $structure_case structure remains untouched"
    fi
done

rm -rf "$PREFIX/share/wol-toolkit"
rm -f "$PREFIX/bin/wol"

# A current-layout installation with broken metadata must never be removed.
for broken_case in missing-version missing-release invalid-version invalid-release; do
    rm -rf "$PREFIX/share/wol-toolkit"
    rm -f "$PREFIX/bin/wol"
    mkdir -p "$PREFIX/share/wol-toolkit" "$PREFIX/bin"
    printf '%s\n' "preserve-$broken_case" > "$PREFIX/bin/wol"

    case "$broken_case" in
        missing-version)
            printf '%s\n' "$OLDER_RELEASE" > "$PREFIX/share/wol-toolkit/RELEASE"
            ;;
        missing-release)
            printf '%s\n' "$PROGRAM_VERSION" > "$PREFIX/share/wol-toolkit/VERSION"
            ;;
        invalid-version)
            printf '%s\n' "v1.x" > "$PREFIX/share/wol-toolkit/VERSION"
            printf '%s\n' "$OLDER_RELEASE" > "$PREFIX/share/wol-toolkit/RELEASE"
            ;;
        invalid-release)
            printf '%s\n' "$PROGRAM_VERSION" > "$PREFIX/share/wol-toolkit/VERSION"
            printf '%s\n' "not-a-release" > "$PREFIX/share/wol-toolkit/RELEASE"
            ;;
    esac

    if WOL_INSTALL_PREFIX="$PREFIX" WOL_SYSCONFDIR="$SYSCONFDIR" sh "$BASE/install.sh" >/dev/null 2>&1; then
        fail "install: $broken_case metadata blocks installation"
    else
        pass "install: $broken_case metadata blocks installation"
    fi

    if [ "$(cat "$PREFIX/bin/wol")" = "preserve-$broken_case" ]; then
        pass "install: $broken_case installation remains untouched"
    else
        fail "install: $broken_case installation remains untouched"
    fi
done

rm -rf "$PREFIX/share/wol-toolkit"
rm -f "$PREFIX/bin/wol"

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

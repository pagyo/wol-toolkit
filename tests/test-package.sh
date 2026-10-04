#!/bin/sh
# Integration tests for the release package builder.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEST_VERSION="9999.9999.9999"
TODAY=$(date '+%Y%m%d')
PASS=0
FAIL=0
ORIGINAL_VERSION=$(IFS= read -r value < "$BASE/VERSION"; printf '%s' "$value")
ORIGINAL_RELEASE=$(IFS= read -r value < "$BASE/RELEASE"; printf '%s' "$value")
CREATED_TAGS=""
CREATED_ARCHIVES=""

##
# Records one successful package-builder assertion.
#
# Parameters:
#   $1  Assertion name.
# Side effects:
#   Increments PASS and prints the result.
# Returns:
#   0.
#
pass() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
##
# Records one failed package-builder assertion without aborting the suite.
#
# Parameters:
#   $1  Assertion name.
# Side effects:
#   Increments FAIL and writes the result to stderr.
# Returns:
#   0.
#
fail() { FAIL=$((FAIL + 1)); printf 'FAIL: %s\n' "$1" >&2; }

##
# Registers a synthetic Git tag for cleanup.
#
# Parameters:
#   $1  Tag created by this test.
# Side effects:
#   Appends to CREATED_TAGS.
# Returns:
#   0.
#
remember_tag()
{
    CREATED_TAGS="$CREATED_TAGS $1"
}

##
# Registers a generated package archive for cleanup.
#
# Parameters:
#   $1  Archive path.
# Side effects:
#   Appends to CREATED_ARCHIVES.
# Returns:
#   0.
#
remember_archive()
{
    CREATED_ARCHIVES="$CREATED_ARCHIVES $1"
}

##
# Restores repository metadata and removes every synthetic test artifact.
#
# Side effects:
#   Restores VERSION/RELEASE, deletes synthetic tags and generated archives.
# Returns:
#   0; individual cleanup failures are intentionally tolerated.
#
cleanup()
{
    printf '%s\n' "$ORIGINAL_VERSION" > "$BASE/VERSION"
    printf '%s\n' "$ORIGINAL_RELEASE" > "$BASE/RELEASE"

    for cleanup_tag in $CREATED_TAGS; do
        git -C "$BASE" tag -d "$cleanup_tag" >/dev/null 2>&1 || :
    done

    for cleanup_archive in $CREATED_ARCHIVES; do
        rm -f "$cleanup_archive"
    done
}
trap cleanup EXIT HUP INT TERM

##
# Validates the distributable archive contract.
#
# Parameters:
#   $1  Expected top-level package directory name.
#   $2  Archive path.
# Side effects:
#   Updates PASS/FAIL for required files and forbidden development directories.
# Returns:
#   0; assertion failures are accumulated.
#
assert_archive_contents()
{
    package_name="$1"
    archive="$2"

    if [ ! -f "$archive" ]; then
        fail "package archive created: $package_name"
        return
    fi
    pass "package archive created: $package_name"

    contents=$(tar -tzf "$archive")
    for required in \
        "$package_name/bin/wol.sh" \
        "$package_name/lib/wol.awk" \
        "$package_name/lib/network.awk" \
        "$package_name/lib/install-common.sh" \
        "$package_name/bash_completion/wol" \
        "$package_name/install.sh" \
        "$package_name/uninstall.sh" \
        "$package_name/VERSION" \
        "$package_name/RELEASE" \
        "$package_name/README.md"
    do
        case "$contents" in
            *"$required"*) pass "package contains: $required" ;;
            *) fail "package contains: $required" ;;
        esac
    done

    case "$contents" in
        *"/tests/"*|*"/.idea/"*|*"/docs/"*|*"/scripts/"*|*"/.git/"*)
            fail "package excludes development files"
            ;;
        *)
            pass "package excludes development files"
            ;;
    esac
}

git -C "$BASE" rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
    echo "FAIL: package tests require a Git repository" >&2
    exit 1
}

# A reserved test-only version isolates synthetic tags from real releases.
printf '%s\n' "$TEST_VERSION" > "$BASE/VERSION"

# No RC tags yet: the first candidate must be rc1.
RC1_PACKAGE="wol-toolkit-$TEST_VERSION-rc1-r$TODAY"
RC1_ARCHIVE="$BASE/dist/$RC1_PACKAGE.tar.gz"
remember_archive "$RC1_ARCHIVE"
rm -f "$RC1_ARCHIVE"
WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" --rc >/dev/null
assert_archive_contents "$RC1_PACKAGE" "$RC1_ARCHIVE"

CURRENT_RELEASE=$(IFS= read -r value < "$BASE/RELEASE"; printf '%s' "$value")
[ "$CURRENT_RELEASE" = "$TODAY" ] &&
    pass "RELEASE updated to build date" ||
    fail "RELEASE updated to build date"

# An accepted rc1 tag makes the next candidate rc2.
RC1_TAG="v$TEST_VERSION-rc1"
git -C "$BASE" tag "$RC1_TAG"
remember_tag "$RC1_TAG"

RC2_PACKAGE="wol-toolkit-$TEST_VERSION-rc2-r$TODAY"
RC2_ARCHIVE="$BASE/dist/$RC2_PACKAGE.tar.gz"
remember_archive "$RC2_ARCHIVE"
rm -f "$RC2_ARCHIVE"
WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" --rc >/dev/null
[ -f "$RC2_ARCHIVE" ] &&
    pass "RC tag increments rc1 to rc2" ||
    fail "RC tag increments rc1 to rc2"

# Final package has no rc/final marker in its filename.
FINAL_PACKAGE="wol-toolkit-$TEST_VERSION-r$TODAY"
FINAL_ARCHIVE="$BASE/dist/$FINAL_PACKAGE.tar.gz"
remember_archive "$FINAL_ARCHIVE"
rm -f "$FINAL_ARCHIVE"
WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" --final >/dev/null
[ -f "$FINAL_ARCHIVE" ] &&
    pass "final package created without channel marker" ||
    fail "final package created without channel marker"

# Once the final tag exists, neither another RC nor another final build is valid.
FINAL_TAG="v$TEST_VERSION"
git -C "$BASE" tag "$FINAL_TAG"
remember_tag "$FINAL_TAG"

if WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" --rc >/dev/null 2>&1; then
    fail "final Git tag blocks later RC builds"
else
    pass "final Git tag blocks later RC builds"
fi

if WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" --final >/dev/null 2>&1; then
    fail "final Git tag blocks duplicate final builds"
else
    pass "final Git tag blocks duplicate final builds"
fi

# VERSION must use the new MAJOR.MINOR.PATCH form.
printf '%s\n' "1.4" > "$BASE/VERSION"
if WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" --rc >/dev/null 2>&1; then
    fail "invalid two-component VERSION is rejected"
else
    pass "invalid two-component VERSION is rejected"
fi

printf '%s\n' "1.4.x" > "$BASE/VERSION"
if WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/scripts/build-package.sh" --rc >/dev/null 2>&1; then
    fail "non-numeric VERSION is rejected"
else
    pass "non-numeric VERSION is rejected"
fi

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

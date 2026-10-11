#!/bin/sh
# Integration tests for the release package builder.
#
# Release tests run in a temporary Git clone so the builder may create
# RELEASE commits and tags without changing the developer's working tree.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TEST_VERSION="9999.9999.9999"
TODAY=$(date '+%Y%m%d')
PASS=0
FAIL=0
TEST_ROOT=""
REMOTE_ONE=""
REMOTE_TWO=""

prepare_test_remotes()
{
    REMOTE_ONE="$TEST_ROOT/remote-one.git"
    REMOTE_TWO="$TEST_ROOT/remote-two.git"
    git init -q --bare "$REMOTE_ONE" || exit 1
    git init -q --bare "$REMOTE_TWO" || exit 1
    git -C "$TEST_REPO" remote remove origin
    git -C "$TEST_REPO" remote add origin "$REMOTE_ONE"
    git -C "$TEST_REPO" remote set-url --add --push origin "$REMOTE_ONE"
    git -C "$TEST_REPO" remote set-url --add --push origin "$REMOTE_TWO"
    git -C "$TEST_REPO" push -q "$REMOTE_ONE" main
    git -C "$TEST_REPO" push -q "$REMOTE_TWO" main
}

publish_test_tag()
{
    git -C "$TEST_REPO" push -q "$REMOTE_ONE" "$1"
    git -C "$TEST_REPO" push -q "$REMOTE_TWO" "$1"
}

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
fail() { FAIL=$((FAIL + 1)); printf '%sFAIL: %s%s\n' "${WOL_TEST_RED:-}" "$1" "${WOL_TEST_RESET:-}" >&2; }

##
# Removes the isolated repository used by the package tests.
#
# Globals:
#   TEST_ROOT  Temporary directory containing the clone.
# Returns:
#   0; cleanup failures are intentionally tolerated.
#
cleanup()
{
    [ -z "$TEST_ROOT" ] || rm -rf "$TEST_ROOT"
}
trap cleanup EXIT HUP INT TERM

##
# Creates an isolated Git clone with deterministic test metadata.
#
# Globals:
#   BASE, TEST_ROOT, TEST_VERSION.
#   TEST_REPO is set to the cloned repository path.
# Side effects:
#   Creates a temporary clone and one setup commit.
# Returns:
#   0 on success; exits when the test repository cannot be prepared.
#
prepare_test_repository()
{
    TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/wol-package-test.XXXXXX") || exit 1
    TEST_REPO="$TEST_ROOT/repo"

    git clone -q "$BASE" "$TEST_REPO" || exit 1
    # The developer may be on a feature branch; the builder expects main.
    # Rename only the isolated test clone branch, never the developer branch.
    git -C "$TEST_REPO" branch -M main || exit 1
    git -C "$TEST_REPO" config user.name "WOL Toolkit Tests"
    git -C "$TEST_REPO" config user.email "wol-toolkit-tests@example.invalid"

    printf '%s\n' "$TEST_VERSION" > "$TEST_REPO/VERSION"
    printf '%s\n' "19000101" > "$TEST_REPO/RELEASE"
    git -C "$TEST_REPO" add VERSION RELEASE
    git -C "$TEST_REPO" commit -q -m "test: prepare synthetic release version"
    prepare_test_remotes
}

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
        "$package_name/README.md" \
        "$package_name/LICENSE"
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
    printf '%sFAIL: package tests require a Git repository%s\n' "${WOL_TEST_RED:-}" "${WOL_TEST_RESET:-}" >&2
    exit 1
}

prepare_test_repository

# A dirty tracked work tree must never be turned into a release commit.
printf '\n# package-test dirty marker\n' >> "$TEST_REPO/README.md"
if WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc >/dev/null 2>&1; then
    fail "dirty tracked working tree is rejected"
else
    pass "dirty tracked working tree is rejected"
fi
git -C "$TEST_REPO" checkout -- README.md

# Release source must already be present at the exact same main commit in every
# configured push repository. The builder reports the mismatch but never pushes.
printf '\n# source synchronization test\n' >> "$TEST_REPO/README.md"
git -C "$TEST_REPO" add README.md
git -C "$TEST_REPO" commit -q -m "test: source ahead of release remotes"
if SOURCE_MISMATCH_OUTPUT=$(WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc 2>&1); then
    fail "unsynchronized release source blocks build"
else
    pass "unsynchronized release source blocks build"
fi
case "$SOURCE_MISMATCH_OUTPUT" in
    *"nincs minden repositoryban szinkronban"*"$REMOTE_ONE"*"$REMOTE_TWO"*"main ágat nem pusholja automatikusan"*)
        pass "source mismatch reports remotes and manual synchronization"
        ;;
    *)
        fail "source mismatch reports remotes and manual synchronization"
        ;;
esac
git -C "$TEST_REPO" push -q "$REMOTE_ONE" main
git -C "$TEST_REPO" push -q "$REMOTE_TWO" main

# A successful full test marker for the current commit lets the builder skip
# its redundant internal test run. A different commit must not be accepted.
TEST_GIT_DIR=$(git -C "$TEST_REPO" rev-parse --git-dir)
case "$TEST_GIT_DIR" in
    /*) ;;
    *) TEST_GIT_DIR="$TEST_REPO/$TEST_GIT_DIR" ;;
esac
PROBE_HEAD=$(git -C "$TEST_REPO" rev-parse HEAD)
printf '%s\n' "$PROBE_HEAD" > "$TEST_GIT_DIR/wol-last-full-test"
if SKIP_TEST_OUTPUT=$(WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc 2>&1); then
    case "$SKIP_TEST_OUTPUT" in
        *"Teljes teszt kihagyva: ezt a commitot már sikeresen teszteltük"*)
            pass "tested HEAD skips redundant build test run"
            ;;
        *)
            fail "tested HEAD skips redundant build test run"
            ;;
    esac
else
    fail "tested HEAD remains buildable"
fi

# Remove artifacts/tag created by this probe and restore release remotes so the
# existing rc1 transaction below still tests the normal path.
git -C "$TEST_REPO" tag -d "v$TEST_VERSION-rc1" >/dev/null 2>&1 || true
git -C "$REMOTE_ONE" update-ref -d "refs/tags/v$TEST_VERSION-rc1"
git -C "$REMOTE_TWO" update-ref -d "refs/tags/v$TEST_VERSION-rc1"
git -C "$TEST_REPO" reset -q --hard "$PROBE_HEAD"
git -C "$TEST_REPO" push -q --force "$REMOTE_ONE" "$PROBE_HEAD:refs/heads/main"
git -C "$TEST_REPO" push -q --force "$REMOTE_TWO" "$PROBE_HEAD:refs/heads/main"
rm -rf "$TEST_REPO/dist"

# No RC tags yet: rc1 is built, RELEASE is committed, and the local tag is created.
RC1_PACKAGE="wol-toolkit-$TEST_VERSION-rc1-r$TODAY"
RC1_ARCHIVE="$TEST_REPO/dist/$RC1_PACKAGE.tar.gz"
BEFORE_RC1=$(git -C "$TEST_REPO" rev-parse HEAD)
if RC1_OUTPUT=$(WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc 2>&1); then
    pass "initial RC builder exits successfully"
else
    fail "initial RC builder exits successfully"
    printf '%s\n' "$RC1_OUTPUT" >&2
fi
assert_archive_contents "$RC1_PACKAGE" "$RC1_ARCHIVE"
RC1_MANIFEST="$TEST_REPO/dist/$RC1_PACKAGE.release"
if awk -v mode=validate -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$RC1_MANIFEST"; then
    pass "RC release manifest validates"
else
    fail "RC release manifest validates"
fi
[ "$(awk -v mode=get -v key=VERSION -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$RC1_MANIFEST")" = "$TEST_VERSION-rc1" ] &&
    pass "RC manifest contains effective VERSION" ||
    fail "RC manifest contains effective VERSION"
[ "$(awk -v mode=get -v key=TYPE -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$RC1_MANIFEST")" = "rc" ] &&
    pass "RC manifest identifies pre-release type" ||
    fail "RC manifest identifies pre-release type"
RC1_MANIFEST_COMMIT=$(awk -v mode=get -v key=COMMIT -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$RC1_MANIFEST")
RC1_TAG_COMMIT=$(git -C "$TEST_REPO" rev-parse "v$TEST_VERSION-rc1^{}")
[ "$RC1_MANIFEST_COMMIT" = "$RC1_TAG_COMMIT" ] &&
    pass "RC manifest COMMIT matches release tag" ||
    fail "RC manifest COMMIT matches release tag"
RC1_MANIFEST_SHA=$(awk -v mode=get -v key=SHA256 -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$RC1_MANIFEST")
RC1_ACTUAL_SHA=$(sha256sum "$RC1_ARCHIVE" | awk '{ print $1 }')
[ "$RC1_MANIFEST_SHA" = "$RC1_ACTUAL_SHA" ] &&
    pass "RC manifest SHA256 matches archive" ||
    fail "RC manifest SHA256 matches archive"
RC1_ARCHIVE_VERSION=$(tar -xOf "$RC1_ARCHIVE" "$RC1_PACKAGE/VERSION")
[ "$RC1_ARCHIVE_VERSION" = "$TEST_VERSION-rc1" ] &&
    pass "RC package embeds rc1 in VERSION" ||
    fail "RC package embeds rc1 in VERSION"
[ "$(IFS= read -r value < "$TEST_REPO/VERSION"; printf '%s' "$value")" = "$TEST_VERSION" ] &&
    pass "RC build leaves repository VERSION unchanged" ||
    fail "RC build leaves repository VERSION unchanged"

case "$RC1_OUTPUT" in
    *"A RELEASE módosult, és commitba került."*)
        pass "RC output reports RELEASE commit"
        ;;
    *)
        fail "RC output reports RELEASE commit"
        ;;
esac
case "$RC1_OUTPUT" in
    *"Git tag készült: v$TEST_VERSION-rc1"*)
        pass "RC output reports created tag"
        ;;
    *)
        fail "RC output reports created tag"
        ;;
esac
case "$RC1_OUTPUT" in
    *"A main ág szinkronizálva lett a release-committal."*"A release tag automatikusan publikálódott"*)
        pass "RC output reports automatic tag publication"
        ;;
    *)
        fail "RC output reports automatic tag publication"
        ;;
esac

CURRENT_RELEASE=$(IFS= read -r value < "$TEST_REPO/RELEASE"; printf '%s' "$value")
[ "$CURRENT_RELEASE" = "$TODAY" ] &&
    pass "RELEASE updated to build date" ||
    fail "RELEASE updated to build date"

AFTER_RC1=$(git -C "$TEST_REPO" rev-parse HEAD)
[ "$AFTER_RC1" != "$BEFORE_RC1" ] &&
    pass "changed RELEASE creates a Git commit" ||
    fail "changed RELEASE creates a Git commit"

git -C "$TEST_REPO" diff --quiet &&
git -C "$TEST_REPO" diff --cached --quiet &&
    pass "release commit leaves tracked work tree clean" ||
    fail "release commit leaves tracked work tree clean"

RC1_TAG="v$TEST_VERSION-rc1"
[ "$(git -C "$TEST_REPO" rev-parse "$RC1_TAG^{}" 2>/dev/null)" = "$AFTER_RC1" ] &&
    pass "RC build creates local rc1 tag on release commit" ||
    fail "RC build creates local rc1 tag on release commit"

[ -n "$(git -C "$REMOTE_ONE" rev-parse -q --verify "refs/tags/$RC1_TAG" 2>/dev/null)" ] &&
[ -n "$(git -C "$REMOTE_TWO" rev-parse -q --verify "refs/tags/$RC1_TAG" 2>/dev/null)" ] &&
    pass "RC build publishes rc1 tag to every push repository" ||
    fail "RC build publishes rc1 tag to every push repository"

# The builder may create a RELEASE commit after the source-sync precondition.
# It deliberately does not push main, so synchronize that release commit before
# starting the next independent release transaction.
git -C "$TEST_REPO" push -q "$REMOTE_ONE" main
git -C "$TEST_REPO" push -q "$REMOTE_TWO" main

# An unchanged release payload must not consume another RC number.
RC2_PACKAGE="wol-toolkit-$TEST_VERSION-rc2-r$TODAY"
RC2_ARCHIVE="$TEST_REPO/dist/$RC2_PACKAGE.tar.gz"
BEFORE_RC2=$(git -C "$TEST_REPO" rev-parse HEAD)
if RC2_OUTPUT=$(WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc 2>&1); then
    pass "unchanged payload exits successfully"
else
    fail "unchanged payload exits successfully"
fi
[ ! -e "$RC2_ARCHIVE" ] && pass "unchanged payload creates no rc2 archive" || fail "unchanged payload creates no rc2 archive"
[ "$(git -C "$TEST_REPO" rev-parse HEAD)" = "$BEFORE_RC2" ] &&
    pass "unchanged payload creates no commit" || fail "unchanged payload creates no commit"
if git -C "$TEST_REPO" rev-parse -q --verify "refs/tags/v$TEST_VERSION-rc2" >/dev/null 2>&1; then
    fail "unchanged payload creates no tag"
else
    pass "unchanged payload creates no tag"
fi

# A new committed release file must be included automatically.
printf 'new module\n' > "$TEST_REPO/lib/config.awk"
git -C "$TEST_REPO" add lib/config.awk
git -C "$TEST_REPO" commit -q -m "test: add packaged module"
git -C "$TEST_REPO" push -q "$REMOTE_ONE" main
git -C "$TEST_REPO" push -q "$REMOTE_TWO" main
if RC2_OUTPUT=$(WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc 2>&1); then
    pass "new packaged file permits rc2"
else
    fail "new packaged file permits rc2"
    printf '%s\n' "$RC2_OUTPUT" >&2
fi
[ -f "$RC2_ARCHIVE" ] && pass "changed payload creates rc2 archive" || fail "changed payload creates rc2 archive"
if tar -tzf "$RC2_ARCHIVE" | grep -q "$RC2_PACKAGE/lib/config.awk"; then
    pass "new packaged file included in archive"
else
    fail "new packaged file included in archive"
fi
RC2_TAG="v$TEST_VERSION-rc2"
if [ "$(git -C "$TEST_REPO" rev-parse "$RC2_TAG^{}")" = "$(git -C "$TEST_REPO" rev-parse HEAD)" ]; then
    pass "rc2 has its own release commit"
else
    fail "rc2 has its own release commit"
fi

# A partially published tag must block the next build.
PARTIAL_TAG="v$TEST_VERSION-rc3"
git -C "$TEST_REPO" tag "$PARTIAL_TAG"
git -C "$TEST_REPO" push -q "$REMOTE_ONE" "$PARTIAL_TAG"
if PARTIAL_OUTPUT=$(WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc 2>&1); then fail "partial remote publication blocks release build"; else pass "partial remote publication blocks release build"; fi
case "$PARTIAL_OUTPUT" in
    *"HIBA:"*"git push"*"$REMOTE_TWO"*"$PARTIAL_TAG"*) pass "partial publication error includes repair push command" ;;
    *) fail "partial publication error includes repair push command" ;;
esac
git -C "$TEST_REPO" push -q "$REMOTE_TWO" "$PARTIAL_TAG"

git -C "$TEST_REPO" remote set-url --delete --push origin "$REMOTE_TWO"
BROKEN_REMOTE="$TEST_ROOT/missing-remote.git"
git -C "$TEST_REPO" remote set-url --add --push origin "$BROKEN_REMOTE"
if UNREACHABLE_OUTPUT=$(WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc 2>&1); then fail "unreachable push target blocks release build"; else pass "unreachable push target blocks release build"; fi
case "$UNREACHABLE_OUTPUT" in
    *"HIBA:"*"git ls-remote"*"$BROKEN_REMOTE"*"refs/heads/main"*) pass "unreachable remote error includes inspection command" ;;
    *) fail "unreachable remote error includes inspection command" ;;
esac
git -C "$TEST_REPO" remote set-url --delete --push origin "$BROKEN_REMOTE"
git -C "$TEST_REPO" remote set-url --add --push origin "$REMOTE_TWO"

# Final package follows the same release transaction as an RC: VERSION and
# RELEASE metadata are embedded, the final tag is created, and that exact tag is
# automatically published to every configured push repository, including
# the release metadata commit on main.
FINAL_PACKAGE="wol-toolkit-$TEST_VERSION-r$TODAY"
FINAL_ARCHIVE="$TEST_REPO/dist/$FINAL_PACKAGE.tar.gz"
if FINAL_OUTPUT=$(WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --final 2>&1); then
    pass "final builder exits successfully"
else
    fail "final builder exits successfully"
    printf '%s\n' "$FINAL_OUTPUT" >&2
fi
[ -f "$FINAL_ARCHIVE" ] &&
    pass "final package created without channel marker" ||
    fail "final package created without channel marker"
FINAL_MANIFEST="$TEST_REPO/dist/$FINAL_PACKAGE.release"
if awk -v mode=validate -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$FINAL_MANIFEST"; then
    pass "final release manifest validates"
else
    fail "final release manifest validates"
fi
[ "$(awk -v mode=get -v key=TYPE -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$FINAL_MANIFEST")" = "final" ] &&
    pass "final manifest identifies final type" ||
    fail "final manifest identifies final type"
FINAL_MANIFEST_COMMIT=$(awk -v mode=get -v key=COMMIT -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$FINAL_MANIFEST")
FINAL_TAG_COMMIT=$(git -C "$TEST_REPO" rev-parse "v$TEST_VERSION^{}")
[ "$FINAL_MANIFEST_COMMIT" = "$FINAL_TAG_COMMIT" ] &&
    pass "final manifest COMMIT matches release tag" ||
    fail "final manifest COMMIT matches release tag"
FINAL_MANIFEST_SHA=$(awk -v mode=get -v key=SHA256 -f "$TEST_REPO/scripts/lib/release-manifest.awk" "$FINAL_MANIFEST")
FINAL_ACTUAL_SHA=$(sha256sum "$FINAL_ARCHIVE" | awk '{ print $1 }')
[ "$FINAL_MANIFEST_SHA" = "$FINAL_ACTUAL_SHA" ] &&
    pass "final manifest SHA256 matches archive" ||
    fail "final manifest SHA256 matches archive"
FINAL_ARCHIVE_VERSION=$(tar -xOf "$FINAL_ARCHIVE" "$FINAL_PACKAGE/VERSION")
[ "$FINAL_ARCHIVE_VERSION" = "$TEST_VERSION" ] &&
    pass "final package embeds base VERSION" ||
    fail "final package embeds base VERSION"
FINAL_ARCHIVE_RELEASE=$(tar -xOf "$FINAL_ARCHIVE" "$FINAL_PACKAGE/RELEASE")
[ "$FINAL_ARCHIVE_RELEASE" = "$TODAY" ] &&
    pass "final package embeds RELEASE build date" ||
    fail "final package embeds RELEASE build date"
[ "$(IFS= read -r value < "$TEST_REPO/VERSION"; printf '%s' "$value")" = "$TEST_VERSION" ] &&
    pass "final build leaves repository VERSION unchanged" ||
    fail "final build leaves repository VERSION unchanged"

FINAL_TAG="v$TEST_VERSION"
FINAL_HEAD=$(git -C "$TEST_REPO" rev-parse HEAD)
[ "$(git -C "$TEST_REPO" rev-parse "$FINAL_TAG^{}" 2>/dev/null)" = "$FINAL_HEAD" ] &&
    pass "final build creates local final tag on release commit" ||
    fail "final build creates local final tag on release commit"
[ -n "$(git -C "$REMOTE_ONE" rev-parse -q --verify "refs/tags/$FINAL_TAG" 2>/dev/null)" ] &&
[ -n "$(git -C "$REMOTE_TWO" rev-parse -q --verify "refs/tags/$FINAL_TAG" 2>/dev/null)" ] &&
    pass "final build publishes final tag to every push repository" ||
    fail "final build publishes final tag to every push repository"
case "$FINAL_OUTPUT" in
    *"A main ág szinkronizálva lett a release-committal."*"A release tag automatikusan publikálódott"*)
        pass "final output reports main and tag publication"
        ;;
    *)
        fail "final output reports main and tag publication"
        ;;
esac

# A successfully built final is published automatically and blocks later releases.
if WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc >/dev/null 2>&1; then
    fail "final Git tag blocks later RC builds"
else
    pass "final Git tag blocks later RC builds"
fi

if WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --final >/dev/null 2>&1; then
    fail "final Git tag blocks duplicate final builds"
else
    pass "final Git tag blocks duplicate final builds"
fi

# VERSION must use the new MAJOR.MINOR.PATCH form. Commit each invalid value so
# the VERSION validator, rather than the clean-tree guard, is what rejects it.
printf '%s\n' "1.4" > "$TEST_REPO/VERSION"
git -C "$TEST_REPO" add VERSION
git -C "$TEST_REPO" commit -q -m "test: invalid two-component version"
git -C "$TEST_REPO" push -q "$REMOTE_ONE" main
git -C "$TEST_REPO" push -q "$REMOTE_TWO" main
if WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc >/dev/null 2>&1; then
    fail "invalid two-component VERSION is rejected"
else
    pass "invalid two-component VERSION is rejected"
fi

printf '%s\n' "1.4.x" > "$TEST_REPO/VERSION"
git -C "$TEST_REPO" add VERSION
git -C "$TEST_REPO" commit -q -m "test: invalid non-numeric version"
git -C "$TEST_REPO" push -q "$REMOTE_ONE" main
git -C "$TEST_REPO" push -q "$REMOTE_TWO" main
if WOL_SKIP_PACKAGE_TEST=1 sh "$TEST_REPO/scripts/build-package.sh" --rc >/dev/null 2>&1; then
    fail "non-numeric VERSION is rejected"
else
    pass "non-numeric VERSION is rejected"
fi

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

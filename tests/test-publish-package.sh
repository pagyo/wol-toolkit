#!/bin/sh
# Offline tests for scripts/publish-package.sh.
# A fake gh command records GitHub operations; no real GitHub Release is changed.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PUBLISHER="$BASE/scripts/publish-package.sh"
PARSER="$BASE/scripts/lib/release-manifest.awk"
PASS=0
FAIL=0
TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/wol-publish-test.XXXXXX") || exit 1
trap 'rm -rf "$TEST_ROOT"' EXIT HUP INT TERM

pass() { PASS=$((PASS + 1)); printf 'PASS: %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf '%sFAIL: %s%s\n' "${WOL_TEST_RED:-}" "$1" "${WOL_TEST_RESET:-}" >&2; }

REPO="$TEST_ROOT/repo"
REMOTE_ONE="$TEST_ROOT/remote-one.git"
REMOTE_TWO="$TEST_ROOT/remote-two.git"
FAKE_BIN="$TEST_ROOT/bin"
GH_LOG="$TEST_ROOT/gh.log"
GH_ASSETS="$TEST_ROOT/gh-assets.log"
: > "$GH_ASSETS"
GH_RELEASES="$TEST_ROOT/gh-releases.log"
: > "$GH_RELEASES"
mkdir -p "$REPO/scripts/lib" "$REPO/dist" "$FAKE_BIN"
cp "$PUBLISHER" "$REPO/scripts/publish-package.sh"
cp "$PARSER" "$REPO/scripts/lib/release-manifest.awk"

git init -q "$REPO"
git init -q --bare "$REMOTE_ONE"
git init -q --bare "$REMOTE_TWO"
git -C "$REPO" config user.name "WOL Test"
git -C "$REPO" config user.email "wol-test@example.invalid"
printf 'test\n' > "$REPO/source.txt"
git -C "$REPO" add source.txt
git -C "$REPO" commit -q -m initial
git -C "$REPO" branch -M main
git -C "$REPO" remote add origin "$REMOTE_ONE"
git -C "$REPO" remote set-url --add --push origin "$REMOTE_ONE"
git -C "$REPO" remote set-url --add --push origin "$REMOTE_TWO"

VERSION="9.8.7-rc1"
RELEASE="20261005"
TAG="v$VERSION"
PACKAGE="wol-toolkit-$VERSION-r$RELEASE"
ARCHIVE="$REPO/dist/$PACKAGE.tar.gz"
MANIFEST="$REPO/dist/$PACKAGE.release"
printf 'archive payload\n' > "$ARCHIVE"
SHA=$(sha256sum "$ARCHIVE" | awk '{ print $1 }')
COMMIT=$(git -C "$REPO" rev-parse HEAD)
git -C "$REPO" tag "$TAG"
git -C "$REPO" push -q "$REMOTE_ONE" "$TAG"
git -C "$REPO" push -q "$REMOTE_TWO" "$TAG"

cat > "$MANIFEST" <<EOF
VERSION=$VERSION
RELEASE=$RELEASE
TAG=$TAG
COMMIT=$COMMIT
TYPE=rc
ARCHIVE=$PACKAGE.tar.gz
SHA256=$SHA
EOF

cat > "$FAKE_BIN/gh" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$GH_LOG"
case "$1 $2" in
    "auth status") exit 0 ;;
    "release view")
        if [ "${FAKE_RELEASE_EXISTS:-0}" = 1 ]; then exit 0; else exit 1; fi
        ;;
    "release create")
        printf 'https://github.com/pagyo/wol-toolkit/releases/tag/%s\n' "$3"
        exit 0
        ;;
    "release delete")
        exit 0
        ;;
    "release upload")
        asset_path=$4
        asset_name=$(basename "$asset_path")
        asset_sha=$(sha256sum "$asset_path" | awk '{ print $1 }')
        printf '%s|sha256:%s\n' "$asset_name" "$asset_sha" >> "$GH_ASSETS"
        exit 0
        ;;
esac
if [ "$1" = api ]; then
    case "$*" in
        *"/releases?per_page=100"*)
            cat "$GH_RELEASES"
            exit 0
            ;;
    esac
    asset_name=$(printf '%s\n' "$*" | sed -n 's/.*select(.name == "\([^"]*\)").*/\1/p')
    awk -F '|' -v expected="$asset_name" '$1 == expected { print $2 }' "$GH_ASSETS"
    exit 0
fi
exit 1
EOF
chmod +x "$FAKE_BIN/gh"

run_publisher()
{
    : > "$GH_LOG"
    PATH="$FAKE_BIN:$PATH" GH_LOG="$GH_LOG" GH_ASSETS="$GH_ASSETS" GH_RELEASES="$GH_RELEASES" \
        FAKE_RELEASE_EXISTS="${FAKE_RELEASE_EXISTS:-0}" \
        sh "$REPO/scripts/publish-package.sh" "$MANIFEST"
}

# The interactive package list must use numeric RC ordering rather than shell
# glob / lexical filename ordering. rc10 and rc11 are the regression boundary.
for rc_number in 8 9 10 11; do
    choice_version="9.8.7-rc$rc_number"
    choice_package="wol-toolkit-$choice_version-r$RELEASE"
    choice_archive="$REPO/dist/$choice_package.tar.gz"
    choice_manifest="$REPO/dist/$choice_package.release"
    printf 'choice archive %s\n' "$rc_number" > "$choice_archive"
    choice_sha=$(sha256sum "$choice_archive" | awk '{ print $1 }')
    cat > "$choice_manifest" <<EOF
VERSION=$choice_version
RELEASE=$RELEASE
TAG=v$choice_version
COMMIT=$COMMIT
TYPE=rc
ARCHIVE=$choice_package.tar.gz
SHA256=$choice_sha
EOF
done

if CHOICE_OUTPUT=$(PATH="$FAKE_BIN:$PATH" GH_LOG="$GH_LOG" GH_ASSETS="$GH_ASSETS" GH_RELEASES="$GH_RELEASES" \
    WOL_PUBLISH_CHOICE=99 sh "$REPO/scripts/publish-package.sh" 2>&1); then
    fail "invalid synthetic package choice is rejected"
else
    pass "invalid synthetic package choice is rejected"
fi
case "$CHOICE_OUTPUT" in
    *"1) 9.8.7-rc11  r$RELEASE"*"2) 9.8.7-rc10  r$RELEASE"*"3) 9.8.7-rc9  r$RELEASE"*"4) 9.8.7-rc8  r$RELEASE"*)
        pass "package choices use descending numeric RC order"
        ;;
    *)
        fail "package choices use descending numeric RC order"
        ;;
esac
[ ! -s "$GH_LOG" ] && pass "package selection test causes no GitHub operation" || fail "package selection test causes no GitHub operation"

if FIRST_OUTPUT=$(run_publisher 2>&1); then pass "valid RC publication succeeds"; else fail "valid RC publication succeeds"; fi
FIRST_URL_COUNT=$(printf '%s\n' "$FIRST_OUTPUT" | grep -c "^https://github.com/pagyo/wol-toolkit/releases/tag/$TAG$" || true)
[ "$FIRST_URL_COUNT" -eq 1 ] && pass "new release prints GitHub URL exactly once" || fail "new release prints GitHub URL exactly once"
grep -q "release create $TAG .*--prerelease" "$GH_LOG" &&
    pass "RC creates a prerelease" || fail "RC creates a prerelease"
grep -q "release upload $TAG $ARCHIVE" "$GH_LOG" &&
    pass "archive is uploaded" || fail "archive is uploaded"
grep -q "release upload $TAG $MANIFEST" "$GH_LOG" &&
    pass "manifest is uploaded" || fail "manifest is uploaded"

FAKE_RELEASE_EXISTS=1
: > "$GH_ASSETS"
printf '%s|sha256:%s\n' "$PACKAGE.tar.gz" "$SHA" >> "$GH_ASSETS"
MANIFEST_SHA=$(sha256sum "$MANIFEST" | awk '{ print $1 }')
printf '%s|sha256:%s\n' "$PACKAGE.release" "$MANIFEST_SHA" >> "$GH_ASSETS"
if RETRY_OUTPUT=$(run_publisher 2>&1); then pass "existing release and asset are retry-safe"; else fail "existing release and asset are retry-safe"; fi
RETRY_URL_COUNT=$(printf '%s\n' "$RETRY_OUTPUT" | grep -c "^https://github.com/pagyo/wol-toolkit/releases/tag/$TAG$" || true)
[ "$RETRY_URL_COUNT" -eq 1 ] && pass "retry prints GitHub URL exactly once" || fail "retry prints GitHub URL exactly once"
if grep -q "release create" "$GH_LOG"; then fail "retry does not recreate release"; else pass "retry does not recreate release"; fi
if grep -q "release upload" "$GH_LOG"; then fail "retry does not reupload asset"; else pass "retry does not reupload asset"; fi
unset FAKE_RELEASE_EXISTS

cp "$MANIFEST" "$MANIFEST.good"
sed 's/^SHA256=.*/SHA256=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/' "$MANIFEST.good" > "$MANIFEST"
if run_publisher >/dev/null 2>&1; then fail "SHA mismatch is rejected"; else pass "SHA mismatch is rejected"; fi
[ ! -s "$GH_LOG" ] && pass "SHA mismatch causes no GitHub operation" || fail "SHA mismatch causes no GitHub operation"
mv "$MANIFEST.good" "$MANIFEST"

git -C "$REMOTE_TWO" tag -d "$TAG" >/dev/null
if run_publisher >/dev/null 2>&1; then fail "missing remote tag is rejected"; else pass "missing remote tag is rejected"; fi
if grep -q "release create\|release upload" "$GH_LOG"; then fail "remote tag failure causes no release mutation"; else pass "remote tag failure causes no release mutation"; fi

# Restore the RC tag for the remaining publication tests.
git -C "$REMOTE_TWO" tag "$TAG" "$COMMIT"

# Existing release without the archive must resume by uploading only the asset.
FAKE_RELEASE_EXISTS=1
: > "$GH_ASSETS"
if run_publisher >/dev/null 2>&1; then pass "existing release without asset resumes successfully"; else fail "existing release without asset resumes successfully"; fi
if grep -q "release create" "$GH_LOG"; then fail "resume does not recreate existing release"; else pass "resume does not recreate existing release"; fi
grep -q "release upload $TAG $ARCHIVE" "$GH_LOG" &&
    pass "resume uploads missing asset" || fail "resume uploads missing asset"
unset FAKE_RELEASE_EXISTS

# A syntactically valid but wrong COMMIT must be rejected before any GitHub mutation.
cp "$MANIFEST" "$MANIFEST.good"
WRONG_COMMIT=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
sed "s/^COMMIT=.*/COMMIT=$WRONG_COMMIT/" "$MANIFEST.good" > "$MANIFEST"
if run_publisher >/dev/null 2>&1; then fail "wrong manifest COMMIT is rejected"; else pass "wrong manifest COMMIT is rejected"; fi
[ ! -s "$GH_LOG" ] && pass "wrong COMMIT causes no GitHub operation" || fail "wrong COMMIT causes no GitHub operation"
mv "$MANIFEST.good" "$MANIFEST"

# Malformed and missing manifests must fail before GitHub is contacted.
cp "$MANIFEST" "$MANIFEST.good"
sed '/^TAG=/d' "$MANIFEST.good" > "$MANIFEST"
if run_publisher >/dev/null 2>&1; then fail "malformed manifest is rejected"; else pass "malformed manifest is rejected"; fi
[ ! -s "$GH_LOG" ] && pass "malformed manifest causes no GitHub operation" || fail "malformed manifest causes no GitHub operation"
mv "$MANIFEST.good" "$MANIFEST"

MISSING_MANIFEST="$REPO/dist/does-not-exist.release"
OLD_MANIFEST="$MANIFEST"
MANIFEST="$MISSING_MANIFEST"
if run_publisher >/dev/null 2>&1; then fail "missing manifest is rejected"; else pass "missing manifest is rejected"; fi
[ ! -s "$GH_LOG" ] && pass "missing manifest causes no GitHub operation" || fail "missing manifest causes no GitHub operation"
MANIFEST="$OLD_MANIFEST"

# Final releases use the same transaction but must not be marked pre-release.
FINAL_VERSION="9.8.7"
FINAL_TAG="v$FINAL_VERSION"
FINAL_PACKAGE="wol-toolkit-$FINAL_VERSION-r$RELEASE"
FINAL_ARCHIVE="$REPO/dist/$FINAL_PACKAGE.tar.gz"
FINAL_MANIFEST="$REPO/dist/$FINAL_PACKAGE.release"
printf 'final archive payload\n' > "$FINAL_ARCHIVE"
FINAL_SHA=$(sha256sum "$FINAL_ARCHIVE" | awk '{ print $1 }')
git -C "$REPO" tag "$FINAL_TAG"
git -C "$REPO" push -q "$REMOTE_ONE" "$FINAL_TAG"
git -C "$REPO" push -q "$REMOTE_TWO" "$FINAL_TAG"
cat > "$FINAL_MANIFEST" <<EOF
VERSION=$FINAL_VERSION
RELEASE=$RELEASE
TAG=$FINAL_TAG
COMMIT=$COMMIT
TYPE=final
ARCHIVE=$FINAL_PACKAGE.tar.gz
SHA256=$FINAL_SHA
EOF
MANIFEST="$FINAL_MANIFEST"
if run_publisher >/dev/null 2>&1; then pass "valid final publication succeeds"; else fail "valid final publication succeeds"; fi
grep -q "release create $FINAL_TAG " "$GH_LOG" &&
    pass "final creates a GitHub Release" || fail "final creates a GitHub Release"
if grep -q -- "--prerelease" "$GH_LOG"; then fail "final is not marked prerelease"; else pass "final is not marked prerelease"; fi
grep -q "release upload $FINAL_TAG $FINAL_ARCHIVE" "$GH_LOG" &&
    pass "final archive is uploaded" || fail "final archive is uploaded"


# Cleanup policy: only superseded GitHub Releases are deleted. Git tags are never touched.
: > "$GH_RELEASES"
printf '%s\n' "v9.8.7-rc1" "v9.8.7-rc2" "v9.8.6-rc9" "v9.8.7" "v9.7.9" > "$GH_RELEASES"
MANIFEST="$REPO/dist/$PACKAGE.release"
FAKE_RELEASE_EXISTS=1
: > "$GH_ASSETS"
printf '%s|sha256:%s\n' "$PACKAGE.tar.gz" "$SHA" >> "$GH_ASSETS"
MANIFEST_SHA=$(sha256sum "$MANIFEST" | awk '{ print $1 }')
printf '%s|sha256:%s\n' "$PACKAGE.release" "$MANIFEST_SHA" >> "$GH_ASSETS"
if run_publisher >/dev/null 2>&1; then pass "RC cleanup run succeeds"; else fail "RC cleanup run succeeds"; fi
if grep -q "release delete v9.8.7-rc2" "$GH_LOG"; then fail "older RC never deletes newer RC"; else pass "older RC never deletes newer RC"; fi
if grep -q "release delete" "$GH_LOG"; then fail "rc1 has no older RC to delete"; else pass "rc1 has no older RC to delete"; fi

# Publishing rc2 deletes rc1, but not rc3 or unrelated releases.
RC2_VERSION="9.8.7-rc2"
RC2_TAG="v$RC2_VERSION"
RC2_PACKAGE="wol-toolkit-$RC2_VERSION-r$RELEASE"
RC2_ARCHIVE="$REPO/dist/$RC2_PACKAGE.tar.gz"
RC2_MANIFEST="$REPO/dist/$RC2_PACKAGE.release"
printf 'rc2 archive payload\n' > "$RC2_ARCHIVE"
RC2_SHA=$(sha256sum "$RC2_ARCHIVE" | awk '{ print $1 }')
git -C "$REPO" tag "$RC2_TAG"
git -C "$REPO" push -q "$REMOTE_ONE" "$RC2_TAG"
git -C "$REPO" push -q "$REMOTE_TWO" "$RC2_TAG"
cat > "$RC2_MANIFEST" <<EOF
VERSION=$RC2_VERSION
RELEASE=$RELEASE
TAG=$RC2_TAG
COMMIT=$COMMIT
TYPE=rc
ARCHIVE=$RC2_PACKAGE.tar.gz
SHA256=$RC2_SHA
EOF
MANIFEST="$RC2_MANIFEST"
: > "$GH_ASSETS"
printf '%s\n' "v9.8.7-rc1" "v9.8.7-rc2" "v9.8.7-rc3" "v9.8.6-rc9" "v9.8.7" "v9.7.9" > "$GH_RELEASES"
if run_publisher >/dev/null 2>&1; then pass "newer RC cleanup succeeds"; else fail "newer RC cleanup succeeds"; fi
grep -q "release delete v9.8.7-rc1" "$GH_LOG" && pass "rc2 deletes rc1 release" || fail "rc2 deletes rc1 release"
if grep -q "release delete v9.8.7-rc3" "$GH_LOG"; then fail "rc2 does not delete rc3"; else pass "rc2 does not delete rc3"; fi
if grep -q "release delete v9.8.6-rc9" "$GH_LOG"; then fail "RC cleanup stays on same patch"; else pass "RC cleanup stays on same patch"; fi

# Final 9.8.7 deletes older same-series finals and RCs up to patch 7, but not newer patch or another minor.
MANIFEST="$FINAL_MANIFEST"
: > "$GH_ASSETS"
printf '%s\n' "v9.8.6" "v9.8.6-rc9" "v9.8.7-rc1" "v9.8.7" "v9.8.8" "v9.8.8-rc1" "v9.7.9" > "$GH_RELEASES"
if run_publisher >/dev/null 2>&1; then pass "final cleanup succeeds"; else fail "final cleanup succeeds"; fi
grep -q "release delete v9.8.6 " "$GH_LOG" && pass "final deletes older same-series final" || fail "final deletes older same-series final"
grep -q "release delete v9.8.7-rc1 " "$GH_LOG" && pass "final deletes same-version RC" || fail "final deletes same-version RC"
grep -q "release delete v9.8.6-rc9 " "$GH_LOG" && pass "final deletes older same-series RC" || fail "final deletes older same-series RC"
if grep -q "release delete v9.8.8" "$GH_LOG"; then fail "final does not delete newer patch"; else pass "final does not delete newer patch"; fi
if grep -q "release delete v9.7.9" "$GH_LOG"; then fail "final does not delete another minor"; else pass "final does not delete another minor"; fi
if grep -q -- "--cleanup-tag" "$GH_LOG"; then fail "cleanup never requests Git tag deletion"; else pass "cleanup never requests Git tag deletion"; fi

unset FAKE_RELEASE_EXISTS

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

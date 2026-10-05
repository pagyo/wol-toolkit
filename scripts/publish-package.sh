#!/bin/sh
# Publish an already issued WOL Toolkit package as a GitHub Release.
#
# Usage:
#   scripts/publish-package.sh dist/wol-toolkit-<version>-r<release>.release
#
# This script never builds packages, creates commits, creates/moves Git tags,
# or pushes Git refs. The release manifest is the durable hand-off from the
# package build transaction.

set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MANIFEST="${1:-}"

die()
{
    printf 'HIBA: %s\n' "$*" >&2
    exit 1
}

[ -n "$MANIFEST" ] || die "add meg a .release manifest fajlt."
[ "$#" -eq 1 ] || die "hasznalat: scripts/publish-package.sh FILE.release"
[ -f "$MANIFEST" ] || die "a manifest nem talalhato: $MANIFEST"

type awk >/dev/null 2>&1 || die "awk szukseges."
type git >/dev/null 2>&1 || die "git szukseges."
type gh >/dev/null 2>&1 || die "GitHub CLI (gh) szukseges."

MANIFEST_PARSER="$BASE/scripts/lib/release-manifest.awk"
[ -f "$MANIFEST_PARSER" ] || die "a release manifest parser nem talalhato."

awk -v mode=validate -f "$MANIFEST_PARSER" "$MANIFEST" ||
    die "ervenytelen release manifest."

manifest_get()
{
    awk -v mode=get -v key="$1" -f "$MANIFEST_PARSER" "$MANIFEST"
}

VERSION=$(manifest_get VERSION)
RELEASE=$(manifest_get RELEASE)
TAG=$(manifest_get TAG)
COMMIT=$(manifest_get COMMIT)
TYPE=$(manifest_get TYPE)
ARCHIVE_NAME=$(manifest_get ARCHIVE)
EXPECTED_SHA256=$(manifest_get SHA256)

MANIFEST_DIR=$(CDPATH= cd -- "$(dirname -- "$MANIFEST")" && pwd)
ARCHIVE="$MANIFEST_DIR/$ARCHIVE_NAME"
[ -f "$ARCHIVE" ] || die "az archivum nem talalhato: $ARCHIVE"

archive_sha256()
{
    if type sha256sum >/dev/null 2>&1; then
        sha256sum "$ARCHIVE" | awk '{ print $1 }'
        return
    fi
    if type openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$ARCHIVE" | awk '{ print $NF }'
        return
    fi
    die "sha256sum vagy openssl szukseges."
}

ACTUAL_SHA256=$(archive_sha256)
[ "$ACTUAL_SHA256" = "$EXPECTED_SHA256" ] ||
    die "az archivum SHA-256 erteke nem egyezik a manifesttel."

LOCAL_COMMIT=$(git -C "$BASE" rev-parse "$TAG^{}" 2>/dev/null) ||
    die "a helyi release tag nem talalhato: $TAG"
[ "$LOCAL_COMMIT" = "$COMMIT" ] ||
    die "a helyi release tag nem a manifest COMMIT ertekere mutat."

push_urls()
{
    git -C "$BASE" remote get-url --push --all origin
}

if ! PUSH_URLS=$(push_urls 2>/dev/null); then
    die "az origin push repositoryk nem olvashatok."
fi
[ -n "$PUSH_URLS" ] || die "az origin remote-hoz nincs push URL beallitva."

while IFS= read -r remote_url; do
    [ -n "$remote_url" ] || continue
    if ! remote_output=$(git -C "$BASE" ls-remote --tags "$remote_url" "refs/tags/$TAG"); then
        printf 'Ellenorzes:\n  git ls-remote --tags "%s" "refs/tags/%s"\n' "$remote_url" "$TAG" >&2
        die "a release tag tavoli allapota nem ellenorizheto: $remote_url"
    fi
    remote_commit=$(printf '%s\n' "$remote_output" | awk 'NR == 1 { print $1 }')
    [ "$remote_commit" = "$COMMIT" ] || {
        printf 'Elvart COMMIT: %s\nKapott COMMIT: %s\nRemote: %s\n'             "$COMMIT" "${remote_commit:-<hianyzik>}" "$remote_url" >&2
        die "a release tag nincs minden push repositoryban a manifest szerinti commiton."
    }
done <<EOF
$PUSH_URLS
EOF

gh auth status >/dev/null 2>&1 ||
    die "a GitHub CLI nincs hitelesitve; futtasd: gh auth login"

# The repository is deliberately explicit: this publisher belongs to WOL Toolkit.
GH_REPO="pagyo/wol-toolkit"

if gh release view "$TAG" --repo "$GH_REPO" >/dev/null 2>&1; then
    printf 'GitHub Release mar letezik: %s\n' "$TAG"
else
    title="WOL Toolkit $VERSION"
    if [ "$TYPE" = "rc" ]; then
        gh release create "$TAG"             --repo "$GH_REPO"             --verify-tag             --prerelease             --title "$title"             --notes "WOL Toolkit $VERSION r$RELEASE"
    else
        gh release create "$TAG"             --repo "$GH_REPO"             --verify-tag             --title "$title"             --notes "WOL Toolkit $VERSION r$RELEASE"
    fi
fi

# Do not clobber an existing asset. A same-named asset is treated as an already
# completed upload; the release tag and local archive identity were validated
# above before reaching this point.
if gh release view "$TAG" --repo "$GH_REPO" --json assets     --jq '.assets[].name' | awk -v expected="$ARCHIVE_NAME" '$0 == expected { found=1 } END { exit !found }'
then
    printf 'Release asset mar letezik: %s\n' "$ARCHIVE_NAME"
else
    gh release upload "$TAG" "$ARCHIVE" --repo "$GH_REPO"
fi

printf '\nGitHub publikacio kesz.\n'
printf 'Release: %s\n' "$TAG"
printf 'Asset  : %s\n' "$ARCHIVE_NAME"
printf 'SHA-256: %s\n' "$EXPECTED_SHA256"

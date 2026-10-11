#!/bin/sh
# Publish an already issued WOL Toolkit package as a GitHub Release.
#
# Usage:
#   scripts/publish-package.sh
#   scripts/publish-package.sh dist/wol-toolkit-<version>-r<release>.release
#
# Without an argument, valid manifest + package pairs from dist/ are listed
# and the user selects which issued package to publish.

set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
DIST="$BASE/dist"
MANIFEST_PARSER="$BASE/scripts/lib/release-manifest.awk"
GH_REPO="pagyo/wol-toolkit"

die()
{
    printf 'HIBA: %s\n' "$*" >&2
    exit 1
}

type awk >/dev/null 2>&1 || die "awk szukseges."
type git >/dev/null 2>&1 || die "git szukseges."
type gh >/dev/null 2>&1 || die "GitHub CLI (gh) szukseges."
[ -f "$MANIFEST_PARSER" ] || die "a release manifest parser nem talalhato."

file_sha256()
{
    if type sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{ print $1 }'
        return
    fi
    if type openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$1" | awk '{ print $NF }'
        return
    fi
    die "sha256sum vagy openssl szukseges."
}

manifest_value()
{
    awk -v mode=get -v key="$2" -f "$MANIFEST_PARSER" "$1"
}

manifest_has_valid_package()
{
    candidate_manifest=$1
    awk -v mode=validate -f "$MANIFEST_PARSER" "$candidate_manifest" >/dev/null 2>&1 || return 1
    candidate_archive=$(manifest_value "$candidate_manifest" ARCHIVE) || return 1
    candidate_sha=$(manifest_value "$candidate_manifest" SHA256) || return 1
    candidate_dir=$(CDPATH= cd -- "$(dirname -- "$candidate_manifest")" && pwd) || return 1
    candidate_path="$candidate_dir/$candidate_archive"
    [ -f "$candidate_path" ] || return 1
    [ "$(file_sha256 "$candidate_path")" = "$candidate_sha" ]
}

select_manifest()
{
    [ -d "$DIST" ] || die "a dist konyvtar nem talalhato: $DIST"
    choices=$(mktemp "${TMPDIR:-/tmp}/wol-publish-choices.XXXXXX") || die "nem hozhato letre ideiglenes fajl."
    trap 'rm -f "$choices"' EXIT HUP INT TERM

    unsorted_choices="$choices.unsorted"
    : > "$unsorted_choices"

    for candidate in "$DIST"/wol-toolkit-*.release; do
        [ -f "$candidate" ] || continue
        if manifest_has_valid_package "$candidate"; then
            version=$(manifest_value "$candidate" VERSION)
            release=$(manifest_value "$candidate" RELEASE)
            sort_key=$(printf '%s\n' "$version" | awk '
                {
                    value = $0
                    is_final = (value !~ /-rc[0-9]+$/)
                    sub(/-rc/, ".", value)
                    split(value, part, /\./)
                    rc = (part[4] == "" ? 0 : part[4] + 0)
                    printf "%010d.%010d.%010d.%01d.%010d", part[1] + 0, part[2] + 0, part[3] + 0, is_final, rc
                }')
            printf '%s|%s|%s|%s\n' "$sort_key" "$version" "$release" "$candidate" >> "$unsorted_choices"
        fi
    done

    count=0
    sort -r "$unsorted_choices" |
    while IFS='|' read -r sort_key version release candidate; do
        count=$((count + 1))
        printf '%s|%s\n' "$count" "$candidate" >> "$choices"
        printf '%d) %s  r%s\n' "$count" "$version" "$release"
    done
    rm -f "$unsorted_choices"
    count=$(awk 'END { print NR + 0 }' "$choices")

    [ "$count" -gt 0 ] || die "nincs publikalhato manifest + package par a dist konyvtarban."
    printf '\nValasztas [1-%d]: ' "$count"
    if [ -n "${WOL_PUBLISH_CHOICE:-}" ]; then
        selected=$WOL_PUBLISH_CHOICE
    elif [ -r /dev/tty ]; then
        IFS= read -r selected </dev/tty
    else
        IFS= read -r selected
    fi
    case "$selected" in
        ''|*[!0-9]*) die "ervenytelen valasztas." ;;
    esac
    MANIFEST=$(awk -F '|' -v n="$selected" '$1 == n { print substr($0, index($0, "|") + 1) }' "$choices")
    [ -n "$MANIFEST" ] || die "ervenytelen valasztas."
    rm -f "$choices"
    trap - EXIT HUP INT TERM
}

case "$#" in
    0)
        printf 'Melyik csomagot szeretned publikalni?\n\n'
        select_manifest
        ;;
    1)
        MANIFEST=$1
        ;;
    *)
        die "hasznalat: scripts/publish-package.sh [FILE.release]"
        ;;
esac

[ -f "$MANIFEST" ] || die "a manifest nem talalhato: $MANIFEST"
awk -v mode=validate -f "$MANIFEST_PARSER" "$MANIFEST" ||
    die "ervenytelen release manifest."

VERSION=$(manifest_value "$MANIFEST" VERSION)
RELEASE=$(manifest_value "$MANIFEST" RELEASE)
TAG=$(manifest_value "$MANIFEST" TAG)
COMMIT=$(manifest_value "$MANIFEST" COMMIT)
TYPE=$(manifest_value "$MANIFEST" TYPE)
ARCHIVE_NAME=$(manifest_value "$MANIFEST" ARCHIVE)
EXPECTED_SHA256=$(manifest_value "$MANIFEST" SHA256)

MANIFEST_DIR=$(CDPATH= cd -- "$(dirname -- "$MANIFEST")" && pwd)
ARCHIVE="$MANIFEST_DIR/$ARCHIVE_NAME"
MANIFEST_NAME=$(basename "$MANIFEST")
[ -f "$ARCHIVE" ] || die "az archivum nem talalhato: $ARCHIVE"

ACTUAL_SHA256=$(file_sha256 "$ARCHIVE")
[ "$ACTUAL_SHA256" = "$EXPECTED_SHA256" ] ||
    die "az archivum SHA-256 erteke nem egyezik a manifesttel."
MANIFEST_SHA256=$(file_sha256 "$MANIFEST")

LOCAL_COMMIT=$(git -C "$BASE" rev-parse "$TAG^{}" 2>/dev/null) ||
    die "a helyi release tag nem talalhato: $TAG"
[ "$LOCAL_COMMIT" = "$COMMIT" ] ||
    die "a helyi release tag nem a manifest COMMIT ertekere mutat."

if ! PUSH_URLS=$(git -C "$BASE" remote get-url --push --all origin 2>/dev/null); then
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
        printf 'Elvart COMMIT: %s\nKapott COMMIT: %s\nRemote: %s\n' "$COMMIT" "${remote_commit:-<hianyzik>}" "$remote_url" >&2
        die "a release tag nincs minden push repositoryban a manifest szerinti commiton."
    }
done <<EOF
$PUSH_URLS
EOF

gh auth status >/dev/null 2>&1 ||
    die "a GitHub CLI nincs hitelesitve; futtasd: gh auth login"

if gh release view "$TAG" --repo "$GH_REPO" >/dev/null 2>&1; then
    printf 'GitHub Release mar letezik: %s\n' "$TAG"
    printf 'https://github.com/%s/releases/tag/%s\n' "$GH_REPO" "$TAG"
else
    title="WOL Toolkit $VERSION"
    if [ "$TYPE" = "rc" ]; then
        gh release create "$TAG" --repo "$GH_REPO" --verify-tag --prerelease \
            --title "$title" --notes "WOL Toolkit $VERSION r$RELEASE"
    else
        gh release create "$TAG" --repo "$GH_REPO" --verify-tag \
            --title "$title" --notes "WOL Toolkit $VERSION r$RELEASE"
    fi
fi

asset_digest()
{
    asset_name=$1
    gh api "repos/$GH_REPO/releases/tags/$TAG" \
        --jq ".assets[] | select(.name == \"$asset_name\") | .digest"
}

ensure_asset()
{
    asset_path=$1
    asset_name=$2
    expected_digest="sha256:$3"
    existing_digest=$(asset_digest "$asset_name")

    if [ -n "$existing_digest" ]; then
        [ "$existing_digest" = "$expected_digest" ] ||
            die "a GitHub asset digestje nem egyezik: $asset_name"
        printf 'Release asset mar letezik es ellenorzott: %s\n' "$asset_name"
    else
        gh release upload "$TAG" "$asset_path" --repo "$GH_REPO"
        uploaded_digest=$(asset_digest "$asset_name")
        [ "$uploaded_digest" = "$expected_digest" ] ||
            die "a feltoltott GitHub asset digestje nem egyezik: $asset_name"
    fi
}

ensure_asset "$ARCHIVE" "$ARCHIVE_NAME" "$EXPECTED_SHA256"
ensure_asset "$MANIFEST" "$MANIFEST_NAME" "$MANIFEST_SHA256"

cleanup_superseded_releases()
{
    current_major=$(printf '%s\n' "$VERSION" | awk -F '[.-]' '{ print $1 + 0 }')
    current_minor=$(printf '%s\n' "$VERSION" | awk -F '[.-]' '{ print $2 + 0 }')
    current_patch=$(printf '%s\n' "$VERSION" | awk -F '[.-]' '{ print $3 + 0 }')

    if [ "$TYPE" = "rc" ]; then
        current_rc=$(printf '%s\n' "$VERSION" | sed -n 's/^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*-rc\([1-9][0-9]*\)$/\1/p')
        [ -n "$current_rc" ] || die "ervenytelen RC verzio: $VERSION"
    fi

    gh api --paginate "repos/$GH_REPO/releases?per_page=100" --jq '.[].tag_name' |
    while IFS= read -r old_tag; do
        [ -n "$old_tag" ] || continue
        [ "$old_tag" != "$TAG" ] || continue

        old_fields=$(printf '%s\n' "$old_tag" | awk '
            /^v[0-9]+\.[0-9]+\.[0-9]+-rc[1-9][0-9]*$/ {
                value = $0
                sub(/^v/, "", value)
                split(value, part, /[.-]/)
                sub(/^rc/, "", part[4])
                printf "%d %d %d %d\n", part[1], part[2], part[3], part[4]
                next
            }
            /^v[0-9]+\.[0-9]+\.[0-9]+$/ {
                value = $0
                sub(/^v/, "", value)
                split(value, part, /\./)
                printf "%d %d %d\n", part[1], part[2], part[3]
            }')
        [ -n "$old_fields" ] || continue

        set -- $old_fields
        old_major=$1
        old_minor=$2
        old_patch=$3
        old_rc=${4:-}

        [ "$old_major" -eq "$current_major" ] || continue
        [ "$old_minor" -eq "$current_minor" ] || continue

        if [ "$TYPE" = "rc" ]; then
            [ "$old_patch" -eq "$current_patch" ] || continue
            [ -n "$old_rc" ] || continue
            [ "$old_rc" -lt "$current_rc" ] || continue
            printf 'Korabbi RC GitHub Release torlese: %s\n' "$old_tag"
            gh release delete "$old_tag" --repo "$GH_REPO" --yes
            continue
        fi

        if [ -n "$old_rc" ]; then
            [ "$old_patch" -le "$current_patch" ] || continue
            printf 'Felulirt RC GitHub Release torlese: %s\n' "$old_tag"
            gh release delete "$old_tag" --repo "$GH_REPO" --yes
        else
            [ "$old_patch" -lt "$current_patch" ] || continue
            printf 'Korabbi final GitHub Release torlese: %s\n' "$old_tag"
            gh release delete "$old_tag" --repo "$GH_REPO" --yes
        fi
    done
}

# Preserve historical releases and assets for auditability and reproducibility.
# No automatic deletion of older RCs or final releases.

printf '\nGitHub publikacio kesz.\n'
printf 'Release : %s\n' "$TAG"
printf 'Package : %s\n' "$ARCHIVE_NAME"
printf 'Manifest: %s\n' "$MANIFEST_NAME"
printf 'SHA-256 : %s\n' "$EXPECTED_SHA256"

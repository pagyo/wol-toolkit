#!/bin/sh
# Build a distributable WOL Toolkit package.
# Interactive use: scripts/build-package.sh
# Test/automation use: scripts/build-package.sh --rc | --final

set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MODE="${1:-}"

##
# Reads and validates the manually maintained MAJOR.MINOR.PATCH version.
#
# Globals:
#   BASE       Repository root containing VERSION.
#   VERSION    Set to the validated version on success.
#
# Returns:
#   0 on success; exits with status 1 for missing or invalid VERSION.
#
read_version()
{
    IFS= read -r build_version < "$BASE/VERSION" || build_version=""
    [ -n "$build_version" ] || {
        echo "HIBA: üres VERSION." >&2
        exit 1
    }

    printf '%s\n' "$build_version" | awk -F. '
        NF != 3 { exit 1 }
        $1 !~ /^[0-9]+$/ || $2 !~ /^[0-9]+$/ || $3 !~ /^[0-9]+$/ { exit 1 }
    ' || {
        echo "HIBA: a VERSION formatuma MAJOR.MINOR.PATCH kell legyen: $build_version" >&2
        exit 1
    }

    VERSION="$build_version"
}

##
# Ensures that release identity can be derived from local Git history.
#
# Globals:
#   BASE  Repository root.
#
# Returns:
#   0 when Git is available and BASE is a work tree; otherwise exits with 1.
#
ensure_git_repository()
{
    command -v git >/dev/null 2>&1 || {
        echo "HIBA: a kiadás elkészítéséhez git szükséges." >&2
        exit 1
    }

    git -C "$BASE" rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
        echo "HIBA: a csomagot Git repositoryból kell készíteni." >&2
        exit 1
    }
}

##
# Refuses a release build when tracked files have uncommitted changes.
#
# Untracked files are intentionally allowed (for example an existing dist/
# directory); only content that could make the release source ambiguous blocks
# the build.
#
# Globals:
#   BASE  Repository root.
#
# Returns:
#   0 for a clean tracked work tree; exits with 1 otherwise.
#
ensure_clean_tracked_worktree()
{
    untracked_package=$(git -C "$BASE" ls-files --others --exclude-standard -- bin lib bash_completion install.sh uninstall.sh README.md LICENSE VERSION) || exit 1
    if [ -n "$untracked_package" ]; then
        printf "HIBA: követetlen csomagforrások vannak:\n%s\n" "$untracked_package" >&2
        exit 1
    fi
    git -C "$BASE" diff --quiet -- &&
    git -C "$BASE" diff --cached --quiet -- &&
        return 0

    echo "HIBA: a release buildhez nem lehet nem commitolt tracked változás." >&2
    echo "Commitold vagy vond vissza a módosításokat, majd indítsd újra." >&2
    exit 1
}

##
# Requires every configured origin push repository to expose the exact local
# HEAD on refs/heads/main before a release build starts.
#
# This is deliberately read-only: the builder never pushes source commits.
# A mismatch means the source must be synchronized manually before retrying.
#
# Globals:
#   BASE
#
# Returns:
#   0 when every push repository main equals local HEAD; exits with 1 otherwise.
#
ensure_source_published()
{
    source_local_oid=$(git -C "$BASE" rev-parse HEAD)

    if ! source_urls=$(push_urls 2>/dev/null); then
        echo "HIBA: az origin push repositoryk nem olvashatók." >&2
        echo 'Ellenőrzés: git remote get-url --push --all origin' >&2
        exit 1
    fi
    [ -n "$source_urls" ] || {
        echo "HIBA: az origin remote-hoz nincs push URL beállítva." >&2
        echo 'Ellenőrzés: git remote get-url --push --all origin' >&2
        exit 1
    }

    source_mismatch="no"
    while IFS= read -r source_url; do
        [ -n "$source_url" ] || continue

        if ! source_output=$(git -C "$BASE" ls-remote "$source_url" "refs/heads/main"); then
            printf 'HIBA: a távoli repository main ága nem ellenőrizhető: %s\n' "$source_url" >&2
            printf 'Ellenőrzés:\n  git ls-remote "%s" "refs/heads/main"\n' "$source_url" >&2
            printf 'A build biztonsági okból megszakadt.\n' >&2
            exit 1
        fi

        source_remote_oid=$(printf '%s\n' "$source_output" | awk 'NR == 1 { print $1 }')
        if [ "$source_remote_oid" != "$source_local_oid" ]; then
            [ "$source_mismatch" = "yes" ] || {
                printf 'HIBA: a release build forrása nincs minden repositoryban szinkronban.\n' >&2
                printf 'Helyi HEAD: %s\n' "$source_local_oid" >&2
            }
            source_mismatch="yes"
            if [ -n "$source_remote_oid" ]; then
                printf 'ELTÉR: %s\n       main = %s\n' "$source_url" "$source_remote_oid" >&2
            else
                printf 'ELTÉR: %s\n       main = <nem található>\n' "$source_url" >&2
            fi
        fi
    done <<EOF
$source_urls
EOF

    if [ "$source_mismatch" = "yes" ]; then
        printf 'A builder a main ágat nem pusholja automatikusan. Szinkronizáld kézzel a repositorykat, majd indítsd újra.\n' >&2
        exit 1
    fi
}

##
# Checks whether an exact local Git tag exists.
tag_exists()
{
    git -C "$BASE" rev-parse -q --verify "refs/tags/$1" >/dev/null 2>&1
}

push_urls()
{
    git -C "$BASE" remote get-url --push --all origin
}

remote_check_failed()
{
    failed_url="$1"
    failed_pattern="$2"
    printf 'HIBA: a távoli repository állapota nem ellenőrizhető: %s\n' "$failed_url" >&2
    printf 'Ellenőrzés:\n  git ls-remote --tags "%s" "%s"\n' "$failed_url" "$failed_pattern" >&2
    printf 'A build biztonsági okból megszakadt.\n' >&2
    exit 1
}

##
# Loads the release tags for VERSION once from every push repository and
# requires every repository to expose the same tag names and object IDs.
#
# This replaces one network round trip per historical RC with one round trip
# per repository.
load_remote_release_tags()
{
    release_pattern="refs/tags/v$VERSION*"
    release_reference=""
    release_urls=$(push_urls 2>/dev/null) || {
        echo "HIBA: az origin push repositoryk nem olvashatók." >&2
        exit 1
    }
    [ -n "$release_urls" ] || {
        echo "HIBA: az origin remote-hoz nincs push URL beállítva." >&2
        exit 1
    }

    release_index=0
    while IFS= read -r release_url; do
        [ -n "$release_url" ] || continue
        release_index=$((release_index + 1))
        release_git_dir=$(git -C "$BASE" rev-parse --git-dir)
        case "$release_git_dir" in
            /*) ;;
            *) release_git_dir="$BASE/$release_git_dir" ;;
        esac
        release_tmp="$release_git_dir/wol-release-tags-$-$release_index"
        if ! git -C "$BASE" ls-remote --tags "$release_url" "$release_pattern" > "$release_tmp"; then
            rm -f "$release_tmp"
            remote_check_failed "$release_url" "$release_pattern"
        fi
        if [ -z "$release_reference" ]; then
            release_reference="$release_tmp"
            release_reference_url="$release_url"
        elif ! cmp -s "$release_reference" "$release_tmp"; then
            release_missing_tag=""
            release_missing_url=""
            release_extra_tag=""

            while IFS="$(printf '\t')" read -r release_oid release_ref; do
                [ -n "$release_ref" ] || continue
                if ! awk -v ref="$release_ref" '$2 == ref { found = 1 } END { exit !found }' "$release_tmp"; then
                    release_missing_tag=${release_ref#refs/tags/}
                    release_missing_url="$release_url"
                    break
                fi
            done < "$release_reference"

            if [ -z "$release_missing_tag" ]; then
                while IFS="$(printf '\t')" read -r release_oid release_ref; do
                    [ -n "$release_ref" ] || continue
                    if ! awk -v ref="$release_ref" '$2 == ref { found = 1 } END { exit !found }' "$release_reference"; then
                        release_missing_tag=${release_ref#refs/tags/}
                        release_missing_url="$release_reference_url"
                        break
                    fi
                done < "$release_tmp"
            fi

            rm -f "$release_tmp" "$release_reference"
            printf 'HIBA: a release tagek nem azonosak minden push repositoryban.\n' >&2
            if [ -n "$release_missing_tag" ]; then
                printf 'A tag hianyzik innen: %s\n' "$release_missing_url" >&2
                printf 'Javitas:\n  git push "%s" "%s"\n' "$release_missing_url" "$release_missing_tag" >&2
            else
                printf 'Azonos nevu tagek eltero objektumra mutatnak.\n' >&2
                printf 'Ellenőrzés: git ls-remote --tags <repository> "%s"\n' "$release_pattern" >&2
            fi
            exit 1
        else
            rm -f "$release_tmp"
        fi
    done <<EOF
$release_urls
EOF

    REMOTE_RELEASE_TAGS="$release_reference"
}

remote_release_tag_oid()
{
    lookup_tag="$1"
    awk -v ref="refs/tags/$lookup_tag" '$2 == ref { print $1; exit }' "$REMOTE_RELEASE_TAGS"
}

next_rc_number()
{
    rc_number=1
    while :; do
        rc_tag="v$VERSION-rc$rc_number"
        rc_oid=$(remote_release_tag_oid "$rc_tag")
        if [ -n "$rc_oid" ]; then
            rc_number=$((rc_number + 1))
        else
            RC_NUMBER="$rc_number"
            LOCAL_TAG_REPLACE="no"
            if tag_exists "$rc_tag"; then
                LOCAL_TAG_REPLACE="yes"
            fi
            return 0
        fi
    done
}

##
# Only a changed release payload can receive another RC number.
# Compare tracked package paths, including additions, deletions and executable
# bits. RELEASE and RELEASE_TAG are deliberately excluded: they are generated
# release metadata, not reasons to increment the RC.
#
ensure_rc_payload_changed()
{
    [ "$MODE" = "rc" ] || return 0
    load_remote_release_tags
    latest_rc=$(awk -v prefix="refs/tags/v$VERSION-rc" '
        index($2, prefix) == 1 {
            n = substr($2, length(prefix) + 1)
            if (n ~ /^[1-9][0-9]*$/ && n + 0 > max) max = n + 0
        }
        END { if (max > 0) print max }
    ' "$REMOTE_RELEASE_TAGS")
    # A published final release closes the version: no later RC is valid.
    final_remote_oid=$(remote_release_tag_oid "v$VERSION")
    if [ -n "$final_remote_oid" ]; then
        rm -f "$REMOTE_RELEASE_TAGS"
        printf 'HIBA: a v%s vegleges kiadas mar letezik; uj RC nem keszulhet.\n' "$VERSION" >&2
        exit 1
    fi
    rm -f "$REMOTE_RELEASE_TAGS"
    [ -n "$latest_rc" ] || return 0

    previous_tag="v$VERSION-rc$latest_rc"
    git -C "$BASE" rev-parse -q --verify "refs/tags/$previous_tag^{}" >/dev/null 2>&1 || {
        printf 'HIBA: a korábbi RC tag helyben hiányzik: %s\n' "$previous_tag" >&2
        exit 1
    }
    git -C "$BASE" merge-base --is-ancestor "$previous_tag" HEAD || {
        printf 'HIBA: a korábbi RC nem őse a HEAD-nek: %s\n' "$previous_tag" >&2
        exit 1
    }
    if git -C "$BASE" diff --quiet "$previous_tag" HEAD -- \
        bin lib bash_completion install.sh uninstall.sh README.md LICENSE VERSION; then
        printf 'Nincs kiadásreleváns változás %s óta. Nem készül új RC.\n' "$previous_tag"
        exit 0
    fi
    printf 'Kiadásreleváns változás található %s óta.\n' "$previous_tag"
}

##
# Selects release-candidate or final build mode.
#
# Globals:
#   MODE  Optional --rc/--final input; replaced by rc/final after selection.
#
# Side effects:
#   Prompts on standard input when no command-line mode was supplied.
#
# Returns:
#   0 for a valid selection; exits with 1 for invalid input.
#
choose_mode()
{
    if [ -n "$MODE" ]; then
        case "$MODE" in
            --rc) MODE="rc" ;;
            --final) MODE="final" ;;
            *)
                echo "HIBA: ismeretlen paraméter: $MODE" >&2
                echo "Használat: scripts/build-package.sh [--rc|--final]" >&2
                exit 1
                ;;
        esac
        return
    fi

    printf '%s\n' 'Milyen csomagot szeretnél készíteni?'
    printf '%s\n' '  1) Release candidate (RC)'
    printf '%s\n' '  2) Végleges kiadás'
    printf 'Választás [1-2]: '
    if [ -r /dev/tty ]; then
        IFS= read -r build_choice </dev/tty
    else
        IFS= read -r build_choice
    fi

    case "$build_choice" in
        1) MODE="rc" ;;
        2) MODE="final" ;;
        *)
            echo "HIBA: érvénytelen választás." >&2
            exit 1
            ;;
    esac
}

##
# Derives RELEASE, package name and planned Git tag for the selected build.
#
# Globals:
#   VERSION, MODE; sets RELEASE, CHANNEL, PACKAGE_VERSION, PACKAGE_NAME and PLANNED_TAG.
#
# Returns:
#   0 on success; exits with 1 if the final VERSION tag already exists.
#
prepare_package_identity()
{
    RELEASE=$(date '+%Y%m%d')

    ensure_git_repository
    load_remote_release_tags
    final_oid=$(remote_release_tag_oid "v$VERSION")
    if [ -n "$final_oid" ]; then
        rm -f "$REMOTE_RELEASE_TAGS"
        echo "HIBA: a v$VERSION végleges Git tag már minden távoli repositoryban létezik; ehhez a verzióhoz nem készülhet új kiadás." >&2
        exit 1
    fi

    LOCAL_TAG_REPLACE="no"
    if [ "$MODE" = "rc" ]; then
        next_rc_number
        CHANNEL="rc$RC_NUMBER"
        PACKAGE_VERSION="$VERSION-$CHANNEL"
        PACKAGE_NAME="wol-toolkit-$PACKAGE_VERSION-r$RELEASE"
        PLANNED_TAG="v$PACKAGE_VERSION"
    else
        CHANNEL="final"
        PACKAGE_VERSION="$VERSION"
        PACKAGE_NAME="wol-toolkit-$PACKAGE_VERSION-r$RELEASE"
        PLANNED_TAG="v$PACKAGE_VERSION"
        if tag_exists "$PLANNED_TAG"; then
            LOCAL_TAG_REPLACE="yes"
        fi
    fi
    rm -f "$REMOTE_RELEASE_TAGS"
    return 0
}

##
# Displays the complete build identity and asks for confirmation in interactive mode.
#
# Parameters:
#   $1  Non-empty for automation mode, which skips the confirmation prompt.
#
# Globals:
#   VERSION, PACKAGE_VERSION, CHANNEL, RELEASE, PACKAGE_NAME, PLANNED_TAG.
#
# Returns:
#   0 when confirmed/automated; exits successfully when the user cancels.
#
confirm_build()
{
    printf '\nVERSION : %s\n' "$PACKAGE_VERSION"
    printf 'Típus   : %s\n' "$CHANNEL"
    printf 'RELEASE : %s\n' "$RELEASE"
    printf 'Csomag  : %s.tar.gz\n' "$PACKAGE_NAME"
    printf 'Git tag : %s (sikeres build után automatikusan publikálódik)\n' "$PLANNED_TAG"
    if [ "$LOCAL_TAG_REPLACE" = "yes" ]; then
        printf 'Állapot : még nem publikált helyi tag; ugyanazzal a névvel újraépül\n'
    fi

    [ -n "${1:-}" ] && return

    printf '\nElkészítsem a csomagot? [i/N]: '
    if [ -r /dev/tty ]; then
        IFS= read -r build_confirm </dev/tty
    else
        IFS= read -r build_confirm
    fi
    case "$build_confirm" in
        i|I|igen|IGEN|Igen) ;;
        *)
            echo "Megszakítva."
            exit 0
            ;;
    esac
}

ensure_git_repository
ensure_clean_tracked_worktree
ensure_source_published
read_version
choose_mode
ensure_rc_payload_changed
prepare_package_identity
confirm_build "${1:-}"

DIST_DIR="$BASE/dist"
STAGE_ROOT="$DIST_DIR/.stage-$$"
STAGE_DIR="$STAGE_ROOT/$PACKAGE_NAME"
ARCHIVE="$DIST_DIR/$PACKAGE_NAME.tar.gz"
MANIFEST="$DIST_DIR/$PACKAGE_NAME.release"

##
# Removes the process-specific staging directory on normal exit or interruption.
#
# Globals:
#   STAGE_ROOT  Temporary package staging root.
#
# Returns:
#   Exit status of rm; trap callers do not depend on it.
#
cleanup()
{
    rm -rf "$STAGE_ROOT"
}
trap cleanup EXIT HUP INT TERM

git_dir=$(git -C "$BASE" rev-parse --git-dir)
case "$git_dir" in
    /*) ;;
    *) git_dir="$BASE/$git_dir" ;;
esac
last_full_test_file="$git_dir/wol-last-full-test"
current_head=$(git -C "$BASE" rev-parse HEAD)
last_full_test=""
if [ -r "$last_full_test_file" ]; then
    IFS= read -r last_full_test < "$last_full_test_file" || last_full_test=""
fi

if [ "$last_full_test" = "$current_head" ]; then
    printf '\nTeljes teszt kihagyva: ezt a commitot már sikeresen teszteltük (%s).\n' "$current_head"
else
    printf '\nTesztkészlet futtatása...\n'
    WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/tests/run-tests.sh"

    # The regression suite must restore every tracked fixture it changes.
    ensure_clean_tracked_worktree
fi

printf '%s\n' "$RELEASE" > "$BASE/RELEASE"

rm -rf "$STAGE_ROOT"
mkdir -p "$STAGE_DIR"

# Git archive excludes untracked and ignored files and automatically includes
# newly committed files in the release directories.
git -C "$BASE" archive HEAD -- bin lib bash_completion install.sh uninstall.sh README.md LICENSE |
    tar -xf - -C "$STAGE_DIR"
printf '%s\n' "$PACKAGE_VERSION" > "$STAGE_DIR/VERSION"
cp "$BASE/RELEASE" "$STAGE_DIR/RELEASE"
chmod 644 "$STAGE_DIR/VERSION" "$STAGE_DIR/RELEASE"

mkdir -p "$DIST_DIR"
rm -f "$ARCHIVE"
(
    cd "$STAGE_ROOT"
    tar -czf "$ARCHIVE" "$PACKAGE_NAME"
)

##
# Records the release date when needed and tags the exact local release tree.
#
# Globals:
#   BASE, RELEASE, PLANNED_TAG.
#
# Side effects:
#   May create one Git commit containing only RELEASE, then creates PLANNED_TAG.
#   Does not push main or the tag itself; tag publication is handled immediately
#   afterwards by publish_release_tag().
#
# Returns:
#   0 on success; Git failures abort the builder through set -e.
#
record_local_release()
{
    RELEASE_COMMITTED="no"

    # Each actual release gets its own meaningful metadata commit even when
    # two RCs are built on the same date.
    printf '%s\n' "$PLANNED_TAG" > "$BASE/RELEASE_TAG"
    git -C "$BASE" add -- RELEASE RELEASE_TAG
    git -C "$BASE" commit -m "release: $PLANNED_TAG"
    RELEASE_COMMITTED="yes"

    if [ "$LOCAL_TAG_REPLACE" = "yes" ]; then
        git -C "$BASE" tag -d "$PLANNED_TAG" >/dev/null
    fi
    git -C "$BASE" tag "$PLANNED_TAG"
}

record_local_release

publish_release_tag()
{
    publish_urls=$(push_urls)
    # The release metadata commit must be reachable from every main before
    # its tag is advertised. A partial push is a hard error to repair manually.
    while IFS= read -r publish_url; do
        [ -n "$publish_url" ] || continue
        git -C "$BASE" push "$publish_url" HEAD:refs/heads/main
    done <<EOF
$publish_urls
EOF
    while IFS= read -r publish_url; do
        [ -n "$publish_url" ] || continue
        git -C "$BASE" push "$publish_url" "$PLANNED_TAG"
    done <<EOF
$publish_urls
EOF
}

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

    echo "HIBA: a release manifesthez sha256sum vagy openssl szükséges." >&2
    exit 1
}

write_release_manifest()
{
    manifest_sha256=$(archive_sha256)
    manifest_commit=$(git -C "$BASE" rev-parse "$PLANNED_TAG^{}")
    manifest_type="$MODE"
    manifest_tmp="$MANIFEST.tmp-$"

    {
        printf 'VERSION=%s\n' "$PACKAGE_VERSION"
        printf 'RELEASE=%s\n' "$RELEASE"
        printf 'TAG=%s\n' "$PLANNED_TAG"
        printf 'COMMIT=%s\n' "$manifest_commit"
        printf 'TYPE=%s\n' "$manifest_type"
        printf 'ARCHIVE=%s.tar.gz\n' "$PACKAGE_NAME"
        printf 'SHA256=%s\n' "$manifest_sha256"
    } > "$manifest_tmp"

    if awk -v mode=validate -f "$BASE/scripts/lib/release-manifest.awk" "$manifest_tmp"; then
        mv "$manifest_tmp" "$MANIFEST"
    else
        rm -f "$manifest_tmp"
        echo "HIBA: az elkészült release manifest érvénytelen." >&2
        exit 1
    fi
}

# Complete and validate the durable build hand-off before the irreversible
# remote tag publication. The later publisher must independently verify that
# this exact tag/commit reached every configured push repository.
write_release_manifest

publish_release_tag

printf '\nCsomag elkészült:\n%s\n' "$ARCHIVE"
printf 'Release manifest:\n%s\n\n' "$MANIFEST"
if [ "$RELEASE_COMMITTED" = "yes" ]; then
    printf 'A RELEASE módosult, és commitba került.\n'
else
    printf 'A RELEASE nem változott, ezért új RELEASE commit nem készült.\n'
fi
if [ "$LOCAL_TAG_REPLACE" = "yes" ]; then
    printf 'A még nem publikált helyi tag újraépült: %s\n\n' "$PLANNED_TAG"
else
    printf 'Git tag készült: %s\n\n' "$PLANNED_TAG"
fi
printf 'A main ág szinkronizálva lett a release-committal.\n'
printf 'A release tag automatikusan publikálódott minden beállított push repositoryba: %s\n\n' "$PLANNED_TAG"
printf 'A csomag tartalma ezzel a paranccsal ellenőrizhető:\n'
printf 'tar -tzf "%s"\n' "$ARCHIVE"

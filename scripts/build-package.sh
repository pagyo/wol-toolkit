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
    git -C "$BASE" diff --quiet -- &&
    git -C "$BASE" diff --cached --quiet -- &&
        return 0

    echo "HIBA: a release buildhez nem lehet nem commitolt tracked változás." >&2
    echo "Commitold vagy vond vissza a módosításokat, majd indítsd újra." >&2
    exit 1
}

##
# Checks whether an exact local Git tag exists.
#
# Parameters:
#   $1  Tag name without refs/tags/ prefix.
#
# Returns:
#   0 if the tag exists; non-zero otherwise.
#
tag_exists()
{
    git -C "$BASE" rev-parse -q --verify "refs/tags/$1" >/dev/null 2>&1
}

##
# Finds the next RC number from official v<VERSION>-rcN Git tags.
#
# Globals:
#   VERSION     Version whose RC sequence is inspected.
#   RC_NUMBER   Set to max(existing RC numbers) + 1; rc1 when none exist.
#
# Returns:
#   0.
#
next_rc_number()
{
    rc_max=0

    for rc_tag in $(git -C "$BASE" tag --list "v$VERSION-rc*"); do
        rc_number=${rc_tag#v$VERSION-rc}
        case "$rc_number" in
            ''|*[!0-9]*) continue ;;
        esac
        if [ "$rc_number" -gt "$rc_max" ]; then
            rc_max="$rc_number"
        fi
    done

    RC_NUMBER=$((rc_max + 1))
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
    IFS= read -r build_choice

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
#   VERSION, MODE; sets RELEASE, CHANNEL, PACKAGE_NAME and PLANNED_TAG.
#
# Returns:
#   0 on success; exits with 1 if the final VERSION tag already exists.
#
prepare_package_identity()
{
    RELEASE=$(date '+%Y%m%d')

    ensure_git_repository
    if tag_exists "v$VERSION"; then
        echo "HIBA: a v$VERSION végleges Git tag már létezik; ehhez a verzióhoz nem készülhet új kiadás." >&2
        exit 1
    fi

    if [ "$MODE" = "rc" ]; then
        next_rc_number
        CHANNEL="rc$RC_NUMBER"
        PACKAGE_NAME="wol-toolkit-$VERSION-$CHANNEL-r$RELEASE"
        PLANNED_TAG="v$VERSION-$CHANNEL"
    else
        CHANNEL="final"
        PACKAGE_NAME="wol-toolkit-$VERSION-r$RELEASE"
        PLANNED_TAG="v$VERSION"
    fi
}

##
# Displays the complete build identity and asks for confirmation in interactive mode.
#
# Parameters:
#   $1  Non-empty for automation mode, which skips the confirmation prompt.
#
# Globals:
#   VERSION, CHANNEL, RELEASE, PACKAGE_NAME, PLANNED_TAG.
#
# Returns:
#   0 when confirmed/automated; exits successfully when the user cancels.
#
confirm_build()
{
    printf '\nVERSION : %s\n' "$VERSION"
    printf 'Típus   : %s\n' "$CHANNEL"
    printf 'RELEASE : %s\n' "$RELEASE"
    printf 'Csomag  : %s.tar.gz\n' "$PACKAGE_NAME"
    printf 'Git tag : %s (helyben automatikusan létrejön)\n' "$PLANNED_TAG"

    [ -n "${1:-}" ] && return

    printf '\nElkészítsem a csomagot? [i/N]: '
    IFS= read -r build_confirm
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
read_version
choose_mode
prepare_package_identity
confirm_build "${1:-}"

DIST_DIR="$BASE/dist"
STAGE_ROOT="$DIST_DIR/.stage-$$"
STAGE_DIR="$STAGE_ROOT/$PACKAGE_NAME"
ARCHIVE="$DIST_DIR/$PACKAGE_NAME.tar.gz"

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

printf '\nTesztkészlet futtatása...\n'
WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/tests/run-tests.sh"

# The regression suite must restore every tracked fixture it changes.
ensure_clean_tracked_worktree

printf '%s\n' "$RELEASE" > "$BASE/RELEASE"

rm -rf "$STAGE_ROOT"
mkdir -p "$STAGE_DIR/bin" "$STAGE_DIR/lib" "$STAGE_DIR/bash_completion"

cp "$BASE/bin/wol.sh" "$STAGE_DIR/bin/wol.sh"
cp "$BASE/lib/wol.awk" "$STAGE_DIR/lib/wol.awk"
cp "$BASE/lib/network.awk" "$STAGE_DIR/lib/network.awk"
cp "$BASE/lib/install-common.sh" "$STAGE_DIR/lib/install-common.sh"
cp "$BASE/bash_completion/wol" "$STAGE_DIR/bash_completion/wol"
cp "$BASE/install.sh" "$STAGE_DIR/install.sh"
cp "$BASE/uninstall.sh" "$STAGE_DIR/uninstall.sh"
cp "$BASE/VERSION" "$STAGE_DIR/VERSION"
cp "$BASE/RELEASE" "$STAGE_DIR/RELEASE"
cp "$BASE/README.md" "$STAGE_DIR/README.md"

chmod 755 "$STAGE_DIR/bin/wol.sh" "$STAGE_DIR/lib/wol.awk" \
    "$STAGE_DIR/lib/network.awk" "$STAGE_DIR/install.sh" "$STAGE_DIR/uninstall.sh"
chmod 644 "$STAGE_DIR/lib/install-common.sh" "$STAGE_DIR/bash_completion/wol" \
    "$STAGE_DIR/VERSION" "$STAGE_DIR/RELEASE" "$STAGE_DIR/README.md"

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
#   Never pushes commits or tags.
#
# Returns:
#   0 on success; Git failures abort the builder through set -e.
#
record_local_release()
{
    RELEASE_COMMITTED="no"

    if ! git -C "$BASE" diff --quiet -- RELEASE; then
        git -C "$BASE" add -- RELEASE
        git -C "$BASE" commit -m "release: $PLANNED_TAG"
        RELEASE_COMMITTED="yes"
    fi

    git -C "$BASE" tag "$PLANNED_TAG"
}

record_local_release

printf '\nCsomag elkészült:\n%s\n\n' "$ARCHIVE"
if [ "$RELEASE_COMMITTED" = "yes" ]; then
    printf 'A RELEASE módosult, és commitba került.\n'
else
    printf 'A RELEASE nem változott, ezért új RELEASE commit nem készült.\n'
fi
printf 'Git tag készült: %s\n\n' "$PLANNED_TAG"
printf 'Git push nem történt.\n'
printf 'A push-t szándékosan kézzel kell kiadni, hogy hiba esetén a release még ne kerüljön fel a távoli repositorykba.\n\n'
printf 'A csomag tartalma ezzel a paranccsal ellenőrizhető:\n'
printf 'tar -tzf "%s"\n' "$ARCHIVE"

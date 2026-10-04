#!/bin/sh
# Build a distributable WOL Toolkit package.
# Interactive use: scripts/build-package.sh
# Test/automation use: scripts/build-package.sh --rc | --final

set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MODE="${1:-}"

read_version()
{
    IFS= read -r build_version < "$BASE/VERSION" || build_version=""
    [ -n "$build_version" ] || {
        echo "HIBA: ures VERSION." >&2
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

ensure_git_repository()
{
    command -v git >/dev/null 2>&1 || {
        echo "HIBA: az RC sorszam meghatarozasahoz git szukseges." >&2
        exit 1
    }

    git -C "$BASE" rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
        echo "HIBA: a csomagot Git repositorybol kell kesziteni." >&2
        exit 1
    }
}

tag_exists()
{
    git -C "$BASE" rev-parse -q --verify "refs/tags/$1" >/dev/null 2>&1
}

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

choose_mode()
{
    if [ -n "$MODE" ]; then
        case "$MODE" in
            --rc) MODE="rc" ;;
            --final) MODE="final" ;;
            *)
                echo "HIBA: ismeretlen parameter: $MODE" >&2
                echo "Hasznalat: scripts/build-package.sh [--rc|--final]" >&2
                exit 1
                ;;
        esac
        return
    fi

    printf '%s\n' 'Milyen csomagot szeretnel kesziteni?'
    printf '%s\n' '  1) Release candidate (RC)'
    printf '%s\n' '  2) Vegleges kiadas'
    printf 'Valasztas [1-2]: '
    IFS= read -r build_choice

    case "$build_choice" in
        1) MODE="rc" ;;
        2) MODE="final" ;;
        *)
            echo "HIBA: ervenytelen valasztas." >&2
            exit 1
            ;;
    esac
}

prepare_package_identity()
{
    RELEASE=$(date '+%Y%m%d')

    ensure_git_repository
    if tag_exists "v$VERSION"; then
        echo "HIBA: a v$VERSION vegleges Git tag mar letezik; ehhez a verziohoz nem keszulhet uj kiadas." >&2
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

confirm_build()
{
    printf '\nVERSION : %s\n' "$VERSION"
    printf 'Tipus   : %s\n' "$CHANNEL"
    printf 'RELEASE : %s\n' "$RELEASE"
    printf 'Csomag  : %s.tar.gz\n' "$PACKAGE_NAME"
    printf 'Git tag : %s (nem keszul el automatikusan)\n' "$PLANNED_TAG"

    [ -n "${1:-}" ] && return

    printf '\nElkeszitsem a csomagot? [i/N]: '
    IFS= read -r build_confirm
    case "$build_confirm" in
        i|I|igen|IGEN|Igen) ;;
        *)
            echo "Megszakitva."
            exit 0
            ;;
    esac
}

read_version
choose_mode
prepare_package_identity
confirm_build "${1:-}"

DIST_DIR="$BASE/dist"
STAGE_ROOT="$DIST_DIR/.stage-$$"
STAGE_DIR="$STAGE_ROOT/$PACKAGE_NAME"
ARCHIVE="$DIST_DIR/$PACKAGE_NAME.tar.gz"

cleanup()
{
    rm -rf "$STAGE_ROOT"
}
trap cleanup EXIT HUP INT TERM

printf '\nTesztkeszlet futtatasa...\n'
WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/tests/run-tests.sh"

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

printf '\nCsomag elkeszult:\n%s\n' "$ARCHIVE"
printf 'Tervezett Git tag: %s\n' "$PLANNED_TAG"
printf 'A Git tag es a GitHub Release kulon kiadasi lepes.\n'
printf 'Tartalom ellenorzese: tar -tzf "%s"\n' "$ARCHIVE"

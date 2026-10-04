#!/bin/sh
# Build a distributable WOL Toolkit package.
# Usage: scripts/build-package.sh [rcN|final]

set -eu

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
CHANNEL="${1:-rc1}"

case "$CHANNEL" in
    final|rc[1-9]|rc[1-9][0-9]*) ;;
    *)
        echo "HIBA: ervenytelen kiadasi csatorna: $CHANNEL (hasznalat: rcN vagy final)" >&2
        exit 1
        ;;
esac

VERSION=$(IFS= read -r value < "$BASE/VERSION"; printf '%s' "$value")
RELEASE=$(IFS= read -r value < "$BASE/RELEASE"; printf '%s' "$value")

[ -n "$VERSION" ] || { echo "HIBA: ures VERSION." >&2; exit 1; }
[ -n "$RELEASE" ] || { echo "HIBA: ures RELEASE." >&2; exit 1; }

if [ "$CHANNEL" = "final" ]; then
    PACKAGE_NAME="wol-toolkit-$VERSION-r$RELEASE"
else
    PACKAGE_NAME="wol-toolkit-$VERSION-$CHANNEL-r$RELEASE"
fi

DIST_DIR="$BASE/dist"
STAGE_ROOT="$DIST_DIR/.stage-$$"
STAGE_DIR="$STAGE_ROOT/$PACKAGE_NAME"
ARCHIVE="$DIST_DIR/$PACKAGE_NAME.tar.gz"

cleanup()
{
    rm -rf "$STAGE_ROOT"
}
trap cleanup EXIT HUP INT TERM

printf 'WOL Toolkit package build: v%s r%s (%s)\n' "$VERSION" "$RELEASE" "$CHANNEL"
printf 'Tesztkeszlet futtatasa...\n'
WOL_SKIP_PACKAGE_TEST=1 sh "$BASE/tests/run-tests.sh"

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
printf 'Tartalom ellenorzese: tar -tzf "%s"\n' "$ARCHIVE"

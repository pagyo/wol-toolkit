#!/bin/sh
set -e

BASE=$(CDPATH= cd -- "$(dirname "$0")" 2>/dev/null && pwd)
PREFIX="${WOL_INSTALL_PREFIX:-/usr/local}"
SYSCONFDIR="${WOL_SYSCONFDIR:-/etc}"

APP_DIR="$PREFIX/share/wol-toolkit"
BIN_DIR="$APP_DIR/bin"
LIB_DIR="$APP_DIR/lib"
COMMAND_LINK="$PREFIX/bin/wol"
COMPLETION_DIR="$SYSCONFDIR/bash_completion.d"
COMPLETION_FILE="$COMPLETION_DIR/wol"

[ "$(id -u)" = 0 ] || [ -n "${WOL_INSTALL_PREFIX:-}" ] || {
    echo "HIBA: rootkent futtasd: sudo ./install.sh" >&2
    exit 1
}

. "$BASE/lib/install-common.sh"

TARGET_VERSION=$(read_metadata_file "$BASE/VERSION") || {
    echo "HIBA: a VERSION fajl nem olvashato vagy ures." >&2
    exit 1
}
TARGET_RELEASE=$(read_metadata_file "$BASE/RELEASE") || {
    echo "HIBA: a RELEASE fajl nem olvashato vagy ures." >&2
    exit 1
}
is_valid_version "$TARGET_VERSION" || {
    echo "HIBA: ervenytelen VERSION: $TARGET_VERSION" >&2
    exit 1
}
is_valid_release "$TARGET_RELEASE" || {
    echo "HIBA: ervenytelen RELEASE: $TARGET_RELEASE" >&2
    exit 1
}

detect_installed_wol

case "$WOL_INSTALLED_KIND" in
    current)
        printf 'Telepitett WOL Toolkit: v%s r%s\n' "$WOL_INSTALLED_VERSION" "$WOL_INSTALLED_RELEASE"
        printf 'Telepitendo WOL Toolkit: v%s r%s\n' "$TARGET_VERSION" "$TARGET_RELEASE"

        if installed_is_same_or_newer; then
            echo "Azonos vagy ujabb WOL Toolkit van telepitve. Nincs teendo."
            exit 0
        fi

        remove_detected_wol
        ;;
    legacy)
        printf 'Korabbi WOL Toolkit azonositva: v%s (legacy telepites)\n' "$WOL_INSTALLED_VERSION"
        remove_detected_wol
        ;;
    unknown)
        echo "HIBA: letezik WOL telepites vagy /usr/local/bin/wol megfeleloje, de nem azonosithato biztonsagosan WOL Toolkitkent." >&2
        echo "A telepito nem modositott semmit." >&2
        exit 1
        ;;
    none)
        ;;
esac

##
# Installs one file with a requested mode, with a cp+chmod fallback for old systems.
#
# Parameters:
#   $1  Source file.
#   $2  Destination file.
#   $3  Numeric permission mode.
# Returns:
#   Exit status of install/cp/chmod; set -e aborts the installer on failure.
#
install_file()
{
    install_file_src="$1"
    install_file_dst="$2"
    install_file_mode="$3"

    if command -v install >/dev/null 2>&1; then
        install -m "$install_file_mode" "$install_file_src" "$install_file_dst"
    else
        cp "$install_file_src" "$install_file_dst"
        chmod "$install_file_mode" "$install_file_dst"
    fi
}

mkdir -p "$PREFIX/bin" "$BIN_DIR" "$LIB_DIR"
chmod 755 "$PREFIX/bin" "$APP_DIR" "$BIN_DIR" "$LIB_DIR"
install_file "$BASE/bin/wol.sh" "$BIN_DIR/wol.sh" 755
install_file "$BASE/lib/wol.awk" "$LIB_DIR/wol.awk" 755
install_file "$BASE/lib/network.awk" "$LIB_DIR/network.awk" 755
install_file "$BASE/VERSION" "$APP_DIR/VERSION" 644
install_file "$BASE/RELEASE" "$APP_DIR/RELEASE" 644

rm -f "$COMMAND_LINK"
ln -s "../share/wol-toolkit/bin/wol.sh" "$COMMAND_LINK"

echo "Telepitve: $APP_DIR"
echo "Parancs   : $COMMAND_LINK -> ../share/wol-toolkit/bin/wol.sh"

if [ -d "$COMPLETION_DIR" ]; then
    install_file "$BASE/bash_completion/wol" "$COMPLETION_FILE" 644
    echo "Bash completion: $COMPLETION_FILE"
    echo "Aktualis Bash shellben toltsd ujra: . $COMPLETION_FILE"
else
    echo "Bash completion kihagyva: $COMPLETION_DIR nem letezik."
fi

WOL_BACKEND=""
for wol_backend_candidate in wakeonlan etherwake ether-wake wakelan; do
    if command -v "$wol_backend_candidate" >/dev/null 2>&1; then
        if [ -z "$WOL_BACKEND" ]; then
            WOL_BACKEND="$wol_backend_candidate"
        fi
    fi
done

if [ -n "$WOL_BACKEND" ]; then
    echo "Magic packet kuldo: $WOL_BACKEND"
else
    echo "FIGYELEM: nincs WOL backend. Telepits wakeonlan, etherwake, ether-wake vagy wakelan programot."
fi

echo "Kesz. Proba: wol"

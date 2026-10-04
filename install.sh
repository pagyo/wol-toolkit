#!/bin/sh
set -e

BASE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
PREFIX="${WOL_INSTALL_PREFIX:-/usr/local}"
SYSCONFDIR="${WOL_SYSCONFDIR:-/etc}"

APP_DIR="$PREFIX/share/wol-toolkit"
BIN_DIR="$APP_DIR/bin"
LIB_DIR="$APP_DIR/lib"
COMMAND_LINK="$PREFIX/bin/wol"
COMPLETION_DIR="$SYSCONFDIR/bash_completion.d"
COMPLETION_FILE="$COMPLETION_DIR/wol"

. "$BASE/lib/install-common.sh"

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

TARGET_VERSION=$(read_metadata_file "$BASE/VERSION") || { echo "HIBA: VERSION nem olvashato." >&2; exit 1; }
TARGET_RELEASE=$(read_metadata_file "$BASE/RELEASE") || { echo "HIBA: RELEASE nem olvashato." >&2; exit 1; }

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
        printf 'Korabbi WOL Toolkit azonositva: v%s (legacy)\n' "$WOL_INSTALLED_VERSION"
        remove_detected_wol
        ;;
    unknown)
        echo "HIBA: a meglevo wol telepites nem azonosithato biztonsagosan." >&2
        echo "A telepito nem modositott semmit." >&2
        exit 1
        ;;
esac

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

if command -v wakeonlan >/dev/null 2>&1 ||    command -v wakelan >/dev/null 2>&1 ||    command -v etherwake >/dev/null 2>&1; then
    echo "WOL backend: rendben."
else
    echo "FIGYELEM: telepits wakeonlan, wakelan vagy etherwake programot."
fi

echo "Kesz. Proba: wol"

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

[ "$(id -u)" = 0 ] || [ -n "${WOL_INSTALL_PREFIX:-}" ] || {
    echo "HIBA: rootkent futtasd: sudo ./install.sh" >&2
    exit 1
}

install_file()
{
    src="$1"
    dst="$2"
    mode="$3"

    if command -v install >/dev/null 2>&1; then
        install -m "$mode" "$src" "$dst"
    else
        cp "$src" "$dst"
        chmod "$mode" "$dst"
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

if command -v wakeonlan >/dev/null 2>&1 || \
   command -v wakelan >/dev/null 2>&1 || \
   command -v etherwake >/dev/null 2>&1; then
    echo "WOL backend: rendben."
else
    echo "FIGYELEM: telepits wakeonlan, wakelan vagy etherwake programot."
fi

echo "Kesz. Proba: wol"

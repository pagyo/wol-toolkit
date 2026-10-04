#!/bin/sh
set -e

PREFIX="${WOL_INSTALL_PREFIX:-/usr/local}"
SYSCONFDIR="${WOL_SYSCONFDIR:-/etc}"

APP_DIR="$PREFIX/share/wol-toolkit"
COMMAND_LINK="$PREFIX/bin/wol"
COMPLETION_FILE="$SYSCONFDIR/bash_completion.d/wol"

[ "$(id -u)" = 0 ] || [ -n "${WOL_INSTALL_PREFIX:-}" ] || {
    echo "HIBA: rootkent futtasd: sudo ./uninstall.sh" >&2
    exit 1
}

rm -f "$COMMAND_LINK" "$COMPLETION_FILE"
rm -rf "$APP_DIR"

echo "A WOL Toolkit eltavolitva. Az /etc/hosts valtozatlan maradt."

#!/bin/sh
set -e

BASE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
PREFIX="${WOL_INSTALL_PREFIX:-/usr/local}"
SYSCONFDIR="${WOL_SYSCONFDIR:-/etc}"

APP_DIR="$PREFIX/share/wol-toolkit"
COMMAND_LINK="$PREFIX/bin/wol"
COMPLETION_FILE="$SYSCONFDIR/bash_completion.d/wol"

[ "$(id -u)" = 0 ] || [ -n "${WOL_INSTALL_PREFIX:-}" ] || {
    echo "HIBA: rootkent futtasd: sudo ./uninstall.sh" >&2
    exit 1
}

. "$BASE/lib/install-common.sh"

detect_installed_wol

case "$WOL_INSTALLED_KIND" in
    current)
        printf 'Telepitett WOL Toolkit azonositva: v%s r%s\n' "$WOL_INSTALLED_VERSION" "$WOL_INSTALLED_RELEASE"
        remove_detected_wol
        ;;
    legacy)
        printf 'Korabbi WOL Toolkit azonositva: v%s (legacy)\n' "$WOL_INSTALLED_VERSION"
        remove_detected_wol
        ;;
    none)
        echo "Nincs eltavolithato WOL Toolkit telepites."
        exit 0
        ;;
    unknown)
        echo "HIBA: a megtalalt wol telepites nem azonosithato biztonsagosan." >&2
        echo "Az uninstaller nem modositott semmit." >&2
        exit 1
        ;;
esac

echo "A WOL Toolkit eltavolitva. Az /etc/hosts valtozatlan maradt."

#!/bin/sh
set -e

BASE=`CDPATH= cd "$(dirname "$0")" 2>/dev/null && pwd`

[ "`id -u`" = 0 ] || {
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

mkdir -p /usr/local/bin
install_file "$BASE/bin/wol" /usr/local/bin/wol 755
echo "Telepitve: /usr/local/bin/wol"

if [ -d /etc/bash_completion.d ]; then
    install_file "$BASE/bash_completion/wol" /etc/bash_completion.d/wol 644
    echo "Bash completion: /etc/bash_completion.d/wol"
    echo "Aktualis Bash shellben toltsd ujra: . /etc/bash_completion.d/wol"
else
    echo "Bash completion kihagyva: /etc/bash_completion.d nem letezik."
fi

if command -v wakeonlan >/dev/null 2>&1 || \
   command -v wakelan >/dev/null 2>&1 || \
   command -v etherwake >/dev/null 2>&1; then
    echo "WOL backend: rendben."
else
    echo "FIGYELEM: telepits wakeonlan, wakelan vagy etherwake programot."
fi

echo "Kesz. Proba: wol"

#!/bin/sh
[ "`id -u`" = 0 ] || { echo "HIBA: rootkent futtasd." >&2; exit 1; }
rm -f /usr/local/bin/wol /etc/bash_completion.d/wol
echo "A wol es a Bash completion eltavolitva. Az /etc/hosts valtozatlan maradt."

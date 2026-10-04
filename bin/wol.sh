#!/bin/sh
# WOL Toolkit 1.3
# POSIX /bin/sh kompatibilis fo program.

HOSTS_FILE="${HOSTS_FILE:-/etc/hosts}"

SCRIPT_PATH="$0"
while [ -L "$SCRIPT_PATH" ]; do
    LINK_TARGET=$(readlink "$SCRIPT_PATH") || break
    case "$LINK_TARGET" in
        /*) SCRIPT_PATH="$LINK_TARGET" ;;
        *) SCRIPT_PATH="$(dirname -- "$SCRIPT_PATH")/$LINK_TARGET" ;;
    esac
done

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$SCRIPT_PATH")" && pwd)
AWK_LIB="${WOL_AWK_LIB:-$SCRIPT_DIR/../lib/wol.awk}"
NETWORK_AWK="${WOL_NETWORK_AWK:-$SCRIPT_DIR/../lib/network.awk}"

die()
{
    echo "HIBA: $*" >&2
    exit 1
}

have()
{
    command -v "$1" >/dev/null 2>&1
}

get_ip()
{
    host_name="$1"
    ip_address=""

    if have getent; then
        ip_address=$(getent hosts "$host_name" 2>/dev/null |
            awk -v mode=getent_ipv4 -f "$NETWORK_AWK")
    fi

    if [ -z "$ip_address" ]; then
        ip_address=$(awk -v mode=host_ip -v host_name="$host_name" -f "$AWK_LIB" "$HOSTS_FILE")
    fi

    echo "$ip_address"
}

# Az adott host megjegyzeseben megkeresi az elso Ethernet MAC-et.
get_saved_mac()
{
    host_name="$1"
    awk -v mode=saved_mac -v host_name="$host_name" -f "$AWK_LIB" "$HOSTS_FILE"
}

get_current_mac()
{
    ip_address="$1"
    mac_address=""

    if have ip; then
        mac_address=$(ip neigh show "$ip_address" 2>/dev/null |
            awk -v mode=neighbor_mac -f "$NETWORK_AWK")
    fi

    if [ -z "$mac_address" ] && have arp; then
        mac_address=$(arp -n "$ip_address" 2>/dev/null |
            awk -v mode=arp_mac -f "$NETWORK_AWK")
    fi

    echo "$mac_address"
}

normalize_mac()
{
    echo "$1" | tr 'A-F' 'a-f'
}

get_route_iface()
{
    ip_address="$1"

    if have ip; then
        ip route get "$ip_address" 2>/dev/null |
            awk -v mode=route_interface -f "$NETWORK_AWK"
    fi
}

get_broadcast()
{
    interface_name="$1"

    [ -n "$interface_name" ] || return 0

    if have ip; then
        ip -4 addr show dev "$interface_name" 2>/dev/null |
            awk -v mode=broadcast_address -f "$NETWORK_AWK"
    fi
}

send_wol()
{
    ip_address="$1"
    mac_address="$2"
    interface_name=$(get_route_iface "$ip_address")
    broadcast_address=$(get_broadcast "$interface_name")

    [ -n "$broadcast_address" ] || broadcast_address="255.255.255.255"

    [ "$DEBUG" = 1 ] && {
        echo "Interfesz       : ${interface_name:-ismeretlen}"
        echo "Broadcast       : $broadcast_address"
    }

    # A wakeonlan UDP broadcastot kuld. Eloszor a konkret helyi broadcast
    # cimre kuldunk ketszer, majd ha az nem 255.255.255.255, egy tovabbi
    # limited-broadcast csomagot is kuldunk. Ez nem jelent haromszoros
    # ebresztest: ugyanazt a WOL magic packetet ismeteljuk a megbizhatosagert.
    if have wakeonlan; then
        [ "$DEBUG" = 1 ] && echo "WOL kuldo       : wakeonlan"

        wakeonlan -i "$broadcast_address" -p 9 "$mac_address" || return 1
        sleep 1
        wakeonlan -i "$broadcast_address" -p 9 "$mac_address" || return 1

        if [ "$broadcast_address" != "255.255.255.255" ]; then
            [ "$DEBUG" = 1 ] && echo "Tartalek broadcast: 255.255.255.255:9"
            wakeonlan -i 255.255.255.255 -p 9 "$mac_address" || return 1
        fi
        return 0
    fi

    # Az etherwake kozvetlen Ethernet magic packetet kuld. Sok rendszeren
    # root jogosultsagot igenyel. Ha ismerjuk az interfeszt, explicit megadjuk.
    if have etherwake; then
        [ "$DEBUG" = 1 ] && echo "WOL kuldo       : etherwake"

        if [ -n "$interface_name" ]; then
            etherwake -i "$interface_name" "$mac_address" || return 1
            sleep 1
            etherwake -i "$interface_name" "$mac_address" || return 1
        else
            etherwake "$mac_address" || return 1
            sleep 1
            etherwake "$mac_address" || return 1
        fi
        return 0
    fi

    # Regi DSM rendszereken gyakori fallback.
    if have wakelan; then
        [ "$DEBUG" = 1 ] && echo "WOL kuldo       : wakelan"
        wakelan -m "$mac_address" || return 1
        sleep 1
        wakelan -m "$mac_address" || return 1
        return 0
    fi

    echo "HIBA: nincs WOL kuldo program (wakeonlan/etherwake/wakelan)." >&2
    return 1
}

list_hosts()
{
    awk -v mode=list -f "$AWK_LIB" "$HOSTS_FILE"
}

list_completion_hosts()
{
    awk -v mode=complete -f "$AWK_LIB" "$HOSTS_FILE"
}

if [ "$1" = "--complete" ] 2>/dev/null; then
    list_completion_hosts
    exit 0
fi

DEBUG=0

if [ "$1" = "--debug" ] 2>/dev/null; then
    DEBUG=1
    shift
fi

if [ $# -eq 0 ]; then
    if [ "$DEBUG" = 1 ]; then
        echo "Hasznalat: wol [--debug] gepnev" >&2
        exit 1
    fi
    list_hosts
    exit 0
fi

if [ $# -ne 1 ]; then
    echo "Hasznalat:"
    echo "  wol gepnev"
    echo "  wol --debug gepnev"
    echo "  wol"
    exit 1
fi

HOST="$1"
IP=$(get_ip "$HOST")
[ -n "$IP" ] || die "ismeretlen gepnev: $HOST"

SAVED_MAC=$(get_saved_mac "$HOST")
CURRENT_MAC=$(get_current_mac "$IP")

echo "Gep             : $HOST"
echo "IP-cim          : $IP"
echo "Neighbour MAC   : ${CURRENT_MAC:-nincs}"
echo "/etc/hosts MAC  : ${SAVED_MAC:-nincs}"

if [ -n "$CURRENT_MAC" ] && [ -n "$SAVED_MAC" ]; then
    A=$(normalize_mac "$CURRENT_MAC")
    B=$(normalize_mac "$SAVED_MAC")

    if [ "$A" != "$B" ]; then
        echo
        echo "FIGYELEM: MAC-CIM ELTERES!"
        echo "  neighbour : $CURRENT_MAC"
        echo "  /etc/hosts: $SAVED_MAC"
        echo "A WOL csomagot nem kuldom el."
        exit 2
    fi
fi

if [ -n "$CURRENT_MAC" ]; then
    MAC="$CURRENT_MAC"
elif [ -n "$SAVED_MAC" ]; then
    MAC="$SAVED_MAC"
else
    die "nem ismert Ethernet MAC-cim ehhez a gephez"
fi

echo "WOL MAC         : $MAC"
echo
echo "Magic packet kuldese..."
if send_wol "$IP" "$MAC"; then
    echo "Magic packet elkuldve."
else
    die "a magic packet kuldese sikertelen"
fi

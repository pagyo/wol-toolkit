#!/bin/sh
# WOL Toolkit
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
VERSION_FILE="${WOL_VERSION_FILE:-$SCRIPT_DIR/../VERSION}"
RELEASE_FILE="${WOL_RELEASE_FILE:-$SCRIPT_DIR/../RELEASE}"

read_runtime_metadata()
{
    read_runtime_metadata_path="$1"
    read_runtime_metadata_label="$2"
    read_runtime_metadata_value=""

    [ -r "$read_runtime_metadata_path" ] ||
        die "nem olvashato a $read_runtime_metadata_label fajl: $read_runtime_metadata_path"

    IFS= read -r read_runtime_metadata_value < "$read_runtime_metadata_path" ||
        [ -n "$read_runtime_metadata_value" ] ||
        die "nem olvashato a $read_runtime_metadata_label fajl: $read_runtime_metadata_path"

    [ -n "$read_runtime_metadata_value" ] ||
        die "ures a $read_runtime_metadata_label fajl: $read_runtime_metadata_path"

    printf '%s\n' "$read_runtime_metadata_value"
}

get_version_string()
{
    version_number=$(read_runtime_metadata "$VERSION_FILE" "VERSION")
    release_number=$(read_runtime_metadata "$RELEASE_FILE" "RELEASE")
    printf 'v%s r%s\n' "$version_number" "$release_number"
}

print_banner()
{
    printf 'WOL Toolkit %s - pagyo & ChatGPT\n' "$(get_version_string)"
}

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
    get_ip_host_name="$1"
    get_ip_address=""

    if have getent; then
        get_ip_address=$(getent hosts "$get_ip_host_name" 2>/dev/null |
            awk -v mode=getent_ipv4 -f "$NETWORK_AWK")
    fi

    if [ -z "$get_ip_address" ]; then
        get_ip_address=$(awk -v mode=host_ip -v host_name="$get_ip_host_name" -f "$AWK_LIB" "$HOSTS_FILE")
    fi

    printf '%s\n' "$get_ip_address"
}

# Az adott host megjegyzeseben megkeresi az elso Ethernet MAC-et.
get_saved_mac()
{
    saved_mac_host_name="$1"
    awk -v mode=saved_mac -v host_name="$saved_mac_host_name" -f "$AWK_LIB" "$HOSTS_FILE"
}

get_current_mac()
{
    current_mac_ip_address="$1"
    current_mac_address=""

    if have ip; then
        current_mac_address=$(ip neigh show "$current_mac_ip_address" 2>/dev/null |
            awk -v mode=neighbor_mac -f "$NETWORK_AWK")
    fi

    if [ -z "$current_mac_address" ] && have arp; then
        current_mac_address=$(arp -n "$current_mac_ip_address" 2>/dev/null |
            awk -v mode=arp_mac -f "$NETWORK_AWK")
    fi

    printf '%s\n' "$current_mac_address"
}

normalize_mac()
{
    printf '%s\n' "$1" | tr 'A-F' 'a-f'
}

get_route_iface()
{
    route_ip_address="$1"

    if have ip; then
        ip route get "$route_ip_address" 2>/dev/null |
            awk -v mode=route_interface -f "$NETWORK_AWK"
    fi
}

get_broadcast()
{
    broadcast_interface_name="$1"

    [ -n "$broadcast_interface_name" ] || return 0

    if have ip; then
        ip -4 addr show dev "$broadcast_interface_name" 2>/dev/null |
            awk -v mode=broadcast_address -f "$NETWORK_AWK"
    fi
}

send_with_wakeonlan()
{
    wakeonlan_broadcast_address="$1"
    wakeonlan_mac_address="$2"

    [ "$DEBUG" = 1 ] && echo "WOL kuldo       : wakeonlan"

    wakeonlan -i "$wakeonlan_broadcast_address" -p 9 "$wakeonlan_mac_address" || return 1
    sleep 1
    wakeonlan -i "$wakeonlan_broadcast_address" -p 9 "$wakeonlan_mac_address" || return 1

    if [ "$wakeonlan_broadcast_address" != "255.255.255.255" ]; then
        [ "$DEBUG" = 1 ] && echo "Tartalek broadcast: 255.255.255.255:9"
        wakeonlan -i 255.255.255.255 -p 9 "$wakeonlan_mac_address" || return 1
    fi
}

send_with_etherwake()
{
    etherwake_interface_name="$1"
    etherwake_mac_address="$2"

    [ "$DEBUG" = 1 ] && echo "WOL kuldo       : etherwake"

    if [ -n "$etherwake_interface_name" ]; then
        etherwake -i "$etherwake_interface_name" "$etherwake_mac_address" || return 1
        sleep 1
        etherwake -i "$etherwake_interface_name" "$etherwake_mac_address" || return 1
    else
        etherwake "$etherwake_mac_address" || return 1
        sleep 1
        etherwake "$etherwake_mac_address" || return 1
    fi
}

send_with_wakelan()
{
    wakelan_mac_address="$1"

    [ "$DEBUG" = 1 ] && echo "WOL kuldo       : wakelan"

    wakelan -m "$wakelan_mac_address" || return 1
    sleep 1
    wakelan -m "$wakelan_mac_address" || return 1
}

send_wol()
{
    send_wol_ip_address="$1"
    send_wol_mac_address="$2"
    send_wol_interface_name=$(get_route_iface "$send_wol_ip_address")
    send_wol_broadcast_address=$(get_broadcast "$send_wol_interface_name")

    [ -n "$send_wol_broadcast_address" ] || send_wol_broadcast_address="255.255.255.255"

    [ "$DEBUG" = 1 ] && {
        echo "Interfesz       : ${send_wol_interface_name:-ismeretlen}"
        echo "Broadcast       : $send_wol_broadcast_address"
    }

    if have wakeonlan; then
        send_with_wakeonlan "$send_wol_broadcast_address" "$send_wol_mac_address"
        return $?
    fi

    if have etherwake; then
        send_with_etherwake "$send_wol_interface_name" "$send_wol_mac_address"
        return $?
    fi

    if have wakelan; then
        send_with_wakelan "$send_wol_mac_address"
        return $?
    fi

    echo "HIBA: nincs WOL kuldo program (wakeonlan/etherwake/wakelan)." >&2
    return 1
}

list_hosts()
{
    completion_hosts=$(awk -v mode=complete -f "$AWK_LIB" "$HOSTS_FILE")

    if [ -z "$completion_hosts" ]; then
        echo "Nincs WOL-ra konfiguralt gep az alabbi fajlban: $HOSTS_FILE"
        return 0
    fi

    awk -v mode=list -f "$AWK_LIB" "$HOSTS_FILE"
}

list_completion_hosts()
{
    awk -v mode=complete -f "$AWK_LIB" "$HOSTS_FILE"
}

print_usage()
{
    echo "Hasznalat:"
    echo "  wol gepnev"
    echo "  wol --debug gepnev"
    echo "  wol"
}

verify_mac_addresses()
{
    verify_current_mac="$1"
    verify_saved_mac="$2"

    [ -n "$verify_current_mac" ] || return 0
    [ -n "$verify_saved_mac" ] || return 0

    verify_current_mac_normalized=$(normalize_mac "$verify_current_mac")
    verify_saved_mac_normalized=$(normalize_mac "$verify_saved_mac")

    if [ "$verify_current_mac_normalized" != "$verify_saved_mac_normalized" ]; then
        echo
        echo "FIGYELEM: MAC-CIM ELTERES!"
        echo "  neighbour : $verify_current_mac"
        echo "  /etc/hosts: $verify_saved_mac"
        echo "A WOL csomagot nem kuldom el."
        return 2
    fi
}

select_wol_mac()
{
    select_current_mac="$1"
    select_saved_mac="$2"

    if [ -n "$select_current_mac" ]; then
        printf '%s\n' "$select_current_mac"
    elif [ -n "$select_saved_mac" ]; then
        printf '%s\n' "$select_saved_mac"
    else
        return 1
    fi
}

wake_host()
{
    wake_host_name="$1"
    wake_host_ip_address=$(get_ip "$wake_host_name")
    [ -n "$wake_host_ip_address" ] || die "ismeretlen gepnev: $wake_host_name"

    wake_host_saved_mac=$(get_saved_mac "$wake_host_name")
    wake_host_current_mac=$(get_current_mac "$wake_host_ip_address")

    echo "Gep             : $wake_host_name"
    echo "IP-cim          : $wake_host_ip_address"
    echo "Neighbour MAC   : ${wake_host_current_mac:-nincs}"
    echo "/etc/hosts MAC  : ${wake_host_saved_mac:-nincs}"

    verify_mac_addresses "$wake_host_current_mac" "$wake_host_saved_mac" || return $?

    wake_host_wol_mac=$(select_wol_mac "$wake_host_current_mac" "$wake_host_saved_mac") ||
        die "nem ismert Ethernet MAC-cim ehhez a gephez"

    echo "WOL MAC         : $wake_host_wol_mac"
    echo
    echo "Magic packet kuldese..."

    if send_wol "$wake_host_ip_address" "$wake_host_wol_mac"; then
        echo "Magic packet elkuldve."
    else
        die "a magic packet kuldese sikertelen"
    fi
}

main()
{
    DEBUG=0

    if [ "$1" = "--complete" ] 2>/dev/null; then
        list_completion_hosts
        return 0
    fi

    if [ "$1" = "--version" ] 2>/dev/null; then
        [ $# -eq 1 ] || {
            print_usage
            return 1
        }
        get_version_string
        return 0
    fi

    if [ "$1" = "--debug" ] 2>/dev/null; then
        DEBUG=1
        shift
    fi

    print_banner
    echo

    if [ $# -eq 0 ]; then
        if [ "$DEBUG" = 1 ]; then
            echo "Hasznalat: wol [--debug] gepnev" >&2
            return 1
        fi
        list_hosts
        return 0
    fi

    if [ $# -ne 1 ]; then
        print_usage
        return 1
    fi

    wake_host "$1"
}

main "$@"

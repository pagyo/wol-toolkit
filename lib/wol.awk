#!/bin/awk -f
# WOL Toolkit - hosts/WOL parser
#
# Public interface:
#   awk -v mode=saved_mac -v host_name=HOST -f wol.awk HOSTS_FILE
#   awk -v mode=list                         -f wol.awk HOSTS_FILE
#   awk -v mode=complete                     -f wol.awk HOSTS_FILE
#
# POSIX awk compatible.

function is_wifi(prefix, normalized_prefix)
{
    normalized_prefix = tolower(prefix)
    return (normalized_prefix ~ /(^|[ \t,;])wifi[ \t]*:[ \t]*$/)
}

function find_ethernet_mac(text, remaining, prefix, ethernet_mac)
{
    remaining = text

    while (match(remaining, mac_re)) {
        prefix = substr(remaining, 1, RSTART - 1)
        ethernet_mac = substr(remaining, RSTART, RLENGTH)

        if (!is_wifi(prefix))
            return ethernet_mac

        remaining = substr(remaining, RSTART + RLENGTH)
    }

    return ""
}

function line_contains_host(expected_host_name, field_index)
{
    for (field_index = 2; field_index <= NF; field_index++) {
        if ($field_index == "#")
            break

        if ($field_index == expected_host_name)
            return 1
    }

    return 0
}

BEGIN {
    if (mode == "") {
        print "wol.awk - WOL Toolkit hosts parser"
        print ""
        print "Reads WOL host information from a hosts file."
        print "Modes: saved_mac, list, complete"
        print ""
        print "Usage:"
        print "  wol.awk -v mode=saved_mac -v host_name=HOST HOSTS_FILE"
        print "  wol.awk -v mode=list HOSTS_FILE"
        print "  wol.awk -v mode=complete HOSTS_FILE"
        exit
    }

    if (mode == "list") {
        printf "%-18s %-16s %s\n", "GEP", "IP", "ETHERNET MAC"
        printf "%-18s %-16s %s\n", "------------------", "----------------", "-----------------"
    }

    mac_re = "[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]"
}

# Ignore comments and lines that cannot contain a host name.
/^[ \t]*#/ { next }
NF < 2 { next }

{
    hash_position = index($0, "#")

    if (mode == "saved_mac") {
        if (!line_contains_host(host_name))
            next

        if (!hash_position)
            exit

        comment = substr($0, hash_position + 1)
        ethernet_mac = find_ethernet_mac(comment)

        if (ethernet_mac != "")
            print ethernet_mac

        exit
    }

    if (mode == "list" || mode == "complete") {
        if (!hash_position)
            next

        ip_address = $1
        primary_host_name = $2
        comment = substr($0, hash_position + 1)
        ethernet_mac = find_ethernet_mac(comment)

        if (ethernet_mac == "")
            next

        if (mode == "complete")
            print primary_host_name
        else
            printf "%-18s %-16s %s\n", primary_host_name, ip_address, ethernet_mac
    }
}

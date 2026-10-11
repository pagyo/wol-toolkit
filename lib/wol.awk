#!/bin/awk -f
#
# WOL Toolkit hosts parser
# POSIX AWK compatible.
#
# Run without mode for usage information.

##
# Prints the short command-line help for this AWK program.
#
# Returns:
#   No value. The help text is written to standard output.
#
function print_help()
{
    print "wol.awk - WOL Toolkit hosts parser"
    print ""
    print "Reads WOL host information from a hosts file."
    print "Modes: host_ip, saved_mac, list, complete"
    print ""
    print "Usage:"
    print "  wol.awk -v mode=host_ip -v host_name=HOST HOSTS_FILE"
    print "  wol.awk -v mode=saved_mac -v host_name=HOST HOSTS_FILE"
    print "  wol.awk -v mode=list HOSTS_FILE"
    print "  wol.awk -v mode=complete HOSTS_FILE"
}

##
# Checks whether the text immediately preceding a MAC address marks it as Wi-Fi.
#
# The comparison is case-insensitive and accepts optional spaces or tabs around
# the colon. A Wi-Fi marker may start the prefix or follow whitespace, a comma,
# or a semicolon.
#
# Parameters:
#   prefix              Text preceding the MAC address being examined.
#
# Local variables:
#   normalized_prefix   Lowercase form of prefix used for matching.
#
# Returns:
#   1  if the MAC address is marked as Wi-Fi.
#   0  otherwise.
#
function is_wifi(prefix,    normalized_prefix)
{
    normalized_prefix = tolower(prefix)
    return (normalized_prefix ~ /(^|[ \t,;])wifi[ \t]*:[ \t]*$/)
}

##
# Finds the first Ethernet MAC address in a hosts-file comment.
#
# MAC addresses explicitly preceded by a Wi-Fi marker are skipped. The first
# MAC address not marked as Wi-Fi is returned.
#
# Parameters:
#   text           Hosts-file comment text to search.
#
# Local variables:
#   remaining      Part of text that has not yet been searched.
#   prefix         Text immediately preceding the current MAC candidate.
#   ethernet_mac   Current MAC candidate.
#
# Returns:
#   The first Ethernet MAC address, or an empty string if none is found.
#
function find_ethernet_mac(text,    remaining, prefix, ethernet_mac)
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

##
# Prints the IP address of the current hosts-file line when it contains the
# requested host name or alias.
#
# Field 1 is the IP address, so host-name matching starts at field 2 and stops
# at the "#" comment delimiter.
#
# Parameters:
#   expected_host_name   Host name or alias to find.
#
# Local variables:
#   field_index          Index of the field currently being examined.
#
# Returns:
#   No value. On a match, the IP address is written to standard output and
#   processing stops.
#
function find_host_ip(expected_host_name,    field_index)
{
    for (field_index = 2; field_index <= NF; field_index++) {
        if ($field_index == "#")
            break

        if ($field_index == expected_host_name) {
            print $1
            exit
        }
    }
}

##
# Checks whether the current hosts-file line contains the requested host name.
#
# Field 1 is the IP address, so the search starts at field 2. Only fields before
# the "#" comment delimiter are considered host names or aliases.
#
# Parameters:
#   expected_host_name   Host name or alias to find.
#
# Local variables:
#   field_index          Index of the field currently being examined.
#
# Returns:
#   1  if the host name is present.
#   0  otherwise.
#
function line_contains_host_name(expected_host_name,    field_index)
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
        print_help()
        exit
    }

    if (mode == "list") {
        # Column headings are initialized once and treated as constants.
        HEADER_HOST = "GEP"
        HEADER_IP = "IP"
        HEADER_MAC = "ETHERNET MAC"

        host_width = length(HEADER_HOST)
        ip_width = length(HEADER_IP)
        mac_width = length(HEADER_MAC)
        host_count = 0
    }

    mac_re = "[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]"
}

# Ignore comments and lines that cannot contain a host name.
/^[ \t]*#/ { next }
NF < 2 { next }

{
    if (mode == "host_ip") {
        find_host_ip(host_name)
        next
    }

    hash_position = index($0, "#")

    if (mode == "saved_mac") {
        if (!line_contains_host_name(host_name))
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
        else {
            host_count++
            hosts[host_count] = primary_host_name
            ips[host_count] = ip_address
            macs[host_count] = ethernet_mac
            if (length(primary_host_name) > host_width) host_width = length(primary_host_name)
            if (length(ip_address) > ip_width) ip_width = length(ip_address)
            if (length(ethernet_mac) > mac_width) mac_width = length(ethernet_mac)
        }
    }
}

function repeat_dash(count,    result, j) {
    result = ""
    for (j = 0; j < count; j++) result = result "-"
    return result
}

# Compare IPv4 addresses numerically, octet by octet.
# Equal addresses retain their original input order.
function ip_greater(left, right,    a, b, j) {
    split(left, a, ".")
    split(right, b, ".")
    for (j = 1; j <= 4; j++) {
        if ((a[j] + 0) > (b[j] + 0)) return 1
        if ((a[j] + 0) < (b[j] + 0)) return 0
    }
    return 0
}

# Stable insertion sort, portable across POSIX AWK implementations.
function sort_hosts_by_ip(    i, j, h, ip, mac) {
    for (i = 2; i <= host_count; i++) {
        h = hosts[i]
        ip = ips[i]
        mac = macs[i]
        j = i - 1
        while (j >= 1 && ip_greater(ips[j], ip)) {
            hosts[j + 1] = hosts[j]
            ips[j + 1] = ips[j]
            macs[j + 1] = macs[j]
            j--
        }
        hosts[j + 1] = h
        ips[j + 1] = ip
        macs[j + 1] = mac
    }
}

# Render the table after determining column widths from all rows.
END {
    if (mode != "list") exit
    printf "%-*s  %-*s  %s\n", host_width, HEADER_HOST, ip_width, HEADER_IP, HEADER_MAC
    printf "%s  %s  %s\n", repeat_dash(host_width), repeat_dash(ip_width), repeat_dash(mac_width)
    sort_hosts_by_ip()
    for (i = 1; i <= host_count; i++)
        printf "%-*s  %-*s  %s\n", host_width, hosts[i], ip_width, ips[i], macs[i]
}

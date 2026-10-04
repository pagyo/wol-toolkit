#!/bin/awk -f
#
# WOL Toolkit network command output parser
# POSIX AWK compatible.
#
# Input is read from standard input. Select the parser with -v mode=....

##
# Prints the first IPv4 address from getent hosts output and stops processing.
#
# Input:
#   Current AWK record; field 1 is expected to contain the resolved address.
#
# Returns:
#   No value. On a match, writes the IPv4 address and exits the AWK program.
#
function print_getent_ipv4()
{
    if ($1 ~ /^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*/) {
        print $1
        exit
    }
}

##
# Prints the MAC address following the lladdr field in ip neigh output.
#
# Local variables:
#   field_index   Field currently being inspected.
#
# Returns:
#   No value. On a match, writes the MAC address and exits the AWK program.
#
function print_neighbor_mac(    field_index)
{
    for (field_index = 1; field_index <= NF; field_index++) {
        if ($field_index == "lladdr" && (field_index + 1) <= NF) {
            print $(field_index + 1)
            exit
        }
    }
}

##
# Prints the first syntactically valid MAC address found in arp output.
#
# Globals:
#   mac_re        Regular expression used to recognize a complete MAC field.
#
# Local variables:
#   field_index   Field currently being inspected.
#
# Returns:
#   No value. On a match, writes the MAC address and exits the AWK program.
#
function print_arp_mac(    field_index)
{
    for (field_index = 1; field_index <= NF; field_index++) {
        if ($field_index ~ mac_re) {
            print $field_index
            exit
        }
    }
}

##
# Prints the interface following the dev field in ip route output.
#
# Local variables:
#   field_index   Field currently being inspected.
#
# Returns:
#   No value. On a match, writes the interface name and exits the AWK program.
#
function print_route_interface(    field_index)
{
    for (field_index = 1; field_index <= NF; field_index++) {
        if ($field_index == "dev" && (field_index + 1) <= NF) {
            print $(field_index + 1)
            exit
        }
    }
}

##
# Prints the broadcast address following the brd field in ip addr output.
#
# Local variables:
#   field_index   Field currently being inspected.
#
# Returns:
#   No value. On a match, writes the broadcast address and exits the AWK program.
#
function print_broadcast_address(    field_index)
{
    for (field_index = 1; field_index <= NF; field_index++) {
        if ($field_index == "brd" && (field_index + 1) <= NF) {
            print $(field_index + 1)
            exit
        }
    }
}

BEGIN {
    mac_re = "^[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f][0-9A-Fa-f]$"
}

mode == "getent_ipv4"      { print_getent_ipv4() }
mode == "neighbor_mac"     { print_neighbor_mac() }
mode == "arp_mac"          { print_arp_mac() }
mode == "route_interface"  { print_route_interface() }
mode == "broadcast_address" { print_broadcast_address() }

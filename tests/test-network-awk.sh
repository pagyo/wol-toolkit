#!/bin/sh
# Unit tests for lib/network.awk.

set -u

BASE=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
NETWORK_AWK="$BASE/lib/network.awk"

PASS=0
FAIL=0

expect_eq()
{
    test_name="$1"
    expected="$2"
    actual="$3"

    if [ "$actual" = "$expected" ]; then
        PASS=$((PASS + 1))
        printf 'PASS: %s\n' "$test_name"
    else
        FAIL=$((FAIL + 1))
        printf 'FAIL: %s\n' "$test_name" >&2
        printf '  expected: <%s>\n' "$expected" >&2
        printf '  actual  : <%s>\n' "$actual" >&2
    fi
}

parse()
{
    mode="$1"
    awk -v mode="$mode" -f "$NETWORK_AWK"
}

expect_eq "getent: first IPv4 address" "192.0.2.10" "$(printf '%s\n' \
    '192.0.2.10 desktop' \
    '2001:db8::10 desktop' | parse getent_ipv4)"

expect_eq "ip neigh: lladdr MAC" "aa:bb:cc:dd:ee:ff" "$(printf '%s\n' \
    '192.0.2.10 dev eth0 lladdr aa:bb:cc:dd:ee:ff REACHABLE' | parse neighbor_mac)"

expect_eq "arp: MAC address" "AA:BB:CC:DD:EE:FF" "$(printf '%s\n' \
    '? (192.0.2.10) at AA:BB:CC:DD:EE:FF [ether] on eth0' | parse arp_mac)"

expect_eq "ip route: interface" "eth0" "$(printf '%s\n' \
    '192.0.2.10 via 192.0.2.1 dev eth0 src 192.0.2.20 uid 1000' | parse route_interface)"

expect_eq "ip addr: broadcast" "192.0.2.255" "$(printf '%s\n' \
    'inet 192.0.2.20/24 brd 192.0.2.255 scope global eth0' | parse broadcast_address)"

printf '\nResult: %s passed, %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]

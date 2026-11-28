#!/bin/sh
set -eu
CONFIG=${CLOUDAPP_POLICY_CONFIG:-/etc/cloud-application/network-policy.env}
. "$CONFIG"
IPTABLES=/usr/sbin/iptables
CHAIN=CLOUDAPP-LR40
python3 - "$VM_LAB_IP" "$CLIENT_IP" "$APP_HOST_PORT" <<'PY'
import ipaddress
import sys
for value in sys.argv[1:3]:
    ipaddress.IPv4Address(value)
assert 1 <= int(sys.argv[3]) <= 65535
PY
ip link show dev "$LAB_IF" >/dev/null
jump() {
    "$IPTABLES" -w "$1" DOCKER-USER ${2:+"$2"} -i "$LAB_IF" -p tcp \
        -m conntrack --ctorigdst "$VM_LAB_IP" --ctorigdstport "$APP_HOST_PORT" \
        -j "$CHAIN"
}
case "${1:-}" in
    apply)
        "$IPTABLES" -w -S DOCKER-USER >/dev/null
        "$IPTABLES" -w -S "$CHAIN" >/dev/null 2>&1 || "$IPTABLES" -w -N "$CHAIN"
        "$IPTABLES" -w -F "$CHAIN"
        "$IPTABLES" -w -A "$CHAIN" -s "$CLIENT_IP/32" -j ACCEPT
        "$IPTABLES" -w -A "$CHAIN" -j DROP
        jump -C 2>/dev/null || jump -I 1
        ;;
    remove)
        while jump -C 2>/dev/null; do jump -D; done
        if "$IPTABLES" -w -S "$CHAIN" >/dev/null 2>&1; then
            "$IPTABLES" -w -F "$CHAIN"
            "$IPTABLES" -w -X "$CHAIN"
        fi
        ;;
    *) echo "Usage: $0 {apply|remove}" >&2; exit 2 ;;
esac

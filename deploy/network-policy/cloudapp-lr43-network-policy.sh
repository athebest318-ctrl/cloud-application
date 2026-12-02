#!/usr/bin/env bash
set -Eeuo pipefail
CONFIG=${CLOUDAPP_LR43_CONFIG:-/etc/cloud-application/network-policy-lr43.env}
UFW=/usr/sbin/ufw
[[ $EUID -eq 0 ]] || { echo 'Run as root' >&2; exit 1; }
[[ -r "$CONFIG" && -x "$UFW" ]] || { echo 'Missing configuration or UFW' >&2; exit 1; }
source "$CONFIG"
: "${LAB_IF:?}" "${VM_LAB_IP:?}" "${CLIENT_IP:?}"
python3 - "$VM_LAB_IP" "$CLIENT_IP" <<'PY'
import ipaddress, sys
for value in sys.argv[1:]:
    ipaddress.IPv4Address(value)
PY
ip -4 -o addr show dev "$LAB_IF" | awk '{print $4}' | cut -d / -f 1 | grep -Fxq "$VM_LAB_IP"
prepend_rule() {
    if LC_ALL=C "$UFW" status numbered | grep -Eq '^\[ *[0-9]+\]'; then
        "$UFW" insert 1 "$@"
    else
        "$UFW" "$@"
    fi
}
case "${1:-}" in
apply)
    LC_ALL=C "$UFW" status | grep -q '^Status: active' || {
        echo 'UFW inactive: review management access before enabling it' >&2; exit 1;
    }
    for port in 80 443; do
        prepend_rule deny in on "$LAB_IF" from any to "$VM_LAB_IP" port "$port" proto tcp comment "LR43 deny $port others"
    done
    for port in 80 443; do
        prepend_rule allow in on "$LAB_IF" from "$CLIENT_IP" to "$VM_LAB_IP" port "$port" proto tcp comment "LR43 allow $port client"
    done
    ;;
remove)
    for port in 443 80; do
        "$UFW" --force delete allow in on "$LAB_IF" from "$CLIENT_IP" to "$VM_LAB_IP" port "$port" proto tcp
        "$UFW" --force delete deny in on "$LAB_IF" from any to "$VM_LAB_IP" port "$port" proto tcp
    done
    ;;
status) ;;
*) echo "Usage: $0 {apply|remove|status}" >&2; exit 2 ;;
esac
"$UFW" status numbered

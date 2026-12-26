#!/bin/sh
# Resolve saved profiles by SSID, even when the user renamed the connection.
# Keep the network name out of shell syntax and let nmcli handle association.
set -eu
key=${QUICKINTOSH_WIFI_KEY:-}
unset QUICKINTOSH_WIFI_KEY
action=$1
network=$2
case "$action" in
    disconnect) shift 2; exec nmcli connection down "$@" ;;
    join|forget) ;;
    *) exit 2 ;;
esac

entries=$(nmcli -t -f UUID,TYPE connection show)
while IFS=: read -r uuid type; do
    [ "$type" = 802-11-wireless ] || continue
    name=$(nmcli -e no -g 802-11-wireless.ssid connection show uuid "$uuid" 2>/dev/null) || continue
    [ "$name" = "$network" ] || continue
    if [ "$action" = forget ]; then
        nmcli connection delete uuid "$uuid"
    elif [ -z "$key" ]; then
        exec nmcli --wait 25 connection up uuid "$uuid"
    else
        # Supply the replacement secret through a pipe without removing saved profiles.
        printf '802-11-wireless-security.psk:%s\n' "$key" |
            nmcli --wait 25 connection up uuid "$uuid" passwd-file /dev/stdin
        exit $?
    fi
done <<PROFILES
$entries
PROFILES
[ "$action" = join ] || exit 0
if [ -n "$key" ]; then
    exec nmcli --wait 25 device wifi connect "$network" password "$key"
fi
exec nmcli --wait 25 device wifi connect "$network"

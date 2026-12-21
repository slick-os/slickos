#!/bin/sh
set -eu

ip link set lo up 2>/dev/null || true
for iface_path in /sys/class/net/eth* /sys/class/net/en*; do
    [ -e "$iface_path" ] || continue
    iface="${iface_path##*/}"
    ip link set "$iface" up 2>/dev/null || true
    if udhcpc -i "$iface" -n -q -s /etc/udhcpc.script >/dev/null 2>&1; then
        if [ -x /usr/bin/yoink ]; then
            (/usr/bin/yoink sync >/dev/null 2>&1 &) || true
        fi
        break
    fi
done

#!/bin/sh
# wglite dnsmasq.postconf hook.
# Linked as /jffs/scripts/dnsmasq.postconf while wglite runs in DNS mode "conf".
# It removes stock upstreams and forwards dnsmasq only to the configured
# WireGuard DNS servers. All state comes from /tmp/wglite/state written by wgctl.

CONFIG="$1"
STATE=/tmp/wglite/state

[ -f "$STATE" ] || exit 0
[ "$(sed -n 's/^dns_mode=//p' "$STATE" 2>/dev/null | tail -n 1)" = "conf" ] || exit 0
dns_list="$(sed -n 's/^dns=//p' "$STATE" 2>/dev/null | tail -n 1)"
[ -n "$dns_list" ] || exit 0
[ -f "$CONFIG" ] || exit 0

# Drop stock upstream sources and plain upstream server lines.
# Domain-specific server=/domain/... entries (if any) are preserved.
sed -i \
	-e '/^resolv-file=/d' \
	-e '/^servers-file=/d' \
	-e '/^server=[^/]/d' \
	-e '/^no-resolv$/d' \
	"$CONFIG"

{
	echo "no-resolv"
	for d in $(echo "$dns_list" | tr ',' ' '); do
		[ -n "$d" ] && echo "server=$d"
	done
} >> "$CONFIG"

exit 0

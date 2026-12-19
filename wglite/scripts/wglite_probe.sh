#!/bin/sh
# wglite connectivity probe - runs every minute via cron (wglite_mon) and after apply/stop.
# Writes wglite_status_* dbus fields consumed by the software-center UI.

[ -f /koolshare/scripts/base.sh ] && . /koolshare/scripts/base.sh
export PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin

WG_IF=wg0

set_status() {
	local st="$1" ms="$2" detail="$3" t
	t="$(TZ=UTC-8 date '+%Y-%m-%d %H:%M:%S')"
	dbus set wglite_status_state="$st" >/dev/null 2>&1
	dbus set wglite_status_ms="$ms" >/dev/null 2>&1
	dbus set wglite_status_time="$t" >/dev/null 2>&1
	dbus set wglite_status_detail="$detail" >/dev/null 2>&1
}

if [ "$(dbus get wglite_basic_enable 2>/dev/null)" != "1" ]; then
	set_status stopped "" "未启用"
	exit 0
fi

alive=0
for p in $(pidof wireguard-go 2>/dev/null); do
	cmd="$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)"
	case "$cmd" in
		*"$WG_IF"*) alive=1 ;;
	esac
done
if [ "$alive" != "1" ] || [ ! -S "/var/run/wireguard/$WG_IF.sock" ] || [ ! -d "/sys/class/net/$WG_IF" ]; then
	set_status error "" "wireguard-go 未运行"
	exit 0
fi

# Probe through the tunnel: IPv6 when the router's IPv6 default goes via wg0,
# otherwise IPv4 when table 320 has routes (e.g. a 0.0.0.0/0 config).
ms=""
if ip -6 route show default 2>/dev/null | grep -q "dev $WG_IF"; then
	out="$(ping6 -c 2 -W 2 -I "$WG_IF" 2606:4700:4700::1111 2>&1)"
	ms="$(printf '%s\n' "$out" | sed -n 's/.*time=\([0-9.]*\) *ms.*/\1/p' | awk '{s+=$1;n++} END{if(n>0) printf "%.0f", s/n}')"
elif [ -n "$(ip -4 route show table 320 2>/dev/null)" ]; then
	out="$(ping -c 2 -W 2 -I "$WG_IF" 1.1.1.1 2>&1)"
	ms="$(printf '%s\n' "$out" | sed -n 's/.*time=\([0-9.]*\) *ms.*/\1/p' | awk '{s+=$1;n++} END{if(n>0) printf "%.0f", s/n}')"
fi

if [ -n "$ms" ]; then
	set_status ok "$ms" "探测正常"
else
	set_status error "" "隧道探测超时"
fi
exit 0

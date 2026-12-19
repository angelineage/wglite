#!/bin/sh
# wglite watchdog - run from cron every minute.
# If wglite is enabled but wireguard-go / wg0 is gone (e.g. Go runtime OOM),
# automatically re-apply the saved configuration.

[ -f /koolshare/scripts/base.sh ] && . /koolshare/scripts/base.sh
export PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin

WG_IF=wg0
RUN_DIR=/tmp/wglite
LOG=$RUN_DIR/watchdog.log

[ "$(dbus get wglite_basic_enable 2>/dev/null)" = "1" ] || exit 0
# Do not race with an in-progress config apply/stop.
[ -d /tmp/wglite.lock ] && exit 0

alive=0
for p in $(pidof wireguard-go 2>/dev/null); do
	cmd=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
	case "$cmd" in
		*"$WG_IF"*) alive=1 ;;
	esac
done

if [ "$alive" = "1" ] && [ -S "/var/run/wireguard/$WG_IF.sock" ] && [ -d "/sys/class/net/$WG_IF" ]; then
	exit 0
fi

now=$(date +%s 2>/dev/null || echo 0)
last=$(cat "$RUN_DIR/watchdog.last" 2>/dev/null)
if [ -n "$last" ] && [ "$now" -gt 0 ] && [ $((now - last)) -lt 20 ]; then
	exit 0
fi
echo "$now" > "$RUN_DIR/watchdog.last" 2>/dev/null

# Keep the tail of a Go crash log for diagnostics.
if [ -f "$RUN_DIR/daemon.log" ] && grep -qE 'fatal error|panic:' "$RUN_DIR/daemon.log" 2>/dev/null; then
	{ echo "=== $(date '+%Y-%m-%d %H:%M:%S') wireguard-go crash ==="; head -n 30 "$RUN_DIR/daemon.log"; } > "$RUN_DIR/crash.log" 2>/dev/null
fi

# Trim the watchdog log so it cannot grow without bound.
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null)" -gt 20000 ]; then
	tail -n 60 "$LOG" > "$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"
fi

echo "【$(date '+%Y-%m-%d %H:%M:%S')】检测到 wireguard-go 进程或 $WG_IF 异常，开始自动恢复（alive=$alive）" >> "$LOG"
/bin/sh /koolshare/scripts/wglite_config.sh apply >> "$LOG" 2>&1
rc=$?
echo "【$(date '+%Y-%m-%d %H:%M:%S')】自动恢复结束 rc=$rc" >> "$LOG"
exit $rc

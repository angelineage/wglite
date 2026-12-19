#!/bin/sh
# wglite - standalone WireGuard userspace client for Koolshare Merlin 380
# Subcommands: apply (default) | start | restart | stop | nat-start | boot | status

[ -f /koolshare/scripts/base.sh ] && . /koolshare/scripts/base.sh
export PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin

KSROOT=/koolshare
WG_IF=wg0
WG_BIN=$KSROOT/bin/wireguard-go
WGCTL=$KSROOT/bin/wgctl
RA_BIN=$KSROOT/bin/ra-deprecate
PROBE=$KSROOT/scripts/wglite_probe.sh
RUN_DIR=/tmp/wglite
RA_PID=$RUN_DIR/ra.pid
RA_LOG=$RUN_DIR/ra.log
RELAYD_SAVED=$RUN_DIR/relayd.cmd
CONF=$RUN_DIR/wg0.conf
NEWCONF=$RUN_DIR/wg0.conf.new
STATE=$RUN_DIR/state
PIDFILE=$RUN_DIR/daemon.pid
DLOG=$RUN_DIR/daemon.log
LOCK=/tmp/wglite.lock
DNS_CONF=/jffs/configs/dnsmasq.d/wglite.conf
POSTCONF_LINK=/jffs/scripts/dnsmasq.postconf
POSTCONF_SRC=/koolshare/wglite/dnsmasq.postconf
TUN_KO=/lib/modules/$(uname -r)/kernel/drivers/net/tun.ko
TABLE=320

alias echo_date='echo 【$(TZ=UTC-8 date -R +%Y年%m月%d日\ %X)】:'

acquire_lock() {
	i=0
	while ! mkdir "$LOCK" 2>/dev/null; do
		i=$((i + 1))
		if [ "$i" -ge 20 ]; then
			rm -rf "$LOCK"
			mkdir "$LOCK" 2>/dev/null || return 1
		fi
		sleep 1
	done
	return 0
}

release_lock() {
	rmdir "$LOCK" 2>/dev/null
}

get_lan4() {
	ip -4 route show dev br0 2>/dev/null | awk '/proto kernel/ && /scope link/ {print $1; exit}'
}

xraylite_conflict() {
	# Exclude grep itself: its command line contains the pattern text.
	if ps w 2>/dev/null | grep -E '(/koolshare/bin/xray |xray run -config|/koolshare/bin/xl_dns |xl_dns -c )' | grep -v grep >/dev/null 2>&1; then
		return 0
	fi
	if [ "$(dbus get xraylite_basic_enable 2>/dev/null)" = "1" ]; then
		return 0
	fi
	return 1
}

ensure_tun() {
	if ! lsmod 2>/dev/null | grep -q '^tun '; then
		if [ -f "$TUN_KO" ]; then
			insmod "$TUN_KO" >/dev/null 2>&1
		fi
	fi
	mkdir -p /dev/net
	if [ ! -c /dev/net/tun ]; then
		mknod /dev/net/tun c 10 200 >/dev/null 2>&1
	fi
	chmod 600 /dev/net/tun 2>/dev/null
	if ! (lsmod 2>/dev/null | grep -q '^tun ') || [ ! -c /dev/net/tun ]; then
		echo_date "错误：TUN 模块未加载或 /dev/net/tun 不可用"
		return 1
	fi
	return 0
}

ensure_netfilter_modules() {
	local m
	# xt_comment is required by wglite's -m comment rules; ip6table_mangle/filter
	# may not be loaded yet when wglite boots before Merlin's firewall init.
	for m in xt_comment ip6table_mangle ip6table_filter; do
		modprobe "$m" >/dev/null 2>&1
	done
	return 0
}

ensure_watchdog_cron() {
	command -v cru >/dev/null 2>&1 || return 0
	cru l 2>/dev/null | grep -q 'wglite_wd' || cru a wglite_wd "*/1 * * * * /bin/sh /koolshare/scripts/wglite_watchdog.sh" >/dev/null 2>&1
	cru l 2>/dev/null | grep -q 'wglite_mon' || cru a wglite_mon "*/1 * * * * /bin/sh /koolshare/scripts/wglite_probe.sh" >/dev/null 2>&1
	return 0
}

remove_watchdog_cron() {
	cru d wglite_wd >/dev/null 2>&1
	cru d wglite_mon >/dev/null 2>&1
	sed -i -e '/wglite_wd/d' -e '/wglite_mon/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
	return 0
}

update_probe() {
	[ -x "$PROBE" ] || return 0
	/bin/sh "$PROBE" >/dev/null 2>&1
	return 0
}

# R6300v2 uses vm.overcommit_memory=2 with no swap (CommitLimit ~125 MB).
# wireguard-go is a Go program that maps tens of MB of address space that are
# only partly touched; strict accounting rejects those mmaps and Go aborts with
# "fatal error: runtime: out of memory". Use heuristic overcommit while wglite
# runs and restore the original setting when it stops.
prepare_overcommit() {
	if [ ! -f "$RUN_DIR/overcommit.orig" ]; then
		cat /proc/sys/vm/overcommit_memory > "$RUN_DIR/overcommit.orig" 2>/dev/null
	fi
	if [ "$(cat /proc/sys/vm/overcommit_memory 2>/dev/null)" != "1" ]; then
		echo 1 > /proc/sys/vm/overcommit_memory 2>/dev/null
	fi
	return 0
}

restore_overcommit() {
	local orig
	if [ -f "$RUN_DIR/overcommit.orig" ]; then
		orig=$(cat "$RUN_DIR/overcommit.orig" 2>/dev/null)
		case "$orig" in
			0|1|2)
				if [ "$(cat /proc/sys/vm/overcommit_memory 2>/dev/null)" != "$orig" ]; then
					echo "$orig" > /proc/sys/vm/overcommit_memory 2>/dev/null
				fi
				;;
		esac
		rm -f "$RUN_DIR/overcommit.orig"
	fi
	return 0
}

cleanup_dnsmasq() {
	local changed=0
	rm -f "$DNS_CONF.tmp" 2>/dev/null
	if [ -f "$DNS_CONF" ]; then
		rm -f "$DNS_CONF"
		changed=1
	fi
	if [ -L "$POSTCONF_LINK" ] && [ "$(readlink "$POSTCONF_LINK" 2>/dev/null)" = "$POSTCONF_SRC" ]; then
		rm -f "$POSTCONF_LINK"
		changed=1
	fi
	if [ "$changed" = "1" ]; then
		service restart_dnsmasq >/dev/null 2>&1
		return 0
	fi
	return 1
}

apply_dnsmasq() {
	local dns_mode="$1" dns_list br0_v6 ra_range f changed=0 link_tgt
	f="$DNS_CONF.tmp"
	rm -f "$f" 2>/dev/null
	dns_list=""
	br0_v6=""
	ra_range=""
	if [ -f "$STATE" ]; then
		dns_list=$(sed -n 's/^dns=//p' "$STATE" 2>/dev/null | tail -n 1)
		br0_v6=$(sed -n 's/^br0_v6_added=//p' "$STATE" 2>/dev/null | tail -n 1)
		ra_range=$(sed -n 's/^lan6_ra_range=//p' "$STATE" 2>/dev/null | tail -n 1)
	fi
	# LAN IPv6 RA config lives in conf-dir. DNS upstream is handled by postconf.
	if [ "$br0_v6" = "1" ] && [ -n "$ra_range" ]; then
		echo "# wglite auto-generated - do not edit" > "$f"
		echo "enable-ra" >> "$f"
		echo "dhcp-range=${ra_range},ra-stateless,64" >> "$f"
		if ! cmp -s "$f" "$DNS_CONF" 2>/dev/null; then
			mv -f "$f" "$DNS_CONF"
			chmod 644 "$DNS_CONF"
			changed=1
		else
			rm -f "$f"
		fi
	else
		if [ -f "$DNS_CONF" ]; then
			rm -f "$DNS_CONF"
			changed=1
		fi
		rm -f "$f"
	fi
	if [ "$dns_mode" = "conf" ] && [ -n "$dns_list" ]; then
		if [ -L "$POSTCONF_LINK" ]; then
			link_tgt=$(readlink "$POSTCONF_LINK" 2>/dev/null)
			if [ "$link_tgt" != "$POSTCONF_SRC" ]; then
				echo_date "警告：/jffs/scripts/dnsmasq.postconf 已被其他脚本占用（$link_tgt），跳过 DNS 接管"
			elif [ ! -e "$POSTCONF_SRC" ]; then
				echo_date "警告：缺少 $POSTCONF_SRC，无法接管 DNS"
			fi
		elif [ -e "$POSTCONF_LINK" ]; then
			echo_date "警告：/jffs/scripts/dnsmasq.postconf 是普通文件，跳过 DNS 接管"
		elif [ -e "$POSTCONF_SRC" ]; then
			ln -sf "$POSTCONF_SRC" "$POSTCONF_LINK"
			changed=1
		else
			echo_date "警告：缺少 $POSTCONF_SRC，无法接管 DNS"
		fi
	else
		if [ -L "$POSTCONF_LINK" ] && [ "$(readlink "$POSTCONF_LINK" 2>/dev/null)" = "$POSTCONF_SRC" ]; then
			rm -f "$POSTCONF_LINK"
			changed=1
		fi
	fi
	if [ "$changed" = "1" ]; then
		if service restart_dnsmasq >/dev/null 2>&1; then
			echo_date "已应用 dnsmasq 配置（DNS 模式 ${dns_mode}，上游 ${dns_list:-无}，LAN IPv6 RA ${ra_range:+已启用}）"
		else
			echo_date "警告：重启 dnsmasq 失败，请检查 /jffs/configs/dnsmasq.d/wglite.conf 与 dnsmasq.postconf"
		fi
	else
		echo_date "dnsmasq 配置未变化（DNS 模式 ${dns_mode}，上游 ${dns_list:-无}）"
	fi
}

stop_ra_deprecate() {
	local p pid
	if [ -f "$RA_PID" ]; then
		pid=$(cat "$RA_PID" 2>/dev/null)
		[ -n "$pid" ] && kill "$pid" 2>/dev/null
		rm -f "$RA_PID"
	fi
	for p in $(pidof ra-deprecate 2>/dev/null); do
		kill "$p" 2>/dev/null
	done
}

# Old /64 prefixes to deprecate on the LAN: WAN-side prefixes currently on
# br0/vlan2 (e.g. ISP SLAAC), the legacy XrayLite fd99:1::/64 and the tunnel's
# own transfer /64 (when LAN uses a different routed /64 from a /56), excluding
# the tunnel LAN prefix itself.
collect_old_prefixes() {
	local lan6="$1"
	{
		ip -6 route show dev br0 2>/dev/null | sed -n 's/^\([0-9a-fA-F:][0-9a-fA-F:]*\/64\).*/\1/p'
		ip -6 route show dev vlan2 2>/dev/null | sed -n 's/^\([0-9a-fA-F:][0-9a-fA-F:]*\/64\).*/\1/p'
		ip -6 route show dev "$WG_IF" 2>/dev/null | sed -n 's/^\([0-9a-fA-F:][0-9a-fA-F:]*\/64\).*/\1/p'
		echo "fd99:1::/64"
	} | grep -v '^fe80:' | grep -v "^${lan6}$" | sort -u | tr '\n' ' '
}

# Merlin's IPv6 passthrough daemon keeps advertising the ISP /64 and its DNS.
# While wglite provides LAN IPv6 through the tunnel, stop it and remember how
# to restart it when wglite stops.
stop_6relayd() {
	local p cmd
	p=$(pidof 6relayd 2>/dev/null)
	[ -n "$p" ] || return 0
	if [ ! -f "$RELAYD_SAVED" ]; then
		cmd=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
		[ -n "$cmd" ] || cmd="/usr/sbin/6relayd -drs -Rrelay -Dserver -N -n vlan2 br0 "
		echo "$cmd" > "$RELAYD_SAVED"
	fi
	kill $p 2>/dev/null
	sleep 1
	p=$(pidof 6relayd 2>/dev/null)
	[ -n "$p" ] && kill -9 $p 2>/dev/null
	return 0
}

restore_6relayd() {
	local cmd
	[ -f "$RELAYD_SAVED" ] || return 0
	if [ -z "$(pidof 6relayd 2>/dev/null)" ]; then
		cmd=$(cat "$RELAYD_SAVED" 2>/dev/null)
		if [ -n "$cmd" ]; then
			nohup $cmd >/dev/null 2>&1 </dev/null &
			sleep 1
			echo_date "已恢复系统 IPv6 中继（6relayd）"
		fi
	fi
	rm -f "$RELAYD_SAVED"
}

start_ra_deprecate() {
	local lan6="$1" old
	[ -n "$lan6" ] || return 0
	[ -x "$RA_BIN" ] || return 0
	stop_ra_deprecate
	old="$(collect_old_prefixes "$lan6")"
	[ -n "$old" ] || return 0
	nohup "$RA_BIN" br0 60 $old >> "$RA_LOG" 2>&1 &
	echo $! > "$RA_PID"
	echo_date "已启动旧 IPv6 前缀弃用（$old）；LAN 设备将改用隧道前缀 $lan6"
}

_stop_engine() {
	local silent="$1" p cmd rc
	rc=0
	ensure_netfilter_modules
	stop_ra_deprecate
	# Cleanup routes/firewall while the interface still exists.
	if [ -x "$WGCTL" ] && { [ -f "$STATE" ] || [ -f "$CONF" ]; }; then
		LAN4=$(get_lan4)
		LAN6=$(dbus get wglite_basic_lan6 2>/dev/null | tr -d ' \r\n')
		SET_ARGS="--iface $WG_IF --state-file $STATE --conf $CONF --table $TABLE"
		[ -n "$LAN4" ] && SET_ARGS="$SET_ARGS --lan4 $LAN4"
		[ -n "$LAN6" ] && SET_ARGS="$SET_ARGS --lan6-prefix $LAN6"
		if [ "$silent" = "1" ]; then
			"$WGCTL" down $SET_ARGS >/dev/null 2>&1
		else
			OUT=$("$WGCTL" down $SET_ARGS 2>&1)
			if [ -n "$OUT" ]; then echo "$OUT" | while IFS= read -r l; do echo_date "$l"; done; fi
		fi
	fi
	# Stop wireguard-go (pidfile first, then any matching wg0 process).
	if [ -f "$PIDFILE" ]; then
		p=$(cat "$PIDFILE" 2>/dev/null)
		[ -n "$p" ] && kill "$p" 2>/dev/null
	fi
	for p in $(pidof wireguard-go 2>/dev/null); do
		cmd=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
		case "$cmd" in
			*"$WG_IF"*) kill "$p" 2>/dev/null ;;
		esac
	done
	sleep 1
	for p in $(pidof wireguard-go 2>/dev/null); do
		cmd=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
		case "$cmd" in
			*"$WG_IF"*) kill -9 "$p" 2>/dev/null ;;
		esac
	done
	[ -d "/sys/class/net/$WG_IF" ] && ip link del "$WG_IF" >/dev/null 2>&1
	rm -f "$PIDFILE" "$STATE" "$CONF" "/var/run/wireguard/$WG_IF.sock" 2>/dev/null
	if cleanup_dnsmasq; then
		[ "$silent" = "1" ] || echo_date "已移除 dnsmasq 的 wglite 配置并重启 dnsmasq"
	fi
	if [ "$silent" = "1" ]; then
		return $rc
	fi
	echo_date "WireGuard 已停止"
	return $rc
}

do_start() {
	local conf_b64 wpid i lan4 lan6 dns_mode set_args line
	if xraylite_conflict; then
		echo_date "检测到 XrayLite 已启用或正在运行。本插件是纯 WireGuard 客户端，不能与 XrayLite 同时使用。"
		echo_date "请先在 XrayLite 插件页面关闭它，然后再启用 WireGuard。"
		echo_date "已自动取消本次启用（wglite_basic_enable=0）并停止 wglite。"
		_stop_engine 1
		restore_6relayd
		remove_watchdog_cron
		restore_overcommit
		dbus set wglite_basic_enable=0
		update_probe
		return 1
	fi

	ensure_watchdog_cron
	mkdir -p "$RUN_DIR"
	chmod 700 "$RUN_DIR"

	conf_b64="$(dbus get wglite_basic_conf 2>/dev/null | tr -d ' \r\n')"
	if [ -z "$conf_b64" ]; then
		echo_date "配置为空：请先粘贴或导入 WireGuard .conf 配置"
		update_probe
		return 1
	fi
	rm -f "$NEWCONF" "$RUN_DIR/decode.err"
	printf '%s' "$conf_b64" | openssl enc -base64 -d -A > "$NEWCONF" 2> "$RUN_DIR/decode.err"
	if [ ! -s "$NEWCONF" ]; then
		echo_date "配置 Base64 解码失败：$(cat "$RUN_DIR/decode.err" 2>/dev/null)"
		rm -f "$NEWCONF"
		update_probe
		return 1
	fi
	if ! "$WGCTL" parse "$NEWCONF" >/dev/null 2> "$RUN_DIR/parse.err"; then
		echo_date "配置文件校验失败（当前运行不受影响）："
		while IFS= read -r line; do echo_date "  $line"; done < "$RUN_DIR/parse.err"
		rm -f "$NEWCONF"
		update_probe
		return 1
	fi

	if ! ensure_tun; then
		rm -f "$NEWCONF"
		update_probe
		return 1
	fi

	# New config is valid; replace the previous instance only now.
	_stop_engine 1
	mv -f "$NEWCONF" "$CONF"
	chmod 600 "$CONF"

	rm -f "/var/run/wireguard/$WG_IF.sock" 2>/dev/null
	mkdir -p /var/run/wireguard
	chmod 700 /var/run/wireguard
	prepare_overcommit
	# Cap the Go heap so it never requests a new multi-10MB arena from the
	# router's strict overcommit kernel (vm.overcommit_memory=2, no swap).
	GOGC=50 GOMEMLIMIT=48MiB WG_PROCESS_FOREGROUND=1 LOG_LEVEL=error nohup "$WG_BIN" -f "$WG_IF" > "$DLOG" 2>&1 &
	wpid=$!
	echo "$wpid" > "$PIDFILE"

	i=0
	while [ "$i" -lt 8 ]; do
		[ -S "/var/run/wireguard/$WG_IF.sock" ] && break
		kill -0 "$wpid" 2>/dev/null || break
		sleep 1
		i=$((i + 1))
	done
	if [ ! -S "/var/run/wireguard/$WG_IF.sock" ]; then
		echo_date "wireguard-go 启动失败，日志如下："
		if [ -f "$DLOG" ]; then
			tail -n 8 "$DLOG" 2>/dev/null | while IFS= read -r line; do echo_date "  $line"; done
		fi
		kill "$wpid" 2>/dev/null
		rm -f "$PIDFILE" "$CONF" "$STATE"
		restore_overcommit
		update_probe
		return 1
	fi

	lan4=$(get_lan4)
	lan6=$(dbus get wglite_basic_lan6 2>/dev/null | tr -d ' \r\n')
	dns_mode=$(dbus get wglite_basic_dns_mode 2>/dev/null | tr -d ' \r\n')
	case "$dns_mode" in
		conf|keep) ;;
		*) dns_mode=conf ;;
	esac

	set_args="--iface $WG_IF --conf $CONF --state-file $STATE --table $TABLE --dns-mode $dns_mode --br0 br0"
	[ -n "$lan4" ] && set_args="$set_args --lan4 $lan4"
	[ -n "$lan6" ] && set_args="$set_args --lan6-prefix $lan6"

	ensure_netfilter_modules
	if ! "$WGCTL" up $set_args > "$RUN_DIR/up.log" 2>&1; then
		echo_date "应用路由/防火墙失败："
		while IFS= read -r line; do echo_date "  $line"; done < "$RUN_DIR/up.log"
		_stop_engine 1
		restore_overcommit
		update_probe
		return 1
	fi
	while IFS= read -r line; do echo_date "$line"; done < "$RUN_DIR/up.log"

	apply_dnsmasq "$dns_mode"
	[ -n "$lan6" ] && stop_6relayd
	start_ra_deprecate "$lan6"
	if [ -n "$lan6" ]; then
		# In case Merlin starts 6relayd after wan-start; re-check shortly.
		(sleep 8; [ "$(dbus get wglite_basic_enable 2>/dev/null)" = "1" ] && stop_6relayd) >/dev/null 2>&1 </dev/null &
	fi

	echo_date "WireGuard 已启动：接口 $WG_IF，局域网 IPv4 ${lan4:-无}，LAN IPv6 前缀 ${lan6:-不接管}"
	"$WGCTL" status --iface "$WG_IF" 2>/dev/null | while IFS= read -r line; do echo_date "  $line"; done
	dbus set wglite_basic_enable=1
	update_probe
	return 0
}

do_stop() {
	remove_watchdog_cron
	_stop_engine 0
	restore_overcommit
	restore_6relayd
	dbus set wglite_basic_enable=0
	update_probe
}

do_apply() {
	if [ "$(dbus get wglite_basic_enable 2>/dev/null)" = "1" ]; then
		do_start
	else
		remove_watchdog_cron
		_stop_engine 0
		restore_overcommit
		restore_6relayd
		update_probe
	fi
}

do_nat_start() {
	local lan4 lan6 dns_mode set_args
	if [ "$(dbus get wglite_basic_enable 2>/dev/null)" != "1" ]; then
		return 0
	fi
	if [ ! -S "/var/run/wireguard/$WG_IF.sock" ] || [ ! -f "$CONF" ] || [ ! -f "$STATE" ]; then
		return 0
	fi
	lan4=$(get_lan4)
	lan6=$(dbus get wglite_basic_lan6 2>/dev/null | tr -d ' \r\n')
	dns_mode=$(dbus get wglite_basic_dns_mode 2>/dev/null | tr -d ' \r\n')
	case "$dns_mode" in conf|keep) ;; *) dns_mode=conf ;; esac
	set_args="--iface $WG_IF --conf $CONF --state-file $STATE --table $TABLE --dns-mode $dns_mode --br0 br0 --restore 1"
	[ -n "$lan4" ] && set_args="$set_args --lan4 $lan4"
	[ -n "$lan6" ] && set_args="$set_args --lan6-prefix $lan6"
	ensure_netfilter_modules
	ensure_watchdog_cron
	"$WGCTL" up $set_args >> "$RUN_DIR/restore.log" 2>&1
	[ -f "$DNS_CONF" ] || apply_dnsmasq "$dns_mode" >> "$RUN_DIR/restore.log" 2>&1
	if [ -n "$lan6" ] && [ -x "$RA_BIN" ]; then
		stop_6relayd
		start_ra_deprecate "$lan6" >> "$RUN_DIR/restore.log" 2>&1
	fi
	return 0
}

wait_network() {
	local i=0
	while [ "$i" -lt 30 ]; do
		if [ -d /sys/class/net/br0 ] && [ -n "$(get_lan4)" ] && [ -n "$(ip -4 route show default 2>/dev/null)" ]; then
			return 0
		fi
		sleep 1
		i=$((i + 1))
	done
	return 1
}

CMD="${1:-apply}"
if [ "$CMD" = "status" ]; then
	sh /koolshare/scripts/wglite_status.sh
	echo "XU6J03M6"
	exit 0
fi

if [ "$CMD" = "boot" ]; then
	[ "$(dbus get wglite_basic_enable 2>/dev/null)" = "1" ] || exit 0
	wait_network
	[ "$(dbus get wglite_basic_enable 2>/dev/null)" = "1" ] || exit 0
fi

acquire_lock || { echo_date "无法获取运行锁"; echo "XU6J03M6"; exit 1; }
trap release_lock 0 2 15

case "$CMD" in
	apply) do_apply; RC=$? ;;
	start|restart) do_start; RC=$? ;;
	stop) do_stop; RC=$? ;;
	nat-start) do_nat_start; RC=$? ;;
	boot) do_start; RC=$?; if [ "$RC" != "0" ] && [ "$(dbus get wglite_basic_enable 2>/dev/null)" = "1" ]; then sleep 6; do_start; RC=$?; fi ;;
	*) echo_date "未知参数: $CMD"; RC=2 ;;
esac

echo "XU6J03M6"
exit $RC

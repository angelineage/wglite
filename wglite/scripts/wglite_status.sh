#!/bin/sh
# wglite status reporter (plain text)
[ -f /koolshare/scripts/base.sh ] && . /koolshare/scripts/base.sh
export PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin

WG_IF=wg0
STATE=/tmp/wglite/state
DNS_CONF=/jffs/configs/dnsmasq.d/wglite.conf

echo "===== wglite 状态 ====="
en="$(dbus get wglite_basic_enable 2>/dev/null)"
case "$en" in
	1) echo "启用开关: 已启用（拨动即启停，开机按此状态自动启动）" ;;
	*) echo "启用开关: 未启用" ;;
esac

if ps w 2>/dev/null | grep -E '(/koolshare/bin/xray |xray run -config|/koolshare/bin/xl_dns |xl_dns -c )' | grep -v grep >/dev/null 2>&1; then
	echo "互斥检查: XrayLite 正在运行（请先关闭 XrayLite 再启用 wglite）"
elif [ "$(dbus get xraylite_basic_enable 2>/dev/null)" = "1" ]; then
	echo "互斥检查: XrayLite 处于启用状态（请先关闭 XrayLite 再启用 wglite）"
fi

if [ -x /koolshare/bin/wgctl ]; then
	/koolshare/bin/wgctl status --iface "$WG_IF" 2>&1
else
	echo "状态: wgctl 未安装"
fi

if [ -f "$STATE" ]; then
	echo "===== 网络配置 ====="
	table="$(sed -n 's/^table=//p' "$STATE" 2>/dev/null | tail -n 1)"
	lan4="$(sed -n 's/^lan4=//p' "$STATE" 2>/dev/null | tail -n 1)"
	echo "路由表: ${table:-320}"
	if [ -n "$lan4" ] && ip rule show 2>/dev/null | grep -q "from $lan4 lookup ${table:-320}"; then
		echo "LAN IPv4 策略路由: 已启用（$lan4 -> table ${table:-320}）"
	else
		echo "LAN IPv4 策略路由: 未启用（AllowedIPs 无 IPv4 路由）"
	fi
	lan6="$(sed -n 's/^lan6=//p' "$STATE" 2>/dev/null | tail -n 1)"
	if [ -n "$lan6" ] && ip -6 rule show 2>/dev/null | grep -q "from $lan6 lookup ${table:-320}"; then
		echo "LAN IPv6 策略路由: 已启用（$lan6 -> table ${table:-320}）"
	else
		echo "LAN IPv6 策略路由: 未接管"
	fi
	if [ "$(sed -n 's/^br0_v6_added=//p' "$STATE" 2>/dev/null | tail -n 1)" = "1" ]; then
		echo "br0 IPv6 地址: $(sed -n 's/^br0_v6_addr=//p' "$STATE" 2>/dev/null | tail -n 1)（由 wglite 添加）"
	fi
	if [ "$(sed -n 's/^v6_router_rule=//p' "$STATE" 2>/dev/null | tail -n 1)" = "1" ]; then
		echo "路由器 IPv6 出口: 经 $WG_IF 默认路由（主表 metric $(sed -n 's/^v6_main_default_metric=//p' "$STATE" 2>/dev/null | tail -n 1)，非隧道 LAN IPv6 回退 table 319）"
	else
		echo "路由器 IPv6 出口: 未启用（AllowedIPs 无 IPv6 路由）"
	fi
	echo "DNS 模式: $(sed -n 's/^dns_mode=//p' "$STATE" 2>/dev/null | tail -n 1)（conf=使用配置 DNS / keep=保持路由器 DNS）"
	echo "DNS 主机路由: $(sed -n 's/^dns=//p' "$STATE" 2>/dev/null | tail -n 1)"
fi

if [ -f "$DNS_CONF" ]; then
	echo "dnsmasq RA 配置: 已写入 /jffs/configs/dnsmasq.d/wglite.conf"
else
	echo "dnsmasq RA 配置: 未修改"
fi
if [ -L /jffs/scripts/dnsmasq.postconf ] && [ "$(readlink /jffs/scripts/dnsmasq.postconf 2>/dev/null)" = "/koolshare/wglite/dnsmasq.postconf" ]; then
	echo "dnsmasq DNS 上游: 已由 wglite postconf 接管（仅配置内 DNS）"
else
	echo "dnsmasq DNS 上游: 保持系统设置"
fi

if [ -f /tmp/wglite/ra.pid ]; then
	ra_pid="$(cat /tmp/wglite/ra.pid 2>/dev/null)"
	if [ -n "$ra_pid" ] && kill -0 "$ra_pid" 2>/dev/null; then
		echo "旧 IPv6 前缀弃用: 运行中（设备自动改用隧道前缀）"
	fi
fi
if [ -f /tmp/wglite/state ] && [ -n "$(sed -n 's/^lan6=//p' /tmp/wglite/state 2>/dev/null | tail -n 1)" ]; then
	if [ -z "$(pidof 6relayd 2>/dev/null)" ]; then
		echo "系统 IPv6 中继(6relayd): 已暂停（避免旧 ISP 前缀/ DNS 干扰隧道）"
	fi
fi

if [ -f /tmp/wglite/daemon.log ] && [ ! -S "/var/run/wireguard/$WG_IF.sock" ]; then
	last="$(tail -n 3 /tmp/wglite/daemon.log 2>/dev/null | tr '\n' ' ')"
	[ -n "$last" ] && echo "最近守护进程日志: $last"
fi
if [ -f /tmp/wglite/boot.log ]; then
	lastboot="$(tail -n 1 /tmp/wglite/boot.log 2>/dev/null)"
	[ -n "$lastboot" ] && echo "最近启动日志: $lastboot"
fi

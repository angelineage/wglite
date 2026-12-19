#! /bin/sh
# wglite - standalone pure WireGuard client for Koolshare Merlin 380 (R6300v2 / armv7l)

alias echo_date='echo 【$(TZ=UTC-8 date -R +%Y年%m月%d日\ %X)】:'

# 判断路由架构
case $(uname -m) in
	armv7l)
		echo_date 固件平台【koolshare merlin armv7l】符合安装要求，开始安装 wglite 插件！
	;;
	*)
		echo_date 本插件适用于 koolshare merlin armv7l 固件平台，你的平台"$(uname -m)"不能安装！
		echo_date 退出安装！
		exit 1
	;;
esac

# 停止旧实例并清理旧文件（保留 dbus 配置，便于升级）
if [ -f /koolshare/scripts/wglite_config.sh ]; then
	echo_date 停止现有 wglite 服务...
	sh /koolshare/scripts/wglite_config.sh stop >/dev/null 2>&1
fi

rm -f /koolshare/bin/wireguard-go /koolshare/bin/wgctl /koolshare/bin/ra-deprecate
rm -f /koolshare/scripts/wglite_*.sh /koolshare/scripts/uninstall_wglite.sh
rm -f /koolshare/webs/Module_wglite.asp
rm -f /koolshare/res/icon-wglite.png
rm -rf /koolshare/wglite
rm -f /jffs/configs/dnsmasq.d/wglite.conf
if [ -L /jffs/scripts/dnsmasq.postconf ] && [ "$(readlink /jffs/scripts/dnsmasq.postconf 2>/dev/null)" = "/koolshare/wglite/dnsmasq.postconf" ]; then
	rm -f /jffs/scripts/dnsmasq.postconf
fi

# 解压安装包（由软件中心解压到 /tmp/wglite，或手动 tar 解压）
if [ ! -f /tmp/wglite/install.sh ]; then
	echo_date 找不到安装文件 /tmp/wglite/install.sh，安装失败！
	exit 1
fi

echo_date 复制二进制文件...
mkdir -p /koolshare/bin /koolshare/scripts /koolshare/webs /koolshare/res /koolshare/wglite
cp -f /tmp/wglite/bin/wireguard-go /koolshare/bin/wireguard-go
cp -f /tmp/wglite/bin/wgctl /koolshare/bin/wgctl
cp -f /tmp/wglite/bin/ra-deprecate /koolshare/bin/ra-deprecate
chmod 755 /koolshare/bin/wireguard-go /koolshare/bin/wgctl /koolshare/bin/ra-deprecate

echo_date 复制脚本与页面文件...
cp -f /tmp/wglite/scripts/wglite_config.sh /koolshare/scripts/wglite_config.sh
cp -f /tmp/wglite/scripts/wglite_status.sh /koolshare/scripts/wglite_status.sh
cp -f /tmp/wglite/scripts/wglite_page_status.sh /koolshare/scripts/wglite_page_status.sh
cp -f /tmp/wglite/scripts/wglite_boot.sh /koolshare/scripts/wglite_boot.sh
cp -f /tmp/wglite/scripts/wglite_watchdog.sh /koolshare/scripts/wglite_watchdog.sh
cp -f /tmp/wglite/scripts/wglite_probe.sh /koolshare/scripts/wglite_probe.sh
chmod 755 /koolshare/scripts/wglite_config.sh /koolshare/scripts/wglite_status.sh /koolshare/scripts/wglite_page_status.sh /koolshare/scripts/wglite_boot.sh /koolshare/scripts/wglite_watchdog.sh /koolshare/scripts/wglite_probe.sh
cp -f /tmp/wglite/scripts/wglite_dnsmasq_postconf.sh /koolshare/wglite/dnsmasq.postconf
chmod 755 /koolshare/wglite/dnsmasq.postconf
cp -f /tmp/wglite/install.sh /koolshare/scripts/wglite_install.sh
cp -f /tmp/wglite/uninstall.sh /koolshare/scripts/uninstall_wglite.sh
chmod 755 /koolshare/scripts/wglite_install.sh /koolshare/scripts/uninstall_wglite.sh
cp -f /tmp/wglite/webs/Module_wglite.asp /koolshare/webs/Module_wglite.asp
chmod 644 /koolshare/webs/Module_wglite.asp
cp -f /tmp/wglite/res/icon-wglite.png /koolshare/res/icon-wglite.png
chmod 644 /koolshare/res/icon-wglite.png
cp -f /tmp/wglite/version /koolshare/wglite/version
CUR_VERSION=$(cat /koolshare/wglite/version)

# 开机自启 / 防火墙恢复钩子（注意只动带 wglite 的行）
echo_date 注册启动钩子...
mkdir -p /jffs/scripts
if [ ! -f /jffs/scripts/wan-start ]; then
	printf '#!/bin/sh\n' > /jffs/scripts/wan-start
fi
sed -i '/wglite_boot\.sh/d' /jffs/scripts/wan-start 2>/dev/null
echo "sh /koolshare/scripts/wglite_boot.sh" >> /jffs/scripts/wan-start
chmod 755 /jffs/scripts/wan-start

if [ ! -f /jffs/scripts/nat-start ]; then
	printf '#!/bin/sh\n' > /jffs/scripts/nat-start
fi
sed -i '/wglite_config\.sh nat-start/d' /jffs/scripts/nat-start 2>/dev/null
echo "sh /koolshare/scripts/wglite_config.sh nat-start" >> /jffs/scripts/nat-start
chmod 755 /jffs/scripts/nat-start

# dbus 默认值与软件中心注册
[ -z "$(dbus get wglite_basic_dns_mode 2>/dev/null)" ] && dbus set wglite_basic_dns_mode="conf"
dbus set wglite_basic_version_local="$CUR_VERSION"
dbus set softcenter_module_wglite_name="wglite"
dbus set softcenter_module_wglite_install="4"
dbus set softcenter_module_wglite_version="$CUR_VERSION"
dbus set softcenter_module_wglite_title="wglite"
dbus set softcenter_module_wglite_description="纯 WireGuard 客户端（用户态，支持 IPv4/IPv6）"
dbus set softcenter_module_wglite_home_url="Module_wglite.asp"

echo_date 清理安装包临时文件...
rm -rf /tmp/wglite /tmp/wg0.conf /tmp/wgctl >/dev/null 2>&1

if [ "$(dbus get wglite_basic_enable 2>/dev/null)" = "1" ]; then
	echo_date 检测到已启用，重新应用 wglite 配置...
	sh /koolshare/scripts/wglite_config.sh apply
fi
sh /koolshare/scripts/wglite_probe.sh >/dev/null 2>&1

echo_date wglite 插件安装成功！版本 $CUR_VERSION
echo_date 请到软件中心刷新页面，打开 WireGuard 插件配置 .conf 并启用。
exit 0

#! /bin/sh
# wglite uninstall script - only removes wglite files and keys; leaves XrayLite intact.

alias echo_date='echo 【$(TZ=UTC-8 date -R +%Y年%m月%d日\ %X)】:'

if [ -f /koolshare/scripts/wglite_config.sh ]; then
	echo_date 停止 wglite 服务并清理路由/防火墙...
	sh /koolshare/scripts/wglite_config.sh stop >/dev/null 2>&1
fi

# 清理残留的 dnsmasq 配置、接口与临时文件（只删除属于 wglite 的 postconf 软链）
rm -f /jffs/configs/dnsmasq.d/wglite.conf /jffs/configs/dnsmasq.d/wglite.conf.tmp
if [ -L /jffs/scripts/dnsmasq.postconf ] && [ "$(readlink /jffs/scripts/dnsmasq.postconf 2>/dev/null)" = "/koolshare/wglite/dnsmasq.postconf" ]; then
	rm -f /jffs/scripts/dnsmasq.postconf
	service restart_dnsmasq >/dev/null 2>&1
fi
rm -rf /tmp/wglite /tmp/wglite.lock /var/run/wireguard/wg0.sock

echo_date 删除 wglite 文件...
rm -f /koolshare/bin/wireguard-go /koolshare/bin/wgctl /koolshare/bin/ra-deprecate
rm -f /koolshare/scripts/wglite_config.sh /koolshare/scripts/wglite_status.sh
rm -f /koolshare/scripts/wglite_page_status.sh /koolshare/scripts/wglite_boot.sh /koolshare/scripts/wglite_watchdog.sh /koolshare/scripts/wglite_probe.sh
cru d wglite_wd >/dev/null 2>&1
cru d wglite_mon >/dev/null 2>&1
sed -i -e '/wglite_wd/d' -e '/wglite_mon/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
rm -f /koolshare/scripts/wglite_install.sh /koolshare/scripts/uninstall_wglite.sh
rm -f /koolshare/webs/Module_wglite.asp
rm -f /koolshare/res/icon-wglite.png
rm -rf /koolshare/wglite

echo_date 移除启动钩子...
sed -i '/wglite_boot\.sh/d' /jffs/scripts/wan-start 2>/dev/null
sed -i '/wglite_config\.sh nat-start/d' /jffs/scripts/nat-start 2>/dev/null

echo_date 清理 dbus 配置...
for key in $(dbus list wglite 2>/dev/null | cut -d= -f1); do
	dbus remove "$key"
done
for key in $(dbus list wglite_ 2>/dev/null | cut -d= -f1); do
	dbus remove "$key"
done
for key in $(dbus list softcenter_module_wglite 2>/dev/null | cut -d= -f1); do
	dbus remove "$key"
done

echo_date wglite 插件卸载完成！
exit 0

#!/bin/sh
# Called from /jffs/scripts/wan-start (background) to auto-start wglite at boot.
[ -f /koolshare/scripts/wglite_config.sh ] || exit 0
[ "$(dbus get wglite_basic_enable 2>/dev/null)" = "1" ] || exit 0
mkdir -p /tmp/wglite
sh /koolshare/scripts/wglite_config.sh boot >> /tmp/wglite/boot.log 2>&1 &
exit 0

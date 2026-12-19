#!/bin/sh
# Build wglite's wireguard-go for ARMv7 soft-float Linux (musl not required:
# wireguard-go is a static-pie-free pure Go binary with CGO_ENABLED=0).
# Usage:
#   ./build-arm.sh
# Env:
#   WG_SRC=/path/to/wireguard-go   reuse an existing checkout (optional)
#   TOOLCHAINS_DIR=/d/Documents/Buddy/toolchains
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
TOOLS=${TOOLCHAINS_DIR:-/d/Documents/Buddy/toolchains}
if [ -f "$TOOLS/env.sh" ]; then
	. "$TOOLS/env.sh"
fi
if [ -z "$WG_SRC" ]; then
	WG_SRC=$(mktemp -d 2>/dev/null || echo /tmp/wireguard-go-wglite)
	if [ ! -d "$WG_SRC/.git" ]; then
		git clone https://github.com/WireGuard/wireguard-go.git "$WG_SRC"
	fi
fi
if [ ! -d "$WG_SRC/.git" ]; then
	echo "WG_SRC is not a git checkout: $WG_SRC" >&2
	exit 1
fi
PIN=b3bc704ef0ee21a36298601a9e1e5ff90377ac52
CUR=$(git -C "$WG_SRC" rev-parse HEAD)
if [ "$CUR" != "$PIN" ]; then
	echo "note: $WG_SRC is at $CUR (expected $PIN)" >&2
fi
if ! grep -q legacySendBatchIO "$WG_SRC/conn/bind_std.go"; then
	git -C "$WG_SRC" apply --ignore-whitespace "$HERE/legacy-sendmmsg.patch"
fi
cd "$WG_SRC"
GOPROXY=${GOPROXY:-https://goproxy.cn,direct} GOSUMDB=${GOSUMDB:-sum.golang.google.cn} \
	CGO_ENABLED=0 GOOS=linux GOARCH=arm GOARM=5 \
	go build -trimpath -ldflags="-s -w" -o out/wireguard-go.arm5 .
ls -l out/wireguard-go.arm5
UPX=$(command -v upx 2>/dev/null || echo "$TOOLS/upx/upx394w/upx.exe")
cp -f out/wireguard-go.arm5 out/wireguard-go.upx
"$UPX" --lzma -9 -q out/wireguard-go.upx
ls -l out/wireguard-go.upx
DEST="$HERE/../../wglite/bin/wireguard-go"
mkdir -p "$(dirname "$DEST")"
cp -f out/wireguard-go.upx "$DEST"
echo "installed: $DEST"
md5sum "$DEST"

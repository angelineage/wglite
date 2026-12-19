#!/bin/sh
# Build wgctl for ARMv7 soft-float Linux (musl static), e.g. R6300v2.
# Usage:
#   ./build-arm.sh            # release binary -> target/armv7-unknown-linux-musleabi/release/wgctl
#   ./build-arm.sh --upx      # also create wgctl.upx via UPX 3.94 --lzma -9
set -e
cd "$(dirname "$0")"

TOOLS=${TOOLCHAINS_DIR:-/d/Documents/Buddy/toolchains}
if [ -d "$TOOLS" ]; then
	export PATH="$HOME/.cargo/bin:$TOOLS/zig/zig-x86_64-windows-0.17.1:$TOOLS/upx/upx394w:$PATH"
	if [ -f "$TOOLS/env.sh" ]; then
		. "$TOOLS/env.sh"
	fi
else
	export PATH="$HOME/.cargo/bin:$PATH"
fi

cargo build --release --target armv7-unknown-linux-musleabi
BIN=target/armv7-unknown-linux-musleabi/release/wgctl
ls -l "$BIN"

if [ "$1" = "--upx" ]; then
	UPX=$(command -v upx 2>/dev/null || echo "$TOOLS/upx/upx394w/upx.exe")
	UPXBIN=${BIN}.upx
	cp -f "$BIN" "$UPXBIN"
	"$UPX" --lzma -9 -q "$UPXBIN"
	ls -l "$UPXBIN"
fi

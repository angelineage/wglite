#!/bin/sh
# Build the tiny ARM static ra-deprecate helper with Zig.
set -e
cd "$(dirname "$0")"
ZIG="${ZIG:-/d/Documents/Buddy/toolchains/zig/zig-x86_64-windows-0.17.1/zig.exe}"
[ -x "$ZIG" ] || ZIG=zig
OUT="../../wglite/bin/ra-deprecate"
"$ZIG" cc -target arm-linux-musleabi -Os -static -s -o "$OUT" ra-deprecate.c
ls -l "$OUT"
md5sum "$OUT"

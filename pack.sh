#!/bin/sh
# Build the Koolshare software-center offline package wglite.tar.gz.
# Layout matches xraylite: archive root is a single "wglite/" directory.
set -e
cd "$(dirname "$0")"
rm -f wglite.tar.gz
tar --owner=0 --group=0 --numeric-owner -czf wglite.tar.gz wglite
ls -l wglite.tar.gz
md5sum wglite.tar.gz

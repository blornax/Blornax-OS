#!/bin/sh
# Rasterise branding/wallpaper.svg to the PNG shipped in the image.
# gdk-pixbuf in the image has no SVG loader (no librsvg), so XFCE/GNOME need PNG.
# Needs rsvg-convert, or falls back to headless Chrome/Chromium.
set -e
cd "$(dirname "$0")"
OUT=../config/includes.chroot/usr/share/blornaxos/wallpaper.png
python3 -I render.py
if command -v rsvg-convert >/dev/null; then
	rsvg-convert -w 1920 -h 1080 wallpaper.svg -o "$OUT"
else
	CHROME="$(command -v chromium || command -v google-chrome)"
	"$CHROME" --headless=new --disable-gpu --no-sandbox --hide-scrollbars \
		--window-size=1920,1080 --screenshot="$PWD/$OUT" "file://$PWD/wallpaper.svg" >/dev/null 2>&1
fi
echo "wrote $OUT"

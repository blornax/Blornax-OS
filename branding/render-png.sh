#!/bin/sh
# Rasterise the branding SVGs to the PNGs shipped in the image.
# gdk-pixbuf in the image has no SVG loader (no librsvg), so XFCE/GNOME need PNG.
# Needs rsvg-convert, or falls back to headless Chrome/Chromium.
set -e
cd "$(dirname "$0")"
DEST=../config/includes.chroot/usr/share/blornaxos
python3 -I render.py

# png SVG OUT WIDTH HEIGHT  (transparent where the SVG has no background)
png() {
	if command -v rsvg-convert >/dev/null; then
		rsvg-convert -w "$3" -h "$4" "$1" -o "$2"
	else
		CHROME="$(command -v chromium || command -v google-chrome)"
		"$CHROME" --headless=new --disable-gpu --no-sandbox --hide-scrollbars \
			--default-background-color=00000000 \
			--window-size="$3,$4" --screenshot="$PWD/$2" "file://$PWD/$1" >/dev/null 2>&1
	fi
	echo "wrote $2"
}

png wallpaper.svg "$DEST/wallpaper.png" 1920 1080
png avatar.svg    "$DEST/avatar.png"    256 256
# GDM shows the logo 48 px high (times the display scale); render it larger.
W=$(sed -n 's/.*viewBox="0 0 \([0-9]*\) \([0-9]*\)".*/\1/p' gdm-logo.svg)
H=$(sed -n 's/.*viewBox="0 0 \([0-9]*\) \([0-9]*\)".*/\2/p' gdm-logo.svg)
png gdm-logo.svg  "$DEST/gdm-logo.png"  "$W" "$H"

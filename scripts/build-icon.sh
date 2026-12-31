#!/bin/sh
# Regenerates packaging/AppIcon.icns from packaging/icon.svg. Only needed after changing the SVG.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/AppIcon.iconset"

# Draws the SVG at its final size, so that small icons stay sharp.
draw() {
    sed "s/width=\"1024\" height=\"1024\" viewBox/width=\"$1\" height=\"$1\" viewBox/" packaging/icon.svg > "$work/icon.svg"
    sips -s format png "$work/icon.svg" --out "$work/AppIcon.iconset/icon_$2.png" > /dev/null
}

for size in 16 32 128 256 512; do
    draw "$size" "${size}x$size"
    draw $((size * 2)) "${size}x$size@2x"
done
iconutil --convert icns --output packaging/AppIcon.icns "$work/AppIcon.iconset"
echo "Wrote packaging/AppIcon.icns"

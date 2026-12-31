#!/bin/sh
# Turns the key drawn by scripts/shots.sh into bridge/AppIcon.icns. Run it after changing the key.
set -eu
cd "$(dirname "$0")/.."
set_dir=build/AppIcon.iconset
rm -rf "$set_dir" && mkdir -p "$set_dir"
# Apple's icon grid: an 824 pixel tile with 185 pixel corners inside 1024.
ffmpeg -nostdin -loglevel error -y -i build/shots/icon.png -vf "scale=824:824,format=rgba,geq=r='r(X,Y)':g='g(X,Y)':b='b(X,Y)':a='255*clip(185.5-hypot(max(abs(X-411.5)-226.5,0),max(abs(Y-411.5)-226.5,0)),0,1)',pad=1024:1024:100:100:color=black@0" -frames:v 1 build/icon-1024.png
for size in 16 32 128 256 512; do
  sips -z $size $size build/icon-1024.png --out "$set_dir/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double build/icon-1024.png --out "$set_dir/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$set_dir" -o bridge/AppIcon.icns
echo "Wrote bridge/AppIcon.icns"

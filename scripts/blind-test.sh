#!/bin/sh
# Builds the blind test page at build/blind-test/index.html.
# Needs ffmpeg (to decode the Ogg recordings) and the pinned Blood compiler.
set -eu
cd "$(dirname "$0")/.."
out=build/blind-test
mkdir -p "$out/input"
for f in recordings/source/*.ogg; do
  ffmpeg -nostdin -loglevel error -y -i "$f" -ac 1 -ar 48000 -c:a pcm_s16le "$out/input/$(basename "${f%.ogg}").wav"
done
blood run --release -- "$out/input" blindtest/page.html "$out"
echo "Open $out/index.html"

#!/bin/sh
# Builds dist/Bloodclack.app and installs it as /Applications/Bloodclack.app. INSTALL=no only builds. Needs ffmpeg, Xcode's command line tools and the pinned compiler.
set -eu
cd "$(dirname "$0")/.."
# Built aside and swapped in at the end, so a running copy keeps its files until then.
app=build/next/Bloodclack.app
out=dist/Bloodclack.app
installed=/Applications/Bloodclack.app
input=build/recordings

mkdir -p "$input"
for f in recordings/source/*; do
  name=$(basename "$f")
  ffmpeg -nostdin -loglevel error -y -i "$f" -ac 1 -ar 48000 -c:a pcm_s24le "$input/${name%.*}.wav"
done

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
blood run bloodclack.library.main --release -- "$input" "$app/Contents/Resources/switches"
blood build bloodclack.app.main --release -o "$app/Contents/MacOS/Bloodclack"
cp bridge/Info.plist "$app/Contents/Info.plist"
cp bridge/AppIcon.icns "$app/Contents/Resources/"
cp recordings/SOURCES.md LICENSE "$app/Contents/Resources/"
# Ad-hoc by default. macOS then forgets the Input Monitoring permission after each rebuild.
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
mkdir -p dist
rm -rf "$out"
mv "$app" "$out"
if [ "${INSTALL:-yes}" = no ]; then
  echo "Built $out"
  exit
fi
# An interrupted run can leave this behind, and ditto would merge into it.
rm -rf "$installed.next"
ditto "$out" "$installed.next"
rm -rf "$installed"
mv "$installed.next" "$installed"
echo "Built $out and installed $installed"

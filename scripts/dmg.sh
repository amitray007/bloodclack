#!/bin/sh
# Builds the app and packs it as dist/Bloodclack-<version>.dmg, with its checksum beside it. Installs and publishes nothing.
set -eu
cd "$(dirname "$0")/.."
INSTALL=no sh scripts/app.sh
app=dist/Bloodclack.app
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
dmg=Bloodclack-$version.dmg
# Outside the repo: the compiler refuses a package tree with the Applications link in it.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

ditto "$app" "$stage/Bloodclack.app"
ln -s /Applications "$stage/Applications"
rm -f "dist/$dmg" "dist/$dmg.sha256"
hdiutil create -quiet -volname Bloodclack -srcfolder "$stage" -fs HFS+ -format UDZO "dist/$dmg"
hdiutil verify -quiet "dist/$dmg"
cd dist
shasum -a 256 "$dmg" > "$dmg.sha256"
cat "$dmg.sha256"

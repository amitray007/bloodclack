#!/bin/sh
# Builds the blind test page at build/blind-test/index.html.
# Needs ffmpeg (to decode the recordings), the pinned Blood compiler, and wasm-ld.
set -eu
cd "$(dirname "$0")/.."
out=build/blind-test
mkdir -p "$out/input"

if [ -z "${BLOOD_WASM_LD:-}" ] && ! command -v wasm-ld >/dev/null; then
  # Rust toolchains ship wasm-ld.
  BLOOD_WASM_LD=$(find "$(rustc --print sysroot 2>/dev/null || echo /nonexistent)" -name wasm-ld -path '*gcc-ld*' 2>/dev/null | head -1)
  [ -n "$BLOOD_WASM_LD" ] || { echo "wasm-ld not found: brew install lld, or set BLOOD_WASM_LD" >&2; exit 1; }
  export BLOOD_WASM_LD
fi

for f in recordings/source/*; do
  name=$(basename "$f")
  ffmpeg -nostdin -loglevel error -y -i "$f" -ac 1 -ar 48000 -c:a pcm_s24le "$out/input/${name%.*}.wav"
done
blood build bloodclack.web --release --target wasm32-unknown-unknown --emit cdylib -o "$out/engine.wasm"
blood run bloodclack.blindtest.main --release -- "$out/input" blindtest/page.html "$out/engine.wasm" "$out"
echo "Open $out/index.html"

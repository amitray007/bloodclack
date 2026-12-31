#!/bin/sh
# Draws every state of the window into build/shots/ without opening it. Run scripts/app.sh first.
set -eu
cd "$(dirname "$0")/.."
blood run bloodclack.shots.main --release -- dist/Bloodclack.app/Contents/Resources/switches build/shots
echo "Drawn into build/shots"

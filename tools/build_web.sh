#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
godot_bin=${GODOT:-godot}
output=build/web

mkdir -p "$output"
"$godot_bin" --headless --path . --editor --import --quit
"$godot_bin" --headless --path . --export-release Web "$output/index.html"
cp web/bunker-cover.webp "$output/bunker-cover.webp"
gzip -n -6 -c "$output/index.wasm" > "$output/engine.bin.tmp"
mv "$output/engine.bin.tmp" "$output/engine.bin"

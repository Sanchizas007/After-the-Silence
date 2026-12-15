#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
godot_bin=${GODOT:-godot}
output=build/web

python3 tools/check_localization.py
mkdir -p "$output"
"$godot_bin" --headless --path . --editor --import --quit
"$godot_bin" --headless --path . --export-release Web "$output/index.html"
"$godot_bin" --headless --path . --script tools/level_packs.gd
# Run outside the project so that loose source files cannot hide a missing
# asset or an accidental dependency on a later level.
root=$PWD
(
	cd "$output"
	"$godot_bin" --headless --main-pack "$PWD/index.pck" --script "$root/tests/packs_smoke.gd" -- "$PWD"
)
cp web/bunker-cover.webp "$output/bunker-cover.webp"
gzip -n -6 -c "$output/index.wasm" > "$output/engine.bin.tmp"
mv "$output/engine.bin.tmp" "$output/engine.bin"

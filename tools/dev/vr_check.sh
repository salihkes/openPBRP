#!/usr/bin/env bash
# Exports the client around the VR check page and drives it in Chrome, without and with a headset.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-/Applications/Godot 4.9 dev1.app/Contents/MacOS/Godot}"
python="$root/.venv/bin/python"
# Kept between runs when given as the first argument, so the emulator is fetched only once.
work="${1:-$(mktemp -d)}"
page="res://tests/xr/web/check.tscn"
# The Immersive Web Emulation Runtime: a headset and its controllers emulated inside the page.
emulator="https://cdn.jsdelivr.net/npm/iwer@2.10.0/build/iwer.min.js"

mkdir -p "$work/client/content" "$work/web" "$work/out"
rsync -a --delete --exclude .godot --exclude content --exclude addons --exclude tools \
	"$root/client/" "$work/client/"
rsync -a "$root/client/content/countryball" "$root/client/content/xr" "$work/client/content/"
cp "$root/client/content/catalog.json" "$work/client/content/"
rsync -a --delete "$root/web/shell" "$work/web/"
sed -i.bak "s|^run/main_scene=.*|run/main_scene=\"$page\"|" "$work/client/project.godot"
sed -i.bak 's|^exclude_filter=.*|exclude_filter=""|' "$work/client/export_presets.cfg"

"$godot" --headless --path "$work/client" --import > "$work/import.log" 2>&1 || true
"$godot" --headless --path "$work/client" --export-release Web "$work/out/index.html" \
	> "$work/export.log" 2>&1
cp "$work/web/shell/boot.js" "$work/web/shell/haptics.js" "$work/web/shell/shell.css" "$work/out/"
if [ ! -s "$work/emulator.js" ]; then
	curl -sL --max-time 60 -o "$work/emulator.js" "$emulator"
fi

"$python" "$root/tools/dev/vr_check.py" "$work/out"
"$python" "$root/tools/dev/vr_check.py" "$work/out" --emulator "$work/emulator.js"

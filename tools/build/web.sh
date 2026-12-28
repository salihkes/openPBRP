#!/usr/bin/env bash
# Exports the small web client into web/play and compresses it for serving.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-/Applications/Godot 4.9 dev1.app/Contents/MacOS/Godot}"
out="$root/web/play"

rm -rf "$out"
mkdir -p "$out"
"$root/.venv/bin/python" "$root/tools/build/build_id.py"
"$godot" --headless --path "$root/client" --import
"$godot" --headless --path "$root/client" --export-release Web "$out/index.html"
cp "$root/web/shell/boot.js" "$root/web/shell/haptics.js" "$root/web/shell/web_input.js" \
	"$root/web/shell/content_store.js" "$root/web/shell/shell.css" "$out/"
"$root/.venv/bin/python" "$root/tools/build/build_id.py" --page
for kind in wasm js pck html css; do
	find "$out" -type f -name "*.$kind" -exec gzip -9 -k -f {} \;
done
du -sh "$out"
ls -la "$out"

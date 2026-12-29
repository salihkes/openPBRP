#!/usr/bin/env bash
# Builds the content packs into server/assets, signs their manifest and compresses them to send.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-/Applications/Godot 4.9 dev1.app/Contents/MacOS/Godot}"

"$godot" --headless --path "$root/client" --import
"$godot" --headless --path "$root/client" --script res://tools/build_packs.gd
if [ -f "$root/server/config/servers.json" ]; then
	(cd "$root" && .venv/bin/python -m tools.build.worlds)
else
	"$root/.venv/bin/python" "$root/tools/build/sign_manifest.py"
fi
"$root/.venv/bin/python" "$root/tools/build/compress_packs.py"

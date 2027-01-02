#!/usr/bin/env bash
# Builds the content packs into server/assets, signs their manifest and compresses them to send.
set -euo pipefail

# packs.sh                        every pack, every server's manifest
# packs.sh --only=a,b SERVER...   those packs alone, and the manifests of those servers alone

# packs.sh --take=ID=/PATH.pck --homes=a/,b/ SERVER...
#                                 a pack another game built, as it is, and no pack built here

# packs.sh --take=ID=/PATH.pck --homes=a/,b/ --beside=OTHER SERVER...
#                                 a pack that may share folders with OTHER, of the same game

root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-/Applications/Godot 4.9 dev1.app/Contents/MacOS/Godot}"
chosen=()
servers=()

for argument in "$@"; do
	case "$argument" in
		--only=*|--take=*|--homes=*|--beside=*) chosen+=("$argument") ;;
		*) servers+=("$argument") ;;
	esac
done

"$godot" --headless --path "$root/client" --import
"$godot" --headless --path "$root/client" --script res://tools/build_packs.gd -- \
	${chosen[@]+"${chosen[@]}"}
if [ -f "$root/server/config/servers.json" ]; then
	(cd "$root" && .venv/bin/python -m tools.build.worlds ${servers[@]+"${servers[@]}"})
else
	"$root/.venv/bin/python" "$root/tools/build/sign_manifest.py"
fi
"$root/.venv/bin/python" "$root/tools/build/compress_packs.py"
# Last, so that nothing scrolls it away: a visitor's pack older than the game it came from.
(cd "$root" && .venv/bin/python -m tools.build.visitor_sources ${servers[@]+"${servers[@]}"})

#!/usr/bin/env bash
# Bakes the scenes a table names into a map's districts in client/content: districts.sh <table>.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-/Applications/Godot 4.9 dev1.app/Contents/MacOS/Godot}"
python="$root/.venv/bin/python"
table="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
work="${DISTRICTS_WORK:-$root/output/districts}"
read_project='import json, sys; print(json.load(open(sys.argv[1]))["project"])'
source_project="$("$python" -c "$read_project" "$table")"

mkdir -p "$work/raw" "$work/plan"
"$godot" --headless --path "$source_project" --script "$root/client/tools/districts_export.gd" \
	-- "$table" "$work/raw"
"$python" "$root/tools/bake/districts.py" "$table" "$work/raw" "$work/plan"
"$godot" --headless --path "$root/client" --script res://tools/districts_import.gd -- "$work/plan"

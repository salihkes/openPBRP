#!/usr/bin/env bash
# Runs the server tests and every client test that needs no window. Prints what failed.
set -uo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-/Applications/Godot 4.9 dev1.app/Contents/MacOS/Godot}"
# This one compares what the renderer draws, so it needs a window; run it by hand.
windowed="test_weather_chart.gd"
failed=""

# What a test needs beyond a plain headless run: the editor, or an argument of its own.
flags_for() {
	case "$1" in
		test_editor_round_trip.gd) echo "--editor" ;;
	esac
}

arguments_for() {
	case "$1" in
		test_front_end.gd) echo "-- --vr-sim" ;;
	esac
}

run_test() {
	local name path said
	name="$(basename "$1")"
	path="res://tests/$(basename "$(dirname "$1")")/$name"
	# shellcheck disable=SC2046
	said="$("$godot" --headless $(flags_for "$name") --path "$root/client" --script "$path" \
		$(arguments_for "$name") 2>&1)" || failed="$failed $path"
	grep ': skipped, ' <<< "$said" || true
}

"$root/tools/dev/check_server.sh" || failed="$failed server"

"$godot" --headless --path "$root/client" --import > /dev/null 2>&1
for test in "$root"/client/tests/*/test_*.gd; do
	case " $windowed " in *" $(basename "$test") "*) continue ;; esac
	run_test "$test"
done

if [ -n "$failed" ]; then
	echo "FAILED:$failed"
	exit 1
fi
echo "all checks passed"

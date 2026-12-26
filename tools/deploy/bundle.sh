#!/usr/bin/env bash
# Packs what the server machine needs into output/deploy/opbrp.tar.gz, after tools/build/all.sh.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
out="$root/output/deploy"
stage="$out/opbrp"

for needed in web/play/index.html server/assets/manifest.json server/assets/manifest.sig; do
	if [ ! -f "$root/$needed" ]; then
		echo "missing $needed: run tools/build/all.sh first" >&2
		exit 1
	fi
done

rm -rf "$out"
mkdir -p "$stage/web"
rsync -a --exclude '__pycache__' --exclude '/server/data' --exclude '/server/tests' \
	--exclude '/server/config/server.json' --exclude '/server/config/*.pem' \
	"$root/server" "$stage/"
rsync -a "$root/web/play" "$stage/web/"
rsync -a "$root/protocol" "$stage/"
cp "$root"/tools/deploy/windows/* "$stage/"
# COPYFILE_DISABLE keeps macOS from adding its own ._ files to the archive.
COPYFILE_DISABLE=1 tar -czf "$out/opbrp.tar.gz" -C "$out" opbrp
rm -rf "$stage"
du -sh "$out/opbrp.tar.gz"

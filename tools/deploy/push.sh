#!/usr/bin/env bash
# Uploads the bundle to the Windows server named in .env and restarts the game there.
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
bundle="$root/output/deploy/opbrp.tar.gz"
folder='C:\OpenPBRP'
stop_seconds=8

# .env holds ipaddress and username lines, and may set folder; sign-in is by SSH key.
set -a
. "$root/.env"
set +a
host="$username@$ipaddress"

if [ ! -f "$bundle" ]; then
	echo "missing $bundle: run tools/deploy/bundle.sh first" >&2
	exit 1
fi
ssh -o BatchMode=yes "$host" "New-Item -ItemType Directory -Force $folder | Out-Null"
scp -q "$bundle" "$host:${folder//\\//}/opbrp.tar.gz"
stop="if (Test-Path stop.bat) { cmd /c stop.bat; Start-Sleep -Seconds $stop_seconds }"
unpack="tar -xzf opbrp.tar.gz --strip-components 1; Remove-Item opbrp.tar.gz"
install="powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1"
ssh -o BatchMode=yes "$host" "cd $folder; $stop; $unpack; $install; cmd /c start.bat"

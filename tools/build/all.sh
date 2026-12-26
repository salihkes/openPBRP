#!/usr/bin/env bash
# Builds everything the server serves: content packs first, then the web client.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
"$here/packs.sh"
"$here/web.sh"

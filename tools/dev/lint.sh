#!/usr/bin/env bash
# Checks the code against docs/CODING_STYLE.md: gdlint, ruff and the project's own style report.
set -uo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
tools="$root/.venv/bin"
status=0

cd "$root" || exit 1
"$tools/gdlint" client/src client/plugins client/tools client/tests client/addons || status=1
"$tools/ruff" check server tools || status=1
"$tools/python" tools/dev/style.py --summary || status=1
exit $status

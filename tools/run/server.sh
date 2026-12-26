#!/bin/sh
# Starts the game server from the project root.
cd "$(dirname "$0")/../.." && exec .venv/bin/python -m server.main "$@"

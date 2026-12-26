#!/bin/sh
# Runs the server tests from the project root.
cd "$(dirname "$0")/../.." && exec .venv/bin/python -m unittest discover -s server/tests -t . "$@"

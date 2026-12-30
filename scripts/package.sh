#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python="${PYTHON:-python3}"
"$python" -c 'import sys; sys.exit(0 if sys.version_info >= (3,11) else "DMG packaging requires Python 3.11+")'
tools="$PWD/.build/dmg-tools"
if [[ ! -x "$tools/bin/python" ]]; then
    "$python" -m venv "$tools"
fi
"$tools/bin/python" -m pip install --disable-pip-version-check --only-binary=:all: \
    --require-hashes -r scripts/dmg/requirements.txt
exec "$tools/bin/python" scripts/dmg/package.py "$@"

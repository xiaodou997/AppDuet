#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! xcrun notarytool history -p "${APPDUET_NOTARY_PROFILE:-AppDuet}" -f json > /dev/null 2>&1; then
    ./scripts/setup-notary.command
fi
exec ./scripts/release.sh publish

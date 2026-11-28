#!/usr/bin/env bash
# Copies the addon (the .toc and .lua files at the repo root) into the game's AddOns folder.
# Only ever writes inside <AddOns>/RollRoster/. Stale .toc/.lua files there are removed.
#
# Usage: ./scripts/deploy.sh
# Override the AddOns folder: ROLLROSTER_ADDONS_DIR="/mnt/d/.../Interface/AddOns" ./scripts/deploy.sh
set -euo pipefail

ADDONS_DIR="${ROLLROSTER_ADDONS_DIR:-/mnt/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TARGET="$ADDONS_DIR/RollRoster"

if [ ! -d "$ADDONS_DIR" ]; then
    echo "AddOns folder not found: $ADDONS_DIR" >&2
    exit 1
fi

mkdir -p "$TARGET"
rsync -rt --delete \
    --include='/*.toc' --include='/*.lua' --exclude='*' \
    "$REPO_DIR/" "$TARGET/"

echo "Deployed to $TARGET:"
ls -1 "$TARGET"

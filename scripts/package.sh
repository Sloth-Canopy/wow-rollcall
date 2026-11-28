#!/usr/bin/env bash
# Builds the zip to upload to CurseForge: dist/LootCall-<version>.zip, holding one
# LootCall/ folder with the .toc and .lua files (plus LICENSE and README.md if present).
#
# Usage: ./scripts/package.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="$(sed -n 's/^## Version: *//p' "$REPO_DIR/LootCall.toc" | tr -d '\r')"
if [ -z "$VERSION" ]; then
    echo "No '## Version:' line in LootCall.toc" >&2
    exit 1
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/LootCall" "$REPO_DIR/dist"
cp "$REPO_DIR"/*.toc "$REPO_DIR"/*.lua "$STAGE/LootCall/"
for extra in LICENSE README.md; do
    if [ -f "$REPO_DIR/$extra" ]; then cp "$REPO_DIR/$extra" "$STAGE/LootCall/"; fi
done

ZIP="$REPO_DIR/dist/LootCall-$VERSION.zip"
rm -f "$ZIP"
(cd "$STAGE" && python3 -m zipfile -c "$ZIP" LootCall)

echo "Built $ZIP:"
python3 -m zipfile -l "$ZIP"

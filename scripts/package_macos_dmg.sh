#!/bin/bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FLUTTER_BIN="${FLUTTER_BIN:-flutter}"
APP_PATH="$PROJECT_ROOT/build/macos/Build/Products/Release/media_saver.app"
STAGING="$PROJECT_ROOT/work/macos-dmg-stage"
OUTPUT="$PROJECT_ROOT/outputs/Media-Saver-macOS.dmg"

cd "$PROJECT_ROOT"
"$FLUTTER_BIN" pub get
"$FLUTTER_BIN" build macos --release

if [[ ! -d "$APP_PATH" ]]; then
  echo "Release app not found at: $APP_PATH" >&2
  exit 1
fi

rm -rf "$STAGING"
mkdir -p "$STAGING" "$PROJECT_ROOT/outputs"
ditto "$APP_PATH" "$STAGING/Media Saver.app"
ln -s /Applications "$STAGING/Applications"
hdiutil create \
  -volname "Media Saver" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$OUTPUT"

echo "Created $OUTPUT"

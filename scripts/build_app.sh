#!/usr/bin/env bash
set -euo pipefail

CONFIG="${1:-debug}"
if [[ "$CONFIG" != "debug" && "$CONFIG" != "release" ]]; then
    echo "Usage: $0 [debug|release]"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

echo "Building VolumeMixer ($CONFIG)..."
swift build -c "$CONFIG"

APP_DIR="$ROOT_DIR/build/Volume Mixer.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
BINARY_SRC="$ROOT_DIR/.build/$CONFIG/VolumeMixer"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"

cp "$BINARY_SRC" "$MACOS_DIR/VolumeMixer"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"

echo "Signing app bundle..."
codesign --force --deep --sign - "$APP_DIR"

echo ""
echo "Build complete: $APP_DIR"
echo "Run with: open \"$APP_DIR\""

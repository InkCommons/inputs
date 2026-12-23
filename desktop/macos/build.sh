#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
OUT="${INKCOMMONS_BUILD_DIR:-$ROOT/desktop/macos/build}"
APP="$OUT/InkCommons Handwriting.app"
HELPER="$APP/Contents/Helpers/InkCommons Export.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/recognizer"
mkdir -p "$HELPER/Contents/MacOS"
cmp "$ROOT/android/app/src/main/assets/mathml-sanitize.mjs" "$ROOT/desktop/macos/MathEditor/mathml-sanitize.mjs"
mkdir -p "$APP/Contents/Resources/math-editor"
cp -R "$ROOT/desktop/macos/MathEditor/." "$APP/Contents/Resources/math-editor/"
cp "$ROOT/desktop/macos/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/desktop/macos/ExportHelper/Info.plist" "$HELPER/Contents/Info.plist"
sh "$ROOT/desktop/macos/stage-reader.sh" "$APP/Contents/Resources/recognizer"
swiftc -swift-version 5 -O -framework AppKit -framework InputMethodKit -framework WebKit -framework Network -framework Carbon \
  "$ROOT"/desktop/macos/Sources/*.swift -o "$APP/Contents/MacOS/InkCommonsInput"
swiftc -swift-version 5 -O -framework AppKit "$ROOT/desktop/macos/ExportHelper/main.swift" -o "$HELPER/Contents/MacOS/InkCommonsExport"
codesign --force --sign - "$HELPER" >/dev/null
codesign --force --sign - "$APP" >/dev/null
printf 'Built %s\n' "$APP"

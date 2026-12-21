#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
OUT="${INKCOMMONS_BUILD_DIR:-$ROOT/desktop/macos/build}"
APP="$OUT/InkCommons Handwriting.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/recognizer"
cp "$ROOT/desktop/macos/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/android/app/src/main/assets/engine.html" "$ROOT/android/app/src/main/assets/engine.js" \
   "$ROOT/android/app/src/main/assets/rulings.mjs" "$ROOT/prototype/worker.js" "$APP/Contents/Resources/recognizer/"
cp "$ROOT/android/app/src/main/assets/RULINGS-LICENSE.txt" "$APP/Contents/Resources/recognizer/"
swiftc -swift-version 5 -O -framework AppKit -framework InputMethodKit -framework WebKit -framework Network \
  "$ROOT"/desktop/macos/Sources/*.swift -o "$APP/Contents/MacOS/InkCommonsInput"
codesign --force --sign - "$APP" >/dev/null
printf 'Built %s\n' "$APP"

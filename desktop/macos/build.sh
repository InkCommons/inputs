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
cp "$ROOT/android/app/src/main/assets/engine.html" "$ROOT/android/app/src/main/assets/engine.js" \
   "$ROOT/android/app/src/main/assets/rulings.mjs" "$ROOT/android/app/src/main/assets/mathml-sanitize.mjs" "$ROOT/prototype/worker.js" "$ROOT/prototype/mixed-reading.mjs" "$APP/Contents/Resources/recognizer/"
cp "$ROOT/android/app/src/main/assets/RULINGS-LICENSE.txt" "$APP/Contents/Resources/recognizer/"
RECOGNIZER="$APP/Contents/Resources/recognizer"
for asset in model.js math.mjs recognizer.mjs math.wasm recognizer.wasm; do
  if [ -n "${INKCOMMONS_RECOGNIZER_DIR:-}" ]; then
    cp "$INKCOMMONS_RECOGNIZER_DIR/$asset" "$RECOGNIZER/$asset"
  else
    rm -f "$RECOGNIZER/$asset"
  fi
done
if [ -n "${INKCOMMONS_RECOGNIZER_DIR:-}" ]; then
  sed 's#https://inkcommons\.github\.io/recognition/demo/model\.js#./model.js#' \
    "$ROOT/prototype/worker.js" > "$RECOGNIZER/worker.js"
  grep -Fq "import('./model.js')" "$RECOGNIZER/worker.js"
fi
swiftc -swift-version 5 -O -framework AppKit -framework InputMethodKit -framework WebKit -framework Network -framework Carbon \
  "$ROOT"/desktop/macos/Sources/*.swift -o "$APP/Contents/MacOS/InkCommonsInput"
swiftc -swift-version 5 -O -framework AppKit "$ROOT/desktop/macos/ExportHelper/main.swift" -o "$HELPER/Contents/MacOS/InkCommonsExport"
codesign --force --sign - "$HELPER" >/dev/null
codesign --force --sign - "$APP" >/dev/null
printf 'Built %s\n' "$APP"

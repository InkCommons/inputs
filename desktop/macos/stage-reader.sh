#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
RECOGNIZER=${1:?Expected a recognizer staging directory}
test -d "$RECOGNIZER" && test ! -L "$RECOGNIZER" || exit 1
test "$(basename "$RECOGNIZER")" = recognizer
if [ -n "${INKCOMMONS_RECOGNIZER_DIR:-}" ]; then
  SOURCE=$(CDPATH= cd -- "$INKCOMMONS_RECOGNIZER_DIR" && pwd -P)
  DEST=$(CDPATH= cd -- "$RECOGNIZER" && pwd -P)
  test "$SOURCE" != "$DEST"
fi
cp "$ROOT/android/app/src/main/assets/engine.html" "$ROOT/android/app/src/main/assets/engine.js" \
   "$ROOT/android/app/src/main/assets/rulings.mjs" "$ROOT/android/app/src/main/assets/mathml-sanitize.mjs" "$ROOT/prototype/worker.js" "$ROOT/prototype/mixed-reading.mjs" "$RECOGNIZER/"
cp "$ROOT/android/app/src/main/assets/RULINGS-LICENSE.txt" "$RECOGNIZER/"
MODEL_ENTRY=model.js
case "${INKCOMMONS_SYSTEMS_PREVIEW:-0}" in
  0|1) ;;
  *) echo 'INKCOMMONS_SYSTEMS_PREVIEW must be 0 or 1' >&2; exit 1 ;;
esac
if [ "${INKCOMMONS_SYSTEMS_PREVIEW:-0}" = 1 ]; then
  : "${INKCOMMONS_RECOGNIZER_DIR:?Systems preview requires a trusted local reader}"
  cp "$INKCOMMONS_RECOGNIZER_DIR/math-279.wasm" "$INKCOMMONS_RECOGNIZER_DIR/system-rows.mjs" \
     "$ROOT/desktop/macos/systems.mjs" "$RECOGNIZER/"
  cp "$INKCOMMONS_RECOGNIZER_DIR/notices.txt" "$RECOGNIZER/systems-notices.txt"
  grep -Fq 'math-279.wasm' "$RECOGNIZER/systems-notices.txt"
  (cd "$RECOGNIZER" && printf '%s\n' \
    '94175d8709920f4cff25d580a2ea51ddd48caa3a4d892cfc74c5b96fce2f931c  math-279.wasm' \
    '0a8595e7b437b29426c3be88a7988b3d4f38e04340a15461b6b7012befc1447b  system-rows.mjs' | shasum -a 256 -c -)
  grep -Fq 'math-279.wasm' "$INKCOMMONS_RECOGNIZER_DIR/model.js"
  MODEL_ENTRY=systems.mjs
else
  rm -f "$RECOGNIZER/systems.mjs" "$RECOGNIZER/system-rows.mjs" "$RECOGNIZER/math-279.wasm" "$RECOGNIZER/systems-notices.txt"
fi
for asset in model.js math.mjs recognizer.mjs math.wasm recognizer.wasm; do
  if [ -n "${INKCOMMONS_RECOGNIZER_DIR:-}" ]; then
    cp "$INKCOMMONS_RECOGNIZER_DIR/$asset" "$RECOGNIZER/$asset"
  else
    rm -f "$RECOGNIZER/$asset"
  fi
done
if [ -n "${INKCOMMONS_RECOGNIZER_DIR:-}" ]; then
  sed "s#https://inkcommons\.github\.io/recognition/demo/model\.js#./$MODEL_ENTRY#" \
    "$ROOT/prototype/worker.js" > "$RECOGNIZER/worker.js"
  grep -Fq "import('./$MODEL_ENTRY')" "$RECOGNIZER/worker.js"
fi

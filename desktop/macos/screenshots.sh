#!/bin/sh
# Render only the isolated preview view; it never reads user handwriting.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
OUT="${INKCOMMONS_SCREENSHOT_DIR:-$ROOT/docs/screenshots}"
SCRATCH=$(mktemp -d -t inkcommons-screenshots)
trap 'rm -rf "$SCRATCH"' EXIT
mkdir -p "$OUT"
swiftc -swift-version 5 -framework AppKit -framework WebKit \
  "$ROOT/desktop/macos/Sources/PaperGeometry.swift" "$ROOT/desktop/macos/Sources/SheetNavigation.swift" \
  "$ROOT/desktop/macos/Sources/InputPreferences.swift" "$ROOT/desktop/macos/Sources/MathCandidateRow.swift" \
  "$ROOT/desktop/macos/Sources/InkEditingGestures.swift" "$ROOT/desktop/macos/Sources/InkSession.swift" \
  "$ROOT/desktop/macos/Sources/InkMLImport.swift" "$ROOT/desktop/macos/Sources/InkGestureDemo.swift" \
  "$ROOT/desktop/macos/Sources/InkSelection.swift" "$ROOT/desktop/macos/Sources/InkPanel.swift" "$ROOT/desktop/macos/Tests/SyntheticPreview.swift" \
  "$ROOT/desktop/macos/Tests/SyntheticScreenshots.swift" -o "$SCRATCH/inkcommons-screenshots"
"$SCRATCH/inkcommons-screenshots" "$ROOT/desktop/macos/Tests/fixtures/solve.json" \
  "$OUT/macos-writing-synthetic.png" "$OUT/macos-settings.png"

#!/bin/sh
# Network-dependent, exercises the real engine using only synthetic ink.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SCRATCH=$(mktemp -d -t inkcommons-recognition-smoke)
BINARY="$SCRATCH/recognition-smoke"
trap 'rm -rf "$SCRATCH"' EXIT
sh "$ROOT/build.sh"
swiftc -swift-version 5 -framework AppKit -framework WebKit -framework Network \
  "$ROOT/Sources/AssetServer.swift" "$ROOT/Sources/RecognitionEngine.swift" "$ROOT/Sources/PaperGeometry.swift" \
  "$ROOT/Tests/RecognitionSmoke.swift" -o "$BINARY"
"$BINARY" "${INKCOMMONS_BUILD_DIR:-$ROOT/build}/InkCommons Handwriting.app/Contents/Resources/recognizer" \
  "$ROOT/Tests/fixtures/bonjour.json"

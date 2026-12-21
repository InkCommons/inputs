#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BINARY=$(mktemp -t inkcommons-session-test)
trap 'rm -f "$BINARY"' EXIT
swiftc "$ROOT/Sources/InkSession.swift" "$ROOT/Tests/InkSessionTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Sources/EditingPolicy.swift" "$ROOT/Tests/EditingPolicyTests.swift" -o "$BINARY"
"$BINARY"
swiftc -swift-version 5 -framework AppKit "$ROOT/Sources/PaperGeometry.swift" "$ROOT/Sources/InputPreferences.swift" "$ROOT/Sources/InkPanel.swift" "$ROOT/Tests/InkPanelTests.swift" -o "$BINARY"
"$BINARY"

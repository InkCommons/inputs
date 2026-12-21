#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SCRATCH=$(mktemp -d -t inkcommons-session-test)
BINARY="$SCRATCH/inkcommons-test"
trap 'rm -rf "$SCRATCH"' EXIT
swiftc "$ROOT/Sources/InkSession.swift" "$ROOT/Tests/InkSessionTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Sources/EditingPolicy.swift" "$ROOT/Tests/EditingPolicyTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Tests/SyntheticPreview.swift" "$ROOT/Tests/SyntheticPreviewTests.swift" -o "$BINARY"
"$BINARY" "$ROOT/Tests/fixtures/bonjour.json"
swiftc "$ROOT/Sources/SheetNavigation.swift" "$ROOT/Tests/SheetNavigationTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Sources/InkMLExport.swift" "$ROOT/Tests/InkMLExportTests.swift" -o "$BINARY"
"$BINARY"
swiftc -framework AppKit "$ROOT/Sources/InkUndoShortcut.swift" "$ROOT/Tests/InkUndoShortcutTests.swift" -o "$BINARY"
"$BINARY"
swiftc -framework AppKit -framework WebKit "$ROOT/Sources/MathCandidateRow.swift" "$ROOT/Tests/MathCandidateRowTests.swift" -o "$BINARY"
"$BINARY"
swiftc -swift-version 5 -framework AppKit -framework WebKit "$ROOT/Sources/PaperGeometry.swift" "$ROOT/Sources/SheetNavigation.swift" "$ROOT/Sources/InputPreferences.swift" "$ROOT/Sources/MathCandidateRow.swift" "$ROOT/Sources/InkPanel.swift" "$ROOT/Tests/InkPanelTests.swift" -o "$BINARY"
"$BINARY"

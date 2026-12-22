#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SCRATCH=$(mktemp -d -t inkcommons-session-test)
BINARY="$SCRATCH/inkcommons-test"
trap 'rm -rf "$SCRATCH"' EXIT
swiftc "$ROOT/Sources/InkEditingGestures.swift" "$ROOT/Sources/InkSession.swift" "$ROOT/Tests/InkSessionTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Sources/InkSelection.swift" "$ROOT/Tests/InkSelectionTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Sources/InkEditingGestures.swift" "$ROOT/Tests/InkEditingGesturesTests.swift" -o "$BINARY"
"$BINARY"
# Supplement the seven built-in demo tests with ordinary writing when
# Node is available to run the bundled offline Cursive generator.
if command -v node >/dev/null 2>&1; then
    node "$ROOT/Tests/generate-gesture-fixtures.mjs" > "$SCRATCH/ordinary.json"
    swiftc "$ROOT/Sources/InkEditingGestures.swift" "$ROOT/Sources/InkSession.swift" \
        "$ROOT/Sources/SyntheticFormulaInk.swift" "$ROOT/Tests/InkEditingGestureCorpusTests.swift" -o "$BINARY"
    "$BINARY" "$SCRATCH/ordinary.json"
else
    echo "Skipping ordinary writing corpus test (Node unavailable)" >&2
fi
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
swiftc -swift-version 5 -framework AppKit -framework WebKit "$ROOT/Sources/PaperGeometry.swift" "$ROOT/Sources/SheetNavigation.swift" "$ROOT/Sources/InputPreferences.swift" "$ROOT/Sources/InkEditingGestures.swift" "$ROOT/Sources/InkSession.swift" "$ROOT/Sources/MathCandidateRow.swift" "$ROOT/Sources/InkMLImport.swift" "$ROOT/Sources/InkGestureDemo.swift" "$ROOT/Sources/InkSelection.swift" "$ROOT/Sources/InkPanel.swift" "$ROOT/Tests/InkPanelTests.swift" -o "$BINARY"
"$BINARY"
swiftc -framework AppKit -framework WebKit -framework Network "$ROOT/Sources/AssetServer.swift" "$ROOT/Sources/MathEditor.swift" "$ROOT/Tests/MathEditorTests.swift" -o "$BINARY"
"$BINARY" "$ROOT/MathEditor"
swiftc -framework AppKit -framework WebKit -framework Network -framework Carbon "$ROOT/Sources/AssetServer.swift" "$ROOT/Sources/MathEditor.swift" "$ROOT/Tests/MathEditorLayoutTests.swift" -o "$BINARY"
"$BINARY" "$ROOT/MathEditor"
swiftc "$ROOT/Sources/SyntheticFormulaInk.swift" "$ROOT/Tests/SyntheticFormulaInkTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Sources/InkEditingGestures.swift" "$ROOT/Sources/InkSession.swift" "$ROOT/Sources/InkSelection.swift" "$ROOT/Sources/SyntheticFormulaInk.swift" "$ROOT/Sources/FormulaEdit.swift" "$ROOT/Tests/FormulaEditTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Sources/InkMLExport.swift" "$ROOT/Sources/InkMLImport.swift" "$ROOT/Tests/InkMLImportTests.swift" -o "$BINARY"
"$BINARY"
swiftc "$ROOT/Sources/InkPastePlan.swift" "$ROOT/Tests/InkPastePlanTests.swift" -o "$BINARY"
"$BINARY"
swiftc -framework AppKit -framework WebKit -framework Network "$ROOT/Sources/AssetServer.swift" "$ROOT/Sources/PasteGenerator.swift" "$ROOT/Tests/PasteGeneratorTests.swift" -o "$BINARY"
"$BINARY" "$ROOT/MathEditor"
swiftc "$ROOT/Sources/InkMLExport.swift" "$ROOT/Sources/InkMLImport.swift" "$ROOT/Sources/SyntheticFormulaInk.swift" "$ROOT/Sources/InkEditingGestures.swift" "$ROOT/Sources/InkSession.swift" "$ROOT/Tests/InkPasteRoundTripTests.swift" -o "$BINARY"
"$BINARY"
swiftc -framework AppKit "$ROOT/Sources/InkFileOpenCoordinator.swift" "$ROOT/Tests/InkFileOpenCoordinatorTests.swift" -o "$BINARY"
"$BINARY"

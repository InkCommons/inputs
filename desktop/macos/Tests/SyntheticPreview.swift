import Foundation

/// Alignment metadata for the generated bonjour fixture, not user handwriting.
enum SyntheticPreview {
    private static let fixtureBaseline = 22.0 + 1.14629 * 75.0
    private static let fixtureLowercaseHeight = 0.4121 * 75.0
    private static let fixtureOriginX = 35.0

    static func aligned(_ strokes: [[[String: Double]]], baseline: Double, guideSize: Double) -> [[[String: Double]]] {
        let scale = guideSize / fixtureLowercaseHeight
        return strokes.map { stroke in stroke.map { point in
            var result = point
            if let x = point["x"] { result["x"] = fixtureOriginX + (x - fixtureOriginX) * scale }
            if let y = point["y"] { result["y"] = baseline + (y - fixtureBaseline) * scale }
            return result
        }}
    }
}

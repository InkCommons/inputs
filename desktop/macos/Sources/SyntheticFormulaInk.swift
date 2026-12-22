import Foundation

/// Places generator coordinates on the current writing sheet, without mutating it.
enum SyntheticFormulaInk {
    static func place(_ strokes: [[[String: Double]]], width: Double, height: Double, baseline: Double, center: Bool = true, xOffset: Double = 0) -> [[[String: Double]]]? {
        let points = strokes.flatMap { $0 }
        guard !strokes.isEmpty, strokes.allSatisfy({ !$0.isEmpty }), points.count <= 100_000,
              width > 24, height > 24, baseline.isFinite, xOffset.isFinite, xOffset >= 0,
              points.allSatisfy({ p in
                  guard let x = p["x"], let y = p["y"] else { return false }
                  return x.isFinite && y.isFinite && (p["t"].map { $0.isFinite && $0 >= 0 } ?? true) && (p["pressure"].map { $0.isFinite && (0...1).contains($0) } ?? true)
              }) else { return nil }
        let xs = points.map { $0["x"]! }, ys = points.map { $0["y"]! }
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
        let scale = min(60, (width - 24) / max(maxX - minX, 0.1), (height - 24) / max(maxY - minY, 0.1))
        // Generated coordinates use small handwriting units, whereas imported
        // InkML commonly uses pixels. Downscaling pixel ink is valid too.
        guard scale.isFinite, scale >= 0.02 else { return nil }
        let lowY = 12 - minY * scale, highY = height - 12 - maxY * scale
        guard lowY <= highY + 1e-8 else { return nil }
        let anchor = max(lowY, min(highY, baseline))
        let left = xOffset + (center ? (width - (maxX - minX) * scale) / 2 : 12)
        return strokes.map { stroke in stroke.map { point in
            var placed = point
            placed["x"] = left + (point["x"]! - minX) * scale
            placed["y"] = anchor + point["y"]! * scale
            return placed
        } }
    }
}

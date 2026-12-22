import Foundation
import CoreGraphics

/// Select whole strokes that actually cross a dragged rectangle. Coordinates
/// are those of the sheet, not of its horizontally scrolled viewport.
enum InkSelection {
    static func indices(in strokes: [[[String: Double]]], rect: CGRect) -> [Int] {
        let area = rect.standardized
        guard !area.isNull, !area.isInfinite, area.width.isFinite, area.height.isFinite,
              area.minX.isFinite, area.minY.isFinite, area.width >= 2, area.height >= 2 else { return [] }
        return strokes.enumerated().compactMap { index, stroke -> Int? in
            let points = stroke.compactMap { point -> CGPoint? in
                guard let x = point["x"], let y = point["y"], x.isFinite, y.isFinite else { return nil }
                return CGPoint(x: x, y: y)
            }
            guard points.count == stroke.count, let first = points.first else { return nil }
            if area.contains(first) { return index }
            return zip(points, points.dropFirst()).contains { intersects($0.0, $0.1, area) } ? index : nil
        }
    }

    private static func intersects(_ a: CGPoint, _ b: CGPoint, _ r: CGRect) -> Bool {
        var lower = 0.0, upper = 1.0
        let dx = b.x - a.x, dy = b.y - a.y
        for (p, q) in [(-dx, a.x - r.minX), (dx, r.maxX - a.x), (-dy, a.y - r.minY), (dy, r.maxY - a.y)] {
            if p == 0 { if q < 0 { return false }; continue }
            let t = q / p
            if p < 0 { lower = max(lower, t) } else { upper = min(upper, t) }
            if lower > upper { return false }
        }
        return true
    }
}

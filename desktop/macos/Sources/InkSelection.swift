import Foundation
import CoreGraphics

/// Select whole strokes that actually cross a dragged rectangle. Coordinates
/// are those of the sheet, not of its horizontally scrolled viewport.
enum InkSelection {
    // A rectangle can touch just one segment of a long stroke. Show the full
    // extent of the ink that will change, with room to drag a dot or a bar.
    static func frame(for indices: [Int], in strokes: [[[String: Double]]], enclosing rect: CGRect) -> CGRect {
        var box = rect.standardized
        for index in indices {
            for point in strokes[index] {
                guard let x = point["x"], let y = point["y"] else { continue }
                box = box.union(CGRect(x: x, y: y, width: 0, height: 0))
            }
        }
        return box.insetBy(dx: min(0, (box.width - 24) / 2), dy: min(0, (box.height - 24) / 2))
    }

    private static let handleRadius: CGFloat = 9

    static func corners(of rect: CGRect) -> [CGPoint] {
        [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
         CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
    }

    struct Drag {
        let start: CGPoint
        private let rect: CGRect
        private let handle: CGPoint?

        init(start: CGPoint, rect: CGRect) {
            self.start = start
            self.rect = rect
            handle = InkSelection.corners(of: rect).first { hypot(start.x - $0.x, start.y - $0.y) <= InkSelection.handleRadius }
        }

        var hitsSelection: Bool { handle != nil || rect.contains(start) }

        // Project the pen displacement onto the diagonal. Always start from
        // the original frame so that rounding and off-centre taps cannot drift.
        func transform(to point: CGPoint) -> CGAffineTransform {
            let dx = point.x - start.x, dy = point.y - start.y
            guard let handle else { return CGAffineTransform(translationX: dx, y: dy) }
            let anchor = CGPoint(x: 2 * rect.midX - handle.x, y: 2 * rect.midY - handle.y)
            let x = handle.x - anchor.x, y = handle.y - anchor.y
            let length = hypot(x, y)
            guard length > 0 else { return .identity }
            let delta = (dx * x + dy * y) / (x * x + y * y)
            guard abs(delta) * length >= 1 else { return .identity }
            // Leave enough room to grab either handle after shrinking a thin selection.
            let minimum = min(1, 2 * InkSelection.handleRadius / min(rect.width, rect.height))
            let scale = max(minimum, 1 + delta)
            return CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                     tx: anchor.x * (1 - scale), ty: anchor.y * (1 - scale))
        }
    }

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

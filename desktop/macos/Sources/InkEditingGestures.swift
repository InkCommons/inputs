import Foundation

/// Conservative local gesture detection. A shape is only a possible gesture;
/// the caller must also verify that it actually touches existing ink.
enum InkEditingGestures {
    // Match the web pad. A short scratch must be narrow, while broad
    // scribbles need more reversals. The hysteresis ignores pen jitter.
    static func isScratchOut(_ stroke: [[String: Double]]) -> Bool {
        guard stroke.count >= 4, stroke.count <= 4_096 else { return false }
        let points = stroke.compactMap { point -> (Double, Double)? in
            guard let x = point["x"], let y = point["y"], x.isFinite, y.isFinite else { return nil }
            return (x, y)
        }
        guard points.count == stroke.count, let first = points.first else { return false }
        func sweep(_ c: Double, _ s: Double) -> Bool {
            var low = Double.infinity, high = -Double.infinity
            var top = Double.infinity, bottom = -Double.infinity
            for (x, y) in points {
                let along = c * x + s * y, across = c * y - s * x
                low = min(low, along)
                high = max(high, along)
                top = min(top, across)
                bottom = max(bottom, across)
            }
            let span = high - low, breadth = bottom - top
            guard span >= 16, span <= 600, breadth <= 1.35 * span else { return false }
            let threshold = max(5, span * 0.23)
            var extreme = first.0 * c + first.1 * s
            var start = extreme, direction = 0.0, distance = 0.0
            var turns = 0
            for (x, y) in points {
                let u = c * x + s * y
                if (u - extreme) * direction > 0 {
                    extreme = u
                } else if abs(u - extreme) >= threshold {
                    if direction != 0 {
                        turns += 1
                        distance += abs(extreme - start)
                        start = extreme
                    }
                    direction = u > extreme ? 1 : -1
                    extreme = u
                }
            }
            distance += abs(extreme - start)
            return (turns >= 2 && distance >= span * 2.4 && breadth <= span * 0.45)
                || (turns >= 4 && distance >= span * 3.35)
        }
        let d = sqrt(0.5)
        return sweep(1, 0) || sweep(0, 1) || sweep(d, d) || sweep(d, -d)
    }

    /// Return fully enclosed whole strokes for a closed, sufficiently large
    /// loop. A loop around empty space remains ordinary handwriting.
    static func lassoSelection(_ stroke: [[String: Double]], ink: [[[String: Double]]]) -> [Int] {
        guard stroke.count >= 12, stroke.count <= 4_096, !ink.isEmpty,
              ink.count <= 512, ink.reduce(0, { $0 + $1.count }) <= 20_000 else { return [] }
        let points = stroke.compactMap { p -> (Double, Double)? in
            guard let x = p["x"], let y = p["y"], x.isFinite, y.isFinite else { return nil }
            return (x, y)
        }
        guard points.count == stroke.count, let first = points.first, let last = points.last,
              let minX = points.map({ $0.0 }).min(), let maxX = points.map({ $0.0 }).max(),
              let minY = points.map({ $0.1 }).min(), let maxY = points.map({ $0.1 }).max() else { return [] }
        let width = maxX - minX, height = maxY - minY
        guard width >= 40, height >= 26, width <= 1_000, height <= 1_000,
              width <= height * 8, height <= width * 8,
              hypot(last.0 - first.0, last.1 - first.1) <= max(10, hypot(width, height) * 0.12) else { return [] }
        let length = zip(points, points.dropFirst()).reduce(0.0) { $0 + hypot($1.1.0 - $1.0.0, $1.1.1 - $1.0.1) }
        guard length >= 1.4 * (width + height), length <= 5 * (width + height) else { return [] }
        let count = min(points.count, 128)
        let polygon = (0..<count).map { points[$0 * (points.count - 1) / (count - 1)] }
        func contains(_ point: (Double, Double)) -> Bool {
            var inside = false
            for i in polygon.indices {
                let a = polygon[i], b = polygon[(i + 1) % polygon.count]
                if (a.1 > point.1) != (b.1 > point.1) {
                    let crossing = (b.0 - a.0) * (point.1 - a.1) / (b.1 - a.1) + a.0
                    if point.0 < crossing { inside.toggle() }
                }
            }
            return inside
        }
        return ink.enumerated().compactMap { index, inkStroke -> Int? in
            guard !inkStroke.isEmpty else { return nil }
            for point in inkStroke {
                guard let x = point["x"], let y = point["y"], x.isFinite, y.isFinite,
                      x > minX, x < maxX, y > minY, y < maxY, contains((x, y)) else { return nil }
            }
            return index
        }
    }
}

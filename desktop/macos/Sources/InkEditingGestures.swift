import Foundation

/// Conservative local gesture detection. A shape is only a possible gesture;
/// the caller must also verify that it actually touches existing ink.
enum InkEditingGestures {
    static func isScratchOut(_ stroke: [[String: Double]]) -> Bool {
        guard stroke.count >= 7, stroke.count <= 4_096 else { return false }
        let points = stroke.compactMap { point -> (Double, Double)? in
            guard let x = point["x"], let y = point["y"], x.isFinite, y.isFinite else { return nil }
            return (x, y)
        }
        guard points.count == stroke.count, let first = points.first,
              let minX = points.map({ $0.0 }).min(), let maxX = points.map({ $0.0 }).max(),
              let minY = points.map({ $0.1 }).min(), let maxY = points.map({ $0.1 }).max() else { return false }
        let width = maxX - minX, height = maxY - minY
        guard width >= 24, width <= 600, height >= 3, height <= max(40, width * 0.75) else { return false }
        let horizontalDistance = zip(points, points.dropFirst()).reduce(0.0) { $0 + abs($1.1.0 - $1.0.0) }
        guard horizontalDistance >= width * 3.5 else { return false }
        let threshold = max(6, width * 0.28)
        var direction = 0, extreme = first.0, turns = 0
        for point in points.dropFirst() {
            let x = point.0
            if direction == 0 {
                if x - extreme >= threshold { direction = 1; extreme = x }
                else if extreme - x >= threshold { direction = -1; extreme = x }
            } else if direction > 0 {
                if x > extreme { extreme = x }
                else if extreme - x >= threshold { direction = -1; extreme = x; turns += 1 }
            } else {
                if x < extreme { extreme = x }
                else if x - extreme >= threshold { direction = 1; extreme = x; turns += 1 }
            }
        }
        return turns >= 4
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

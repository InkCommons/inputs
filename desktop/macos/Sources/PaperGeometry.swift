import AppKit

/// Renders geometry calculated by InkCommons Core's bundled ruling engine.
final class PaperGeometry {
    private struct Layer { let path: NSBezierPath; let color: NSColor }
    let background: NSColor
    private let fills: [Layer]
    private let strokes: [Layer]

    init?(_ json: [String: Any]) {
        guard let scale = (json["scale"] as? NSNumber)?.doubleValue, scale.isFinite, scale > 0,
              let backgroundText = json["background"] as? String,
              let background = Self.color(backgroundText),
              let fillGroups = json["fills"] as? [[String: Any]],
              let strokeGroups = json["strokes"] as? [[String: Any]] else { return nil }
        self.background = background
        func layers(_ groups: [[String: Any]], filled: Bool) -> [Layer]? {
            var result: [Layer] = []
            for group in groups {
                guard let text = group["colour"] as? String, let color = Self.color(text),
                      let tuples = group[filled ? "rects" : "segments"] as? [[NSNumber]] else { return nil }
                let path = NSBezierPath()
                for tuple in tuples {
                    guard tuple.count == 4 else { return nil }
                    let v = tuple.map { $0.doubleValue * scale }
                    guard v.allSatisfy(\.isFinite) else { return nil }
                    if filled { path.appendRect(NSRect(x: v[0], y: v[1], width: v[2], height: v[3])) }
                    else { path.move(to: NSPoint(x: v[0], y: v[1])); path.line(to: NSPoint(x: v[2], y: v[3])) }
                }
                if !filled {
                    guard let weight = (group["weight"] as? NSNumber)?.doubleValue, weight.isFinite else { return nil }
                    path.lineWidth = min(0.8, max(0.35, weight * scale))
                    if let dash = group["dash"] as? [NSNumber], !dash.isEmpty {
                        var values = dash.map { CGFloat($0.doubleValue * scale) }
                        if values.count % 2 != 0 { values += values }
                        if values.allSatisfy({ $0.isFinite && $0 > 0 }) { path.setLineDash(values, count: values.count, phase: 0) }
                    }
                }
                result.append(Layer(path: path, color: color))
            }
            return result
        }
        guard let fills = layers(fillGroups, filled: true), let strokes = layers(strokeGroups, filled: false) else { return nil }
        self.fills = fills; self.strokes = strokes
    }

    func draw(in bounds: NSRect) {
        background.setFill(); bounds.fill()
        for layer in fills { layer.color.setFill(); layer.path.fill() }
        for layer in strokes { layer.color.setStroke(); layer.path.stroke() }
    }

    private static func color(_ string: String) -> NSColor? {
        guard string.count == 7, string.first == "#", let rgb = UInt32(string.dropFirst(), radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                       blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
}

import AppKit
import Foundation

/// Reproducible product screenshots. All ink and readings here are synthetic.
@main struct SyntheticScreenshots {
    static func main() throws {
        guard CommandLine.arguments.count == 4 else { fatalError("Expected fixture, writing PNG and settings PNG") }
        _ = NSApplication.shared
        let suite = "org.inkcommons.inputs.screenshot.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set("grid", forKey: "paper")
        let preferences = InputPreferences(defaults: defaults)
        let panel = InkPanel(preferences: preferences)
        panel.showStatus("")
        let source = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [[[String: Double]]]
        let writing = SyntheticPreview.aligned(source, baseline: Double(panel.paperBaseline), guideSize: 30)
        let equationOffset = (writing.flatMap { $0 }.compactMap { $0["x"] }.max() ?? 325) + 30 - 355
        func line(_ points: [(Double, Double)]) -> [[String: Double]] {
            points.enumerated().map { ["x": $0.element.0 + equationOffset, "y": $0.element.1, "t": Double($0.offset * 20), "pressure": 0.5] }
        }
        let equation = [line([(355, 117), (371, 134)]), line([(371, 117), (355, 134)]),
                        line([(376, 102), (380, 97), (386, 98), (386, 102), (376, 110), (388, 110)]),
                        line([(394, 115), (409, 115)]), line([(401, 108), (401, 122)]),
                        line([(445, 83), (458, 71), (458, 105)]), line([(418, 115), (493, 115)]),
                        line([(427, 144), (438, 128), (438, 160)]), line([(447, 145), (465, 145)]),
                        line([(456, 135), (456, 155)]), line([(472, 138), (486, 152)]), line([(486, 138), (472, 152)]),
                        line([(512, 110), (535, 110)]), line([(512, 120), (535, 120)]),
                        line([(550, 98), (543, 105), (543, 127), (550, 134), (558, 127), (558, 105), (550, 98)])]
        panel.update(strokes: writing + equation)
        let latex = "x ^ { 2 } + \\frac { 1 } { 1 + x } = 0"
        let mathml = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><msup><mi>x</mi><mn>2</mn></msup><mo>+</mo><mfrac><mn>1</mn><mrow><mn>1</mn><mo>+</mo><mi>x</mi></mrow></mfrac><mo>=</mo><mn>0</mn></math>"
        panel.showCandidates(["solve $\(latex)$", "solve"], mathmls: [latex: mathml])
        panel.orderFrontRegardless()
        // Avoid publishing the host display profile or other machine metadata.
        func stripMetadata(_ png: Data) -> Data {
            let bytes = [UInt8](png)
            guard bytes.count >= 8 else { fatalError("Invalid PNG") }
            var clean = Data(bytes[0..<8]), offset = 8
            let allowed = Set(["IHDR", "PLTE", "IDAT", "IEND", "tRNS", "sRGB"])
            while offset + 12 <= bytes.count {
                let length = bytes[offset..<(offset + 4)].reduce(0) { ($0 << 8) | Int($1) }
                let end = offset + length + 12
                guard end <= bytes.count, let kind = String(bytes: bytes[(offset + 4)..<(offset + 8)], encoding: .ascii) else { fatalError("Invalid PNG chunk") }
                if allowed.contains(kind) { clean.append(contentsOf: bytes[offset..<end]) }
                offset = end
                if kind == "IEND" { return clean }
            }
            fatalError("Incomplete PNG")
        }
        func capture(_ path: String) throws {
            guard let view = panel.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError("Preview bitmap unavailable") }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            guard let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Preview PNG failed") }
            try stripMetadata(png).write(to: URL(fileURLWithPath: path), options: .atomic)
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
        try capture(CommandLine.arguments[2])
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
        guard let content = panel.contentView,
              let settings = descendants(content).compactMap({ $0 as? NSButton }).first(where: { $0.title == "⚙" }) else { fatalError("Settings button missing") }
        settings.performClick(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
        try capture(CommandLine.arguments[3])
        defaults.removePersistentDomain(forName: suite)
        panel.orderOut(nil)
        print("Synthetic writing and settings screenshots captured")
    }
}

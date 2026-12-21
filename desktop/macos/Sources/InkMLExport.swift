import Foundation

enum InkMLExport {
    enum ExportError: LocalizedError {
        case empty, invalid
        var errorDescription: String? {
            switch self {
            case .empty: return "There is no ink to export."
            case .invalid: return "The ink contains incomplete or invalid point channels."
            }
        }
    }

    static func serialize(_ strokes: [[[String: Double]]]) throws -> String {
        guard !strokes.isEmpty else { throw ExportError.empty }
        var formats = Set<String>()
        var traces: [String] = []
        for (index, stroke) in strokes.enumerated() {
            guard let first = stroke.first else { throw ExportError.invalid }
            let time = first["t"] != nil, pressure = first["pressure"] != nil
            let channels = ["x", "y"] + (time ? ["t"] : []) + (pressure ? ["pressure"] : [])
            let id = "xy" + (time ? "t" : "") + (pressure ? "f" : "")
            formats.insert(id)
            let samples = try stroke.map { point -> String in
                guard (point["t"] != nil) == time, (point["pressure"] != nil) == pressure,
                      channels.allSatisfy({ point[$0]?.isFinite == true }) else { throw ExportError.invalid }
                return channels.map { String(point[$0]!) }.joined(separator: " ")
            }
            traces.append("  <trace xml:id=\"t\(index)\" contextRef=\"#\(id)\">\(samples.joined(separator: ", "))</trace>")
        }
        let definitions = formats.sorted().map { id -> String in
            var channels = "<channel name=\"X\" type=\"decimal\"/><channel name=\"Y\" type=\"decimal\"/>"
            if id.contains("t") { channels += "<channel name=\"T\" type=\"decimal\" units=\"ms\"/>" }
            if id.contains("f") { channels += "<channel name=\"F\" type=\"decimal\"/>" }
            return "    <context xml:id=\"\(id)\"><traceFormat>\(channels)</traceFormat></context>"
        }
        return (["<?xml version=\"1.0\" encoding=\"UTF-8\"?>", "<ink xmlns=\"http://www.w3.org/2003/InkML\">", "  <definitions>"] + definitions + ["  </definitions>"] + traces + ["</ink>", ""]).joined(separator: "\n")
    }
}

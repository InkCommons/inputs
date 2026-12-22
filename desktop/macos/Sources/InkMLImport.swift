import Foundation

/// Imports flat, absolute InkML traces. Unsupported channels or encodings are
/// rejected rather than silently discarding data.
final class InkMLImport: NSObject, XMLParserDelegate {
    enum ImportError: Error { case invalid }
    private var contexts: [String: [String]] = [:]
    private var globalChannels: [String] = ["X", "Y"]
    private var contextID: String?
    private var groupContexts: [String?] = []
    private var inFormat = false
    private var channels: [String] = []
    private var traceChannels: [String]?
    private var traceText = ""
    private var result: [[[String: Double]]] = []
    private var points = 0
    private var bad = false
    private var rootSeen = false

    static func parse(_ xml: String) throws -> [[[String: Double]]] {
        guard let data = xml.data(using: .utf8), data.count <= 4_000_000,
              !xml.uppercased().contains("<!DOCTYPE"), !xml.uppercased().contains("<!ENTITY") else { throw ImportError.invalid }
        let reader = InkMLImport(), parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true; parser.shouldResolveExternalEntities = false; parser.delegate = reader
        guard parser.parse(), reader.rootSeen, !reader.bad, !reader.result.isEmpty else { throw ImportError.invalid }
        return reader.result
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        if let namespaceURI, !namespaceURI.isEmpty, namespaceURI != "http://www.w3.org/2003/InkML" { bad = true }
        if !rootSeen {
            rootSeen = name == "ink" && (namespaceURI == "http://www.w3.org/2003/InkML" || namespaceURI == nil || namespaceURI == "")
            if !rootSeen { bad = true }
        }
        switch name {
        case "context":
            if contextID != nil { bad = true }
            if attributes["canvasTransformRef"] != nil || attributes["mappingRef"] != nil { bad = true }
            contextID = attributes["xml:id"] ?? attributes["id"]
        case "traceGroup":
            groupContexts.append(attributes["contextRef"] ?? (groupContexts.last ?? nil))
        case "traceView", "mapping", "canvasTransform", "intermittentChannels":
            bad = true
        case "traceFormat":
            if inFormat { bad = true }
            inFormat = true; channels = []
        case "channel" where inFormat:
            let channel = (attributes["name"] ?? "").uppercased()
            if !["X", "Y", "T", "F"].contains(channel) || channels.contains(channel) { bad = true }
            if let type = attributes["type"], !["decimal", "integer"].contains(type.lowercased()) { bad = true }
            if channel == "T", let unit = attributes["units"], unit.lowercased() != "ms" { bad = true }
            channels.append(channel)
        case "trace":
            if traceChannels != nil { bad = true }
            if let type = attributes["type"], type != "penDown" { bad = true }
            if attributes["continuation"] != nil { bad = true }
            let ref = attributes["contextRef"] ?? (groupContexts.last ?? nil)
            if let ref {
                guard ref.hasPrefix("#"), let known = contexts[String(ref.dropFirst())] else { bad = true; return }
                traceChannels = known
            } else { traceChannels = globalChannels }
            traceText = ""
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if traceChannels != nil { traceText += string; if traceText.utf8.count > 4_000_000 { bad = true } }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        switch name {
        case "traceFormat":
            if !channels.contains("X") || !channels.contains("Y") { bad = true }
            if let id = contextID {
                if contexts[id] != nil { bad = true }; contexts[id] = channels
            } else { globalChannels = channels }
            inFormat = false
        case "context": contextID = nil
        case "traceGroup":
            if groupContexts.isEmpty { bad = true } else { groupContexts.removeLast() }
        case "trace":
            guard let format = traceChannels else { bad = true; return }
            var stroke: [[String: Double]] = []
            for sample in traceText.split(separator: ",", omittingEmptySubsequences: true) {
                let values = sample.split(whereSeparator: { $0.isWhitespace })
                guard values.count == format.count else { bad = true; break }
                var point: [String: Double] = [:]
                for (channel, raw) in zip(format, values) {
                    guard let key = ["X": "x", "Y": "y", "T": "t", "F": "pressure"][channel],
                          let value = Double(raw), value.isFinite else { bad = true; break }
                    if channel == "T" && value < 0 { bad = true }
                    if channel == "F" && !(0...1).contains(value) { bad = true }
                    point[key] = value
                }
                stroke.append(point); points += 1
                if points > 100_000 { bad = true; break }
            }
            if stroke.isEmpty { bad = true } else { result.append(stroke) }
            traceChannels = nil; traceText = ""
        default: break
        }
    }
}

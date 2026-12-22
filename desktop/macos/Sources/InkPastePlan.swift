import Foundation

enum InkPastePlan {
    enum Kind: Equatable { case inkML, text, formula }
    static func classify(_ raw: String, outputType: String) -> Kind {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        if lower.hasPrefix("<ink") || (lower.hasPrefix("<?xml") && lower.contains("<ink")) { return .inkML }
        if ["formula", "inline-math"].contains(outputType) { return .formula }
        if outputType == "auto" && ((text.hasPrefix("$") && text.hasSuffix("$")) || text.contains("\\frac") || text.contains("\\sqrt") || text.contains("^") || text.contains("/")) { return .formula }
        return .text
    }
    static func formulaSource(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("$$"), text.hasSuffix("$$"), text.count >= 4 { return String(text.dropFirst(2).dropLast(2)) }
        if text.hasPrefix("$"), text.hasSuffix("$"), text.count >= 2 { return String(text.dropFirst().dropLast()) }
        return text
    }
}

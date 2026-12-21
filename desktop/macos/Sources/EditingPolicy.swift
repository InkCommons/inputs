import Foundation

enum EditingPolicy {
    private static let word = try! NSRegularExpression(pattern: #"^[\p{L}\p{M}\p{N}]+(?:['’\-][\p{L}\p{M}\p{N}]+)*$"#)

    static func formula(_ text: String, outputType: String, delimiters: String) -> String {
        guard outputType == "formula", !text.isEmpty else { return text }
        switch delimiters {
        case "inline": return "$\(text)$"
        case "display": return "$$\(text)$$"
        default: return text
        }
    }

    static func candidate(_ text: String, appendSpace: Bool, selection: NSRange, documentLength: Int) -> String {
        let range = NSRange(location: 0, length: (text as NSString).length)
        guard appendSpace, selection.location != NSNotFound, selection.length == 0,
              documentLength != NSNotFound, documentLength >= 0, selection.location == documentLength,
              word.firstMatch(in: text, range: range)?.range == range else { return text }
        return text + " "
    }

    static func backspaceRange(selection: NSRange, preceding: String, precedingStart: Int) -> NSRange? {
        guard selection.location != NSNotFound, selection.length != NSNotFound else { return nil }
        if selection.length > 0 { return selection }
        guard selection.location > 0 else { return nil }
        let text = preceding as NSString
        guard text.length > 0, precedingStart >= 0,
              precedingStart <= selection.location,
              text.length == selection.location - precedingStart else { return nil }
        let last = text.rangeOfComposedCharacterSequence(at: text.length - 1)
        // Do not delete part of an unusually long grapheme cut off at the boundary.
        guard last.location > 0 || precedingStart == 0 else { return nil }
        return NSRange(location: precedingStart + last.location, length: last.length)
    }
}

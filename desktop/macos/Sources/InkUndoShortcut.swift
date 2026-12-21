import AppKit

/// Only consume Command-Z or Control-Z while there is handwriting to undo.
enum InkUndoShortcut {
    static func matches(_ event: NSEvent, active: Bool, sensitive: Bool, drawing: Bool, hasInk: Bool) -> Bool {
        guard active, !sensitive, !drawing, hasInk, event.type == .keyDown else { return false }
        let relevant: NSEvent.ModifierFlags = [.control, .command, .option, .shift]
        let modifiers = event.modifierFlags.intersection(relevant)
        return (modifiers == .command || modifiers == .control) && event.charactersIgnoringModifiers?.lowercased() == "z"
    }
}

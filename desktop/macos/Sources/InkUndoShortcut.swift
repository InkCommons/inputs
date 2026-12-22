import AppKit

/// Only consume Command-Z or Control-Z when the requested history is available.
enum InkUndoShortcut {
    static func matches(_ event: NSEvent, active: Bool, sensitive: Bool, drawing: Bool, hasInk: Bool, canRedo: Bool = false) -> Bool {
        guard active, !sensitive, !drawing, event.type == .keyDown else { return false }
        let relevant: NSEvent.ModifierFlags = [.control, .command, .option, .shift]
        var modifiers = event.modifierFlags.intersection(relevant)
        let redo = modifiers.remove(.shift) != nil
        guard redo ? canRedo : hasInk else { return false }
        return (modifiers == .command || modifiers == .control) && event.charactersIgnoringModifiers?.lowercased() == "z"
    }
}

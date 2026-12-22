import AppKit

@main struct InkUndoShortcutTests {
    static func main() {
        func event(_ flags: NSEvent.ModifierFlags, key: String = "z") -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                             windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
                             isARepeat: false, keyCode: 6)!
        }
        func matches(_ event: NSEvent, active: Bool = true, sensitive: Bool = false, drawing: Bool = false, ink: Bool = true) -> Bool {
            InkUndoShortcut.matches(event, active: active, sensitive: sensitive, drawing: drawing, hasInk: ink)
        }
        precondition(matches(event(.control)))
        precondition(matches(event(.command)))
        precondition(!matches(event([.control, .shift])))
        precondition(!matches(event(.control, key: "x")))
        precondition(!matches(event(.control), ink: false))
        precondition(!matches(event(.command), ink: false))
        precondition(!matches(event(.control), drawing: true))
        precondition(!matches(event(.control), sensitive: true))
        precondition(!matches(event(.control), active: false))
        for flags: NSEvent.ModifierFlags in [[.command, .shift], [.control, .shift]] {
            let key = event(flags, key: "Z")
            precondition(InkUndoShortcut.matches(key, active: true, sensitive: false, drawing: false, hasInk: false, canRedo: true))
            precondition(!matches(key))
            precondition(!InkUndoShortcut.matches(key, active: true, sensitive: true, drawing: false, hasInk: true, canRedo: true))
        }
        print("Ink undo shortcut tests passed")
    }
}

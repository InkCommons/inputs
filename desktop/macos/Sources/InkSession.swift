import Foundation

/// The target identity is deliberately opaque; the platform adapter owns it.
/// A recognition result can only be committed to the session that requested it.
struct InkSession {
    private(set) var generation: UInt64 = 0
    private(set) var active = false
    private(set) var sensitive = false
    private(set) var strokes: [[[String: Double]]] = []

    mutating func activate(sensitive: Bool = false) {
        generation &+= 1
        active = true
        self.sensitive = sensitive
        strokes.removeAll()
    }

    mutating func deactivate() {
        generation &+= 1
        active = false
        sensitive = false
        strokes.removeAll()
    }

    mutating func append(_ stroke: [[String: Double]]) {
        guard active && !sensitive && !stroke.isEmpty else { return }
        strokes.append(stroke)
        generation &+= 1
    }

    mutating func beginStroke() {
        guard active && !sensitive else { return }
        generation &+= 1
    }

    mutating func undo() {
        guard !strokes.isEmpty else { return }
        strokes.removeLast()
        generation &+= 1
    }

    mutating func clear() {
        strokes.removeAll()
        generation &+= 1
    }

    func mayCommit(generation expected: UInt64, text: String) -> Bool {
        active && !sensitive && !strokes.isEmpty && generation == expected && !text.isEmpty
    }
}

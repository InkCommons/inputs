import Foundation

/// The target identity is deliberately opaque; the platform adapter owns it.
/// A recognition result can only be committed to the session that requested it.
struct InkSession {
    private(set) var generation: UInt64 = 0
    private(set) var active = false
    private(set) var sensitive = false
    private(set) var strokes: [[[String: Double]]] = []
    private var syntheticHistory: [[[[String: Double]]]] = []
    private mutating func rememberSyntheticUndo(_ snapshot: [[[String: Double]]]) {
        // Keep the original page and bound later snapshots while editing.
        if syntheticHistory.count >= 128 { syntheticHistory.remove(at: 1) }
        syntheticHistory.append(snapshot)
    }

    mutating func activate(sensitive: Bool = false) {
        generation &+= 1
        active = true
        self.sensitive = sensitive
        strokes.removeAll()
        syntheticHistory.removeAll()
    }

    mutating func deactivate() {
        generation &+= 1
        active = false
        sensitive = false
        strokes.removeAll()
        syntheticHistory.removeAll()
    }

    mutating func append(_ stroke: [[String: Double]]) {
        guard active && !sensitive && !stroke.isEmpty else { return }
        if !syntheticHistory.isEmpty { rememberSyntheticUndo(strokes) }
        strokes.append(stroke)
        generation &+= 1
    }

    mutating func beginStroke() {
        guard active && !sensitive else { return }
        generation &+= 1
    }

    mutating func undo() {
        if let prior = syntheticHistory.popLast() {
            strokes = prior; generation &+= 1; return
        }
        guard !strokes.isEmpty else { return }
        strokes.removeLast()
        generation &+= 1
    }

    mutating func clear() {
        strokes.removeAll()
        syntheticHistory.removeAll()
        generation &+= 1
    }

    /// Replace the page only after a complete synthetic result is validated.
    /// Undo can restore the original ink, including after subsequent edits.
    mutating func replaceWithSynthetic(_ replacement: [[[String: Double]]]) -> Bool {
        guard active && !sensitive && !strokes.isEmpty && Self.validReplacement(replacement) else { return false }
        rememberSyntheticUndo(strokes)
        strokes = replacement
        generation &+= 1
        return true
    }

    /// Replace an explicitly selected set atomically, retaining untouched strokes.
    /// A recognition or generation result from an older page must never apply.
    mutating func replaceSelection(indices: [Int], expectedGeneration: UInt64,
                                   with replacement: [[[String: Double]]]) -> Bool {
        guard active && !sensitive, generation == expectedGeneration,
              !indices.isEmpty, Set(indices).count == indices.count,
              indices.allSatisfy({ strokes.indices.contains($0) }), Self.validReplacement(replacement) else { return false }
        let selected = Set(indices)
        let kept = strokes.enumerated().filter { !selected.contains($0.offset) }.map { $0.element }
        guard kept.reduce(0, { $0 + $1.count }) + replacement.reduce(0, { $0 + $1.count }) <= 100_000,
              let first = indices.min() else { return false }
        var result = kept
        result.insert(contentsOf: replacement, at: first)
        rememberSyntheticUndo(strokes)
        strokes = result; generation &+= 1
        return true
    }

    private static func validReplacement(_ added: [[[String: Double]]]) -> Bool {
        !added.isEmpty && added.reduce(0, { $0 + $1.count }) <= 100_000 && added.allSatisfy { stroke in
            guard let first = stroke.first else { return false }
            return stroke.allSatisfy { p in
                guard let x = p["x"], let y = p["y"], x.isFinite, y.isFinite,
                      (p["t"] != nil) == (first["t"] != nil), (p["pressure"] != nil) == (first["pressure"] != nil) else { return false }
                return (p["t"].map { $0.isFinite && $0 >= 0 } ?? true) && (p["pressure"].map { $0.isFinite && (0...1).contains($0) } ?? true)
            }
        }
    }

    func mayCommit(generation expected: UInt64, text: String) -> Bool {
        active && !sensitive && !strokes.isEmpty && generation == expected && !text.isEmpty
    }
}

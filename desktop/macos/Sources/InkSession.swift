import Foundation
import CoreGraphics

/// The target identity is deliberately opaque; the platform adapter owns it.
/// A recognition result can only be committed to the session that requested it.
struct InkSession {
    struct FileTab: Equatable { let id: UUID; let title: String }
    private struct Page {
        var strokes: [[[String: Double]]]
        var history: [[[[String: Double]]]]
        var future: [[[[String: Double]]]] = []
    }
    private(set) var generation: UInt64 = 0
    private(set) var active = false
    private(set) var sensitive = false
    private(set) var strokes: [[[String: Double]]] = []
    private var syntheticHistory: [[[[String: Double]]]] = []
    private var future: [[[[String: Double]]]] = []
    private var eraserSnapshot: [[[String: Double]]]?
    private var writingPage = Page(strokes: [], history: [])
    private var filePages: [UUID: Page] = [:]
    private(set) var fileTabs: [FileTab] = []
    private(set) var selectedFile: UUID?
    var canRedo: Bool { active && !sensitive && eraserSnapshot == nil && !future.isEmpty }
    var canUndo: Bool { !strokes.isEmpty || !syntheticHistory.isEmpty }

    private mutating func rememberSyntheticUndo(_ snapshot: [[[String: Double]]]) {
        future.removeAll()
        if syntheticHistory.count >= 128 { syntheticHistory.removeFirst() }
        syntheticHistory.append(snapshot)
    }

    mutating func activate(sensitive: Bool = false) {
        generation &+= 1
        active = true
        self.sensitive = sensitive
        strokes.removeAll()
        syntheticHistory.removeAll()
        future.removeAll()
        eraserSnapshot = nil
        writingPage = Page(strokes: [], history: []); filePages.removeAll(); fileTabs.removeAll(); selectedFile = nil
    }

    mutating func deactivate() {
        generation &+= 1
        active = false
        sensitive = false
        strokes.removeAll()
        syntheticHistory.removeAll()
        future.removeAll()
        eraserSnapshot = nil
        writingPage = Page(strokes: [], history: []); filePages.removeAll(); fileTabs.removeAll(); selectedFile = nil
    }

    mutating func append(_ stroke: [[String: Double]]) {
        guard active && !sensitive && !stroke.isEmpty else { return }
        if !syntheticHistory.isEmpty { rememberSyntheticUndo(strokes) }
        else { future.removeAll() }
        strokes.append(stroke)
        generation &+= 1
    }

    mutating func beginStroke() {
        guard active && !sensitive else { return }
        generation &+= 1
    }

    mutating func undo() {
        guard active && !sensitive, eraserSnapshot == nil, canUndo else { return }
        if future.count >= 128 { future.removeFirst() }
        future.append(strokes)
        if let prior = syntheticHistory.popLast() {
            strokes = prior; generation &+= 1; return
        }
        guard !strokes.isEmpty else { return }
        strokes.removeLast()
        generation &+= 1
    }

    mutating func redo() {
        guard canRedo, let next = future.popLast() else { return }
        syntheticHistory.append(strokes)
        strokes = next
        generation &+= 1
    }

    enum Gesture: Equatable {
        case shift([Int], Double)
        case erase
        case select([Int])
    }

    /// Keep gesture priority identical in the live sheet and the practice area.
    /// A nil result leaves the stroke available for ordinary writing.
    mutating func applyGesture(_ path: [[String: Double]], spacingArea: CGSize?,
                               spacing: Set<InkEditingGestures.Spacing>, scratch: Bool, lasso: Bool) -> Gesture? {
        guard active && !sensitive, eraserSnapshot == nil else { return nil }
        if let area = spacingArea, !spacing.isEmpty,
           let edit = InkEditingGestures.spacing(path, ink: strokes, enabled: spacing),
           moveSelection(indices: edit.indices, expectedGeneration: generation, dx: edit.dx, dy: 0,
                         width: Double(area.width) - 2, height: Double(area.height)) {
            return .shift(edit.indices, edit.dx)
        }
        if scratch && applyScratchOut(path) { return .erase }
        if lasso {
            let indices = InkEditingGestures.lassoSelection(path, ink: strokes)
            if !indices.isEmpty { return .select(indices) }
        }
        return nil
    }

    /// One drag is one undoable edit, even when it crosses several strokes.
    mutating func beginErase() {
        guard active && !sensitive && eraserSnapshot == nil else { return }
        eraserSnapshot = strokes
    }
    mutating func endErase() {
        guard let original = eraserSnapshot else { return }
        eraserSnapshot = nil
        if original != strokes { rememberSyntheticUndo(original) }
    }

    /// Apply a conservative scratch-out only when it touches existing ink.
    /// A miss is left to the caller as ordinary handwriting.
    mutating func applyScratchOut(_ gesture: [[String: Double]]) -> Bool {
        guard active && !sensitive, eraserSnapshot == nil, !strokes.isEmpty,
              strokes.reduce(0, { $0 + $1.count }) <= 20_000,
              InkEditingGestures.isScratchOut(gesture) else { return false }
        let points = gesture.compactMap { p -> (Double, Double)? in
            guard let x = p["x"], let y = p["y"], x.isFinite, y.isFinite else { return nil }
            return (x, y)
        }
        guard points.count == gesture.count, let first = points.first else { return false }
        var samples = [first]
        for (a, b) in zip(points, points.dropFirst()) {
            let distance = hypot(b.0 - a.0, b.1 - a.1)
            guard distance.isFinite else { return false }
            if distance < 0.5 { continue }
            let steps = max(1, Int(ceil(distance / 6)))
            guard steps <= 512 - samples.count else { return false }
            for i in 1...steps {
                let t = Double(i) / Double(steps)
                samples.append((a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t))
            }
        }
        beginErase()
        var changed = false
        for (x, y) in samples { if erase(x: x, y: y, radius: 8) { changed = true } }
        endErase()
        return changed
    }

    /// Remove whole strokes touched by the eraser, including stationary dots.
    @discardableResult
    mutating func erase(x: Double, y: Double, radius: Double = 12) -> Bool {
        guard active && !sensitive else { return false }
        let prior = strokes
        let before = strokes.count
        strokes.removeAll { stroke in
            let points = stroke.compactMap { p -> (Double, Double)? in
                guard let x = p["x"], let y = p["y"] else { return nil }
                return (x, y)
            }
            guard let first = points.first else { return false }
            func close(_ a: (Double, Double), _ b: (Double, Double)) -> Bool {
                let dx = b.0 - a.0, dy = b.1 - a.1
                let length = dx * dx + dy * dy
                let t = length == 0 ? 0 : max(0, min(1, ((x - a.0) * dx + (y - a.1) * dy) / length))
                let ex = x - (a.0 + t * dx), ey = y - (a.1 + t * dy)
                return ex * ex + ey * ey <= radius * radius
            }
            if points.count == 1 { return close(first, first) }
            return zip(points, points.dropFirst()).contains { close($0.0, $0.1) }
        }
        if strokes.count != before {
            if eraserSnapshot == nil { rememberSyntheticUndo(prior) }
            generation &+= 1; return true
        }
        return false
    }

    mutating func clear() {
        strokes.removeAll()
        syntheticHistory.removeAll()
        future.removeAll()
        eraserSnapshot = nil
        generation &+= 1
    }

    /// Replace the page only after a complete synthetic result is validated.
    /// Undo can restore the original ink, including after subsequent edits.
    mutating func replaceWithSynthetic(_ replacement: [[[String: Double]]]) -> Bool {
        guard active && !sensitive && !strokes.isEmpty && Self.validPaste(replacement) else { return false }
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
              indices.allSatisfy({ strokes.indices.contains($0) }), Self.validPaste(replacement) else { return false }
        let selected = Set(indices)
        let kept = strokes.enumerated().filter { !selected.contains($0.offset) }.map { $0.element }
        guard kept.reduce(0, { $0 + $1.count }) + replacement.reduce(0, { $0 + $1.count }) <= 100_000,
              let first = indices.min() else { return false }
        let insertion = strokes.indices.prefix(first).filter { !selected.contains($0) }.count
        var result = kept
        result.insert(contentsOf: replacement, at: insertion)
        rememberSyntheticUndo(strokes)
        strokes = result; generation &+= 1
        return true
    }

    /// Delete selected whole strokes as one undoable edit, only on the page
    /// and revision where the selection was made.
    mutating func deleteSelection(indices: [Int], expectedGeneration: UInt64) -> Bool {
        guard active && !sensitive, generation == expectedGeneration,
              !indices.isEmpty, Set(indices).count == indices.count,
              indices.allSatisfy({ strokes.indices.contains($0) }) else { return false }
        let selected = Set(indices)
        let original = strokes
        strokes = strokes.enumerated().filter { !selected.contains($0.offset) }.map { $0.element }
        rememberSyntheticUndo(original)
        generation &+= 1
        return true
    }

    /// Move selected ink as one undoable edit while retaining all other
    /// channels and the order of every stroke.
    mutating func moveSelection(indices: [Int], expectedGeneration: UInt64,
                                dx: Double, dy: Double, width: Double, height: Double) -> Bool {
        transformSelection(indices: indices, expectedGeneration: expectedGeneration,
                           by: CGAffineTransform(translationX: dx, y: dy), width: width, height: height)
    }

    /// Commit the same uniform scale or translation used for the live preview.
    mutating func transformSelection(indices: [Int], expectedGeneration: UInt64,
                                     by transform: CGAffineTransform, width: Double, height: Double) -> Bool {
        guard active && !sensitive, eraserSnapshot == nil, generation == expectedGeneration,
              !indices.isEmpty, Set(indices).count == indices.count, indices.allSatisfy({ strokes.indices.contains($0) }),
              width.isFinite, height.isFinite, width > 0, height > 0,
              transform.a.isFinite, transform.a > 0, transform.a == transform.d,
              transform.b == 0, transform.c == 0, transform.tx.isFinite, transform.ty.isFinite,
              transform.a != 1 || hypot(transform.tx, transform.ty) >= 1 else { return false }
        var moved = strokes
        for i in indices {
            for j in moved[i].indices {
                guard let x = moved[i][j]["x"], let y = moved[i][j]["y"], x.isFinite, y.isFinite else { return false }
                let point = CGPoint(x: x, y: y).applying(transform)
                let newX = Double(point.x), newY = Double(point.y)
                guard newX.isFinite, newY.isFinite, (0...width).contains(newX), (0...height).contains(newY) else { return false }
                moved[i][j]["x"] = newX; moved[i][j]["y"] = newY
            }
        }
        guard moved != strokes else { return false }
        rememberSyntheticUndo(strokes)
        strokes = moved; generation &+= 1
        return true
    }

    mutating func appendPastedInk(_ added: [[[String: Double]]]) -> Bool {
        guard active && !sensitive && Self.validPaste(added),
              strokes.reduce(0, { $0 + $1.count }) + added.reduce(0, { $0 + $1.count }) <= 100_000 else { return false }
        rememberSyntheticUndo(strokes)
        strokes.append(contentsOf: added); generation &+= 1
        return true
    }

    /// File pages remain isolated from the writing page and each other.
    mutating func openFiles(_ files: [(title: String, ink: [[[String: Double]]])]) -> Bool {
        guard active && !sensitive, eraserSnapshot == nil, !files.isEmpty, fileTabs.count + files.count <= 64,
              files.allSatisfy({ !$0.title.isEmpty && Self.validPaste($0.ink) }),
              files.reduce(0, { $0 + $1.ink.reduce(0, { $0 + $1.count }) }) <= 500_000 else { return false }
        saveCurrentPage()
        var first: UUID?
        for file in files {
            let id = UUID(); if first == nil { first = id }
            fileTabs.append(FileTab(id: id, title: file.title))
            filePages[id] = Page(strokes: file.ink, history: [])
        }
        guard let id = first, let page = filePages[id] else { return false }
        selectedFile = id; strokes = page.strokes; syntheticHistory = page.history; future = page.future; generation &+= 1
        return true
    }
    @discardableResult
    mutating func selectFile(_ id: UUID?) -> Bool {
        guard active && !sensitive, eraserSnapshot == nil, id != selectedFile, id == nil || filePages[id!] != nil else { return false }
        saveCurrentPage()
        let page = id.flatMap { filePages[$0] } ?? writingPage
        selectedFile = id; strokes = page.strokes; syntheticHistory = page.history; future = page.future; generation &+= 1
        return true
    }
    private mutating func saveCurrentPage() {
        let page = Page(strokes: strokes, history: syntheticHistory, future: future)
        if let id = selectedFile { filePages[id] = page } else { writingPage = page }
    }

    private static func validPaste(_ added: [[[String: Double]]]) -> Bool {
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

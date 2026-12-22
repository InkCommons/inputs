import Foundation

@main struct InkSessionTests {
    static func main() {
        let point = ["x": 1.0, "y": 2.0, "t": 3.0]
        var session = InkSession()
        session.activate()
        session.append([point])
        let first = session.generation
        precondition(session.mayCommit(generation: first, text: "bonjour"))
        precondition(!session.mayCommit(generation: first, text: ""))
        session.beginStroke()
        precondition(!session.mayCommit(generation: first, text: "bonjour"))
        session.append([point])
        precondition(!session.mayCommit(generation: first, text: "bonjour"))
        let second = session.generation
        session.deactivate()
        session.activate()
        session.append([point])
        precondition(!session.mayCommit(generation: second, text: "bonjour"))
        session.activate(sensitive: true)
        session.append([point])
        precondition(session.strokes.isEmpty)
        precondition(!session.mayCommit(generation: session.generation, text: "secret"))
        session.activate()
        session.append([point])
        let original = session.strokes
        let generated = [[["x": 70.0, "y": 20.0, "t": 1.0, "pressure": 0.5]]]
        let oldGeneration = session.generation
        precondition(session.replaceWithSynthetic(generated))
        precondition(!session.mayCommit(generation: oldGeneration, text: "old"))
        session.append([["x": 100, "y": 100]])
        session.undo(); precondition(session.strokes == generated)
        session.undo(); precondition(session.strokes == original)
        session.activate(sensitive: true)
        precondition(!session.replaceWithSynthetic(generated))
        session.undo()
        precondition(session.strokes.isEmpty, "A new input session must not restore previous ink")
        session.activate()
        let left = [["x": 1.0, "y": 1.0, "t": 42.0, "pressure": 0.5]], middle = [["x": 2.0, "y": 2.0]], right = [["x": 3.0, "y": 3.0]]
        session.append(left); session.append(middle); session.append(right)
        let beforeSelection = session.strokes, selectionGeneration = session.generation
        let replacement = [[["x": 9.0, "y": 9.0]]]
        precondition(!session.replaceSelection(indices: [1, 1], expectedGeneration: selectionGeneration, with: replacement))
        precondition(!session.replaceSelection(indices: [3], expectedGeneration: selectionGeneration, with: replacement))
        precondition(!session.replaceSelection(indices: [1], expectedGeneration: selectionGeneration &- 1, with: replacement))
        precondition(session.strokes == beforeSelection)
        precondition(session.replaceSelection(indices: [1], expectedGeneration: selectionGeneration, with: replacement))
        precondition(session.strokes == [left, replacement[0], right])
        precondition(!session.replaceSelection(indices: [0], expectedGeneration: selectionGeneration, with: replacement))
        session.undo(); precondition(session.strokes == beforeSelection)
        let fresh = session.generation
        precondition(!session.replaceSelection(indices: [0], expectedGeneration: fresh, with: []))
        precondition(session.strokes == beforeSelection)
        session.deactivate()
        precondition(!session.replaceSelection(indices: [0], expectedGeneration: session.generation, with: replacement))
        print("InkSession tests passed")
    }
}

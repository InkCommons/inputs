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
        print("InkSession tests passed")
    }
}

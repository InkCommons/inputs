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
        print("InkSession tests passed")
    }
}

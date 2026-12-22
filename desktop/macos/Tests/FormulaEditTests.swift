import Foundation

@main struct FormulaEditTests {
    static func main() {
        var session = InkSession()
        session.activate()
        for x in [20.0, 100.0, 260.0, 130.0] {
            session.append([["x": x, "y": 60, "pressure": 0.4], ["x": x + 20, "y": 100, "pressure": 0.2]])
        }
        let original = session.strokes, generation = session.generation
        let selected = InkSelection.indices(in: original, rect: CGRect(x: 90, y: 55, width: 75, height: 55))
        precondition(selected == [1, 3])
        func edit(_ text: String, _ type: String = "formula", _ mode: String = "suggestions") -> FormulaEdit {
            FormulaEdit(text, generation: generation, indices: selected, outputType: type, returnMode: mode)!
        }

        let held = edit("x+1")
        precondition(FormulaEdit.Wrap.root.apply(held.latex) == "\\sqrt{x+1}")
        precondition(FormulaEdit.Wrap.fraction.apply("x") == "\\frac{x}{1}")
        precondition(FormulaEdit.Wrap.power.apply("x+1") == "{x+1}^{2}")
        precondition(FormulaEdit.Wrap.index.apply("x") == "{x}_{1}")
        precondition(held.isCurrent(in: session, selection: selected, selectedGeneration: generation))
        precondition(held.latex == "x+1" && held.mode == "suggestions" && held.suggestion("x-1") == "x-1")
        precondition(!held.isCurrent(in: session, selection: [1], selectedGeneration: generation))
        precondition(!held.isCurrent(in: session, selection: selected, selectedGeneration: generation - 1))
        precondition(!held.isCurrent(in: session, selection: [], selectedGeneration: nil))
        precondition(edit("x", "inline-math").latex == "x")
        precondition(edit("x", "inline-math").suggestion("y") == "$y$")
        precondition(!FormulaEdit.isMixed("$x$", outputType: "auto"))
        precondition(FormulaEdit.isMixed("let $x^2$ be", outputType: "auto"))
        precondition(edit("x", "auto").suggestion("y") == "$y$")
        let mixed = edit("let $x$ be", "auto", "ink")
        precondition(mixed.latex == "x" && mixed.mode == "suggestions" && mixed.suggestion("y") == "let $y$ be")
        precondition(FormulaEdit("word", generation: generation, indices: [], outputType: "auto", returnMode: "suggestions") == nil)
        precondition(session.strokes == original && session.generation == generation, "Opening or previewing must leave ink intact")

        let redraw = edit("x", "formula", "ink")
        let paper = CGSize(width: 350, height: 160)
        let generated = [[["x": 0.0, "y": 0.0], ["x": 1.0, "y": 1.0]]]
        precondition(redraw.mode == "ink")
        precondition(!session.replaceGeneratedSelection([], indices: selected, generation: generation, paperSize: paper))
        precondition(!session.replaceGeneratedSelection(generated, indices: [4], generation: generation, paperSize: paper))
        precondition(session.strokes == original && session.generation == generation)
        precondition(session.replaceGeneratedSelection(generated, indices: redraw.indices, generation: redraw.generation, paperSize: paper))
        precondition(session.strokes.count == 3 && session.strokes[0] == original[0] && session.strokes[2] == original[2])
        for point in session.strokes[1] {
            precondition((100...150).contains(point["x"]!) && (60...100).contains(point["y"]!))
        }
        session.undo()
        precondition(session.strokes == original)
        precondition(!held.isCurrent(in: session, selection: selected, selectedGeneration: generation))
        precondition(!session.replaceGeneratedSelection(generated, indices: selected, generation: generation, paperSize: paper))
        session.deactivate()
        precondition(!held.isCurrent(in: session, selection: selected, selectedGeneration: generation))
        session.activate()
        session.append([["x": 314, "y": 157], ["x": 346, "y": 157]])
        let flat = session.strokes
        let plus = [[["x": 0.0, "y": 0.5], ["x": 1.0, "y": 0.5]],
                    [["x": 0.5, "y": 0.0], ["x": 0.5, "y": 1.0]]]
        let revision = session.generation
        precondition(session.replaceGeneratedSelection(plus, indices: [0], generation: revision, paperSize: paper))
        precondition(session.strokes[1][1]["y"]! - session.strokes[1][0]["y"]! >= 20)
        for point in session.strokes.flatMap({ $0 }) {
            precondition((0...350).contains(point["x"]!) && (0...160).contains(point["y"]!))
        }
        session.undo()
        precondition(session.strokes == flat)
        print("Formula editing respects the selection, generation, suggestion mode and undo")
    }
}

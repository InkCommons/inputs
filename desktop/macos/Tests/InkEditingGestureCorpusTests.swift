import Foundation

@main struct InkEditingGestureCorpusTests {
    struct Sample: Decodable { let id: String; let strokes: [[[String: Double]]] }
    static func main() throws {
        let samples = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        precondition(samples.count >= 18, "The synthetic corpus is incomplete")
        var checked = 0
        for sample in samples {
            guard let placed = SyntheticFormulaInk.place(sample.strokes, width: 676, height: 220, baseline: 150) else { fatalError("Synthetic ink cannot be placed: \(sample.id)") }
            var session = InkSession(); session.activate()
            for stroke in placed {
                precondition(!session.applyScratchOut(stroke), "Ordinary synthetic stroke triggered scratch-out: \(sample.id) stroke \(checked)")
                precondition(InkEditingGestures.lassoSelection(stroke, ink: session.strokes).isEmpty,
                             "Ordinary synthetic stroke triggered lasso: \(sample.id) stroke \(checked)")
                session.append(stroke); checked += 1
            }
        }
        print("Synthetic ordinary ink: \(samples.count) expressions, \(checked) strokes; no editing gestures triggered")
    }
}

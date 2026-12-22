import Foundation

@main struct InkEditingGesturesTests {
    static func main() {
        func stroke(_ points: [(Double, Double)]) -> [[String: Double]] { points.map { ["x": $0.0, "y": $0.1] } }
        let scratch = stroke([(0, 0), (40, 2), (80, 4), (5, 6), (78, 8), (3, 10), (77, 12), (4, 14), (80, 16)])
        precondition(InkEditingGestures.isScratchOut(scratch))
        precondition(InkEditingGestures.isScratchOut(Array(scratch.reversed())))
        let letterM = stroke([(0, 30), (0, 0), (12, 20), (24, 0), (36, 30)])
        let fraction = stroke([(0, 5), (30, 5), (60, 6), (90, 5)])
        let integral = stroke([(10, 0), (5, 3), (3, 10), (5, 20), (3, 30), (0, 35)])
        let twoTurns = stroke([(0, 0), (80, 4), (0, 8), (80, 12), (0, 16)])
        for ordinary in [letterM, fraction, integral, twoTurns, []] {
            precondition(!InkEditingGestures.isScratchOut(ordinary), "Ordinary ink must remain ink")
        }
        var invalid = scratch; invalid[3]["x"] = .infinity
        precondition(!InkEditingGestures.isScratchOut(invalid))
        let loop = (0...40).map { i -> [String: Double] in
            let angle = Double(i) * 2 * Double.pi / 40
            return ["x": 50 + 45 * cos(angle), "y": 50 + 30 * sin(angle)]
        }
        let inside = [["x": 45.0, "y": 45.0], ["x": 55.0, "y": 55.0]]
        let outside = [["x": 120.0, "y": 50.0]]
        let crossing = [["x": 50.0, "y": 50.0], ["x": 120.0, "y": 50.0]]
        precondition(InkEditingGestures.lassoSelection(loop, ink: [inside, outside, crossing]) == [0])
        precondition(InkEditingGestures.lassoSelection(Array(loop.reversed()), ink: [inside, outside]) == [0])
        precondition(InkEditingGestures.lassoSelection(loop, ink: [outside]).isEmpty, "An empty loop must remain ink")
        precondition(InkEditingGestures.lassoSelection(Array(loop.dropLast(10)), ink: [inside]).isEmpty, "An open curve must remain ink")
        precondition(InkEditingGestures.lassoSelection(invalid, ink: [inside]).isEmpty)
        print("Automatic scratch-out and lasso classification tests passed")
    }
}

import Foundation
import CoreGraphics

@main struct InkSelectionTests {
    static func main() {
        let strokes = [
            [["x": 0.0, "y": 5.0], ["x": 20.0, "y": 5.0]],
            [["x": 7.0, "y": 7.0]],
            [["x": 0.0, "y": 0.0], ["x": 4.0, "y": 20.0]],
            [["x": 0.0, "y": 0.0], ["x": 20.0, "y": 4.0]]
        ]
        let area = CGRect(x: 5, y: 4, width: 5, height: 5)
        precondition(InkSelection.indices(in: strokes, rect: area) == [0, 1])
        precondition(InkSelection.indices(in: strokes, rect: CGRect(x: 10, y: 9, width: -5, height: -5)) == [0, 1])
        precondition(InkSelection.indices(in: strokes, rect: CGRect(x: 5, y: 4, width: 1, height: 1)).isEmpty)
        precondition(InkSelection.indices(in: strokes, rect: CGRect(x: CGFloat.infinity, y: 0, width: 10, height: 10)).isEmpty)
        print("Ink selection geometry tests passed")
    }
}

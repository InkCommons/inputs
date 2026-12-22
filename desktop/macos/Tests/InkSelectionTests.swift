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
        let expanded = InkSelection.frame(for: [0], in: strokes, enclosing: area)
        precondition(expanded.minX <= 0 && expanded.maxX >= 20 && expanded.height >= 24)
        let bar = CGRect(x: 0, y: 0, width: 120, height: 24)
        let shrink = InkSelection.Drag(start: CGPoint(x: 120, y: 24), rect: bar)
            .transform(to: CGPoint(x: 60, y: 12))
        precondition(shrink.a < 1 && bar.applying(shrink).height >= 18, "Thin selections should shrink")
        let box = CGRect(x: 20, y: 30, width: 80, height: 40)
        let corners = InkSelection.corners(of: box)
        precondition(corners.count == 4)
        for corner in corners {
            let opposite = CGPoint(x: 2 * box.midX - corner.x, y: 2 * box.midY - corner.y)
            let start = CGPoint(x: corner.x + 2, y: corner.y - 2)
            let drag = InkSelection.Drag(start: start, rect: box)
            precondition(drag.transform(to: start).isIdentity)
            let end = CGPoint(x: start.x + corner.x - opposite.x, y: start.y + corner.y - opposite.y)
            let transform = drag.transform(to: end)
            precondition(opposite.applying(transform) == opposite)
            precondition(box.applying(transform).size == CGSize(width: 160, height: 80))
            let smaller = drag.transform(to: opposite)
            precondition(smaller.a > 0 && smaller.a < 1 && smaller.d == smaller.a)
        }
        precondition(InkSelection.Drag(start: CGPoint(x: 60, y: 50), rect: box)
            .transform(to: CGPoint(x: 65, y: 60)) == CGAffineTransform(translationX: 5, y: 10))
        print("Ink selection geometry tests passed")
    }
}

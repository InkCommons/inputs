import Foundation

@main struct InkPasteRoundTripTests {
    static func main() throws {
        let source = [[["x": 300.0, "y": 20.0, "t": 123_000_000.0, "pressure": 0.1],
                       ["x": 450.0, "y": 160.0, "t": 123_000_123.0, "pressure": 0.0]]]
        let encoded = try InkMLExport.serialize(source)
        let imported = try InkMLImport.parse(encoded)
        let positioned = SyntheticFormulaInk.place(imported, width: 600, height: 200, baseline: 130)!
        precondition(positioned[0][0]["t"] == source[0][0]["t"] && positioned[0][1]["pressure"] == 0)
        var session = InkSession(); session.activate()
        precondition(session.appendPastedInk(positioned) && !session.strokes.isEmpty)
        session.undo(); precondition(session.strokes.isEmpty)
        print("Pixel-coordinate InkML pastes and undoes without losing channels")
    }
}

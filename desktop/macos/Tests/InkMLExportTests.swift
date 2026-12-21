import Foundation

@main struct InkMLExportTests {
    static func main() throws {
        let ink: [[[String: Double]]] = [
            [["x": 1.25, "y": 2.5, "t": 123], ["x": 3, "y": 4, "t": 124]],
            [["x": 5, "y": 6, "t": 130, "pressure": 0.4]],
        ]
        let xml = try InkMLExport.serialize(ink)
        precondition(xml.contains("contextRef=\"#xyt\""))
        precondition(xml.contains("contextRef=\"#xytf\""))
        precondition(xml.contains("1.25 2.5 123.0, 3.0 4.0 124.0"))
        precondition(!xml.contains("truth"))
        do { _ = try InkMLExport.serialize([[["x": 1, "y": 2, "t": 0], ["x": 2, "y": 3]]]); fatalError("Intermittent channel accepted") } catch InkMLExport.ExportError.invalid {}
        do { _ = try InkMLExport.serialize([[["x": .nan, "y": 1]]]); fatalError("Non-finite value accepted") } catch InkMLExport.ExportError.invalid {}
        print("InkML export tests passed")
    }
}

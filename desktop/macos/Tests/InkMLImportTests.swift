import Foundation

@main struct InkMLImportTests {
    static func main() throws {
        let ink = [
            [["x": 1.0, "y": 2.0, "t": 3.0, "pressure": 0.4], ["x": 4.0, "y": 5.0, "t": 7.0, "pressure": 0.6]],
            [["x": -1.0, "y": 4.0]]
        ]
        let xml = try InkMLExport.serialize(ink)
        let roundTrip = try InkMLImport.parse(xml)
        let defaultFormat = try InkMLImport.parse("<ink xmlns=\"http://www.w3.org/2003/InkML\"><trace>1 2,3 4</trace></ink>")
        let inherited = try InkMLImport.parse("<ink xmlns=\"http://www.w3.org/2003/InkML\"><definitions><context xml:id=\"c\"><traceFormat><channel name=\"Y\"/><channel name=\"X\"/></traceFormat></context></definitions><traceGroup contextRef=\"#c\"><traceGroup><trace>2 1</trace></traceGroup></traceGroup></ink>")
        precondition(roundTrip == ink)
        precondition(defaultFormat.count == 1)
        precondition(inherited[0][0]["x"] == 1 && inherited[0][0]["y"] == 2)
        for invalid in ["<!DOCTYPE ink [<!ENTITY x SYSTEM 'file:///etc/passwd'>]><ink><trace>&x;</trace></ink>",
                        "<ink><trace contextRef=\"#missing\">1 2</trace></ink>",
                        "<ink><trace>1 2, 3 NaN</trace></ink>",
                        "<ink><traceGroup contextRef=\"#other\"><trace>1 2</trace></traceGroup></ink>",
                        "<ink><trace type=\"penUp\">1 2, 3 4</trace></ink>",
                        "<ink><traceFormat><channel name=\"X\"/><channel name=\"Y\"/><channel name=\"Z\"/></traceFormat><trace>1 2 3</trace></ink>",
                        "<ink><trace>1 2 3</trace></ink>"] {
            do { _ = try InkMLImport.parse(invalid); fatalError("Invalid ink accepted") } catch InkMLImport.ImportError.invalid { }
        }
        print("InkML import preserves supported channels and rejects invalid input")
    }
}

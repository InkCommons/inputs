import AppKit
import Foundation

/// Manual network smoke test. Uses only synthetic ink provided as a JSON file.
@main struct RecognitionSmoke {
    static func main() throws {
        guard CommandLine.arguments.count == 3 else { fatalError("Expected resource directory and synthetic ink JSON") }
        let strokes = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))) as! [[[String: Double]]]
        let application = NSApplication.shared
        let engine = try RecognitionEngine(resourceURL: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        let types = ["auto", "text", "number", "alphanumeric", "inline-math", "formula"]
        var submitted = false
        engine.onState = { ready, error in
            if let error { fputs("Engine: \(error)\n", stderr); exit(1) }
            if ready && !submitted {
                submitted = true
                engine.papers { entries in
                    guard entries.count == 72 else { fputs("Paper catalogue incomplete\n", stderr); exit(1) }
                    func checkPaper(_ index: Int) {
                        if index == entries.count {
                            print("All 72 paper geometries verified")
                            engine.submit(strokes: strokes, generation: 1, outputType: types[0])
                            return
                        }
                        guard let id = entries[index]["id"] else { fputs("Paper ID missing\n", stderr); exit(1) }
                        engine.paperGeometry(id: id, width: 1800, height: 190) { json in
                            guard let json, PaperGeometry(json) != nil else { fputs("Paper geometry invalid: \(id)\n", stderr); exit(1) }
                            checkPaper(index + 1)
                        }
                    }
                    checkPaper(0)
                }
            }
        }
        engine.onResult = { generation, candidates, mathmls, error in
            if generation == 7 {
                guard error == nil, candidates.first.map({ $0.contains("\\frac") && $0.contains("1 + x") }) == true, !mathmls.isEmpty else {
                    fputs("Mixed synthetic fraction was not proposed: \(error ?? "unknown")\n", stderr); exit(1)
                }
                print("Mixed synthetic fraction prioritized"); fflush(stdout); exit(0)
            }
            guard generation >= 1, generation <= UInt64(types.count), error == nil, !candidates.isEmpty else {
                fputs("Recognition returned no candidates: \(error ?? "unknown")\n", stderr); exit(1)
            }
            print("Synthetic recognition succeeded: \(types[Int(generation) - 1])")
            fflush(stdout)
            if generation == UInt64(types.count) {
                let paths: [[(Double, Double)]] = [
                    [(480,45),(500,25),(500,75)], [(440,100),(470,101),(510,103),(540,101),(570,90)], [(455,145),(475,115),(475,160)],
                    [(500,137),(535,137)], [(518,120),(518,155)], [(544,127),(565,153)], [(565,127),(544,153)],
                ]
                let fraction = paths.map { path in path.enumerated().map { index, point in ["x": point.0, "y": point.1, "t": Double(index * 20)] } }
                engine.submit(strokes: strokes + fraction, generation: 7, outputType: "auto")
                return
            }
            let next = generation + 1
            engine.submit(strokes: strokes, generation: next, outputType: types[Int(next) - 1])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 180) { fputs("Recognition timed out\n", stderr); exit(1) }
        application.run()
        withExtendedLifetime(engine) {}
    }
}

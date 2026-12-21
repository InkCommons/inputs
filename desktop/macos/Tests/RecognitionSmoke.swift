import AppKit
import Foundation

/// Manual network smoke test. Uses only synthetic ink provided as a JSON file.
@main struct RecognitionSmoke {
    static func main() throws {
        guard CommandLine.arguments.count == 3 else { fatalError("Expected resource directory and synthetic ink JSON") }
        let strokes = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))) as! [[[String: Double]]]
        let application = NSApplication.shared
        let engine = try RecognitionEngine(resourceURL: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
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
                            engine.submit(strokes: strokes, generation: 1)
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
        engine.onResult = { generation, candidates, error in
            guard generation == 1, error == nil, !candidates.isEmpty else {
                fputs("Recognition returned no candidates: \(error ?? "unknown")\n", stderr); exit(1)
            }
            print("Synthetic recognition: \(candidates.joined(separator: ", "))")
            fflush(stdout)
            exit(0)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { fputs("Recognition timed out\n", stderr); exit(1) }
        application.run()
        withExtendedLifetime(engine) {}
    }
}

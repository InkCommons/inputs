import AppKit

@main struct PasteGeneratorTests {
    static func main() throws {
        _ = NSApplication.shared
        let generator = try PasteGenerator(resourceURL: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        for (text, kind) in [("bonjour", "text"), ("\\frac{1}{1-x}", "formula")] {
            var done = false, output: [[[String: Double]]]?, error: String?
            precondition(generator.submit(text: text, kind: kind) { points, failure in output = points; error = failure; done = true })
            let deadline = Date(timeIntervalSinceNow: 20)
            while Date() < deadline && !done { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
            precondition(done && error == nil && (output?.count ?? 0) > 1, "Local handwriting generator failed: \(error ?? "timeout")")
        }
        print("Local handwriting generator produces text and formula strokes")
    }
}

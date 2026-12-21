import Foundation

@main struct SyntheticPreviewTests {
    static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let strokes = try JSONSerialization.jsonObject(with: data) as! [[[String: Double]]]
        for size in [16.0, 30.0, 48.0] {
            let baseline = 196.0 * 0.67
            let aligned = SyntheticPreview.aligned(strokes, baseline: baseline, guideSize: size)
            let lowercaseO = aligned[1].prefix(18).compactMap { $0["y"] }
            precondition(abs(lowercaseO.min()! - (baseline - size)) < 1)
            precondition(abs(lowercaseO.max()! - baseline) < 1)
            let ascender = baseline - aligned[0].compactMap { $0["y"] }.min()!
            let descender = aligned[1].compactMap { $0["y"] }.max()! - baseline
            precondition((2.5 * size...3.2 * size).contains(ascender))
            precondition((1.5 * size...2.2 * size).contains(descender))
        }
        print("Synthetic preview baseline and lowercase height verified")
    }
}

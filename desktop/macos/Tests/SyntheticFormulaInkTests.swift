import Foundation

@main struct SyntheticFormulaInkTests {
    static func main() {
        let input: [[[String: Double]]] = [
            [["x": 0, "y": -1, "t": 0, "pressure": 0.5], ["x": 1, "y": -0.5, "t": 20, "pressure": 0.6]],
            [["x": 0.3, "y": 0.7, "t": 30, "pressure": 0.4]]
        ]
        let output = SyntheticFormulaInk.place(input, width: 500, height: 200, baseline: 130)!
        precondition(output.count == 2 && output[1].count == 1)
        precondition(output.flatMap { $0 }.allSatisfy { (12...488).contains($0["x"]!) && (12...188).contains($0["y"]!) })
        let xs = output.flatMap { $0 }.map { $0["x"]! }
        precondition(abs((xs.min()! + xs.max()!) / 2 - 250) < 0.0001, "The formula must be centered in the visible sheet")
        precondition(abs(output[0][0]["y"]! - 70) < 0.0001, "The formula should retain the paper baseline when it fits")
        precondition(output[0][1]["t"] == 20 && output[0][1]["pressure"] == 0.6)
        precondition(SyntheticFormulaInk.place([], width: 500, height: 200, baseline: 130) == nil)
        precondition(SyntheticFormulaInk.place(input, width: 20, height: 200, baseline: 130) == nil)
        var invalid = input; invalid[0][0]["x"] = .nan
        precondition(SyntheticFormulaInk.place(invalid, width: 500, height: 200, baseline: 130) == nil)
        let xyOnly = [[["x": 1.0, "y": 2.0], ["x": 2.0, "y": 3.0]]]
        let pasted = SyntheticFormulaInk.place(xyOnly, width: 300, height: 200, baseline: 130, center: false, xOffset: 500)!
        precondition(pasted[0][0]["x"] == 512 && pasted[0][0]["t"] == nil && pasted[0][0]["pressure"] == nil)
        let dropped = SyntheticFormulaInk.place(xyOnly, width: 300, height: 200, baseline: 90, center: true, xOffset: 500)!
        precondition(abs((dropped[0][0]["x"]! + dropped[0][1]["x"]!) / 2 - 650) < 0.0001, "A drop should be centered at its intended position")
        let pixelInk = [[["x": 375.0, "y": 31.0, "t": 134_382_571.0, "pressure": 0.13],
                         ["x": 496.0, "y": 148.0, "t": 134_384_813.0, "pressure": 0.0]]]
        let pixelPlaced = SyntheticFormulaInk.place(pixelInk, width: 500, height: 200, baseline: 130)
        precondition(pixelPlaced != nil, "Normal pixel-coordinate InkML must be allowed to downscale")
        precondition(pixelPlaced![0][1]["t"] == 134_384_813.0 && pixelPlaced![0][1]["pressure"] == 0.0)
        print("Synthetic formula placement tests passed")
    }
}

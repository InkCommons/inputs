import Foundation

/// A long press targets one reading of a particular page or stroke selection.
struct FormulaEdit {
    enum Wrap: String, CaseIterable {
        case root = "Square root", fraction = "Fraction", power = "Power", index = "Subscript"

        func apply(_ value: String) -> String {
            switch self {
            case .root: return "\\sqrt{\(value)}"
            case .fraction: return "\\frac{\(value)}{1}"
            case .power: return "{\(value)}^{2}"
            case .index: return "{\(value)}_{1}"
            }
        }
    }

    let candidate: String
    let generation: UInt64
    let indices: [Int]
    let latex: String
    let mode: String
    private let prefix: String
    private let suffix: String

    init?(_ candidate: String, generation: UInt64, indices: [Int], outputType: String, returnMode: String) {
        self.candidate = candidate
        self.generation = generation
        self.indices = indices
        let parts = candidate.components(separatedBy: "$")
        if outputType == "formula" {
            latex = candidate; prefix = ""; suffix = ""
        } else if parts.count == 3 {
            latex = parts[1]; prefix = parts[0] + "$"; suffix = "$" + parts[2]
        } else if !indices.isEmpty, parts.count == 1, ["inline-math", "auto"].contains(outputType) {
            // The explicit hold lets the writer correct even a misread symbol.
            // Mark it as math for both rendering and later ink generation.
            latex = candidate; prefix = "$"; suffix = "$"
        } else { return nil }
        guard !latex.isEmpty else { return nil }
        // The generator only sees the formula. Never erase adjacent prose.
        mode = !indices.isEmpty && Self.isMixed(candidate, outputType: outputType) ? "suggestions" : returnMode
    }

    static func isMixed(_ candidate: String, outputType: String) -> Bool {
        guard outputType != "formula" else { return false }
        let parts = candidate.components(separatedBy: "$")
        return parts.count == 3 && !parts[1].isEmpty && (!parts[0].isEmpty || !parts[2].isEmpty)
    }

    func suggestion(_ edited: String) -> String { prefix + edited + suffix }

    func isCurrent(in session: InkSession, selection: [Int], selectedGeneration: UInt64?) -> Bool {
        selection == indices && (indices.isEmpty || selectedGeneration == generation)
            && indices.allSatisfy { session.strokes.indices.contains($0) }
            && session.mayCommit(generation: generation, text: candidate)
    }
}

extension InkSession {
    /// Use the same fit and single undo step for a tap and an editor redraw.
    mutating func replaceGeneratedSelection(_ raw: [[[String: Double]]], indices: [Int], generation: UInt64, paperSize: CGSize) -> Bool {
        guard self.generation == generation, !indices.isEmpty,
              indices.allSatisfy({ strokes.indices.contains($0) }) else { return false }
        let points = indices.flatMap { strokes[$0] }
        let xs = points.compactMap { $0["x"] }, ys = points.compactMap { $0["y"] }
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return false }
        // The placer reserves 12 points per side. Leave room to turn a flat
        // minus into a legible plus, including near the edge of the paper.
        let sheetWidth = Double(paperSize.width), sheetHeight = Double(paperSize.height)
        let width = min(sheetWidth, max(24, maxX - minX) + 24)
        let height = min(sheetHeight, max(24, maxY - minY) + 24)
        guard width >= 48, height >= 48 else { return false }
        let left = min(sheetWidth - width, max(0, (minX + maxX - width) / 2))
        let top = min(sheetHeight - height, max(0, (minY + maxY - height) / 2))
        guard var placed = SyntheticFormulaInk.place(raw, width: width, height: height, baseline: height * 0.67, xOffset: left) else { return false }
        for i in placed.indices {
            for j in placed[i].indices { placed[i][j]["y", default: 0] += top }
        }
        return replaceSelection(indices: indices, expectedGeneration: generation, with: placed)
    }
}

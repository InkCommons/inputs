import Foundation
import CoreGraphics

@main struct InkSessionTests {
    static func main() {
        let point = ["x": 1.0, "y": 2.0, "t": 3.0]
        var session = InkSession()
        session.activate()
        session.append([point])
        let first = session.generation
        precondition(session.mayCommit(generation: first, text: "bonjour"))
        precondition(!session.mayCommit(generation: first, text: ""))
        session.beginStroke()
        precondition(!session.mayCommit(generation: first, text: "bonjour"))
        session.append([point])
        precondition(!session.mayCommit(generation: first, text: "bonjour"))
        let second = session.generation
        session.deactivate()
        session.activate()
        session.append([point])
        precondition(!session.mayCommit(generation: second, text: "bonjour"))
        session.activate(sensitive: true)
        session.append([point])
        precondition(session.strokes.isEmpty)
        precondition(!session.mayCommit(generation: session.generation, text: "secret"))
        session.activate()
        session.append([["x": 0, "y": 0], ["x": 100, "y": 0]])
        session.append([["x": 50, "y": 50]])
        let beforeErase = session.generation
        precondition(!session.erase(x: 50, y: 30, radius: 5))
        precondition(session.generation == beforeErase)
        precondition(session.erase(x: 50, y: 3, radius: 5))
        precondition(session.strokes.count == 1)
        precondition(!session.mayCommit(generation: beforeErase, text: "old"))
        precondition(session.erase(x: 50, y: 50, radius: 5))
        precondition(session.strokes.isEmpty)
        session.append([point])
        let original = session.strokes
        let generated = [[["x": 70.0, "y": 20.0, "t": 1.0, "pressure": 0.5]]]
        let oldGeneration = session.generation
        precondition(session.replaceWithSynthetic(generated))
        precondition(!session.mayCommit(generation: oldGeneration, text: "old"))
        session.append([["x": 100, "y": 100]])
        precondition(session.erase(x: 70, y: 20))
        session.undo(); precondition(session.strokes.count == 2)
        session.undo(); precondition(session.strokes == generated)
        session.undo(); precondition(session.strokes == original)
        session.activate(sensitive: true)
        precondition(!session.replaceWithSynthetic(generated))
        session.activate()
        let left = [["x": 1.0, "y": 1.0, "t": 42.0, "pressure": 0.5]], middle = [["x": 2.0, "y": 2.0]], right = [["x": 3.0, "y": 3.0]]
        session.append(left); session.append(middle); session.append(right)
        let beforeSelection = session.strokes, selectionGeneration = session.generation
        let replacement = [[["x": 9.0, "y": 9.0]]]
        precondition(!session.replaceSelection(indices: [1, 1], expectedGeneration: selectionGeneration, with: replacement))
        precondition(!session.replaceSelection(indices: [3], expectedGeneration: selectionGeneration, with: replacement))
        precondition(!session.replaceSelection(indices: [1], expectedGeneration: selectionGeneration &- 1, with: replacement))
        precondition(session.strokes == beforeSelection)
        precondition(session.replaceSelection(indices: [1], expectedGeneration: selectionGeneration, with: replacement))
        precondition(session.strokes == [left, replacement[0], right])
        precondition(!session.replaceSelection(indices: [0], expectedGeneration: selectionGeneration, with: replacement))
        session.undo(); precondition(session.strokes == beforeSelection)
        let moveGeneration = session.generation
        precondition(!session.moveSelection(indices: [0], expectedGeneration: moveGeneration &- 1, dx: 2, dy: 3, width: 100, height: 100))
        precondition(!session.moveSelection(indices: [0], expectedGeneration: moveGeneration, dx: -10, dy: 0, width: 100, height: 100))
        precondition(session.strokes == beforeSelection)
        precondition(session.moveSelection(indices: [0, 2], expectedGeneration: moveGeneration, dx: 2, dy: 3, width: 100, height: 100))
        precondition(session.strokes[0][0]["x"] == 3 && session.strokes[0][0]["y"] == 4 && session.strokes[1] == middle)
        precondition(session.strokes[0][0]["t"] == 42 && session.strokes[0][0]["pressure"] == 0.5)
        precondition(session.strokes[2][0]["x"] == 5 && session.strokes[2][0]["y"] == 6)
        session.undo(); precondition(session.strokes == beforeSelection)
        // Scale the fraction as one edit, with an unrelated stroke between its parts.
        var sheet = InkSession()
        sheet.activate()
        sheet.append([["x": 40, "y": 20, "t": 1, "pressure": 0.6]])
        sheet.append([["x": 20, "y": 40], ["x": 60, "y": 40]])
        sheet.append(right)
        sheet.append([["x": 40, "y": 60, "t": 8, "pressure": 0.2]])
        let fraction = sheet.strokes, stamp = sheet.generation
        let scale = CGAffineTransform(a: 2, b: 0, c: 0, d: 2, tx: -20, ty: -20)
        func resize(_ transform: CGAffineTransform, _ indices: [Int] = [0, 1, 3]) -> Bool {
            sheet.transformSelection(indices: indices, expectedGeneration: stamp,
                                     by: transform, width: 100, height: 100)
        }
        precondition(!resize(.identity))
        precondition(!resize(scale, [0, 0]))
        precondition(!resize(CGAffineTransform(scaleX: -1, y: -1)))
        precondition(!resize(CGAffineTransform(scaleX: .nan, y: .nan)))
        precondition(!resize(CGAffineTransform(scaleX: 2, y: 2)), "No partial out-of-bounds edit")
        precondition(sheet.strokes == fraction && sheet.generation == stamp)
        precondition(resize(scale))
        let enlarged = sheet.strokes
        precondition(enlarged[0] == [["x": 60, "y": 20, "t": 1, "pressure": 0.6]])
        precondition(enlarged[1] == [["x": 20, "y": 60], ["x": 100, "y": 60]])
        precondition(enlarged[2] == right)
        precondition(enlarged[3] == [["x": 60, "y": 100, "t": 8, "pressure": 0.2]])
        precondition(!resize(CGAffineTransform(scaleX: 0.5, y: 0.5)), "Stale edit")
        sheet.undo(); precondition(sheet.strokes == fraction)
        sheet.redo(); precondition(sheet.strokes == enlarged)
        let deleteGeneration = session.generation
        precondition(!session.deleteSelection(indices: [0, 0], expectedGeneration: deleteGeneration))
        precondition(!session.deleteSelection(indices: [0], expectedGeneration: deleteGeneration &- 1))
        precondition(session.deleteSelection(indices: [0, 2], expectedGeneration: deleteGeneration))
        precondition(session.strokes == [middle])
        session.undo(); precondition(session.strokes == beforeSelection)
        precondition(session.deleteSelection(indices: [0, 1, 2], expectedGeneration: session.generation))
        precondition(session.strokes.isEmpty && session.canUndo)
        session.undo(); precondition(session.strokes == beforeSelection)
        let fresh = session.generation
        precondition(!session.replaceSelection(indices: [0], expectedGeneration: fresh, with: []))
        precondition(session.strokes == beforeSelection)
        session.deactivate()
        precondition(!session.replaceSelection(indices: [0], expectedGeneration: session.generation, with: replacement))
        session.activate()
        let wipeLeft = [["x": 1.0, "y": 1.0]], wipeRight = [["x": 80.0, "y": 1.0]], untouched = [["x": 160.0, "y": 1.0]]
        session.append(wipeLeft); session.append(wipeRight); session.append(untouched)
        let beforeWipe = session.strokes
        session.beginErase()
        precondition(session.erase(x: 1, y: 1) && session.erase(x: 80, y: 1))
        precondition(session.strokes == [untouched])
        session.endErase()
        session.undo(); precondition(session.strokes == beforeWipe, "One undo must restore the whole eraser drag")
        session.beginErase(); precondition(!session.erase(x: 300, y: 300)); session.endErase()
        session.undo(); precondition(session.strokes == [wipeLeft, wipeRight], "A missed eraser gesture must not create an undo step")
        session.activate()
        let crossed = [["x": 40.0, "y": -10.0], ["x": 40.0, "y": 30.0]]
        session.append(crossed); session.append(untouched)
        let beforeScratch = session.strokes
        let scratch: [[String: Double]] = [(0.0,0.0),(40,2),(80,4),(5,6),(78,8),(3,10),(77,12),(4,14),(80,16)].map { ["x": $0.0, "y": $0.1] }
        precondition(session.applyScratchOut(scratch) && session.strokes == [untouched])
        session.undo(); precondition(session.strokes == beforeScratch, "Scratch-out undo must restore the original ink")
        let missedScratch = scratch.map { ["x": $0["x"]! + 1_000, "y": $0["y"]!] }
        let beforeMiss = session.generation
        precondition(!session.applyScratchOut(missedScratch) && session.strokes == beforeScratch && session.generation == beforeMiss)
        precondition(session.canRedo)
        session.redo()
        precondition(session.strokes == [untouched] && !session.canRedo)
        session.undo()
        precondition(session.openFiles([(title: "Page", ink: [untouched])]))
        precondition(!session.canRedo)
        session.undo()
        precondition(session.canRedo)
        let pageID = session.selectedFile
        precondition(session.selectFile(nil) && session.canRedo)
        session.redo()
        precondition(session.strokes == [untouched])
        precondition(session.selectFile(pageID) && session.canRedo && session.strokes.isEmpty)
        session.redo()
        precondition(session.strokes == [untouched])
        session.undo()
        session.append([point])
        precondition(!session.canRedo)
        session.undo()
        session.deactivate()
        precondition(!session.canRedo)
        session.activate()

        let leftStroke = [["x": 80.0, "y": 50.0], ["x": 80.0, "y": 110.0]]
        let rightStroke = [["x": 200.0, "y": 50.0, "pressure": 0.6, "t": 28.0]]
        session.append(leftStroke)
        session.append(rightStroke)
        let allSpacing = Set(InkEditingGestures.Spacing.allCases)
        // Write |x| and ‖x‖ between existing marks where a downward stroke
        // would otherwise move the right-hand side.
        for bars in [[110.0, 170.0], [100.0, 110.0, 170.0, 180.0]] {
            var expression = session
            expression.append([["x": 130, "y": 65], ["x": 150, "y": 95]])
            expression.append([["x": 130, "y": 95], ["x": 150, "y": 65]])
            for x in bars {
                let bar = [["x": x, "y": 45.0], ["x": x, "y": 110.0]]
                let before = expression.strokes
                precondition(expression.applyGesture(bar, spacingArea: CGSize(width: 400, height: 150),
                                                     spacing: [.insert, .bridge], scratch: true, lasso: true) == nil)
                expression.append(bar)
                precondition(expression.strokes == before + [bar])
            }
        }
        let spacingCases: [([(Double, Double)], Double)] = [
            ([(140, 45), (140, 110)], 24),
            ([(125, 92), (140, 65), (155, 92)], 40),
            ([(149, 80), (139, 66), (130, 75)], 40),
            ([(131, 80), (140, 70), (149, 80)], 40),
            ([(73, 92), (135, 32), (143, 34), (207, 87)], 134),
            ([(96, 89), (105, 66), (170, 66), (187, 89)], -112)
        ]
        for (samples, dx) in spacingCases {
            let path = samples.map { ["x": $0.0, "y": $0.1] }
            let kind: InkEditingGestures.Spacing = dx == 24 ? .space : dx < 0 ? .bridge : .insert
            let area = CGSize(width: 400, height: 150)
            precondition(session.applyGesture(path, spacingArea: area, spacing: allSpacing.subtracting([kind]),
                                              scratch: true, lasso: true) == nil)
            precondition(session.applyGesture(path, spacingArea: area, spacing: [kind], scratch: false, lasso: false) != nil)
            var moved = rightStroke
            moved[0]["x"] = 200 + dx
            precondition(session.strokes == [leftStroke, moved])
            session.undo()
            precondition(session.strokes == [leftStroke, rightStroke])
            session.redo()
            precondition(session.strokes == [leftStroke, moved])
            session.undo()
        }
        for shape: [(Double,Double)] in [[(131,66),(140,80),(149,66)], [(122,80),(155,60),(158,80)]] {
            let path = shape.map { ["x": $0.0, "y": $0.1] }
            precondition(session.applyGesture(path, spacingArea: CGSize(width: 300, height: 150), spacing: allSpacing, scratch: false, lasso: false) == nil)
        }
        let down = [["x": 140.0, "y": 45.0], ["x": 140.0, "y": 110.0]]
        precondition(session.applyGesture(down, spacingArea: CGSize(width: 210, height: 150), spacing: allSpacing, scratch: false, lasso: false) == nil)
        precondition(session.applyGesture(down.reversed(), spacingArea: CGSize(width: 300, height: 150), spacing: allSpacing, scratch: false, lasso: false) == nil)
        session.append([["x": 130, "y": 50], ["x": 150, "y": 50]])
        precondition(session.applyGesture(down, spacingArea: CGSize(width: 300, height: 150), spacing: allSpacing, scratch: false, lasso: false) == nil)
        session.undo()
        session.clear()
        precondition(!session.canUndo && !session.canRedo)
        // Two independent commands on neighbouring symbols, then undo both.
        let other = [["x": 110.0, "y": -28.0], ["x": 132.0, "y": -28.0]]
        session.append(crossed); session.append(other)
        let slanted: [(Double, Double)] = [(10.0, 6.0), (60, -8), (12, 12), (70, -5), (18, 19), (62, 12)]
        let vertical: [(Double, Double)] = [(116.0, -50.0), (117, -10), (122, -46), (125, -7)]
        precondition(session.applyScratchOut(slanted.map { ["x": $0.0, "y": $0.1] }))
        precondition(session.strokes == [other])
        precondition(session.applyScratchOut(vertical.map { ["x": $0.0, "y": $0.1] }))
        precondition(session.strokes.isEmpty)
        session.undo(); precondition(session.strokes == [other])
        session.undo(); precondition(session.strokes == [crossed, other])
        session.activate()
        let pasted = [[["x": 7.0, "y": 8.0]]]
        precondition(session.appendPastedInk(pasted) && session.strokes == pasted)
        precondition(session.canUndo)
        session.undo(); precondition(session.strokes.isEmpty)
        session.append([point]); let writing = session.strokes
        let a = [[["x": 1.0, "y": 1.0]]], b = [[["x": 2.0, "y": 2.0]]]
        precondition(session.openFiles([(title: "a.inkml", ink: a), (title: "b.inkml", ink: b)]))
        precondition(session.fileTabs.count == 2 && session.strokes == a)
        let aID = session.fileTabs[0].id, bID = session.fileTabs[1].id
        let beforeSwitch = session.generation
        session.append([["x": 4, "y": 4]])
        let editedA = session.strokes
        precondition(session.selectFile(bID) && session.strokes == b)
        precondition(!session.mayCommit(generation: beforeSwitch, text: "stale"))
        precondition(session.selectFile(aID) && session.strokes == editedA)
        precondition(session.selectFile(nil) && session.strokes == writing)
        let count = session.fileTabs.count
        precondition(!session.openFiles([(title: "bad.inkml", ink: [])]) && session.fileTabs.count == count)
        session.deactivate(); precondition(session.fileTabs.isEmpty && session.strokes.isEmpty)
        print("InkSession tests passed")
    }
}

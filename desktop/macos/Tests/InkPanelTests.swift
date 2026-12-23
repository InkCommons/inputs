import AppKit

private final class FakeDrag: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard(name: .init(UUID().uuidString))
    var draggingDestinationWindow: NSWindow? = nil
    var draggingSourceOperationMask: NSDragOperation = .copy
    var draggingLocation: NSPoint = .zero
    var draggedImageLocation: NSPoint = .zero
    var draggedImage: NSImage? = nil
    var draggingSource: Any? = nil
    var draggingSequenceNumber: Int = 1
    var draggingFormation: NSDraggingFormation = .none
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    var springLoadingHighlight: NSSpringLoadingHighlight = .none
    func slideDraggedImage(to screenPoint: NSPoint) {}
    override func namesOfPromisedFilesDropped(atDestination dropDestination: URL) -> [String]? { nil }
    func enumerateDraggingItems(options: NSDraggingItemEnumerationOptions = [], for view: NSView?, classes classArray: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey : Any] = [:], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
    func resetSpringLoading() {}
}

@main struct InkPanelTests {
    // These are the timed InkML files played in Gesture demos. Test both
    // the original channels and the same ink with per-point pressure.
    static func verifyDemo(_ example: InkGestureExample) {
        guard let demo = InkGestureDemo(example) else { fatalError("Invalid demo fixture") }
        precondition(demo.ink.count == 5 && demo.command.allSatisfy { $0["t"] != nil })
        precondition(!demo.matches([["x": 0, "y": 0]]))
        for withPressure in [false, true] {
            var original = demo.ink
            if withPressure {
                for i in original.indices {
                    for j in original[i].indices {
                        original[i][j]["pressure"] = Double(j + 1) / 10
                    }
                }
            }
            var page = InkSession()
            page.activate()
            for stroke in original { page.append(stroke) }
            page.beginStroke()
            let action = page.applyGesture(demo.command, spacingArea: CGSize(width: 260, height: 100),
                                           spacing: Set(InkEditingGestures.Spacing.allCases), scratch: true, lasso: true)
            var expected = original
            switch example {
            case .insert, .space, .bridge:
                let dx: Double = example == .insert ? 40 : example == .space ? 24 : -39
                precondition(action == .shift([2, 3, 4], dx), example.rawValue)
                for i in 2...4 {
                    for j in expected[i].indices { expected[i][j]["x"]! += dx }
                }
            case .short, .slanted, .vertical:
                precondition(action == .erase, example.rawValue)
                expected.removeFirst(2)
            case .loop:
                precondition(action == .select([0, 1]) && page.strokes == original)
                precondition(page.deleteSelection(indices: [0, 1], expectedGeneration: page.generation))
                expected.removeFirst(2)
            }
            if !withPressure {
                precondition(demo.outcome(demo.command) == (example == .loop ? original : expected), example.rawValue)
            }
            precondition(page.strokes == expected, example.rawValue)
            page.undo()
            precondition(page.strokes == original, example.rawValue)
            page.redo()
            precondition(page.strokes == expected, example.rawValue)
        }
    }

    static func main() {
        _ = NSApplication.shared
        let suite = "org.inkcommons.inputs.panel-test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = InputPreferences(defaults: defaults)
        let panel = InkPanel(preferences: preferences)
        precondition(panel.becomesKeyOnlyIfNeeded)
        precondition(panel.activePointerMode == .pen)
        panel.showCandidates(["bonjour", "bonsoir"])
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
        guard let content = panel.contentView else { fatalError("No panel content") }
        guard let typeMenu = descendants(content).compactMap({ $0 as? NSPopUpButton }).first(where: { $0.itemTitles.contains("Formula (LaTeX)") }) else { fatalError("No input type menu") }
        var typeChanges = 0
        panel.onOutputTypeChanged = { typeChanges += 1 }
        typeMenu.selectItem(withTitle: "Number")
        precondition(typeMenu.sendAction(typeMenu.action, to: typeMenu.target))
        precondition(preferences.outputType == "number" && typeChanges == 1)
        typeMenu.selectItem(withTitle: "Auto")
        precondition(typeMenu.sendAction(typeMenu.action, to: typeMenu.target))
        precondition(preferences.outputType == "auto" && typeChanges == 2)
        func button(_ title: String) -> NSButton {
            guard let item = descendants(content).compactMap({ $0 as? NSButton }).first(where: { $0.title == title || $0.accessibilityLabel() == title }) else {
                fatalError("Button not found: \(title)")
            }
            return item
        }
        precondition(descendants(content).compactMap { $0 as? NSPopUpButton }.contains { $0.itemTitles.contains("Grid") })
        InkGestureExample.allCases.forEach(verifyDemo)
        button("⚙").performClick(nil)
        button("Gesture demos…").performClick(nil)
        guard let practice = descendants(content).compactMap({ $0 as? GesturePracticeView }).first else { fatalError("Missing practice surface") }
        precondition(!practice.isHiddenOrHasHiddenAncestor && practice.example == .insert)
        // Replay the exact demo coordinates as local view events. Do not
        // send events to the window server or to the user's input client.
        for item in InkGestureExample.allCases {
            button(item.rawValue).performClick(nil)
            guard let demo = InkGestureDemo(item) else { fatalError(item.rawValue) }
            let scale = min(practice.bounds.width / 260, practice.bounds.height / 100)
            for (index, point) in demo.command.enumerated() {
                let position = CGPoint(x: practice.bounds.midX + (point["x"]! - 123) * scale,
                                       y: practice.bounds.midY + (point["y"]! - 45) * scale)
                let type: NSEvent.EventType = index == 0 ? .leftMouseDown :
                    (index == demo.command.count - 1 ? .leftMouseUp : .leftMouseDragged)
                let event = NSEvent.mouseEvent(with: type, location: practice.convert(position, to: nil),
                                               modifierFlags: [], timestamp: point["t"]! / 1000,
                                               windowNumber: panel.windowNumber, context: nil,
                                               eventNumber: index, clickCount: 1, pressure: 0.5)!
                switch type {
                case .leftMouseDown: practice.mouseDown(with: event)
                case .leftMouseUp: practice.mouseUp(with: event)
                default: practice.mouseDragged(with: event)
                }
            }
            precondition(descendants(content).compactMap { $0 as? NSTextField }.contains {
                $0.stringValue.hasPrefix("Gesture recognized.")
            }, item.rawValue)
        }
        button("Short scratch").performClick(nil)
        precondition(practice.example == .short)
        button("Replay").performClick(nil)
        button("Back to settings").performClick(nil)
        precondition(practice.isHiddenOrHasHiddenAncestor && preferences.spacingGestures.isEmpty)
        button("Done").performClick(nil)
        let gestureMenu = panel.makeGestureMenu()
        guard let scratchSetting = gestureMenu.item(withTitle: "Scratch out ink"),
              let lassoSetting = gestureMenu.item(withTitle: "Circle ink to select") else { fatalError("No gesture settings") }
        guard let preview = gestureMenu.items.last?.view as? GesturePracticeView else { fatalError("Missing gesture preview") }
        precondition(preview.hitTest(.zero) == nil)
        for example in [InkGestureExample.insert, .bridge, .space] {
            guard let toggle = gestureMenu.item(withTitle: example.rawValue) else { fatalError(example.rawValue) }
            precondition(toggle.state == .off)
            gestureMenu.delegate?.menu?(gestureMenu, willHighlight: toggle)
            precondition(preview.example == example)
            guard let item = gestureMenu.item(withTitle: example.rawValue + "…") else { fatalError(example.rawValue) }
            precondition(item.image?.isTemplate == true && item.isEnabled)
            gestureMenu.delegate?.menu?(gestureMenu, willHighlight: item)
            precondition(preview.example == example)
            precondition(preferences.spacingGestures.isEmpty && practice.isHiddenOrHasHiddenAncestor)
            gestureMenu.delegate?.menuDidClose?(gestureMenu)
            precondition(!preview.isPlaying)
            button("⚙").performClick(nil)
            gestureMenu.performActionForItem(at: gestureMenu.index(of: item))
            precondition(!practice.isHiddenOrHasHiddenAncestor && practice.example == example)
            precondition(preferences.spacingGestures.isEmpty)
            button("Back to settings").performClick(nil)
            button("Done").performClick(nil)
        }
        // An ordinary default-mode timer would freeze while the menu tracks.
        preview.show(.bridge, replay: true)
        precondition(preview.isPlaying)
        let deadline = Date(timeIntervalSinceNow: 3)
        while preview.isPlaying && Date() < deadline {
            if !RunLoop.current.run(mode: .eventTracking, before: deadline) { break }
        }
        precondition(!preview.isPlaying, "Menu preview must finish during event tracking")
        precondition(scratchSetting.image != nil && lassoSetting.image != nil)
        gestureMenu.delegate?.menu?(gestureMenu, willHighlight: scratchSetting)
        precondition(preview.example == .short)
        gestureMenu.delegate?.menu?(gestureMenu, willHighlight: lassoSetting)
        precondition(preview.example == .loop)
        gestureMenu.delegate?.menuDidClose?(gestureMenu)
        // The former shared preference must never opt a writer into ↓.
        defaults.set(true, forKey: "spacingGesture")
        precondition(preferences.spacingGestures == [.insert, .bridge])
        func toggleSpacing(_ title: String, from state: NSControl.StateValue) {
            let menu = panel.makeGestureMenu()
            guard let item = menu.item(withTitle: title) else { fatalError(title) }
            precondition(item.state == state)
            menu.performActionForItem(at: menu.index(of: item))
        }
        toggleSpacing("Add space", from: .off)
        precondition(InputPreferences(defaults: defaults).spacingGestures == [.insert, .bridge, .space])
        toggleSpacing("Make room", from: .on)
        precondition(preferences.spacingGestures == [.bridge, .space])
        toggleSpacing("Close gap", from: .on)
        precondition(preferences.spacingGestures == [.space])
        toggleSpacing("Add space", from: .on)
        precondition(InputPreferences(defaults: defaults).spacingGestures.isEmpty)
        precondition(scratchSetting.state == .on && lassoSetting.state == .on)
        _ = panel.perform(scratchSetting.action!, with: scratchSetting)
        _ = panel.perform(lassoSetting.action!, with: lassoSetting)
        precondition(!InputPreferences(defaults: defaults).scratchOutGesture && !InputPreferences(defaults: defaults).lassoGesture)
        _ = panel.perform(scratchSetting.action!, with: scratchSetting)
        _ = panel.perform(lassoSetting.action!, with: lassoSetting)
        precondition(preferences.scratchOutGesture && preferences.lassoGesture)
        var pastes = 0
        panel.onPaste = { pastes += 1 }
        button("Paste").performClick(nil)
        precondition(pastes == 1, "Paste button must target the writing sheet")
        var inkCopies = 0, copiedCandidate: String?
        panel.onCopyInk = { inkCopies += 1 }; panel.onCopyCandidate = { copiedCandidate = $0 }
        panel.canCopyInk = { true }; panel.canCopyCandidate = { true }
        precondition(button("Copy").accessibilityLabel() == "Copy")
        _ = panel.perform(NSSelectorFromString("copyInkPressed:"), with: NSMenuItem())
        let copyMenu = panel.makeCopyMenu()
        guard let choices = copyMenu.item(withTitle: "Copy suggestion")?.submenu else { fatalError("No copy suggestion menu") }
        precondition(choices.items.count == 2)
        let secondCopy = choices.items[1]
        _ = panel.perform(secondCopy.action!, with: secondCopy)
        precondition(inkCopies == 1 && copiedCandidate == "bonsoir", "Copy must use the chosen suggestion")
        let candidate = button("bonjour")
        precondition(!candidate.acceptsFirstResponder && !candidate.needsPanelToBecomeKey)
        var selected: String?
        panel.onSelect = { selected = $0 }
        candidate.performClick(nil)
        precondition(selected == "bonjour")
        selected = nil
        precondition(panel.markCandidatesStale())
        precondition(!candidate.isEnabled && button("bonjour") === candidate)
        candidate.performClick(nil)
        precondition(selected == nil)
        panel.showCandidates(["bonjour encore"])
        let updated = button("bonjour encore")
        precondition(updated.isEnabled)
        updated.performClick(nil)
        precondition(selected == "bonjour encore")
        let manyReadings = (0..<16).map { "candidate number \($0)" }
        panel.showCandidates(manyReadings)
        selected = nil
        let firstReading = button(manyReadings[0])
        guard let readingScroll = firstReading.enclosingScrollView else { fatalError("No suggestions scroller") }
        content.layoutSubtreeIfNeeded()
        let start = firstReading.convert(NSPoint(x: firstReading.bounds.midX, y: firstReading.bounds.midY), to: nil)
        func candidateEvent(_ type: NSEvent.EventType, _ x: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: start.y), modifierFlags: [], timestamp: 0,
                               windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        firstReading.mouseDown(with: candidateEvent(.leftMouseDown, start.x))
        firstReading.mouseUp(with: candidateEvent(.leftMouseUp, start.x))
        precondition(selected == manyReadings[0], "Clicking a suggestion must still select it")
        var edited: String?
        panel.onEditCandidate = { edited = $0 }
        selected = nil
        firstReading.mouseDown(with: candidateEvent(.leftMouseDown, start.x))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
        firstReading.mouseUp(with: candidateEvent(.leftMouseUp, start.x))
        precondition(edited == manyReadings[0] && selected == nil, "Holding a suggestion must edit without inserting")
        selected = nil
        firstReading.mouseDown(with: candidateEvent(.leftMouseDown, start.x))
        firstReading.mouseDragged(with: candidateEvent(.leftMouseDragged, start.x - 100))
        firstReading.mouseUp(with: candidateEvent(.leftMouseUp, start.x - 100))
        precondition(readingScroll.contentView.bounds.origin.x > 0 && selected == nil, "Dragging suggestions must scroll without selecting")
        panel.showCandidates(["bonjour encore"])
        edited = nil
        firstReading.mouseDown(with: candidateEvent(.leftMouseDown, start.x))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
        firstReading.mouseUp(with: candidateEvent(.leftMouseUp, start.x))
        precondition(edited == nil && selected == nil, "A detached button must not edit a new reading")
        let fraction = "\\frac { 1 } { 1 + x }"
        let mathml = "<math xmlns=\"http://www.w3.org/1998/Math/MathML\"><mfrac><mn>1</mn><mi>x</mi></mfrac></math>"
        let mixed = "word $\(fraction)$"
        panel.showCandidates([mixed], mathmls: [fraction: mathml])
        guard let mathRow = descendants(content).compactMap({ $0 as? MathCandidateRow }).first else { fatalError("No math row") }
        precondition(!mathRow.isHidden && MathCandidateRow.content(mixed, mathmls: [fraction: mathml], formulaMode: false)?.contains("<mfrac>") == true)
        selected = nil; mathRow.onChoose?(0)
        precondition(selected == mixed)
        mathRow.onEdit?(0)
        precondition(edited == mixed)
        edited = nil
        _ = panel.markCandidatesStale(); selected = nil; mathRow.onChoose?(0)
        mathRow.onEdit?(0)
        precondition(edited == nil)
        precondition(selected == nil)
        panel.showCandidates(["bonjour encore"])
        mathRow.onChoose?(0); precondition(selected == nil)
        var separators: [String] = []
        panel.onSeparator = { separators.append($0) }
        let space = button("Space")
        let lineBreak = button("Insert line break")
        precondition(!lineBreak.acceptsFirstResponder && !lineBreak.needsPanelToBecomeKey)
        func checkSeparatorLayout() {
            content.layoutSubtreeIfNeeded()
            precondition(abs(space.frame.midX - content.bounds.midX) < 0.5 && space.frame.width >= 160)
            precondition(abs(lineBreak.frame.minX - space.frame.maxX - 4) < 0.5)
            precondition(lineBreak.frame.midY == space.frame.midY && lineBreak.frame.width >= 44)
            precondition(lineBreak.frame.maxX < button("Pen").frame.minX)
        }
        guard let undoInk = descendants(content).compactMap({ $0 as? NSButton }).first(where: { $0.toolTip == "Undo stroke" }),
              let redoInk = descendants(content).compactMap({ $0 as? NSButton }).first(where: { $0.toolTip == "Redo stroke" }) else { fatalError("History buttons missing") }
        precondition(button("Clear ink").frame.maxX < undoInk.frame.minX)
        precondition(undoInk.frame.maxX < redoInk.frame.minX && redoInk.frame.maxX < space.frame.minX)
        var redone = false
        panel.onRedo = { redone = true }
        panel.canRedo = { true }
        panel.update(strokes: [])
        redoInk.performClick(nil)
        precondition(redone)
        precondition(space.frame.midY < scrollYBoundary(in: content))
        checkSeparatorLayout()
        space.performClick(nil)
        lineBreak.performClick(nil)
        precondition(separators == [" ", "\n"] && selected == nil)
        precondition(button("bonjour encore").isEnabled, "A line break must preserve pending suggestions")
        guard let scroll = descendants(content).compactMap({ $0 as? NSScrollView }).first else { fatalError("No writing sheet") }
        precondition(abs(panel.visiblePaperWidth - scroll.contentSize.width) < 0.5, "Synthetic ink must use the visible width, not the longer sheet")
        let beforeTabs = scroll.frame.width
        let firstTab = InkSession.FileTab(id: UUID(), title: "first.inkml")
        let secondTab = InkSession.FileTab(id: UUID(), title: "second.inkml")
        var chosenTab: UUID?
        panel.onSelectFile = { chosenTab = $0 }
        panel.setFileTabs([firstTab, secondTab], selected: firstTab.id)
        precondition(scroll.frame.width < beforeTabs && button("Writing").accessibilityLabel() == "Writing")
        button("second.inkml").performClick(nil)
        precondition(chosenTab == secondTab.id, "A file tab must select the corresponding page")
        panel.setFileTabs([], selected: nil)
        precondition(abs(scroll.frame.width - beforeTabs) < 0.5)
        guard let dropCanvas = scroll.documentView else { fatalError("No writing canvas") }
        let drag = FakeDrag()
        drag.draggingPasteboard.setString("synthetic text", forType: .string)
        drag.draggingLocation = dropCanvas.convert(NSPoint(x: 80, y: 70), to: nil)
        var dropped: NSPoint?
        panel.canAcceptDrop = { true }
        panel.onDrop = { board, point in
            guard board.string(forType: .string) == "synthetic text" else { return false }
            dropped = point; return true
        }
        precondition(dropCanvas.draggingEntered(drag) == .copy && dropCanvas.performDragOperation(drag))
        precondition(abs((dropped?.x ?? -100) - 80) < 0.5 && abs((dropped?.y ?? -100) - 70) < 0.5)
        dropped = nil; panel.canAcceptDrop = { false }
        precondition(dropCanvas.draggingEntered(drag).isEmpty && !dropCanvas.performDragOperation(drag) && dropped == nil)
        precondition(panel.styleMask.contains(.resizable))
        let initialSheetWidth = scroll.contentSize.width
        panel.setContentSize(NSSize(width: 1100, height: 350))
        content.layoutSubtreeIfNeeded()
        precondition(scroll.contentSize.width > initialSheetWidth + 390)
        checkSeparatorLayout()
        precondition(button("Recognize").frame.maxX <= content.bounds.maxX)
        let baseline = panel.paperBaseline, initialHeight = panel.paperSize.height
        panel.setContentSize(NSSize(width: 1100, height: 550))
        content.layoutSubtreeIfNeeded()
        precondition(panel.paperSize.height > initialHeight + 190 && panel.paperBaseline == baseline)
        panel.setContentSize(NSSize(width: 700, height: 350))
        content.layoutSubtreeIfNeeded()
        checkSeparatorLayout()
        let initialX = scroll.contentView.bounds.origin.x
        button("Continue →").performClick(nil)
        precondition(scroll.contentView.bounds.origin.x > initialX)
        button("← Back").performClick(nil)
        precondition(scroll.contentView.bounds.origin.x == initialX)
        panel.resetSheet()
        preferences.advance = true
        let visibleWidth = scroll.contentSize.width
        panel.scheduleAutomaticAdvance(afterStrokeAt: visibleWidth * 0.82)
        precondition(scroll.contentView.bounds.origin.x == initialX)
        panel.cancelAutomaticAdvance() // A new stroke or manual navigation cancels the pending move.
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.2))
        precondition(scroll.contentView.bounds.origin.x == initialX)
        panel.scheduleAutomaticAdvance(afterStrokeAt: visibleWidth * 0.82)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.2))
        let moved = scroll.contentView.bounds.origin.x - initialX
        precondition(moved >= visibleWidth * 0.6 && moved <= visibleWidth * 0.8 + 1)
        precondition(panel.isSettling)
        guard let canvas = scroll.documentView else { fatalError("No canvas") }
        canvas.resetCursorRects()
        func mouse(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: NSPoint(x: 50, y: 50), modifierFlags: [], timestamp: 0,
                               windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        var begins = 0, completed = 0
        panel.onStrokeBegin = { begins += 1 }
        panel.onStroke = { _ in completed += 1 }
        canvas.mouseDown(with: mouse(.leftMouseDown))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
        canvas.mouseDragged(with: mouse(.leftMouseDragged))
        canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(!panel.isSettling && begins == 0 && completed == 0)
        canvas.mouseDown(with: mouse(.leftMouseDown))
        canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(begins == 1 && completed == 1)
        var erased = 0, eraseBegan = 0, eraseEnded = 0
        panel.onErase = { _, _ in erased += 1 }
        panel.onEraseBegin = { eraseBegan += 1 }
        panel.onEraseEnd = { eraseEnded += 1 }
        button("Eraser").performClick(nil)
        precondition(panel.activePointerMode == .eraser)
        canvas.resetCursorRects()
        canvas.mouseDown(with: mouse(.leftMouseDown)); canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(erased > 0 && eraseBegan == 1 && eraseEnded == 1 && completed == 1)
        preferences.eraserOneShot = true
        canvas.mouseDown(with: mouse(.leftMouseDown)); canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(eraseEnded == 2)
        precondition(panel.activePointerMode == .pen, "one-shot eraser must restore the pen pointer")
        canvas.mouseDown(with: mouse(.leftMouseDown)); canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(completed == 2, "one-shot eraser must return to writing")
        button("Eraser").performClick(nil)
        button("Pen").performClick(nil)
        canvas.mouseDown(with: mouse(.leftMouseDown)); canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(completed == 3, "pen button must return to writing")
        var selectionCount = 0
        panel.onSelection = { _ in selectionCount += 1 }
        button("Select strokes").performClick(nil)
        precondition(panel.activePointerMode == .selection)
        canvas.resetCursorRects()
        canvas.mouseDown(with: mouse(.leftMouseDown)); canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(selectionCount == 1 && completed == 3, "selection must not create ink")
        panel.showGestureSelection(CGRect(x: 20, y: 20, width: 80, height: 50), indices: [0])
        panel.showCandidates(["x+1", "x-1"], formulaMode: true)
        let held = button("x-1")
        selected = nil; edited = nil
        held.mouseDown(with: candidateEvent(.leftMouseDown, start.x))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
        held.mouseUp(with: candidateEvent(.leftMouseUp, start.x))
        precondition(edited == "x-1" && selected == nil, "A hold must edit the chosen selection reading")
        var move: CGAffineTransform?
        var moves = 0, menus = 0
        panel.makeSelectionMenu = { menus += 1; return nil }
        panel.onSelectionDragBegin = { moves += 1; return true }
        panel.onSelectionDragEnd = { move = $0 }
        func at(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, clicks: Int = 1, time: Double = 0) -> NSEvent {
            let location = canvas.convert(NSPoint(x: x, y: y), to: nil)
            return NSEvent.mouseEvent(with: type, location: location, modifierFlags: [], timestamp: time,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: clicks, pressure: 1)!
        }
        func tap(_ time: Double, clicks: Int = 1) {
            canvas.mouseDown(with: at(.leftMouseDown, 30, 30, clicks: clicks, time: time))
            canvas.mouseUp(with: at(.leftMouseUp, 31, 31, clicks: clicks, time: time))
        }
        tap(1)
        precondition(menus == 0 && moves == 0, "A click must preserve recognition")
        tap(1.05, clicks: 2)
        precondition(menus == 1 && moves == 0 && move == nil)
        tap(3); tap(3.05)
        precondition(menus == 2 && moves == 0, "Stylus taps can both have clickCount 1")
        tap(5); tap(9)
        precondition(menus == 2 && moves == 0)
        canvas.mouseDown(with: at(.leftMouseDown, 30, 30))
        canvas.mouseDragged(with: at(.leftMouseDragged, 50, 40))
        canvas.mouseUp(with: at(.leftMouseUp, 50, 40, clicks: 2))
        precondition(menus == 2 && moves == 1, "A drag takes precedence over a double click")
        precondition(move == CGAffineTransform(translationX: 20, y: 10) && completed == 3, "Dragging selected ink must not create a stroke")
        canvas.mouseDown(with: at(.leftMouseDown, 100, 70))
        canvas.mouseDragged(with: at(.leftMouseDragged, 140, 95))
        precondition(moves == 2 && move?.a == 1, "Preview only until pen-up")
        canvas.mouseUp(with: at(.leftMouseUp, 180, 120))
        precondition(move == CGAffineTransform(a: 2, b: 0, c: 0, d: 2, tx: -20, ty: -20))
        precondition(menus == 2 && completed == 3)
        canvas.mouseDown(with: at(.leftMouseDown, 20, 20))
        canvas.mouseDragged(with: at(.leftMouseDragged, 5, 5))
        canvas.mouseUp(with: at(.leftMouseUp, 20, 20))
        precondition(move == .identity && moves == 3, "Returning to the handle cancels the resize")
        var deletedSelection = 0
        panel.onEraseSelection = { deletedSelection += 1; return true }
        preferences.eraserOneShot = false
        button("Eraser").performClick(nil)
        precondition(deletedSelection == 1 && panel.activePointerMode == .eraser, "eraser must delete selection and remain active")
        button("Select strokes").performClick(nil)
        preferences.eraserOneShot = true
        button("Eraser").performClick(nil)
        precondition(deletedSelection == 2 && panel.activePointerMode == .pen, "one-shot eraser must return to the pen")
        panel.onEraseSelection = nil
        button("Pen").performClick(nil)
        precondition(panel.activePointerMode == .pen)
        canvas.mouseDown(with: mouse(.leftMouseDown)); canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(completed == 4, "pen must leave selection mode")
        let beforeDismiss = begins
        var dismissals = 0
        panel.onSelectionCancelled = { dismissals += 1 }
        let area = CGRect(x: 20, y: 20, width: 80, height: 50)
        // A lasso leaves the pen active. An outside tap must not add a dot.
        panel.showGestureSelection(area, indices: [0])
        canvas.mouseDown(with: at(.leftMouseDown, 125, 45))
        canvas.mouseUp(with: at(.leftMouseUp, 125, 45))
        precondition(dismissals == 1 && begins == beforeDismiss && completed == 4,
                     "An outside tap must only dismiss the lasso selection")
        // A drag starting outside a rectangular selection must not start another rectangle.
        button("Select strokes").performClick(nil)
        panel.showGestureSelection(area, indices: [0])
        canvas.mouseDown(with: at(.leftMouseDown, 125, 45))
        precondition(dismissals == 2 && panel.activePointerMode == .pen)
        canvas.mouseDragged(with: at(.leftMouseDragged, 60, 45))
        canvas.mouseUp(with: at(.leftMouseUp, 40, 45))
        precondition(begins == beforeDismiss && completed == 4 && selectionCount == 1 && moves == 3 && menus == 2)
        canvas.mouseDown(with: at(.leftMouseDown, 40, 45))
        canvas.mouseUp(with: at(.leftMouseUp, 65, 45))
        precondition(begins == beforeDismiss + 1 && completed == 5 && dismissals == 2,
                     "The next contact must write normally, even inside the former selection")
        panel.onSelectionCancelled = nil
        preferences.eraserOneShot = false
        panel.resetSheet()
        panel.scheduleAutomaticAdvance(afterStrokeAt: visibleWidth * 0.82)
        button("Continue →").performClick(nil)
        let manualPosition = scroll.contentView.bounds.origin.x
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.2))
        precondition(scroll.contentView.bounds.origin.x == manualPosition)
        panel.resetSheet()
        panel.scheduleAutomaticAdvance(afterStrokeAt: visibleWidth * 0.82)
        scroll.contentView.scroll(to: NSPoint(x: 20, y: 0))
        let userPosition = scroll.contentView.bounds.origin.x
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.2))
        precondition(scroll.contentView.bounds.origin.x == userPosition)
        panel.resetSheet()
        panel.scheduleAutomaticAdvance(afterStrokeAt: visibleWidth * 0.82)
        space.performClick(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.2))
        precondition(scroll.contentView.bounds.origin.x == initialX && separators == [" ", "\n", " "])
        panel.scheduleAutomaticAdvance(afterStrokeAt: visibleWidth * 0.82)
        lineBreak.performClick(nil)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.2))
        precondition(scroll.contentView.bounds.origin.x == initialX && separators == [" ", "\n", " ", "\n"])
        button("⚙").performClick(nil)
        guard let formulaMenu = descendants(content).compactMap({ $0 as? NSPopUpButton }).first(where: { $0.itemTitles.contains("$$…$$ (display)") }) else { fatalError("No formula insertion menu") }
        precondition(formulaMenu.titleOfSelectedItem == "LaTeX code")
        formulaMenu.selectItem(withTitle: "$$…$$ (display)")
        precondition(formulaMenu.sendAction(formulaMenu.action, to: formulaMenu.target))
        precondition(preferences.formulaDelimiters == "display")
        let renderMath = button("Render formulas in suggestions")
        precondition(renderMath.state == .on)
        renderMath.performClick(nil)
        precondition(!preferences.renderMath)
        let spaceSetting = button("Add a space after a single word")
        precondition(spaceSetting.state == .on)
        spaceSetting.performClick(nil)
        precondition(!preferences.space)
        panel.setPapers([["id":"test-paper", "name":"Test paper", "region":"Test", "level":"All"]])
        guard let paperMenu = descendants(content).compactMap({ $0 as? NSPopUpButton }).first(where: { $0.itemTitles.contains("Grid") }) else {
            fatalError("No paper menu")
        }
        precondition(paperMenu.itemTitles.contains(where: { $0.contains("Test paper") }))
        var paperChanges = 0
        panel.onPaperChanged = { paperChanges += 1 }
        paperMenu.selectItem(withTitle: "Grid")
        precondition(paperMenu.sendAction(paperMenu.action, to: paperMenu.target))
        precondition(preferences.paper == "grid" && paperChanges == 1)
        guard let guideMenu = descendants(content).compactMap({ $0 as? NSPopUpButton }).first(where: { $0.itemTitles.contains("Fine") }) else {
            fatalError("No guide size menu")
        }
        precondition(guideMenu.titleOfSelectedItem == "Standard")
        guideMenu.selectItem(withTitle: "Large")
        precondition(guideMenu.sendAction(guideMenu.action, to: guideMenu.target))
        precondition(preferences.guideSize == 48 && paperChanges == 2)
        guard let suggestionMenu = descendants(content).compactMap({ $0 as? NSPopUpButton }).first(where: { $0.itemTitles.contains("Extra large") }) else {
            fatalError("No suggestion size menu")
        }
        let sheet = content.subviews.compactMap { $0 as? NSScrollView }.first!
        let standardHeight = sheet.frame.height
        suggestionMenu.selectItem(withTitle: "Extra large")
        precondition(suggestionMenu.sendAction(suggestionMenu.action, to: suggestionMenu.target))
        precondition(preferences.suggestionSize == 2 && sheet.frame.height < standardHeight)
        precondition(InputPreferences(defaults: defaults).suggestionSize == 2)
        suggestionMenu.selectItem(withTitle: "Standard")
        precondition(suggestionMenu.sendAction(suggestionMenu.action, to: suggestionMenu.target))
        guard let returnMenu = descendants(content).compactMap({ $0 as? NSPopUpButton }).first(where: { $0.itemTitles.contains("Redraw as handwriting") }) else {
            fatalError("No formula return menu")
        }
        returnMenu.selectItem(withTitle: "Redraw as handwriting")
        precondition(returnMenu.sendAction(returnMenu.action, to: returnMenu.target))
        precondition(InputPreferences(defaults: defaults).mathEditorReturn == "ink")
        let remember = button("Remember window position and size")
        precondition(remember.state == .on)
        panel.setContentSize(NSSize(width: 1000, height: 500))
        panel.setFrameOrigin(NSPoint(x: panel.frame.origin.x + 10, y: panel.frame.origin.y + 10))
        let savedFrame = panel.frame
        precondition(preferences.windowFrame != nil)
        let restored = InkPanel(preferences: preferences)
        precondition(abs(restored.frame.width - savedFrame.width) < 1)
        precondition(abs(restored.frame.height - savedFrame.height) < 1)
        precondition(abs(restored.frame.origin.x - savedFrame.origin.x) < 1)
        precondition(abs(restored.frame.origin.y - savedFrame.origin.y) < 1)
        button("Reset window position and size").performClick(nil)
        precondition(abs(panel.contentView!.bounds.width - 700) < 1)
        precondition(abs(panel.contentView!.bounds.height - 350) < 1)
        let resetFrame = panel.frame
        let afterReset = InkPanel(preferences: preferences)
        precondition(abs(afterReset.frame.width - resetFrame.width) < 1)
        remember.performClick(nil)
        precondition(!preferences.rememberWindow && preferences.windowFrame == nil)
        panel.setContentSize(NSSize(width: 1000, height: 350))
        precondition(preferences.windowFrame == nil)
        let withoutMemory = InkPanel(preferences: preferences)
        precondition(abs(withoutMemory.contentView!.bounds.width - 700) < 1)
        // The previous IMK client may exit without first deactivating.
        // Its delayed close must not release a newer controller's panel.
        var retired = 0
        panel.claimInput { retired += 1 }
        panel.claimInput { retired += 1 }
        precondition(retired == 0)
        withoutMemory.claimInput { retired += 10 }
        precondition(retired == 1)
        panel.orderOut(nil)
        panel.claimInput { retired += 100 }
        precondition(retired == 11)
        panel.orderOut(nil)
        withoutMemory.claimInput {}
        precondition(retired == 11)
        withoutMemory.orderOut(nil)
        print("InkPanel controls and settings tests passed")
    }

    static func scrollYBoundary(in content: NSView) -> CGFloat {
        guard let scroll = content.subviews.compactMap({ $0 as? NSScrollView }).first else { fatalError("No writing sheet") }
        return scroll.frame.minY
    }
}

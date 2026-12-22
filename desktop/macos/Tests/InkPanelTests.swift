import AppKit

@main struct InkPanelTests {
    static func main() {
        _ = NSApplication.shared
        let suite = "org.inkcommons.inputs.panel-test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = InputPreferences(defaults: defaults)
        let panel = InkPanel(preferences: preferences)
        precondition(panel.becomesKeyOnlyIfNeeded)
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
            guard let item = descendants(content).compactMap({ $0 as? NSButton }).first(where: { $0.title == title }) else {
                fatalError("Button not found: \(title)")
            }
            return item
        }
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
        let manyReadings = (0..<4).map { "a long formula candidate number \($0) with several terms" }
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
        edited = nil
        firstReading.mouseDown(with: candidateEvent(.leftMouseDown, start.x))
        panel.showCandidates(["bonjour encore"])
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
        var spaces = 0
        panel.onSpace = { spaces += 1 }
        let space = button("Space")
        precondition(button("Clear ink").frame.maxX < button("Undo stroke").frame.minX)
        precondition(space.frame.midY < scrollYBoundary(in: content))
        precondition(abs(space.frame.midX - content.bounds.midX) < 0.5 && space.frame.width >= 160)
        space.performClick(nil)
        precondition(spaces == 1)
        guard let scroll = descendants(content).compactMap({ $0 as? NSScrollView }).first else { fatalError("No writing sheet") }
        precondition(panel.styleMask.contains(.resizable))
        let initialSheetWidth = scroll.contentSize.width
        panel.setContentSize(NSSize(width: 1100, height: 350))
        content.layoutSubtreeIfNeeded()
        precondition(scroll.contentSize.width > initialSheetWidth + 390)
        precondition(abs(space.frame.midX - content.bounds.midX) < 0.5)
        precondition(button("Recognize").frame.maxX <= content.bounds.maxX)
        let baseline = panel.paperBaseline, initialHeight = panel.paperSize.height
        panel.setContentSize(NSSize(width: 1100, height: 550))
        content.layoutSubtreeIfNeeded()
        precondition(panel.paperSize.height > initialHeight + 190 && panel.paperBaseline == baseline)
        panel.setContentSize(NSSize(width: 700, height: 350))
        content.layoutSubtreeIfNeeded()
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
        var selectedRect: CGRect?
        var cancellations = 0
        panel.onSelectionBegin = { panel.showCandidates([]) }
        panel.onSelection = {
            selectedRect = $0
            panel.showCandidates(["x+1", "x-1"], formulaMode: true)
        }
        panel.onSelectionCancelled = { cancellations += 1 }
        let select = button("Select")
        precondition(select.frame.minX > button("⌫").frame.maxX && select.frame.maxX < button("⚙").frame.minX)
        select.performClick(nil)
        precondition(panel.selectionEnabled)
        func at(_ type: NSEvent.EventType, _ location: NSPoint) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: canvas.convert(location, to: nil), modifierFlags: [], timestamp: 0,
                               windowNumber: panel.windowNumber, context: nil, eventNumber: 3, clickCount: 1, pressure: 1)!
        }
        canvas.mouseDown(with: at(.leftMouseDown, NSPoint(x: 90, y: 65)))
        canvas.mouseDragged(with: at(.leftMouseDragged, NSPoint(x: 25, y: 8)))
        canvas.mouseUp(with: at(.leftMouseUp, NSPoint(x: 20, y: 5)))
        precondition(selectedRect == CGRect(x: 20, y: 5, width: 70, height: 60))
        precondition(begins == 1 && completed == 1, "Selecting must never draw")
        content.layoutSubtreeIfNeeded()
        let held = button("x-1")
        let point = held.convert(NSPoint(x: held.bounds.midX, y: held.bounds.midY), to: nil)
        func holdEvent(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0,
                               windowNumber: panel.windowNumber, context: nil, eventNumber: 4, clickCount: 1, pressure: 1)!
        }
        selected = nil
        edited = nil
        held.mouseDown(with: holdEvent(.leftMouseDown))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
        held.mouseUp(with: holdEvent(.leftMouseUp))
        precondition(edited == "x-1" && selected == nil, "Holding a second reading of the selection must only request editing")
        panel.onSelectionBegin = nil
        panel.onSelection = nil
        select.performClick(nil)
        precondition(!panel.selectionEnabled)
        canvas.mouseDown(with: mouse(.leftMouseDown)); canvas.mouseUp(with: mouse(.leftMouseUp))
        precondition(cancellations == 1 && begins == 2 && completed == 2, "Toggle selection off to resume writing")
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
        precondition(scroll.contentView.bounds.origin.x == initialX && spaces == 2)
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
        print("InkPanel controls and settings tests passed")
    }

    static func scrollYBoundary(in content: NSView) -> CGFloat {
        guard let scroll = content.subviews.compactMap({ $0 as? NSScrollView }).first else { fatalError("No writing sheet") }
        return scroll.frame.minY
    }
}

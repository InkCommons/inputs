import AppKit

private class NonActivatingButton: NSButton {
    var recommended = false
    var symbolName: String?
    override var acceptsFirstResponder: Bool { false }
    override var needsPanelToBecomeKey: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        let emphasized = recommended && isEnabled
        (emphasized ? NSColor(calibratedWhite: 0.94, alpha: 1) : NSColor(calibratedWhite: isHighlighted ? 0.28 : 0.19, alpha: 1)).setFill()
        path.fill(); NSColor.gray.setStroke(); path.lineWidth = 1; path.stroke()
        let paragraph = NSMutableParagraphStyle(); paragraph.alignment = .center; paragraph.lineBreakMode = .byTruncatingTail
        let font = emphasized ? NSFont.boldSystemFont(ofSize: 13) : NSFont.systemFont(ofSize: 13)
        let color = emphasized ? NSColor.black : NSColor(calibratedWhite: isEnabled ? 1 : 0.72, alpha: 1)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        let size = (title as NSString).size(withAttributes: attributes)
        if let symbolName, let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let iconWidth: CGFloat = 14, gap: CGFloat = 6
            let textWidth = min(size.width, max(0, bounds.width - iconWidth - gap - 12))
            let start = max(6, (bounds.width - iconWidth - gap - textWidth) / 2)
            let configured = symbol.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [color])) ?? symbol
            configured.draw(in: NSRect(x: start, y: (bounds.height - iconWidth) / 2, width: iconWidth, height: iconWidth))
            (title as NSString).draw(in: NSRect(x: start + iconWidth + gap, y: (bounds.height - size.height) / 2, width: textWidth, height: size.height), withAttributes: attributes)
        } else {
            (title as NSString).draw(in: NSRect(x: 4, y: (bounds.height - size.height) / 2, width: max(0, bounds.width - 8), height: size.height), withAttributes: attributes)
        }
    }
}
private final class CandidateButton: NonActivatingButton {
    var onDrag: ((CGFloat) -> Void)?
    var onLongPress: (() -> Void)?
    private var pressTimer: Timer?
    private var held = false
    private var start: NSPoint?
    private var last: NSPoint?
    private var dragging = false
    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        pressTimer?.invalidate()
        let point = event.locationInWindow
        start = point; last = point; dragging = false; held = false
        let timer = Timer(timeInterval: 0.6, repeats: false) { [weak self] _ in
            guard let self, self.isEnabled, self.start != nil, !self.dragging else { return }
            self.held = true; self.onLongPress?()
        }
        pressTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let start, let last else { return }
        let point = event.locationInWindow
        if hypot(point.x - start.x, point.y - start.y) > 5 { dragging = true; pressTimer?.invalidate() }
        if dragging { onDrag?(point.x - last.x) }
        self.last = point
    }
    override func mouseUp(with event: NSEvent) {
        guard start != nil else { return }
        pressTimer?.invalidate(); pressTimer = nil
        defer { start = nil; last = nil }
        guard isEnabled, !dragging, !held, bounds.contains(convert(event.locationInWindow, from: nil)), let action else { return }
        sendAction(action, to: target)
    }
}
private final class NonActivatingCheckbox: NSButton {
    override var acceptsFirstResponder: Bool { false }
    override var needsPanelToBecomeKey: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        let box = NSRect(x: 2, y: (bounds.height - 16) / 2, width: 16, height: 16)
        let path = NSBezierPath(roundedRect: box, xRadius: 3, yRadius: 3)
        (state == .on ? NSColor.controlAccentColor : NSColor(calibratedWhite: 0.22, alpha: 1)).setFill(); path.fill()
        NSColor.gray.setStroke(); path.stroke()
        if state == .on { ("✓" as NSString).draw(at: NSPoint(x: box.minX + 2, y: box.minY), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 13), .foregroundColor: NSColor.white]) }
        (title as NSString).draw(at: NSPoint(x: 26, y: (bounds.height - 16) / 2), withAttributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white])
    }
}
private final class NonActivatingPopup: NSPopUpButton {
    override var acceptsFirstResponder: Bool { false }
    override var needsPanelToBecomeKey: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
        NSColor(calibratedWhite: 0.19, alpha: 1).setFill(); path.fill(); NSColor.gray.setStroke(); path.stroke()
        let paragraph = NSMutableParagraphStyle(); paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white, .paragraphStyle: paragraph]
        ((titleOfSelectedItem ?? "") as NSString).draw(in: NSRect(x: 8, y: (bounds.height - 16) / 2, width: max(0, bounds.width - 30), height: 18), withAttributes: attributes)
        ("▾" as NSString).draw(at: NSPoint(x: bounds.width - 20, y: (bounds.height - 16) / 2), withAttributes: attributes)
    }
}
private final class InkSettingsView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedWhite: 0.14, alpha: 1).setFill(); bounds.fill()
    }
}

private final class InkCanvas: NSView {
    var onStrokeBegin: (() -> Void)?
    var onStroke: (([[String: Double]]) -> Void)?
    var selectionEnabled = false
    var onSelectionBegin: (() -> Void)?
    var onSelection: ((CGRect) -> Void)?
    var selectedIndices: Set<Int> = [] { didSet { needsDisplay = true } }
    private var selectionStart: CGPoint?
    private var selectionRect: CGRect? { didSet { needsDisplay = true } }

    func clearSelection() {
        selectionEnabled = false
        selectionStart = nil
        selectionRect = nil
        selectedIndices = []
    }

    var drawn: [[[String: Double]]] = [] { didSet { needsDisplay = true } }
    var paper = "lines" { didSet { geometry = nil; needsDisplay = true } }
    var guideSize: CGFloat = 30 { didSet { needsDisplay = true } }
    var baseline: CGFloat = 196 * 0.67 { didSet { needsDisplay = true } }
    var geometry: PaperGeometry? { didSet { needsDisplay = true } }
    private var current: [[String: Double]] = []
    private var rejectingGesture = false
    var isDrawing: Bool { !current.isEmpty || selectionStart != nil }
    var isSettling = false {
        didSet {
            setAccessibilityHelp(isSettling ? "Sheet moved; wait briefly before writing" : nil)
            needsDisplay = true
        }
    }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        if let geometry { geometry.draw(in: bounds) }
        else {
            NSColor(calibratedWhite: 0.14, alpha: 1).setFill(); bounds.fill()
            NSColor(calibratedRed: 0.34, green: 0.42, blue: 0.59, alpha: 1).setStroke()
            let guide = NSBezierPath(); guide.lineWidth = 1
            if paper == "grid" {
                for x in stride(from: 0.0, through: Double(bounds.width), by: Double(guideSize)) {
                    guide.move(to: NSPoint(x: x, y: 0)); guide.line(to: NSPoint(x: x, y: bounds.height))
                }
                for y in stride(from: Double(baseline.truncatingRemainder(dividingBy: guideSize)), through: Double(bounds.height), by: Double(guideSize)) {
                    guide.move(to: NSPoint(x: 0, y: y)); guide.line(to: NSPoint(x: bounds.width, y: y))
                }
            } else if paper != "plain" {
                let lines = paper == "baseline" ? [baseline] : [baseline - guideSize, baseline]
                for y in lines { guide.move(to: NSPoint(x: 0, y: y)); guide.line(to: NSPoint(x: bounds.width, y: y)) }
            }
            guide.stroke()
        }
        for (index, stroke) in (drawn + (current.isEmpty ? [] : [current])).enumerated() {
            let color = selectedIndices.contains(index) ? NSColor.controlAccentColor : NSColor.white
            color.setStroke(); color.setFill()
            guard let first = stroke.first, let x = first["x"], let y = first["y"] else { continue }
            let path = NSBezierPath(); path.lineWidth = 3.5; path.lineCapStyle = .round; path.lineJoinStyle = .round
            path.move(to: NSPoint(x: x, y: y))
            for point in stroke.dropFirst() {
                if let x = point["x"], let y = point["y"] { path.line(to: NSPoint(x: x, y: y)) }
            }
            path.stroke()
            if stroke.count == 1 || stroke.allSatisfy({ $0["x"] == x && $0["y"] == y }) {
                NSBezierPath(ovalIn: NSRect(x: x - 1.75, y: y - 1.75, width: 3.5, height: 3.5)).fill()
            }
        }
        if let rect = selectionRect {
            NSColor.controlAccentColor.withAlphaComponent(0.18).setFill(); rect.fill()
            NSColor.controlAccentColor.setStroke(); NSBezierPath(rect: rect).stroke()
        }
        if isSettling {
            let visible = visibleRect
            NSColor(calibratedWhite: 0, alpha: 0.55).setFill(); visible.fill()
            let message = "Sheet moved — wait briefly" as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 14), .foregroundColor: NSColor.white]
            let size = message.size(withAttributes: attributes)
            message.draw(at: NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2), withAttributes: attributes)
        }
    }

    private func point(_ event: NSEvent) -> [String: Double] {
        let p = convert(event.locationInWindow, from: nil)
        return ["x": p.x, "y": p.y, "t": event.timestamp * 1000, "pressure": Double(event.pressure)]
    }
    override func mouseDown(with event: NSEvent) {
        guard !isSettling else { rejectingGesture = true; return }
        rejectingGesture = false
        if selectionEnabled {
            let p = convert(event.locationInWindow, from: nil)
            selectionStart = p
            selectionRect = CGRect(origin: p, size: .zero)
            selectedIndices = []
            onSelectionBegin?()
            return
        }
        onStrokeBegin?(); current = [point(event)]; needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        if let start = selectionStart {
            let p = convert(event.locationInWindow, from: nil)
            selectionRect = CGRect(x: start.x, y: start.y, width: p.x - start.x, height: p.y - start.y).standardized
            return
        }
        guard !rejectingGesture, !current.isEmpty else { return }
        current.append(point(event)); needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        if rejectingGesture { rejectingGesture = false; return }
        if selectionStart != nil {
            mouseDragged(with: event)
            selectionStart = nil
            if let rect = selectionRect { onSelection?(rect) }
            return
        }
        guard !current.isEmpty else { return }
        current.append(point(event)); let stroke = current; current = []; onStroke?(stroke); needsDisplay = true
    }
}

/// The controls do not take focus from the application receiving the text.
final class InkPanel: NSPanel {
    private let preferences: InputPreferences
    private let canvas = InkCanvas(frame: NSRect(x: 0, y: 0, width: 1800, height: 196))
    private let scrollSheet = NSScrollView(frame: NSRect(x: 12, y: 58, width: 676, height: 200))
    private var selectButton: NonActivatingButton?
    private let suggestions = NSStackView()
    private let suggestionScroll = NSScrollView(frame: NSRect(x: 12, y: 264, width: 676, height: 32))
    private let mathCandidates = MathCandidateRow(frame: NSRect(x: 12, y: 260, width: 676, height: 40))
    private let status = NSTextField(labelWithString: "Loading recognition…")
    private let settings = InkSettingsView()
    private let paperMenu = NonActivatingPopup()
    private let guideSizeMenu = NonActivatingPopup()
    private let mathReturnMenu = NonActivatingPopup()
    private let delayMenu = NonActivatingPopup()
    private let formulaDelimiterMenu = NonActivatingPopup()
    private let formulaDelimiters = ["raw", "inline", "display"]
    private let outputTypeMenu = NonActivatingPopup()
    private let outputTypes = ["auto", "text", "number", "alphanumeric", "inline-math", "formula"]
    private let advanceCheck = NonActivatingCheckbox(checkboxWithTitle: "Advance sheet after writing near the edge", target: nil, action: nil)
    private let previewCheck = NonActivatingCheckbox(checkboxWithTitle: "Recognize after a pause", target: nil, action: nil)
    private let spaceCheck = NonActivatingCheckbox(checkboxWithTitle: "Add a space after a single word", target: nil, action: nil)
    private let rememberWindowCheck = NonActivatingCheckbox(checkboxWithTitle: "Remember window position and size", target: nil, action: nil)
    private let renderMathCheck = NonActivatingCheckbox(checkboxWithTitle: "Render formulas in suggestions", target: nil, action: nil)
    private var catalogue: [(id: String, label: String)] = []
    private var paperIDs: [String] = []
    private let delays = [0.8, 1.2, 2.0, 3.0]
    private let guideSizes = [16, 30, 48]
    private var automaticAdvance: DispatchWorkItem?
    private var advanceRevision = 0
    private var settleTask: DispatchWorkItem?
    private var settleRevision = 0
    private var frameObservers: [NSObjectProtocol] = []
    private var displayedCandidates: [String] = []
    private var displayedMathML: [String: String] = [:]
    private var displayedFormulaMode = false
    private var candidatesStale = false
    var onStroke: (([[String: Double]]) -> Void)?
    var onStrokeBegin: (() -> Void)?
    var onUndo: (() -> Void)?
    var onClear: (() -> Void)?
    var onRecognize: (() -> Void)?
    var onSelect: ((String) -> Void)?
    var onSelectionBegin: (() -> Void)?
    var onSelection: ((CGRect) -> Void)?
    var onSelectionCancelled: (() -> Void)?
    var onEditCandidate: ((String) -> Void)?
    var onSpace: (() -> Void)?
    var onBackspace: (() -> Void)?
    var onPreferencesChanged: (() -> Void)?
    var onOutputTypeChanged: (() -> Void)?
    var onPaperChanged: (() -> Void)?
    var onExport: (() -> Void)?

    init(preferences: InputPreferences = InputPreferences()) {
        self.preferences = preferences
        super.init(contentRect: NSRect(x: 0, y: 0, width: 700, height: 350),
                   styleMask: [.titled, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        contentMinSize = NSSize(width: 700, height: 350)
        contentMaxSize = NSSize(width: 1800, height: 1000)
        title = "InkCommons handwriting"
        appearance = NSAppearance(named: .darkAqua)
        isFloatingPanel = true; becomesKeyOnlyIfNeeded = true; level = .floating
        hidesOnDeactivate = false; isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        canvas.paper = preferences.paper
        canvas.guideSize = CGFloat(preferences.guideSize)
        canvas.onSelectionBegin = { [weak self] in self?.onSelectionBegin?() }
        canvas.onSelection = { [weak self] rect in self?.onSelection?(rect) }
        canvas.onStrokeBegin = { [weak self] in self?.cancelAutomaticAdvance(); self?.onStrokeBegin?() }
        canvas.onStroke = { [weak self] stroke in
            guard let self else { return }
            self.onStroke?(stroke)
            if let x = stroke.last?["x"] { self.scheduleAutomaticAdvance(afterStrokeAt: x) }
        }
        scrollSheet.documentView = canvas; scrollSheet.hasHorizontalScroller = true; scrollSheet.autohidesScrollers = true
        scrollSheet.drawsBackground = false; scrollSheet.borderType = .bezelBorder
        scrollSheet.autoresizingMask = [.width, .height]
        contentView?.addSubview(scrollSheet)
        suggestions.orientation = .horizontal; suggestions.spacing = 6
        suggestions.frame = NSRect(x: 0, y: 0, width: 676, height: 32)
        suggestionScroll.documentView = suggestions; suggestionScroll.drawsBackground = false
        suggestionScroll.hasHorizontalScroller = false; suggestionScroll.autoresizingMask = [.width, .minYMargin]
        contentView?.addSubview(suggestionScroll)
        mathCandidates.autoresizingMask = [.width, .minYMargin]; mathCandidates.isHidden = true
        mathCandidates.onChoose = { [weak self] index in
            guard let self, !self.mathCandidates.isHidden, !self.candidatesStale, self.displayedCandidates.indices.contains(index) else { return }
            self.onSelect?(self.displayedCandidates[index])
        }
        mathCandidates.onEdit = { [weak self] index in
            guard let self, !self.mathCandidates.isHidden, !self.candidatesStale, self.displayedCandidates.indices.contains(index) else { return }
            self.onEditCandidate?(self.displayedCandidates[index])
        }
        contentView?.addSubview(mathCandidates)

        func button(_ title: String, _ selector: Selector, _ frame: NSRect, _ mask: NSView.AutoresizingMask = [.minYMargin], symbol: String? = nil) -> NSButton {
            let control = NonActivatingButton(title: title, target: self, action: selector)
            control.symbolName = symbol
            control.frame = frame; control.autoresizingMask = mask; contentView?.addSubview(control); return control
        }
        _ = button("← Back", #selector(backPressed), NSRect(x: 12, y: 307, width: 80, height: 30))
        _ = button("Continue →", #selector(continuePressed), NSRect(x: 96, y: 307, width: 110, height: 30))
        outputTypeMenu.frame = NSRect(x: 212, y: 307, width: 150, height: 30)
        outputTypeMenu.autoresizingMask = [.minYMargin]
        outputTypeMenu.addItems(withTitles: ["Auto", "Text", "Number", "Alphanumeric", "Inline math", "Formula (LaTeX)"])
        outputTypeMenu.selectItem(at: outputTypes.firstIndex(of: preferences.outputType) ?? 0)
        outputTypeMenu.toolTip = "Input type; formulas are inserted as LaTeX"
        outputTypeMenu.target = self; outputTypeMenu.action = #selector(outputTypePressed)
        contentView?.addSubview(outputTypeMenu)
        _ = button("⌫", #selector(backspacePressed), NSRect(x: 498, y: 307, width: 46, height: 30), [.minXMargin, .minYMargin])
        let select = button("Select", #selector(selectPressed), NSRect(x: 550, y: 307, width: 77, height: 30),
                            [.minXMargin, .minYMargin], symbol: "rectangle.dashed")
        select.setAccessibilityLabel("Select strokes")
        select.toolTip = "Select strokes to correct. Choose again to resume writing."
        selectButton = select as? NonActivatingButton
        _ = button("⚙", #selector(settingsPressed), NSRect(x: 633, y: 307, width: 55, height: 30), [.minXMargin, .minYMargin])
        _ = button("Clear ink", #selector(clearPressed), NSRect(x: 12, y: 14, width: 100, height: 32), [], symbol: "trash")
        _ = button("Undo stroke", #selector(undoPressed), NSRect(x: 116, y: 14, width: 132, height: 32), [], symbol: "arrow.uturn.backward")
        _ = button("Space", #selector(spacePressed), NSRect(x: 260, y: 14, width: 180, height: 32), [.minXMargin, .maxXMargin], symbol: "space")
        _ = button("Recognize", #selector(recognizePressed), NSRect(x: 578, y: 14, width: 110, height: 32), [.minXMargin], symbol: "text.viewfinder")
        status.frame = NSRect(x: 365, y: 312, width: 120, height: 20)
        status.autoresizingMask = [.minYMargin]; status.textColor = .white; contentView?.addSubview(status)
        setupSettings()
        center()
        restoreWindowFrame()
        synchronizeSheetHeight()
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            frameObservers.append(NotificationCenter.default.addObserver(forName: name, object: self, queue: .main) { [weak self] _ in
                if name == NSWindow.didResizeNotification { self?.synchronizeSheetHeight() }
                self?.saveWindowFrame()
            })
        }
    }

    deinit { for observer in frameObservers { NotificationCenter.default.removeObserver(observer) } }

    private func saveWindowFrame() {
        if preferences.rememberWindow { preferences.windowFrame = NSStringFromRect(frame) }
    }

    private func restoreWindowFrame() {
        guard preferences.rememberWindow, let saved = preferences.windowFrame else { return }
        let rect = NSRectFromString(saved)
        guard [rect.minX, rect.minY, rect.width, rect.height].allSatisfy(\.isFinite),
              rect.width >= frameRect(forContentRect: NSRect(x: 0, y: 0, width: 700, height: 350)).width,
              rect.width <= frameRect(forContentRect: NSRect(x: 0, y: 0, width: 1800, height: 350)).width,
              rect.height >= frameRect(forContentRect: NSRect(x: 0, y: 0, width: 700, height: 350)).height,
              rect.height <= frameRect(forContentRect: NSRect(x: 0, y: 0, width: 700, height: 1000)).height,
              NSScreen.screens.contains(where: { screen in
                  let titleBar = NSRect(x: rect.minX, y: rect.maxY - 28, width: rect.width, height: 28)
                  let intersection = screen.visibleFrame.intersection(titleBar)
                  return intersection.width >= 150 && intersection.height >= 20
              }) else { return }
        setFrame(rect, display: false)
    }

    private func synchronizeSheetHeight() {
        let height = scrollSheet.contentSize.height
        guard height > 0, abs(canvas.frame.height - height) > 0.5 else { return }
        canvas.setFrameSize(NSSize(width: canvas.frame.width, height: height))
        onPaperChanged?()
    }

    private func setupSettings() {
        settings.frame = NSRect(x: 0, y: 0, width: 700, height: 350)
        settings.autoresizingMask = [.width, .height]
        func label(_ value: String, _ y: CGFloat) {
            let field = NSTextField(labelWithString: value); field.frame = NSRect(x: 20, y: y, width: 480, height: 22)
            field.textColor = .white
            field.autoresizingMask = [.minYMargin]; settings.addSubview(field)
        }
        label("Settings", 313)
        let export = NonActivatingButton(title: "Export InkML…", target: self, action: #selector(exportPressed))
        export.frame = NSRect(x: 400, y: 305, width: 175, height: 30); export.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(export)
        let done = NonActivatingButton(title: "Done", target: self, action: #selector(settingsPressed))
        done.frame = NSRect(x: 590, y: 305, width: 90, height: 30); done.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(done)
        for (checkbox, y, selected) in [(advanceCheck, 270, preferences.advance), (previewCheck, 238, preferences.preview), (spaceCheck, 206, preferences.space)] {
            checkbox.frame = NSRect(x: 20, y: y, width: 396, height: 26); checkbox.autoresizingMask = [.minYMargin]
            checkbox.state = selected ? .on : .off; checkbox.target = self; checkbox.action = #selector(preferencesPressed)
            settings.addSubview(checkbox)
        }
        let returnLabel = NSTextField(labelWithString: "After editing a formula")
        returnLabel.frame = NSRect(x: 430, y: 267, width: 250, height: 22)
        returnLabel.textColor = .white; returnLabel.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(returnLabel)
        mathReturnMenu.frame = NSRect(x: 430, y: 234, width: 250, height: 30)
        mathReturnMenu.autoresizingMask = [.minXMargin, .minYMargin]
        mathReturnMenu.addItems(withTitles: ["Return to suggestions", "Redraw as handwriting"])
        mathReturnMenu.selectItem(at: preferences.mathEditorReturn == "ink" ? 1 : 0)
        mathReturnMenu.target = self; mathReturnMenu.action = #selector(mathReturnPressed)
        settings.addSubview(mathReturnMenu)
        label("Paper", 176)
        paperMenu.frame = NSRect(x: 20, y: 143, width: 600, height: 30); paperMenu.autoresizingMask = [.width, .minYMargin]
        paperMenu.target = self; paperMenu.action = #selector(paperPressed); settings.addSubview(paperMenu)
        label("Guide size", 115)
        guideSizeMenu.frame = NSRect(x: 20, y: 80, width: 180, height: 30); guideSizeMenu.autoresizingMask = [.minYMargin]
        guideSizeMenu.addItems(withTitles: ["Fine", "Standard", "Large"])
        guideSizeMenu.selectItem(at: guideSizes.firstIndex(of: preferences.guideSize) ?? 1)
        guideSizeMenu.target = self; guideSizeMenu.action = #selector(guideSizePressed); settings.addSubview(guideSizeMenu)
        let delayLabel = NSTextField(labelWithString: "Pause before recognition")
        delayLabel.frame = NSRect(x: 230, y: 115, width: 190, height: 22); delayLabel.textColor = .white
        delayLabel.autoresizingMask = [.minYMargin]; settings.addSubview(delayLabel)
        delayMenu.frame = NSRect(x: 230, y: 80, width: 180, height: 30); delayMenu.autoresizingMask = [.minYMargin]
        delayMenu.addItems(withTitles: ["0.8 seconds", "1.2 seconds", "2 seconds", "3 seconds"])
        delayMenu.selectItem(at: delays.firstIndex(of: preferences.delay) ?? 1)
        delayMenu.target = self; delayMenu.action = #selector(delayPressed); settings.addSubview(delayMenu)
        let formulaLabel = NSTextField(labelWithString: "Formula insertion")
        formulaLabel.frame = NSRect(x: 430, y: 115, width: 250, height: 22); formulaLabel.textColor = .white
        formulaLabel.autoresizingMask = [.minYMargin]; settings.addSubview(formulaLabel)
        formulaDelimiterMenu.frame = NSRect(x: 430, y: 80, width: 250, height: 30); formulaDelimiterMenu.autoresizingMask = [.minYMargin]
        formulaDelimiterMenu.addItems(withTitles: ["LaTeX code", "$…$ (inline)", "$$…$$ (display)"])
        formulaDelimiterMenu.selectItem(at: formulaDelimiters.firstIndex(of: preferences.formulaDelimiters) ?? 0)
        formulaDelimiterMenu.target = self; formulaDelimiterMenu.action = #selector(formulaDelimiterPressed); settings.addSubview(formulaDelimiterMenu)
        rememberWindowCheck.frame = NSRect(x: 20, y: 40, width: 365, height: 26)
        rememberWindowCheck.autoresizingMask = [.minYMargin]
        rememberWindowCheck.state = preferences.rememberWindow ? .on : .off
        rememberWindowCheck.target = self; rememberWindowCheck.action = #selector(rememberWindowPressed)
        settings.addSubview(rememberWindowCheck)
        renderMathCheck.frame = NSRect(x: 20, y: 8, width: 365, height: 26)
        renderMathCheck.autoresizingMask = [.minYMargin]
        renderMathCheck.state = preferences.renderMath ? .on : .off
        renderMathCheck.target = self; renderMathCheck.action = #selector(renderMathPressed)
        settings.addSubview(renderMathCheck)
        let resetWindow = NonActivatingButton(title: "Reset window position and size", target: self, action: #selector(resetWindowPressed))
        resetWindow.frame = NSRect(x: 405, y: 36, width: 275, height: 30)
        resetWindow.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(resetWindow)
        settings.isHidden = true; contentView?.addSubview(settings)
        rebuildPaperMenu()
    }

    func update(strokes: [[[String: Double]]]) { canvas.drawn = strokes }
    func showStatus(_ message: String) { status.stringValue = message }
    func showCandidates(_ candidates: [String], mathmls: [String: String] = [:], formulaMode: Bool = false) {
        displayedCandidates = candidates; displayedMathML = mathmls; displayedFormulaMode = formulaMode; candidatesStale = false
        let rendered = preferences.renderMath && mathCandidates.show(candidates, mathmls: mathmls, formulaMode: formulaMode, stale: false)
        mathCandidates.isHidden = !rendered; suggestionScroll.isHidden = rendered
        for view in suggestions.arrangedSubviews { suggestions.removeArrangedSubview(view); view.removeFromSuperview() }
        var width: CGFloat = 0
        for (index, text) in candidates.enumerated() {
            let button = CandidateButton(title: text, target: self, action: #selector(candidatePressed(_:)))
            button.onLongPress = { [weak self, weak button] in
                guard let self, let button, button.superview != nil, !self.candidatesStale,
                      self.suggestions.arrangedSubviews.contains(where: { $0 === button }) else { return }
                self.onEditCandidate?(text)
            }
            button.onDrag = { [weak self] dx in
                guard let self else { return }
                let clip = self.suggestionScroll.contentView
                let maximum = max(0, self.suggestions.frame.width - clip.bounds.width)
                let next = max(0, min(maximum, clip.bounds.origin.x - dx))
                clip.scroll(to: NSPoint(x: next, y: 0)); self.suggestionScroll.reflectScrolledClipView(clip)
            }
            if index == 0 { button.recommended = true }
            button.toolTip = "Insert \(text)"; suggestions.addArrangedSubview(button)
            width += max(60, button.intrinsicContentSize.width) + suggestions.spacing
        }
        suggestions.setFrameSize(NSSize(width: max(suggestionScroll.contentSize.width, width), height: 32))
        suggestionScroll.contentView.scroll(to: .zero); suggestionScroll.reflectScrolledClipView(suggestionScroll.contentView)
    }
    @discardableResult
    func markCandidatesStale() -> Bool {
        candidatesStale = true
        if !mathCandidates.isHidden {
            _ = mathCandidates.show(displayedCandidates, mathmls: displayedMathML, formulaMode: displayedFormulaMode, stale: true)
        }
        let buttons = suggestions.arrangedSubviews.compactMap { $0 as? NSButton }
        for button in buttons {
            button.isEnabled = false
            button.toolTip = "Previous reading; recognize again before inserting"
        }
        return !buttons.isEmpty
    }
    func setPapers(_ entries: [[String: String]]) {
        catalogue = entries.compactMap { entry in
            guard let id = entry["id"], let name = entry["name"], !id.isEmpty, !name.isEmpty else { return nil }
            return (id, "\(entry["region"] ?? "") · \(name) — \(entry["level"] ?? "")")
        }
        rebuildPaperMenu()
    }
    private func rebuildPaperMenu() {
        let common = [("plain", "Plain"), ("baseline", "Baseline"), ("lines", "Writing lines"), ("grid", "Grid"), ("fr-seyes-2", "Seyès ruling")]
        var choices = common + catalogue.filter { entry in !common.contains(where: { $0.0 == entry.id }) }.map { ($0.id, $0.label) }
        if !choices.contains(where: { $0.0 == preferences.paper }) { choices.append((preferences.paper, preferences.paper)) }
        paperIDs = choices.map(\.0); paperMenu.removeAllItems(); paperMenu.addItems(withTitles: choices.map(\.1))
        paperMenu.selectItem(at: paperIDs.firstIndex(of: preferences.paper) ?? 2)
    }
    var paperSize: NSSize { canvas.bounds.size }
    var visiblePaperWidth: CGFloat { scrollSheet.contentSize.width }
    var paperBaseline: CGFloat { canvas.baseline }
    func setPaper(_ id: String, geometry: PaperGeometry?) { canvas.paper = id; canvas.guideSize = CGFloat(preferences.guideSize); canvas.geometry = geometry }
    var isSettling: Bool { canvas.isSettling }
    func resetSheet() { cancelAutomaticAdvance(); cancelSettling(); canvas.setFrameSize(NSSize(width: 1800, height: scrollSheet.contentSize.height)); scrollSheet.contentView.scroll(to: .zero); scrollSheet.reflectScrolledClipView(scrollSheet.contentView); onPaperChanged?() }
    func cancelAutomaticAdvance() {
        advanceRevision += 1
        automaticAdvance?.cancel(); automaticAdvance = nil
    }
    func cancelSettling() {
        settleRevision += 1
        settleTask?.cancel(); settleTask = nil; canvas.isSettling = false
    }
    private func startSettling() {
        cancelSettling(); canvas.isSettling = true
        let revision = settleRevision
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.settleRevision == revision else { return }
            self.settleTask = nil; self.canvas.isSettling = false
        }
        settleTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }
    func scheduleAutomaticAdvance(afterStrokeAt x: CGFloat) {
        cancelAutomaticAdvance()
        let clip = scrollSheet.contentView
        let origin = clip.bounds.origin.x
        let width = scrollSheet.contentSize.width
        guard preferences.advance, let target = SheetNavigation.automaticTarget(strokeX: x, scrollX: origin, viewportWidth: width) else { return }
        let revision = advanceRevision
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.advanceRevision == revision, self.preferences.advance, !self.canvas.isDrawing,
                  abs(self.scrollSheet.contentView.bounds.origin.x - origin) < 0.5,
                  abs(self.scrollSheet.contentSize.width - width) < 0.5 else { return }
            self.automaticAdvance = nil
            self.scrollTo(target)
        }
        automaticAdvance = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }
    private func moveSheet(_ direction: Int) {
        cancelAutomaticAdvance()
        let clip = scrollSheet.contentView
        let width = scrollSheet.contentSize.width
        let next = max(0, clip.bounds.origin.x + width * 0.75 * CGFloat(direction))
        scrollTo(next)
    }
    private func scrollTo(_ next: CGFloat) {
        let clip = scrollSheet.contentView
        let width = scrollSheet.contentSize.width
        let oldX = clip.bounds.origin.x
        if next + width > canvas.frame.width && canvas.frame.width < 6000 {
            canvas.setFrameSize(NSSize(width: min(6000, max(canvas.frame.width + 900, next + width)), height: scrollSheet.contentSize.height))
            onPaperChanged?()
        }
        clip.scroll(to: NSPoint(x: min(next, max(0, canvas.frame.width - width)), y: 0))
        scrollSheet.reflectScrolledClipView(clip)
        if abs(clip.bounds.origin.x - oldX) >= 0.5 { startSettling() }
    }
    @objc private func backPressed() { moveSheet(-1) }
    @objc private func continuePressed() { moveSheet(1) }
    var selectionEnabled: Bool { canvas.selectionEnabled }
    @objc private func selectPressed() {
        cancelAutomaticAdvance()
        if canvas.selectionEnabled {
            clearSelection()
            onSelectionCancelled?()
            return
        }
        canvas.selectionEnabled = true
        onSelectionBegin?()
        selectButton?.recommended = true
        selectButton?.setAccessibilityValue("On")
        selectButton?.needsDisplay = true
        showStatus("Drag around ink")
    }
    func highlightSelection(_ indices: [Int]) {
        canvas.selectedIndices = Set(indices)
    }
    func clearSelection() {
        canvas.clearSelection()
        selectButton?.recommended = false
        selectButton?.setAccessibilityValue("Off")
        selectButton?.needsDisplay = true
    }
    @objc private func undoPressed() { cancelAutomaticAdvance(); onUndo?() }
    @objc private func clearPressed() { cancelAutomaticAdvance(); onClear?() }
    @objc private func recognizePressed() { cancelAutomaticAdvance(); onRecognize?() }
    @objc private func spacePressed() { cancelAutomaticAdvance(); onSpace?() }
    @objc private func backspacePressed() { cancelAutomaticAdvance(); onBackspace?() }
    @objc private func settingsPressed() { cancelAutomaticAdvance(); settings.isHidden.toggle() }
    @objc private func exportPressed() { cancelAutomaticAdvance(); settings.isHidden = true; onExport?() }
    @objc private func outputTypePressed() {
        let index = outputTypeMenu.indexOfSelectedItem
        guard outputTypes.indices.contains(index), outputTypes[index] != preferences.outputType else { return }
        preferences.outputType = outputTypes[index]
        onOutputTypeChanged?()
    }
    @objc private func rememberWindowPressed() {
        preferences.rememberWindow = rememberWindowCheck.state == .on
        if preferences.rememberWindow { saveWindowFrame() } else { preferences.windowFrame = nil }
    }
    @objc private func renderMathPressed() {
        preferences.renderMath = renderMathCheck.state == .on
        let stale = candidatesStale
        showCandidates(displayedCandidates, mathmls: displayedMathML, formulaMode: displayedFormulaMode)
        if stale { _ = markCandidatesStale() }
    }
    @objc private func mathReturnPressed() {
        preferences.mathEditorReturn = mathReturnMenu.indexOfSelectedItem == 1 ? "ink" : "suggestions"
    }
    @objc private func formulaDelimiterPressed() {
        let index = formulaDelimiterMenu.indexOfSelectedItem
        guard formulaDelimiters.indices.contains(index) else { return }
        preferences.formulaDelimiters = formulaDelimiters[index]
    }
    @objc private func resetWindowPressed() {
        cancelAutomaticAdvance()
        setContentSize(NSSize(width: 700, height: 350)); center()
        preferences.windowFrame = nil
        saveWindowFrame()
    }
    @objc private func preferencesPressed() {
        preferences.advance = advanceCheck.state == .on; preferences.preview = previewCheck.state == .on; preferences.space = spaceCheck.state == .on
        if !preferences.advance { cancelAutomaticAdvance() }
        onPreferencesChanged?()
    }
    @objc private func paperPressed() {
        let index = paperMenu.indexOfSelectedItem
        guard paperIDs.indices.contains(index) else { return }
        preferences.paper = paperIDs[index]; onPaperChanged?()
    }
    @objc private func delayPressed() {
        let index = delayMenu.indexOfSelectedItem
        guard delays.indices.contains(index) else { return }
        preferences.delay = delays[index]; onPreferencesChanged?()
    }
    @objc private func guideSizePressed() {
        let index = guideSizeMenu.indexOfSelectedItem
        guard guideSizes.indices.contains(index) else { return }
        preferences.guideSize = guideSizes[index]; onPaperChanged?()
    }
    @objc private func candidatePressed(_ sender: NSButton) {
        guard !candidatesStale, suggestions.arrangedSubviews.contains(where: { $0 === sender }) else { return }
        NSLog("InkCommons: candidate button action")
        onSelect?(sender.title)
    }
}

import AppKit

private final class NonActivatingButton: NSButton {
    var recommended = false
    override var acceptsFirstResponder: Bool { false }
    override var needsPanelToBecomeKey: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        (recommended ? NSColor(calibratedWhite: 0.94, alpha: 1) : NSColor(calibratedWhite: isHighlighted ? 0.28 : 0.19, alpha: 1)).setFill()
        path.fill(); NSColor.gray.setStroke(); path.lineWidth = 1; path.stroke()
        let paragraph = NSMutableParagraphStyle(); paragraph.alignment = .center; paragraph.lineBreakMode = .byTruncatingTail
        let font = recommended ? NSFont.boldSystemFont(ofSize: 13) : NSFont.systemFont(ofSize: 13)
        let color = recommended ? NSColor.black : NSColor.white
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        let size = (title as NSString).size(withAttributes: attributes)
        (title as NSString).draw(in: NSRect(x: 4, y: (bounds.height - size.height) / 2, width: max(0, bounds.width - 8), height: size.height), withAttributes: attributes)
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
    var drawn: [[[String: Double]]] = [] { didSet { needsDisplay = true } }
    var paper = "lines" { didSet { geometry = nil; needsDisplay = true } }
    var geometry: PaperGeometry? { didSet { needsDisplay = true } }
    private var current: [[String: Double]] = []
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        if let geometry { geometry.draw(in: bounds) }
        else {
            NSColor(calibratedWhite: 0.14, alpha: 1).setFill(); bounds.fill()
            NSColor(calibratedRed: 0.34, green: 0.42, blue: 0.59, alpha: 1).setStroke()
            let guide = NSBezierPath(); guide.lineWidth = 1
            if paper == "grid" {
                for x in stride(from: 0.0, through: Double(bounds.width), by: 24) {
                    guide.move(to: NSPoint(x: x, y: 0)); guide.line(to: NSPoint(x: x, y: bounds.height))
                }
                for y in stride(from: 0.0, through: Double(bounds.height), by: 24) {
                    guide.move(to: NSPoint(x: 0, y: y)); guide.line(to: NSPoint(x: bounds.width, y: y))
                }
            } else if paper != "plain" {
                let lines = paper == "baseline" ? [bounds.height * 0.67] : [bounds.height * 0.33, bounds.height * 0.67]
                for y in lines { guide.move(to: NSPoint(x: 0, y: y)); guide.line(to: NSPoint(x: bounds.width, y: y)) }
            }
            guide.stroke()
        }
        NSColor.white.setStroke(); NSColor.white.setFill()
        for stroke in drawn + (current.isEmpty ? [] : [current]) {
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
    }

    private func point(_ event: NSEvent) -> [String: Double] {
        let p = convert(event.locationInWindow, from: nil)
        return ["x": p.x, "y": p.y, "t": event.timestamp * 1000, "pressure": Double(event.pressure)]
    }
    override func mouseDown(with event: NSEvent) { onStrokeBegin?(); current = [point(event)]; needsDisplay = true }
    override func mouseDragged(with event: NSEvent) { current.append(point(event)); needsDisplay = true }
    override func mouseUp(with event: NSEvent) {
        current.append(point(event)); let stroke = current; current = []; onStroke?(stroke); needsDisplay = true
    }
}

/// The controls do not take focus from the application receiving the text.
final class InkPanel: NSPanel {
    private let preferences: InputPreferences
    private let canvas = InkCanvas(frame: NSRect(x: 0, y: 0, width: 1800, height: 196))
    private let scrollSheet = NSScrollView(frame: NSRect(x: 12, y: 58, width: 676, height: 200))
    private let suggestions = NSStackView()
    private let suggestionScroll = NSScrollView(frame: NSRect(x: 12, y: 264, width: 676, height: 32))
    private let status = NSTextField(labelWithString: "Loading recognition…")
    private let settings = InkSettingsView()
    private let paperMenu = NonActivatingPopup()
    private let delayMenu = NonActivatingPopup()
    private let advanceCheck = NonActivatingCheckbox(checkboxWithTitle: "Advance sheet after writing near the edge", target: nil, action: nil)
    private let previewCheck = NonActivatingCheckbox(checkboxWithTitle: "Recognize after a pause", target: nil, action: nil)
    private let spaceCheck = NonActivatingCheckbox(checkboxWithTitle: "Add a space after a single word", target: nil, action: nil)
    private var catalogue: [(id: String, label: String)] = []
    private var paperIDs: [String] = []
    private let delays = [0.8, 1.2, 2.0, 3.0]
    var onStroke: (([[String: Double]]) -> Void)?
    var onStrokeBegin: (() -> Void)?
    var onUndo: (() -> Void)?
    var onClear: (() -> Void)?
    var onRecognize: (() -> Void)?
    var onSelect: ((String) -> Void)?
    var onSpace: (() -> Void)?
    var onBackspace: (() -> Void)?
    var onPreferencesChanged: (() -> Void)?
    var onPaperChanged: (() -> Void)?

    init(preferences: InputPreferences = InputPreferences()) {
        self.preferences = preferences
        super.init(contentRect: NSRect(x: 0, y: 0, width: 700, height: 350),
                   styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "InkCommons handwriting"
        appearance = NSAppearance(named: .darkAqua)
        isFloatingPanel = true; becomesKeyOnlyIfNeeded = true; level = .floating
        hidesOnDeactivate = false; isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        canvas.paper = preferences.paper
        canvas.onStrokeBegin = { [weak self] in self?.onStrokeBegin?() }
        canvas.onStroke = { [weak self] stroke in
            guard let self else { return }
            self.onStroke?(stroke)
            if self.preferences.advance, let x = stroke.last?["x"], x - self.scrollSheet.contentView.bounds.origin.x >= self.scrollSheet.contentSize.width * 0.8 {
                self.moveSheet(1)
            }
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

        func button(_ title: String, _ selector: Selector, _ frame: NSRect, _ mask: NSView.AutoresizingMask = [.minYMargin]) -> NSButton {
            let control = NonActivatingButton(title: title, target: self, action: selector)
            control.frame = frame; control.autoresizingMask = mask; contentView?.addSubview(control); return control
        }
        _ = button("← Back", #selector(backPressed), NSRect(x: 12, y: 307, width: 80, height: 30))
        _ = button("Continue →", #selector(continuePressed), NSRect(x: 96, y: 307, width: 110, height: 30))
        _ = button("⌫", #selector(backspacePressed), NSRect(x: 498, y: 307, width: 46, height: 30), [.minXMargin, .minYMargin])
        _ = button("⚙", #selector(settingsPressed), NSRect(x: 633, y: 307, width: 55, height: 30), [.minXMargin, .minYMargin])
        _ = button("Undo stroke", #selector(undoPressed), NSRect(x: 12, y: 14, width: 110, height: 32), [])
        _ = button("Clear ink", #selector(clearPressed), NSRect(x: 128, y: 14, width: 90, height: 32), [])
        _ = button("Space", #selector(spacePressed), NSRect(x: 260, y: 14, width: 180, height: 32), [.minXMargin, .maxXMargin])
        _ = button("Recognize", #selector(recognizePressed), NSRect(x: 590, y: 14, width: 98, height: 32), [.minXMargin])
        status.frame = NSRect(x: 215, y: 312, width: 270, height: 20)
        status.autoresizingMask = [.minYMargin]; status.textColor = .white; contentView?.addSubview(status)
        setupSettings()
        center()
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
        let done = NonActivatingButton(title: "Done", target: self, action: #selector(settingsPressed))
        done.frame = NSRect(x: 590, y: 305, width: 90, height: 30); done.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(done)
        for (checkbox, y, selected) in [(advanceCheck, 270, preferences.advance), (previewCheck, 238, preferences.preview), (spaceCheck, 206, preferences.space)] {
            checkbox.frame = NSRect(x: 20, y: y, width: 550, height: 26); checkbox.autoresizingMask = [.minYMargin]
            checkbox.state = selected ? .on : .off; checkbox.target = self; checkbox.action = #selector(preferencesPressed)
            settings.addSubview(checkbox)
        }
        label("Paper", 176)
        paperMenu.frame = NSRect(x: 20, y: 143, width: 600, height: 30); paperMenu.autoresizingMask = [.width, .minYMargin]
        paperMenu.target = self; paperMenu.action = #selector(paperPressed); settings.addSubview(paperMenu)
        label("Pause before recognition", 115)
        delayMenu.frame = NSRect(x: 20, y: 80, width: 180, height: 30); delayMenu.autoresizingMask = [.minYMargin]
        delayMenu.addItems(withTitles: ["0.8 seconds", "1.2 seconds", "2 seconds", "3 seconds"])
        delayMenu.selectItem(at: delays.firstIndex(of: preferences.delay) ?? 1)
        delayMenu.target = self; delayMenu.action = #selector(delayPressed); settings.addSubview(delayMenu)
        label("Use the macOS input menu to switch keyboards.", 40)
        settings.isHidden = true; contentView?.addSubview(settings)
        rebuildPaperMenu()
    }

    func update(strokes: [[[String: Double]]]) { canvas.drawn = strokes }
    func showStatus(_ message: String) { status.stringValue = message }
    func showCandidates(_ candidates: [String]) {
        for view in suggestions.arrangedSubviews { suggestions.removeArrangedSubview(view); view.removeFromSuperview() }
        var width: CGFloat = 0
        for (index, text) in candidates.enumerated() {
            let button = NonActivatingButton(title: text, target: self, action: #selector(candidatePressed(_:)))
            if index == 0 { button.recommended = true }
            button.toolTip = "Insert \(text)"; suggestions.addArrangedSubview(button)
            width += max(60, button.intrinsicContentSize.width) + suggestions.spacing
        }
        suggestions.setFrameSize(NSSize(width: max(suggestionScroll.contentSize.width, width), height: 32))
        suggestionScroll.contentView.scroll(to: .zero); suggestionScroll.reflectScrolledClipView(suggestionScroll.contentView)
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
    func setPaper(_ id: String, geometry: PaperGeometry?) { canvas.paper = id; canvas.geometry = geometry }
    func resetSheet() { canvas.setFrameSize(NSSize(width: 1800, height: scrollSheet.contentSize.height)); scrollSheet.contentView.scroll(to: .zero); scrollSheet.reflectScrolledClipView(scrollSheet.contentView); onPaperChanged?() }
    private func moveSheet(_ direction: Int) {
        let clip = scrollSheet.contentView
        let width = scrollSheet.contentSize.width
        let next = max(0, clip.bounds.origin.x + width * 0.75 * CGFloat(direction))
        if direction > 0 && next + width > canvas.frame.width && canvas.frame.width < 6000 {
            canvas.setFrameSize(NSSize(width: min(6000, max(canvas.frame.width + 900, next + width)), height: scrollSheet.contentSize.height))
            onPaperChanged?()
        }
        clip.scroll(to: NSPoint(x: min(next, max(0, canvas.frame.width - width)), y: 0))
        scrollSheet.reflectScrolledClipView(clip)
    }
    @objc private func backPressed() { moveSheet(-1) }
    @objc private func continuePressed() { moveSheet(1) }
    @objc private func undoPressed() { onUndo?() }
    @objc private func clearPressed() { onClear?() }
    @objc private func recognizePressed() { onRecognize?() }
    @objc private func spacePressed() { onSpace?() }
    @objc private func backspacePressed() { onBackspace?() }
    @objc private func settingsPressed() { settings.isHidden.toggle() }
    @objc private func preferencesPressed() {
        preferences.advance = advanceCheck.state == .on; preferences.preview = previewCheck.state == .on; preferences.space = spaceCheck.state == .on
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
    @objc private func candidatePressed(_ sender: NSButton) {
        NSLog("InkCommons: candidate button action")
        onSelect?(sender.title)
    }
}

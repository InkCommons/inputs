import AppKit

private class NonActivatingButton: NSButton {
    var recommended = false
    var symbolName: String?
    var titleSize: CGFloat = 13
    override var acceptsFirstResponder: Bool { false }
    override var needsPanelToBecomeKey: Bool { false }
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        let emphasized = recommended && isEnabled
        (emphasized ? NSColor(calibratedWhite: 0.94, alpha: 1) : NSColor(calibratedWhite: isHighlighted ? 0.28 : 0.19, alpha: 1)).setFill()
        path.fill(); NSColor.gray.setStroke(); path.lineWidth = 1; path.stroke()
        let paragraph = NSMutableParagraphStyle(); paragraph.alignment = .center; paragraph.lineBreakMode = .byTruncatingTail
        let font = emphasized ? NSFont.boldSystemFont(ofSize: titleSize) : NSFont.systemFont(ofSize: titleSize)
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
private final class EraserButton: NonActivatingButton {
    var onLongPress: (() -> Void)?
    private(set) var longPressTriggered = false
    override func mouseDown(with event: NSEvent) {
        longPressTriggered = false
        let timer = Timer(timeInterval: 0.55, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.longPressTriggered = true
            self.onLongPress?()
        }
        RunLoop.main.add(timer, forMode: .eventTracking)
        RunLoop.main.add(timer, forMode: .default)
        super.mouseDown(with: event)
        timer.invalidate()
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

enum InkPointerMode { case pen, eraser, selection }

private enum InkPointers {
    static let pen: NSCursor = {
        let image = NSImage(size: NSSize(width: 24, height: 24), flipped: false) { _ in
            let shape = NSBezierPath()
            shape.move(to: NSPoint(x: 2, y: 2)); shape.line(to: NSPoint(x: 5, y: 10))
            shape.line(to: NSPoint(x: 16, y: 21)); shape.line(to: NSPoint(x: 21, y: 16))
            shape.line(to: NSPoint(x: 10, y: 5)); shape.close()
            NSColor.white.setFill(); shape.fill(); NSColor.black.setStroke(); shape.lineWidth = 1.5; shape.stroke()
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: 2, y: 22))
    }()
    static let eraser: NSCursor = {
        let image = NSImage(size: NSSize(width: 28, height: 28), flipped: false) { _ in
            let circle = NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 24, height: 24))
            NSColor.black.setStroke(); circle.lineWidth = 3; circle.stroke()
            NSColor.white.setStroke(); circle.lineWidth = 1; circle.stroke()
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: 14, y: 14))
    }()
    static func cursor(_ mode: InkPointerMode) -> NSCursor {
        switch mode { case .pen: return pen; case .eraser: return eraser; case .selection: return .crosshair }
    }
}

private final class InkCanvas: NSView {
    var onStrokeBegin: (() -> Void)?
    var onStroke: (([[String: Double]]) -> Void)?
    var onErase: ((Double, Double) -> Void)?
    var onEraseBegin: (() -> Void)?
    var onEraseEnd: (() -> Void)?
    var onSelection: ((CGRect) -> Void)?
    var onSelectionDragBegin: (() -> Bool)?
    var onSelectionDragEnd: ((CGAffineTransform) -> Void)?
    var canAcceptDrop: (() -> Bool)?
    var onDrop: ((NSPasteboard, NSPoint) -> Bool)?
    private var dragTarget = false { didSet { needsDisplay = true } }
    var eraserEnabled = false { didSet { if oldValue != eraserEnabled { window?.invalidateCursorRects(for: self) } } }
    var selectionEnabled = false { didSet { if oldValue != selectionEnabled { window?.invalidateCursorRects(for: self) } } }
    var pointerMode: InkPointerMode { selectionEnabled ? .selection : (eraserEnabled ? .eraser : .pen) }
    var selectionRect: CGRect? { didSet { needsDisplay = true } }
    var selectedStrokeIndices: Set<Int> = [] { didSet { lastSelectionTap = nil; needsDisplay = true } }
    var onSelectionActions: ((CGPoint) -> Void)?
    var onDismissSelection: (() -> Void)?
    private var lastSelectionTap: (point: CGPoint, time: TimeInterval)?
    private var draggingSelection = false
    private var selectionStart: CGPoint?
    private var selectionDrag: InkSelection.Drag?
    private var previewTransform = CGAffineTransform.identity
    private var erasePoint: NSPoint?
    var drawn: [[[String: Double]]] = [] { didSet { needsDisplay = true } }
    var paper = "lines" { didSet { geometry = nil; needsDisplay = true } }
    var guideSize: CGFloat = 30 { didSet { needsDisplay = true } }
    var baseline: CGFloat = 196 * 0.67 { didSet { needsDisplay = true } }
    var geometry: PaperGeometry? { didSet { needsDisplay = true } }
    private var current: [[String: Double]] = []
    private var rejectingGesture = false
    var isDrawing: Bool { !current.isEmpty || erasePoint != nil || selectionStart != nil || selectionDrag != nil }
    var isSettling = false {
        didSet {
            setAccessibilityHelp(isSettling ? "Sheet moved; wait briefly before writing" : nil)
            needsDisplay = true
        }
    }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }
    func clearSelectionState() {
        selectionEnabled = false; selectionRect = nil; selectedStrokeIndices = []
        selectionStart = nil; selectionDrag = nil; previewTransform = .identity
        draggingSelection = false
        needsDisplay = true
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: InkPointers.cursor(pointerMode))
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.string, .fileURL])
    }
    required init?(coder: NSCoder) { fatalError("Not supported") }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let supported = sender.draggingPasteboard.availableType(from: [.fileURL, .string]) != nil
        dragTarget = supported && (canAcceptDrop?() ?? false) && sender.draggingSourceOperationMask.contains(.copy)
        return dragTarget ? .copy : []
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingEntered(sender)
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { dragTarget = false }
    override func concludeDragOperation(_ sender: NSDraggingInfo?) { dragTarget = false }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { dragTarget = false }
        guard dragTarget, canAcceptDrop?() == true else { return false }
        return onDrop?(sender.draggingPasteboard, convert(sender.draggingLocation, from: nil)) ?? false
    }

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
        NSColor.white.setStroke(); NSColor.white.setFill()
        for (index, stroke) in (drawn + (current.isEmpty ? [] : [current])).enumerated() {
            guard let first = stroke.first, let x = first["x"], let y = first["y"] else { continue }
            let transform = selectedStrokeIndices.contains(index) ? previewTransform : .identity
            let origin = CGPoint(x: x, y: y).applying(transform)
            let path = NSBezierPath(); path.lineWidth = 3.5; path.lineCapStyle = .round; path.lineJoinStyle = .round
            path.move(to: origin)
            for point in stroke.dropFirst() {
                if let x = point["x"], let y = point["y"] { path.line(to: CGPoint(x: x, y: y).applying(transform)) }
            }
            path.stroke()
            if stroke.count == 1 || stroke.allSatisfy({ $0["x"] == x && $0["y"] == y }) {
                NSBezierPath(ovalIn: NSRect(x: origin.x - 1.75, y: origin.y - 1.75, width: 3.5, height: 3.5)).fill()
            }
        }
        if let original = selectionRect {
            let rect = original.applying(previewTransform)
            NSColor.controlAccentColor.withAlphaComponent(0.18).setFill(); rect.fill()
            NSColor.controlAccentColor.setStroke(); NSBezierPath(rect: rect).stroke()
            if !selectedStrokeIndices.isEmpty {
                NSColor.controlAccentColor.setFill()
                NSColor.white.setStroke()
                for corner in InkSelection.corners(of: rect) {
                    let handle = NSBezierPath(ovalIn: CGRect(x: corner.x - 5, y: corner.y - 5, width: 10, height: 10))
                    handle.fill(); handle.stroke()
                }
            }
        }
        if isSettling {
            let visible = visibleRect
            NSColor(calibratedWhite: 0, alpha: 0.55).setFill(); visible.fill()
            let message = "Sheet moved — wait briefly" as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 14), .foregroundColor: NSColor.white]
            let size = message.size(withAttributes: attributes)
            message.draw(at: NSPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2), withAttributes: attributes)
        }
        if dragTarget {
            NSColor.controlAccentColor.setStroke()
            let outline = NSBezierPath(rect: visibleRect.insetBy(dx: 2, dy: 2)); outline.lineWidth = 3; outline.stroke()
        }
    }

    private func point(_ event: NSEvent) -> [String: Double] {
        let p = convert(event.locationInWindow, from: nil)
        return ["x": p.x, "y": p.y, "t": event.timestamp * 1000, "pressure": Double(event.pressure)]
    }
    override func mouseDown(with event: NSEvent) {
        guard !isSettling else { rejectingGesture = true; return }
        let location = convert(event.locationInWindow, from: nil)
        // Starting a move invalidates the readings. Wait for a real drag.
        if !eraserEnabled, let rect = selectionRect, !selectedStrokeIndices.isEmpty {
            let drag = InkSelection.Drag(start: location, rect: rect)
            guard drag.hitsSelection else {
                // Consume this entire contact before either the pen or Select can start.
                rejectingGesture = true
                onDismissSelection?()
                return
            }
            selectionDrag = drag; previewTransform = .identity; return
        }
        lastSelectionTap = nil
        if selectionEnabled {
            let p = location
            selectionStart = p; selectionRect = CGRect(origin: p, size: .zero); return
        }
        rejectingGesture = false; onStrokeBegin?()
        if eraserEnabled {
            onEraseBegin?()
            let p = convert(event.locationInWindow, from: nil)
            erasePoint = p; onErase?(p.x, p.y); return
        }
        current = [point(event)]; needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        if let drag = selectionDrag {
            let start = drag.start
            let p = convert(event.locationInWindow, from: nil)
            if !draggingSelection {
                guard hypot(p.x - start.x, p.y - start.y) >= 4 else { return }
                lastSelectionTap = nil
                guard onSelectionDragBegin?() == true else { selectionDrag = nil; return }
                draggingSelection = true
            }
            previewTransform = drag.transform(to: p); needsDisplay = true; return
        }
        if let start = selectionStart {
            let p = convert(event.locationInWindow, from: nil)
            selectionRect = CGRect(x: min(start.x, p.x), y: min(start.y, p.y), width: abs(p.x-start.x), height: abs(p.y-start.y)); return
        }
        if let previous = erasePoint {
            let next = convert(event.locationInWindow, from: nil)
            let count = max(1, Int(ceil(hypot(next.x - previous.x, next.y - previous.y) / 6)))
            for i in 1...count {
                let t = CGFloat(i) / CGFloat(count)
                onErase?(previous.x + (next.x - previous.x) * t, previous.y + (next.y - previous.y) * t)
            }
            erasePoint = next; return
        }
        guard !rejectingGesture, !current.isEmpty else { return }
        current.append(point(event)); needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        if selectionDrag != nil {
            mouseDragged(with: event)
            guard let start = selectionDrag?.start else { return }
            selectionDrag = nil
            if !draggingSelection {
                // Some tablet drivers report two individual clicks.
                let doubleTap = lastSelectionTap.map {
                    let elapsed = event.timestamp - $0.time
                    return elapsed > 0 && elapsed <= NSEvent.doubleClickInterval
                        && hypot(start.x - $0.point.x, start.y - $0.point.y) <= 14
                } ?? false
                if event.clickCount == 2 || doubleTap {
                    lastSelectionTap = nil
                    onSelectionActions?(start)
                } else { lastSelectionTap = (start, event.timestamp) }
                return
            }
            draggingSelection = false
            let transform = previewTransform; previewTransform = .identity; needsDisplay = true
            onSelectionDragEnd?(transform); return
        }
        if selectionStart != nil {
            mouseDragged(with: event); selectionStart = nil
            if let rect = selectionRect { onSelection?(rect) }; return
        }
        if rejectingGesture { rejectingGesture = false; return }
        if erasePoint != nil { mouseDragged(with: event); erasePoint = nil; onEraseEnd?(); return }
        guard !current.isEmpty else { return }
        current.append(point(event)); let stroke = current; current = []; onStroke?(stroke); needsDisplay = true
    }
}

/// The controls do not take focus from the application receiving the text.
final class InkPanel: NSPanel, NSMenuDelegate {
    private let preferences: InputPreferences
    private let canvas = InkCanvas(frame: NSRect(x: 0, y: 0, width: 1800, height: 196))
    var activePointerMode: InkPointerMode { canvas.pointerMode }
    private let scrollSheet = NSScrollView(frame: NSRect(x: 12, y: 58, width: 676, height: 200))
    private let fileTabScroll = NSScrollView(frame: NSRect(x: 12, y: 58, width: 132, height: 200))
    private let fileTabStack = NSStackView()
    private var fileTabIDs: [UUID] = []
    private let suggestions = NSStackView()
    private let suggestionScroll = NSScrollView(frame: NSRect(x: 12, y: 264, width: 676, height: 32))
    private let mathCandidates = MathCandidateRow(frame: NSRect(x: 12, y: 260, width: 676, height: 40))
    private let status = NSTextField(labelWithString: "Loading recognition…")
    private let settings = InkSettingsView()
    private let demoPage = InkSettingsView()
    private let practice = GesturePracticeView()
    private var demoChoices: [NonActivatingButton] = []
    private let paperMenu = NonActivatingPopup()
    private let guideSizeMenu = NonActivatingPopup()
    private let suggestionSizeMenu = NonActivatingPopup()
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
    private let eraserOneShotCheck = NonActivatingCheckbox(checkboxWithTitle: "Eraser turns off after one gesture", target: nil, action: nil)
    private var eraserButton: EraserButton?
    private var penButton: NonActivatingButton?
    private var selectButton: NonActivatingButton?
    private var catalogue: [(id: String, label: String)] = []
    private var paperIDs: [String] = []
    private let delays = [0.8, 1.2, 2.0, 3.0]
    private let guideSizes = [16, 30, 48]
    private var automaticAdvance: DispatchWorkItem?
    private var advanceRevision = 0
    private var settleTask: DispatchWorkItem?
    private var settleRevision = 0
    private var suppressAdvanceOnce = false
    private var frameObservers: [NSObjectProtocol] = []
    private var displayedCandidates: [String] = []
    private var displayedMathML: [String: String] = [:]
    private var displayedFormulaMode = false
    private var candidatesStale = false
    var onStroke: (([[String: Double]]) -> Void)?
    var onStrokeBegin: (() -> Void)?
    var onErase: ((Double, Double) -> Void)?
    var onEraseBegin: (() -> Void)?
    var onEraseEnd: (() -> Void)?
    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?
    var canRedo: (() -> Bool)?
    private weak var redoButton: NSButton?
    var onClear: (() -> Void)?
    var onRecognize: (() -> Void)?
    var onSelect: ((String) -> Void)?
    var onEditCandidate: ((String) -> Void)?
    var onSeparator: ((String) -> Void)?
    var onBackspace: (() -> Void)?
    var onPreferencesChanged: (() -> Void)?
    var onOutputTypeChanged: (() -> Void)?
    var onPaperChanged: (() -> Void)?
    var onExport: (() -> Void)?
    var onPaste: (() -> Void)?
    var onCopyInk: (() -> Void)?
    var onCopyCandidate: ((String) -> Void)?
    var canCopyInk: (() -> Bool)?
    var canCopyCandidate: (() -> Bool)?
    var canAcceptDrop: (() -> Bool)?
    var onDrop: ((NSPasteboard, NSPoint) -> Bool)?
    var onSelectFile: ((UUID?) -> Void)?
    var onSelection: ((CGRect) -> Void)?
    var onSelectionCancelled: (() -> Void)?
    var onEraseSelection: (() -> Bool)?
    var makeSelectionMenu: (() -> NSMenu?)?
    var onSelectionDragBegin: (() -> Bool)?
    var onSelectionDragEnd: ((CGAffineTransform) -> Void)?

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
        canvas.canAcceptDrop = { [weak self] in self?.canAcceptDrop?() ?? false }
        canvas.onDrop = { [weak self] board, point in self?.onDrop?(board, point) ?? false }
        canvas.onSelection = { [weak self] rect in self?.onSelection?(rect) }
        canvas.onDismissSelection = { [weak self] in self?.penPressed() }
        canvas.onSelectionActions = { [weak self] point in
            guard let self, let menu = self.makeSelectionMenu?() else { return }
            menu.popUp(positioning: nil, at: point, in: self.canvas)
        }
        canvas.onSelectionDragBegin = { [weak self] in self?.onSelectionDragBegin?() ?? false }
        canvas.onSelectionDragEnd = { [weak self] transform in self?.onSelectionDragEnd?(transform) }
        canvas.onStrokeBegin = { [weak self] in self?.cancelAutomaticAdvance(); self?.onStrokeBegin?() }
        canvas.onErase = { [weak self] x, y in self?.onErase?(x, y) }
        canvas.onEraseBegin = { [weak self] in self?.onEraseBegin?() }
        canvas.onEraseEnd = { [weak self] in
            guard let self else { return }
            if self.preferences.eraserOneShot { self.setEraser(false) }
            self.onEraseEnd?()
        }
        canvas.onStroke = { [weak self] stroke in
            guard let self else { return }
            self.onStroke?(stroke)
            if self.suppressAdvanceOnce { self.suppressAdvanceOnce = false; return }
            if let x = stroke.last?["x"] { self.scheduleAutomaticAdvance(afterStrokeAt: x) }
        }
        scrollSheet.documentView = canvas; scrollSheet.hasHorizontalScroller = true; scrollSheet.autohidesScrollers = true
        scrollSheet.drawsBackground = false; scrollSheet.borderType = .bezelBorder
        scrollSheet.autoresizingMask = [.width, .height]
        contentView?.addSubview(scrollSheet)
        fileTabStack.orientation = .vertical; fileTabStack.alignment = .leading; fileTabStack.spacing = 4
        fileTabScroll.documentView = fileTabStack; fileTabScroll.drawsBackground = false
        fileTabScroll.hasVerticalScroller = true; fileTabScroll.autohidesScrollers = true
        fileTabScroll.autoresizingMask = [.height]; fileTabScroll.isHidden = true
        fileTabScroll.setAccessibilityLabel("Open InkML files")
        contentView?.addSubview(fileTabScroll)
        suggestions.orientation = .horizontal; suggestions.spacing = 6
        suggestions.frame = NSRect(x: 0, y: 0, width: 676, height: 32)
        suggestionScroll.documentView = suggestions; suggestionScroll.drawsBackground = false
        suggestionScroll.hasHorizontalScroller = true; suggestionScroll.autohidesScrollers = true; suggestionScroll.autoresizingMask = [.width, .minYMargin]
        suggestionScroll.setAccessibilityHelp("Scroll horizontally for more suggestions")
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
            let control: NonActivatingButton = symbol == "eraser" ? EraserButton(title: title, target: self, action: selector) : NonActivatingButton(title: title, target: self, action: selector)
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
        let copy = button("", #selector(copyPressed(_:)), NSRect(x: 444, y: 307, width: 48, height: 30), [.minXMargin, .minYMargin], symbol: "doc.on.doc")
        copy.setAccessibilityLabel("Copy"); copy.toolTip = "Copy ink or a suggestion"
        let paste = EraserButton(title: "Paste", target: self, action: #selector(pastePressed(_:)))
        paste.frame = NSRect(x: 548, y: 307, width: 80, height: 30); paste.autoresizingMask = [.minXMargin, .minYMargin]
        paste.symbolName = "doc.on.clipboard"; paste.toolTip = "Paste into writing sheet"
        paste.setAccessibilityHelp("Paste text, LaTeX or InkML into the writing sheet")
        contentView?.addSubview(paste)
        _ = button("⚙", #selector(settingsPressed), NSRect(x: 633, y: 307, width: 55, height: 30), [.minXMargin, .minYMargin])
        _ = button("Clear ink", #selector(clearPressed), NSRect(x: 12, y: 14, width: 100, height: 32), [], symbol: "trash")
        let undo = button("", #selector(undoPressed), NSRect(x: 116, y: 14, width: 64, height: 32), [], symbol: "arrow.uturn.backward")
        undo.setAccessibilityLabel("Undo stroke"); undo.toolTip = "Undo stroke"
        let redo = button("", #selector(redoPressed), NSRect(x: 184, y: 14, width: 64, height: 32), [], symbol: "arrow.uturn.forward")
        redo.setAccessibilityLabel("Redo stroke"); redo.toolTip = "Redo stroke"
        redo.isEnabled = false; redoButton = redo
        let space = button("Space", #selector(spacePressed), NSRect(x: 270, y: 14, width: 160, height: 32), [.minXMargin, .maxXMargin], symbol: "space")
        let lineBreak = button("↵", #selector(lineBreakPressed), NSRect(x: 434, y: 14, width: 44, height: 32), [])
        (lineBreak as? NonActivatingButton)?.titleSize = 20
        lineBreak.setAccessibilityLabel("Insert line break")
        lineBreak.toolTip = "Insert a line break in the active text field"
        func positionLineBreak() {
            lineBreak.setFrameOrigin(NSPoint(x: space.frame.maxX + 4, y: space.frame.minY))
        }
        let select = button("Select", #selector(selectPressed), NSRect(x: 365, y: 307, width: 72, height: 30), [.minYMargin], symbol: "rectangle.dashed")
        selectButton = select as? NonActivatingButton; select.setAccessibilityLabel("Select strokes"); select.toolTip = "Select strokes to correct"
        let pen = button("", #selector(penPressed), NSRect(x: 482, y: 14, width: 43, height: 32), [.minXMargin], symbol: "pencil.tip")
        penButton = pen as? NonActivatingButton
        pen.setAccessibilityLabel("Pen"); pen.toolTip = "Pen"
        let eraser = button("", #selector(eraserPressed(_:)), NSRect(x: 529, y: 14, width: 43, height: 32), [.minXMargin], symbol: "eraser")
        eraserButton = eraser as? EraserButton
        eraserButton?.onLongPress = { [weak self] in self?.showEraserMenu() }
        eraser.setAccessibilityLabel("Eraser"); eraser.toolTip = "Eraser — hold for modes"
        eraser.setAccessibilityHelp("Toggle eraser; hold to choose whether it stays active")
        setEraser(false)
        _ = button("Recognize", #selector(recognizePressed), NSRect(x: 578, y: 14, width: 110, height: 32), [.minXMargin], symbol: "text.viewfinder")
        status.frame = NSRect(x: 12, y: 46, width: 676, height: 12)
        status.font = .systemFont(ofSize: 9); status.autoresizingMask = [.width]; status.textColor = .white; contentView?.addSubview(status)
        setupSettings()
        applySuggestionSize()
        center()
        restoreWindowFrame()
        positionLineBreak()
        synchronizeSheetHeight()
        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            frameObservers.append(NotificationCenter.default.addObserver(forName: name, object: self, queue: .main) { [weak self] _ in
                if name == NSWindow.didResizeNotification {
                    positionLineBreak()
                    self?.synchronizeSheetHeight()
                }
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
        let demos = NonActivatingButton(title: "Gesture demos…", target: self, action: #selector(openDemos))
        demos.frame = NSRect(x: 96, y: 305, width: 145, height: 30)
        demos.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(demos)
        let gestures = NonActivatingButton(title: "Gestures…", target: self, action: #selector(gesturesPressed(_:)))
        gestures.frame = NSRect(x: 248, y: 305, width: 145, height: 30); gestures.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(gestures)
        let export = NonActivatingButton(title: "Export InkML…", target: self, action: #selector(exportPressed))
        export.frame = NSRect(x: 400, y: 305, width: 175, height: 30); export.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(export)
        let done = NonActivatingButton(title: "Done", target: self, action: #selector(settingsPressed))
        done.frame = NSRect(x: 590, y: 305, width: 90, height: 30); done.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(done)
        for (checkbox, y, selected) in [(advanceCheck, 270, preferences.advance), (previewCheck, 238, preferences.preview), (spaceCheck, 206, preferences.space)] {
            checkbox.frame = NSRect(x: 20, y: y, width: 550, height: 26); checkbox.autoresizingMask = [.minYMargin]
            checkbox.state = selected ? .on : .off; checkbox.target = self; checkbox.action = #selector(preferencesPressed)
            settings.addSubview(checkbox)
        }
        let suggestionLabel = NSTextField(labelWithString: "Suggestion size")
        suggestionLabel.frame = NSRect(x: 430, y: 270, width: 250, height: 22)
        suggestionLabel.textColor = .white; suggestionLabel.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(suggestionLabel)
        suggestionSizeMenu.frame = NSRect(x: 430, y: 235, width: 250, height: 30)
        suggestionSizeMenu.autoresizingMask = [.minXMargin, .minYMargin]
        suggestionSizeMenu.addItems(withTitles: ["Standard", "Large", "Extra large"])
        suggestionSizeMenu.selectItem(at: preferences.suggestionSize)
        suggestionSizeMenu.target = self; suggestionSizeMenu.action = #selector(suggestionSizePressed)
        settings.addSubview(suggestionSizeMenu)
        let returnLabel = NSTextField(labelWithString: "After editing a formula")
        returnLabel.frame = NSRect(x: 430, y: 207, width: 250, height: 22)
        returnLabel.textColor = .white; returnLabel.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(returnLabel)
        mathReturnMenu.frame = NSRect(x: 430, y: 174, width: 250, height: 30)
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
        eraserOneShotCheck.frame = NSRect(x: 405, y: 8, width: 275, height: 26)
        eraserOneShotCheck.autoresizingMask = [.minXMargin, .minYMargin]
        eraserOneShotCheck.state = preferences.eraserOneShot ? .on : .off
        eraserOneShotCheck.target = self; eraserOneShotCheck.action = #selector(eraserOneShotPressed)
        settings.addSubview(eraserOneShotCheck)
        let resetWindow = NonActivatingButton(title: "Reset window position and size", target: self, action: #selector(resetWindowPressed))
        resetWindow.frame = NSRect(x: 405, y: 36, width: 275, height: 30)
        resetWindow.autoresizingMask = [.minXMargin, .minYMargin]
        settings.addSubview(resetWindow)
        settings.isHidden = true; contentView?.addSubview(settings)
        rebuildPaperMenu()
        setupDemos()
    }

    private func setupDemos() {
        demoPage.frame = settings.bounds
        demoPage.autoresizingMask = [.width, .height]
        demoPage.isHidden = true
        settings.addSubview(demoPage)
        func control(_ title: String, _ selector: Selector, _ frame: NSRect) -> NonActivatingButton {
            let item = NonActivatingButton(title: title, target: self, action: selector)
            item.frame = frame
            item.autoresizingMask = [.minYMargin]
            demoPage.addSubview(item)
            return item
        }
        let title = NSTextField(labelWithString: "Gesture demos")
        title.font = .boldSystemFont(ofSize: 16)
        title.frame = NSRect(x: 18, y: 304, width: 165, height: 24)
        title.autoresizingMask = [.minYMargin]
        demoPage.addSubview(title)
        let back = control("Back to settings", #selector(closeDemos), NSRect(x: 530, y: 300, width: 150, height: 34))
        back.autoresizingMask = [.minXMargin, .minYMargin]
        _ = control("Replay", #selector(replayDemo), NSRect(x: 200, y: 300, width: 110, height: 34))
        for (index, item) in InkGestureExample.allCases.enumerated() {
            let choice = control(item.rawValue, #selector(chooseDemo(_:)),
                                 NSRect(x: 18, y: CGFloat(252 - 39 * index), width: 163, height: 34))
            choice.tag = index
            demoChoices.append(choice)
        }
        practice.frame = NSRect(x: 200, y: 85, width: 480, height: 201)
        practice.autoresizingMask = [.width, .height]
        practice.setAccessibilityLabel("Practice the selected gesture here")
        demoPage.addSubview(practice)
        let hint = NSTextField(wrappingLabelWithString: "")
        hint.frame = NSRect(x: 200, y: 41, width: 480, height: 38)
        hint.autoresizingMask = [.width]
        hint.setAccessibilityRole(.staticText)
        demoPage.addSubview(hint)
        practice.onMessage = { [weak hint] message in hint?.stringValue = message }
        let note = NSTextField(labelWithString: "Try it here. Your writing and settings stay unchanged.")
        note.frame = NSRect(x: 200, y: 14, width: 480, height: 22)
        note.autoresizingMask = [.width]
        note.textColor = .secondaryLabelColor
        demoPage.addSubview(note)
    }

    @objc private func openDemos() {
        demoPage.isHidden = false
        chooseDemo(demoChoices[0])
    }

    @objc private func chooseDemo(_ sender: NSButton) {
        for button in demoChoices {
            button.recommended = sender === button
            button.setAccessibilityValue(button.recommended ? "On" : "Off")
            button.needsDisplay = true
        }
        practice.show(InkGestureExample.allCases[sender.tag])
    }

    @objc private func replayDemo() {
        if let item = practice.example { practice.show(item, replay: true) }
    }

    @objc private func closeDemos() {
        practice.stop()
        demoPage.isHidden = true
    }

    // An IMK client can disappear before its deactivation arrives. A new
    // session always retires the previous writing sheet, even if the old
    // input controller has already been released by the system.
    private static weak var currentInputPanel: InkPanel?
    private var onSuperseded: (() -> Void)?

    func claimInput(onSuperseded: @escaping () -> Void) {
        let previous = Self.currentInputPanel
        Self.currentInputPanel = self
        self.onSuperseded = onSuperseded
        if let previous, previous !== self {
            let retire = previous.onSuperseded
            previous.orderOut(nil)
            retire?()
        }
    }

    override func orderOut(_ sender: Any?) {
        if Self.currentInputPanel === self { Self.currentInputPanel = nil }
        onSuperseded = nil
        closeDemos()
        super.orderOut(sender)
    }

    func update(strokes: [[[String: Double]]]) {
        canvas.drawn = strokes
        redoButton?.isEnabled = canRedo?() ?? false
    }
    func suppressNextAutomaticAdvance() { suppressAdvanceOnce = true }
    func showGestureSelection(_ rect: CGRect, indices: [Int]) { canvas.selectionRect = rect; canvas.selectedStrokeIndices = Set(indices) }
    func transformSelectionOutline(by transform: CGAffineTransform) { canvas.selectionRect = canvas.selectionRect?.applying(transform) }
    func showStatus(_ message: String) { status.stringValue = message }
    func showCandidates(_ candidates: [String], mathmls: [String: String] = [:], formulaMode: Bool = false) {
        displayedCandidates = candidates; displayedMathML = mathmls; displayedFormulaMode = formulaMode; candidatesStale = false
        let rendered = preferences.renderMath && mathCandidates.show(candidates, mathmls: mathmls, formulaMode: formulaMode, stale: false, size: preferences.suggestionSize)
        mathCandidates.isHidden = !rendered; suggestionScroll.isHidden = rendered
        for view in suggestions.arrangedSubviews { suggestions.removeArrangedSubview(view); view.removeFromSuperview() }
        var width: CGFloat = 0
        for (index, text) in candidates.enumerated() {
            let button = CandidateButton(title: text, target: self, action: #selector(candidatePressed(_:)))
            button.onLongPress = { [weak self, weak button] in
                guard let self, let button, !self.candidatesStale,
                      self.suggestions.arrangedSubviews.contains(where: { $0 === button }) else { return }
                self.onEditCandidate?(text)
            }
            button.titleSize = [13, 18, 24][preferences.suggestionSize]
            button.font = .systemFont(ofSize: button.titleSize)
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
        suggestions.setFrameSize(NSSize(width: max(suggestionScroll.contentSize.width, width), height: suggestionScroll.contentSize.height))
        suggestionScroll.contentView.scroll(to: .zero); suggestionScroll.reflectScrolledClipView(suggestionScroll.contentView)
    }
    @discardableResult
    func markCandidatesStale() -> Bool {
        candidatesStale = true
        if !mathCandidates.isHidden {
            _ = mathCandidates.show(displayedCandidates, mathmls: displayedMathML, formulaMode: displayedFormulaMode, stale: true, size: preferences.suggestionSize)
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
    var visiblePaperOrigin: CGFloat { scrollSheet.contentView.bounds.origin.x }
    func setFileTabs(_ tabs: [InkSession.FileTab], selected: UUID?) {
        fileTabIDs = tabs.map(\.id)
        for view in fileTabStack.arrangedSubviews { fileTabStack.removeArrangedSubview(view); view.removeFromSuperview() }
        let entries: [(String, UUID?)] = [("Writing", nil)] + tabs.map { ($0.title, Optional($0.id)) }
        for (index, entry) in entries.enumerated() {
            let button = NonActivatingButton(title: entry.0, target: self, action: #selector(fileTabPressed(_:)))
            button.tag = index - 1; button.recommended = entry.1 == selected; button.toolTip = entry.0
            button.setAccessibilityLabel(entry.0); button.setAccessibilityValue(button.recommended ? "Selected" : "Not selected")
            button.widthAnchor.constraint(equalToConstant: 124).isActive = true
            button.heightAnchor.constraint(equalToConstant: 30).isActive = true
            fileTabStack.addArrangedSubview(button)
        }
        let visible = !tabs.isEmpty
        fileTabScroll.isHidden = !visible
        let inset: CGFloat = visible ? 140 : 0
        let bounds = contentView?.bounds ?? .zero
        scrollSheet.setFrameOrigin(NSPoint(x: 12 + inset, y: scrollSheet.frame.origin.y))
        scrollSheet.setFrameSize(NSSize(width: max(1, bounds.width - 24 - inset), height: scrollSheet.frame.height))
        fileTabScroll.setFrameSize(NSSize(width: 132, height: scrollSheet.frame.height))
        fileTabStack.setFrameSize(NSSize(width: 124, height: max(fileTabScroll.contentSize.height, CGFloat(entries.count * 34))))
    }
    @objc private func fileTabPressed(_ sender: NSButton) {
        guard sender.tag == -1 || fileTabIDs.indices.contains(sender.tag) else { return }
        onSelectFile?(sender.tag == -1 ? nil : fileTabIDs[sender.tag])
    }
    func revealPastedInk(upTo x: CGFloat) {
        let desired = max(0, x - scrollSheet.contentSize.width * 0.8)
        scrollTo(desired)
    }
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
    @objc private func redoPressed() { cancelAutomaticAdvance(); onRedo?() }
    @objc private func undoPressed() { cancelAutomaticAdvance(); onUndo?() }
    @objc private func penPressed() { cancelAutomaticAdvance(); clearSelection(); setEraser(false) }
    @objc private func selectPressed() {
        cancelAutomaticAdvance(); setEraser(false); canvas.selectionEnabled = true
        selectButton?.recommended = true; selectButton?.needsDisplay = true
        penButton?.recommended = false; penButton?.needsDisplay = true
        showStatus("Drag around ink to correct")
    }
    func clearSelection() {
        canvas.clearSelectionState()
        selectButton?.recommended = false; selectButton?.needsDisplay = true
        penButton?.recommended = !canvas.eraserEnabled; penButton?.needsDisplay = true
        penButton?.setAccessibilityValue(canvas.eraserEnabled ? "Off" : "On")
        onSelectionCancelled?()
    }
    @objc private func eraserPressed(_ sender: EraserButton) {
        guard !sender.longPressTriggered else { return }
        let removedSelection = onEraseSelection?() ?? false
        clearSelection()
        cancelAutomaticAdvance()
        setEraser(removedSelection ? !preferences.eraserOneShot : !canvas.eraserEnabled)
    }
    private func showEraserMenu() {
        guard let eraserButton else { return }
        let menu = NSMenu()
        for (title, oneShot) in [("One gesture", true), ("Stay active", false)] {
            let item = NSMenuItem(title: title, action: #selector(eraserModePressed(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = oneShot
            item.state = preferences.eraserOneShot == oneShot ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: eraserButton.bounds.height), in: eraserButton)
    }
    @objc private func eraserModePressed(_ sender: NSMenuItem) {
        guard let oneShot = sender.representedObject as? Bool else { return }
        clearSelection()
        preferences.eraserOneShot = oneShot
        eraserOneShotCheck.state = oneShot ? .on : .off
        setEraser(true)
    }
    private func setEraser(_ enabled: Bool) {
        canvas.eraserEnabled = enabled; eraserButton?.recommended = enabled
        penButton?.recommended = !enabled
        penButton?.setAccessibilityValue(enabled ? "Off" : "On")
        penButton?.needsDisplay = true
        eraserButton?.setAccessibilityValue(enabled ? "On" : "Off")
        eraserButton?.needsDisplay = true
    }
    @objc private func eraserOneShotPressed() { preferences.eraserOneShot = eraserOneShotCheck.state == .on }
    func makeGestureMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        let spacing = preferences.spacingGestures
        for (title, key, enabled) in [("Scratch out ink", "scratch", preferences.scratchOutGesture),
                                      ("Circle ink to select", "lasso", preferences.lassoGesture),
                                      (InkGestureExample.insert.rawValue, "insert", spacing.contains(.insert)),
                                      (InkGestureExample.bridge.rawValue, "bridge", spacing.contains(.bridge)),
                                      (InkGestureExample.space.rawValue, "space", spacing.contains(.space))] {
            let item = NSMenuItem(title: title, action: #selector(gestureSettingPressed(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = key
            item.state = enabled ? .on : .off
            if let example = previewExample(item) {
                item.image = InkGestureDemo(example)?.menuIcon
                item.toolTip = example == .space ? "Draw down to add space. Leave off for absolute values and norms." : example.hint
            }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Practice spacing", action: nil, keyEquivalent: "").isEnabled = false
        for example in [InkGestureExample.insert, .bridge, .space] {
            let item = menu.addItem(withTitle: example.rawValue + "…", action: #selector(practiceGesture(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = example
            item.image = InkGestureDemo(example)?.menuIcon
            item.toolTip = example.hint
        }
        let preview = GesturePracticeView(frame: NSRect(x: 0, y: 0, width: 260, height: 100))
        preview.previewOnly = true
        preview.show(.insert, animate: false)
        let footer = NSMenuItem()
        footer.isEnabled = false
        footer.view = preview
        menu.addItem(footer)
        return menu
    }

    private func previewExample(_ item: NSMenuItem) -> InkGestureExample? {
        switch item.representedObject as? String {
        case "scratch": return .short
        case "lasso": return .loop
        case "insert": return .insert
        case "bridge": return .bridge
        case "space": return .space
        default: return item.representedObject as? InkGestureExample
        }
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        guard let preview = menu.items.last?.view as? GesturePracticeView,
              let item, let example = previewExample(item) else { return }
        preview.show(example)
    }

    func menuDidClose(_ menu: NSMenu) {
        (menu.items.last?.view as? GesturePracticeView)?.stop()
    }

    @objc private func practiceGesture(_ sender: NSMenuItem) {
        guard let example = sender.representedObject as? InkGestureExample,
              let index = InkGestureExample.allCases.firstIndex(of: example) else { return }
        demoPage.isHidden = false
        chooseDemo(demoChoices[index])
    }

    @objc private func gesturesPressed(_ sender: NSButton) {
        makeGestureMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
    }
    @objc private func gestureSettingPressed(_ sender: NSMenuItem) {
        switch sender.representedObject as? String {
        case "scratch": preferences.scratchOutGesture.toggle()
        case "lasso": preferences.lassoGesture.toggle()
        case let key?:
            if let gesture = InkEditingGestures.Spacing(rawValue: key) { preferences.toggleSpacingGesture(gesture) }
        case nil: break
        }
    }
    @objc private func pastePressed(_ sender: EraserButton) {
        guard !sender.longPressTriggered else { return }
        cancelAutomaticAdvance(); onPaste?()
    }
    @objc private func copyPressed(_ sender: NSButton) {
        makeCopyMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height), in: sender)
    }
    func makeCopyMenu() -> NSMenu {
        let menu = NSMenu()
        let ink = NSMenuItem(title: "Copy ink as InkML", action: #selector(copyInkPressed(_:)), keyEquivalent: "")
        ink.target = self; ink.isEnabled = canCopyInk?() ?? false; menu.addItem(ink)
        let candidate = NSMenuItem(title: "Copy suggestion", action: nil, keyEquivalent: "")
        let submenu = NSMenu(); submenu.autoenablesItems = false
        for (index, text) in displayedCandidates.enumerated() {
            let item = NSMenuItem(title: "\(index + 1). \(text)", action: #selector(copyCandidatePressed(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = text; item.isEnabled = !candidatesStale && (canCopyCandidate?() ?? false)
            submenu.addItem(item)
        }
        candidate.submenu = submenu; candidate.isEnabled = !submenu.items.isEmpty && !candidatesStale && (canCopyCandidate?() ?? false)
        menu.addItem(candidate)
        menu.autoenablesItems = false
        return menu
    }
    @objc private func copyInkPressed(_ sender: NSMenuItem) { onCopyInk?() }
    @objc private func copyCandidatePressed(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        onCopyCandidate?(text)
    }
    @objc private func clearPressed() { cancelAutomaticAdvance(); onClear?() }
    @objc private func recognizePressed() { cancelAutomaticAdvance(); onRecognize?() }
    @objc private func spacePressed() { cancelAutomaticAdvance(); onSeparator?(" ") }
    @objc private func lineBreakPressed() { cancelAutomaticAdvance(); onSeparator?("\n") }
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
    private func applySuggestionSize() {
        guard let content = contentView else { return }
        let level = preferences.suggestionSize
        let extra: CGFloat = [0, 16, 38][level]
        let height = content.bounds.height
        suggestionScroll.frame = NSRect(x: 12, y: height - 86 - extra, width: content.bounds.width - 24, height: 32 + extra)
        mathCandidates.frame = NSRect(x: 12, y: height - 90 - extra, width: content.bounds.width - 24, height: 40 + extra)
        scrollSheet.setFrameSize(NSSize(width: scrollSheet.frame.width, height: height - 150 - extra))
        fileTabScroll.setFrameSize(NSSize(width: fileTabScroll.frame.width, height: scrollSheet.frame.height))
        synchronizeSheetHeight()
    }
    @objc private func suggestionSizePressed() {
        let level = suggestionSizeMenu.indexOfSelectedItem
        guard (0...2).contains(level) else { return }
        preferences.suggestionSize = level
        applySuggestionSize()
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

import AppKit

/// The timed InkML examples from InkCommons/inkcommons.github.io a10050cc,
/// inputs/gestures/examples.mjs. No files, clipboard or active session needed.
enum InkGestureExample: String, CaseIterable {
    case insert = "Make room"
    case space = "Add space"
    case bridge = "Close gap"
    case short = "Short scratch"
    case slanted = "Slanted scratch"
    case vertical = "Vertical scratch"
    case loop = "Circle to select"

    var hint: String {
        switch self {
        case .insert: return "Draw ∧ in the gap in one stroke. Either direction works."
        case .space: return "Draw straight down between the x and the plus."
        case .bridge: return "Draw a wide flat-topped arch across the gap."
        case .short: return "Cross the x three times in a narrow band without lifting."
        case .slanted: return "Sweep diagonally across the x at least five times."
        case .vertical: return "Sweep up and down across the x without lifting."
        case .loop: return "Enclose both strokes of the x in a single closed loop."
        }
    }

    var inkml: String {
        let command: String
        switch self {
        case .insert: command = "77 57 1600, 92 32 2340, 108 57 3050"
        case .space: command = "91 21 1600, 91 45 2340, 91 68 3050"
        case .bridge: command = "73 58 1600, 80 38 2050, 103 38 2600, 112 58 3050"
        case .short: command = "12 45 1600, 86 47 2083, 16 51 2567, 84 53 3050"
        case .slanted: command = "10 43 1600, 65 16 1807, 16 57 2014, 76 25 2221, 22 68 2429, 81 40 2636, 31 79 2843, 76 56 3050"
        case .vertical: command = "32 10 1600, 34 80 1890, 43 16 2180, 47 71 2470, 53 8 2760, 58 81 3050"
        case .loop: command = "90 45 1600, 89 52 1645, 87 60 1691, 83 66 1736, 78 72 1781, 72 77 1827, 65 80 1872, 57 82 1917, 49 83 1962, 41 82 2008, 33 80 2053, 26 77 2098, 20 72 2144, 15 66 2189, 11 60 2234, 9 52 2280, 8 45 2325, 9 38 2370, 11 30 2416, 15 24 2461, 20 18 2506, 26 13 2552, 33 10 2597, 41 8 2642, 49 7 2688, 57 8 2733, 65 10 2778, 72 13 2823, 78 18 2869, 83 24 2914, 87 30 2959, 89 38 3005, 90 45 3050"
        }
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <ink xmlns="http://www.w3.org/2003/InkML">
          <traceFormat><channel name="X" type="decimal"/><channel name="Y" type="decimal"/><channel name="T" type="decimal" units="ms"/></traceFormat>
          <annotation type="source">InkCommons synthetic gesture example</annotation>
          <trace xml:id="left">27 28 0, 32 25 40, 37 26 70, 43 34 120, 55 58 210, 61 64 250, 69 60 290</trace>
          <trace xml:id="right">67 26 380, 61 25 410, 56 33 450, 41 55 540, 34 64 600, 26 62 640</trace>
          <trace xml:id="bar">116 46 700, 148 46 790</trace>
          <trace xml:id="stem">132 30 850, 132 62 940</trace>
          <trace xml:id="one">178 36 1000, 192 22 1070, 192 65 1190</trace>
          <trace xml:id="gesture">\(command)</trace>
        </ink>
        """
    }
}

/// Classify against a fresh synthetic page on every attempt.
struct InkGestureDemo {
    typealias Stroke = [[String: Double]]
    let example: InkGestureExample
    let ink: [Stroke]
    let command: Stroke

    init?(_ example: InkGestureExample) {
        guard var strokes = try? InkMLImport.parse(example.inkml),
              let path = strokes.popLast(), strokes.count == 5 else { return nil }
        self.example = example
        ink = strokes
        command = path
    }

    /// Draw the same command that the practice view replays. The only
    /// directional spacing gesture gets an arrowhead at its final sample.
    var menuIcon: NSImage {
        let points = command.map { CGPoint(x: $0["x"]!, y: $0["y"]!) }
        let bounds = points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
        let factor = 16 / max(1, bounds.width, bounds.height)
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: true) { [example] rect in
            let line = NSBezierPath()
            line.lineWidth = 1.8
            line.lineJoinStyle = .round
            line.lineCapStyle = .round
            for (i, p) in points.enumerated() {
                let next = CGPoint(x: rect.midX + (p.x - bounds.midX) * factor,
                                   y: rect.midY + (p.y - bounds.midY) * factor)
                if i == 0 { line.move(to: next) } else { line.line(to: next) }
            }
            if example == .space {
                let tip = line.currentPoint
                line.line(to: CGPoint(x: tip.x - 4, y: tip.y - 5))
                line.move(to: tip)
                line.line(to: CGPoint(x: tip.x + 4, y: tip.y - 5))
            }
            NSColor.black.setStroke()
            line.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }

    func outcome(_ path: Stroke) -> [Stroke]? {
        var page = InkSession()
        page.activate()
        for stroke in ink { page.append(stroke) }
        let action = page.applyGesture(path, spacingArea: CGSize(width: 260, height: 100),
                                       spacing: Set(InkEditingGestures.Spacing.allCases), scratch: true, lasso: true)
        switch (example, action) {
        case (.insert, .shift(let indices, let dx)) where indices == [2, 3, 4] && dx >= 40,
             (.space, .shift(let indices, let dx)) where indices == [2, 3, 4] && dx == 24,
             (.bridge, .shift(let indices, let dx)) where indices == [2, 3, 4] && dx < 0:
            return page.strokes
        case (.loop, .select(let indices)) where indices == [0, 1]:
            return page.strokes
        case (.short, .erase), (.slanted, .erase), (.vertical, .erase):
            return page.strokes == Array(ink.dropFirst(2)) ? page.strokes : nil
        default: return nil
        }
    }

    func matches(_ path: Stroke) -> Bool { outcome(path) != nil }
}

final class GesturePracticeView: NSView {
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override var needsPanelToBecomeKey: Bool { false }
    var onMessage: ((String) -> Void)?
    private var demo: InkGestureDemo?
    var example: InkGestureExample? { demo?.example }
    var previewOnly = false
    override func hitTest(_ point: NSPoint) -> NSView? { previewOnly ? nil : super.hitTest(point) }
    var isPlaying: Bool { timer?.isValid == true }
    private var timer: Timer?
    private var path: InkGestureDemo.Stroke = []
    private var result: [InkGestureDemo.Stroke]?
    private var drawing = false
    private var scale: CGFloat { min(bounds.width / 260, bounds.height / 100) }
    private var offset: CGPoint { CGPoint(x: bounds.midX - 123 * scale, y: bounds.midY - 45 * scale) }

    func stop() {
        timer?.invalidate()
        timer = nil
        drawing = false
        path = []
        result = nil
        needsDisplay = true
    }

    func show(_ item: InkGestureExample, replay: Bool = false, animate: Bool = true) {
        stop()
        demo = InkGestureDemo(item)
        guard let demo, let start = demo.command.first?["t"], let end = demo.command.last?["t"] else {
            onMessage?("Example unavailable.")
            return
        }
        onMessage?(item.hint)
        if !animate || (!replay && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) {
            path = demo.command
            return
        }
        let began = ProcessInfo.processInfo.systemUptime
        let playback = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
            guard let self, self.timer === timer, !self.isHiddenOrHasHiddenAncestor else {
                timer.invalidate()
                return
            }
            let t = start + (ProcessInfo.processInfo.systemUptime - began) * 1000
            self.path = Array(demo.command.prefix { ($0["t"] ?? 0) <= t })
            if let a = self.path.last, self.path.count < demo.command.count {
                let b = demo.command[self.path.count]
                let ratio = (t - a["t"]!) / max(1, b["t"]! - a["t"]!)
                self.path.append(["x": a["x"]! + ratio * (b["x"]! - a["x"]!),
                                  "y": a["y"]! + ratio * (b["y"]! - a["y"]!)])
            }
            if t >= end + 300 {
                self.result = demo.outcome(demo.command)
                self.path = []
                timer.invalidate()
                self.timer = nil
            }
            self.needsDisplay = true
        }
        timer = playback
        // Menus run a nested event-tracking loop.
        RunLoop.main.add(playback, forMode: previewOnly ? .common : .default)
    }

    private func append(_ event: NSEvent) {
        guard drawing, scale > 0, path.count < 4096 else { return }
        let p = convert(event.locationInWindow, from: nil)
        path.append(["x": Double((p.x - offset.x) / scale), "y": Double((p.y - offset.y) / scale)])
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        stop()
        drawing = true
        onMessage?(demo?.example.hint ?? "")
        append(event)
    }
    override func mouseDragged(with event: NSEvent) { append(event) }
    override func mouseUp(with event: NSEvent) {
        guard drawing, let demo else { return }
        append(event)
        drawing = false
        result = demo.outcome(path)
        path = []
        onMessage?(result == nil ? "Try again or press Replay. " + demo.example.hint : "Gesture recognized. Draw here to try again.")
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedWhite: 0.095, alpha: 1).setFill()
        bounds.fill()
        guard let demo else { return }
        func location(_ p: [String: Double]) -> CGPoint {
            CGPoint(x: offset.x + CGFloat(p["x"] ?? 0) * scale, y: offset.y + CGFloat(p["y"] ?? 0) * scale)
        }
        func paint(_ stroke: InkGestureDemo.Stroke, _ color: NSColor) {
            guard let first = stroke.first else { return }
            let line = NSBezierPath()
            line.lineWidth = max(2, 1.7 * scale)
            line.lineCapStyle = .round
            line.lineJoinStyle = .round
            line.move(to: location(first))
            for p in stroke.dropFirst() { line.line(to: location(p)) }
            color.setStroke()
            line.stroke()
        }
        for stroke in result ?? demo.ink { paint(stroke, .white) }
        if result != nil && demo.example == .loop {
            NSColor.systemOrange.setStroke()
            NSBezierPath(roundedRect: NSRect(x: offset.x + 19 * scale, y: offset.y + 16 * scale,
                                             width: 58 * scale, height: 56 * scale), xRadius: 6, yRadius: 6).stroke()
        }
        paint(path, .systemOrange)
        if let tip = path.last {
            let p = location(tip)
            NSColor.systemOrange.setFill()
            NSBezierPath(ovalIn: NSRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10)).fill()
        }
    }
}

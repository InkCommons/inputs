import AppKit
import WebKit

/// Renders sanitized MathML locally while the original string remains the insertion value.
final class MathCandidateRow: WKWebView, WKNavigationDelegate {
    var onChoose: ((Int) -> Void)?
    var onEdit: ((Int) -> Void)?
    var stale = false
    private(set) var serial = 0
    private var pressPoint: NSPoint?
    private var lastDragPoint: NSPoint?
    private var pressSerial = 0
    private var dragging = false
    private var pressTimer: Timer?
    private var held = false
    override var acceptsFirstResponder: Bool { false }
    override var needsPanelToBecomeKey: Bool { false }

    init(frame: NSRect) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        super.init(frame: frame, configuration: configuration)
        navigationDelegate = self
        setAccessibilityLabel("Recognition suggestions")
    }
    required init?(coder: NSCoder) { fatalError("Not supported") }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func content(_ candidate: String, mathmls: [String: String], formulaMode: Bool) -> String? {
        if formulaMode, let math = mathmls[candidate] { return math }
        let parts = candidate.components(separatedBy: "$")
        guard parts.count >= 3, parts.count % 2 == 1 else { return nil }
        var result = ""
        for (index, part) in parts.enumerated() {
            if index % 2 == 0 { result += escape(part) }
            else { guard let math = mathmls[part] else { return nil }; result += math }
        }
        return result
    }
    func show(_ values: [String], mathmls: [String: String], formulaMode: Bool, stale: Bool) -> Bool {
        let rendered = values.map { Self.content($0, mathmls: mathmls, formulaMode: formulaMode) }
        guard rendered.contains(where: { $0 != nil }) else { return false }
        self.stale = stale
        serial &+= 1
        let rows = values.enumerated().map { index, value in
            let body = rendered[index] ?? Self.escape(value)
            let label = Self.escape(value)
            return "<a href=\"inkcommons-candidate://choose/\(serial)/\(index)\" data-serial=\"\(serial)\" data-index=\"\(index)\" aria-label=\"\(label)\" class=\"\(index == 0 ? "best" : "")\">\(body)</a>"
        }.joined()
        let opacity = stale ? "0.60" : "1"
        let html = """
        <!doctype html><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
        <style>html,body{margin:0;background:#242424;color:#fff;height:100%;font:13px -apple-system}
        body{display:flex;align-items:center;gap:6px;overflow-x:auto;white-space:nowrap;opacity:\(opacity)}
        a{display:inline-flex;align-items:center;gap:3px;flex:none;box-sizing:border-box;height:34px;padding:0 7px;border:1px solid #888;border-radius:6px;color:#fff;background:#303030;text-decoration:none}
        a.best{background:#f0f0f0;color:#000;font-weight:bold} math{font-size:16px}</style>\(rows)
        """
        loadHTMLString(html, baseURL: nil)
        return true
    }
    // Handle holds here even when WebKit has a private content subview.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    private func candidate(at point: NSPoint, serial expected: Int, edit: Bool) {
        let y = isFlipped ? point.y : bounds.height - point.y
        let hit = "document.elementFromPoint(\(Double(point.x)), \(Double(y)))?.closest('a[data-serial=\"\(expected)\"]')?.dataset.index"
        evaluateJavaScript(hit) { [weak self] value, _ in
            guard let self, !self.stale, self.serial == expected, let text = value as? String, let index = Int(text) else { return }
            if edit { self.onEdit?(index) } else { self.onChoose?(index) }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !stale, !isLoading else { return }
        pressTimer?.invalidate()
        let point = convert(event.locationInWindow, from: nil)
        pressPoint = point; lastDragPoint = point; pressSerial = serial; dragging = false; held = false
        let expected = serial
        let timer = Timer(timeInterval: 0.6, repeats: false) { [weak self] _ in
            guard let self, !self.stale, self.serial == expected, self.pressPoint != nil, !self.dragging else { return }
            self.held = true
            self.candidate(at: point, serial: expected, edit: true)
        }
        pressTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let start = pressPoint, let previous = lastDragPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        if hypot(point.x - start.x, point.y - start.y) > 5 { dragging = true; pressTimer?.invalidate() }
        if dragging {
            let dx = point.x - previous.x
            evaluateJavaScript("document.scrollingElement.scrollLeft -= \(Double(dx))", completionHandler: nil)
        }
        lastDragPoint = point
    }
    override func mouseUp(with event: NSEvent) {
        guard let start = pressPoint else { return }
        pressTimer?.invalidate(); pressTimer = nil
        pressPoint = nil; lastDragPoint = nil
        guard !dragging, !held, !stale, pressSerial == serial else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard hypot(point.x - start.x, point.y - start.y) <= 5, bounds.contains(point) else { return }
        candidate(at: point, serial: pressSerial, edit: false)
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        if url.scheme == "inkcommons-candidate", url.host == "choose" {
            let parts = url.pathComponents.filter { $0 != "/" }
            if !stale, parts.count == 2, Int(parts[0]) == serial, let index = Int(parts[1]) { onChoose?(index) }
            decisionHandler(.cancel)
        } else if url.absoluteString == "about:blank" { decisionHandler(.allow) }
        else { decisionHandler(.cancel) }
    }
}

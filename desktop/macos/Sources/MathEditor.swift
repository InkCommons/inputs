import AppKit
import WebKit
import Carbon

private final class MathEditorPanel: NSPanel {
    var physicalKeyboardEnabled = false
    override var canBecomeKey: Bool { physicalKeyboardEnabled }
}
private final class MathEditorView: WKWebView {
    var physicalKeyboardEnabled = false
    override var acceptsFirstResponder: Bool { physicalKeyboardEnabled }
    override var needsPanelToBecomeKey: Bool { physicalKeyboardEnabled }
}

/// Local MathLive editor. A result is handed back to the controller for session validation.
final class MathEditor: NSObject, WKScriptMessageHandler, WKNavigationDelegate, NSWindowDelegate {
    private let resourceURL: URL?
    private let copyLatex: (String) -> Bool
    private var window: MathEditorPanel?
    private var web: WKWebView?
    private var server: AssetServer?
    private var localPort: UInt16?
    private var initial = ""
    private var returnMode = "suggestions"
    private var completion: ((String?, String?, [[[String: Double]]]?) -> Bool)?
    var isOpen: Bool { window != nil }

    init(resourceURL: URL? = nil, copyLatex: @escaping (String) -> Bool = { text in
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        return clipboard.setString(text, forType: .string)
    }) {
        self.resourceURL = resourceURL
        self.copyLatex = copyLatex
        super.init()
    }

    func open(latex: String, mode: String = "suggestions", completion: @escaping (String?, String?, [[[String: Double]]]?) -> Bool) {
        guard window == nil, let folder = resourceURL ?? Bundle.main.resourceURL?.appendingPathComponent("math-editor", isDirectory: true) else { _ = completion(nil, nil, nil); return }
        let file = folder.appendingPathComponent("editor.html")
        guard FileManager.default.fileExists(atPath: file.path) else { _ = completion(nil, nil, nil); return }
        guard let server = try? AssetServer(resourceURL: folder, mathEditor: true) else { _ = completion(nil, nil, nil); return }
        initial = latex; returnMode = mode == "ink" ? "ink" : "suggestions"; self.completion = completion
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(self, name: "editor")
        let view = MathEditorView(frame: NSRect(x: 0, y: 0, width: 750, height: 600), configuration: configuration)
        view.navigationDelegate = self
        let panel = MathEditorPanel(contentRect: view.frame, styleMask: [.titled, .closable, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Edit formula"; panel.contentMinSize = NSSize(width: 600, height: 450)
        panel.isFloatingPanel = true; panel.becomesKeyOnlyIfNeeded = true; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.delegate = self; panel.contentView = view
        window = panel; web = view
        self.server = server
        server.onReady = { [weak self] port in
            guard let self, self.window != nil else { return }
            self.localPort = port
            self.web?.load(URLRequest(url: URL(string: "http://127.0.0.1:\(port)/editor.html")!))
        }
        server.onError = { [weak self] _ in self?.finish(nil) }
        server.start()
        panel.center(); panel.orderFrontRegardless()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "editor", message.frameInfo.isMainFrame,
              message.frameInfo.securityOrigin.host == "127.0.0.1", message.frameInfo.securityOrigin.port == Int(localPort ?? 0),
              let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        switch action {
        case "ready":
            guard let data = try? JSONSerialization.data(withJSONObject: [initial, returnMode]),
                  let value = String(data: data, encoding: .utf8) else { finish(nil); return }
            web?.evaluateJavaScript("window.setFormula(...\(value))", completionHandler: nil)
        case "cancel": finish(nil)
        case "keyboard": enablePhysicalKeyboard()
        case "focus": refreshKeyboardStatus()
        case "copy":
            guard !IsSecureEventInputEnabled(), let latex = body["latex"] as? String,
                  !latex.isEmpty, latex.utf8.count <= 16_384 else { return }
            let copied = copyLatex(latex)
            web?.evaluateJavaScript(copied ? "document.querySelector('#status').textContent='LaTeX copied.'" : "document.querySelector('#status').textContent='Could not copy LaTeX.'", completionHandler: nil)
        case "apply":
            guard !IsSecureEventInputEnabled(), let latex = body["latex"] as? String, !latex.isEmpty, latex.utf8.count <= 16_384 else { return }
            let mathml = (body["mathml"] as? String).flatMap { $0.utf8.count <= 20_000 ? $0 : nil }
            let strokes = body["strokes"] as? [[[String: Double]]]
            guard returnMode != "ink" || strokes != nil else { web?.evaluateJavaScript("window.editorError()", completionHandler: nil); return }
            guard completion?(latex, mathml, strokes) == true else { web?.evaluateJavaScript("window.editorError()", completionHandler: nil); return }
            completion = nil; finish(nil)
        default: break
        }
    }
    private func enablePhysicalKeyboard() {
        guard !IsSecureEventInputEnabled(), let panel = window, let view = web as? MathEditorView else { return }
        panel.physicalKeyboardEnabled = true; view.physicalKeyboardEnabled = true
        panel.makeKeyAndOrderFront(nil)
        guard panel.makeFirstResponder(view) else { disablePhysicalKeyboard(); return }
        focusFormula(attemptsRemaining: 5)
    }
    private func focusFormula(attemptsRemaining: Int) {
        guard let panel = window, panel.physicalKeyboardEnabled,
              let view = web as? MathEditorView, !IsSecureEventInputEnabled() else { disablePhysicalKeyboard(); return }
        view.evaluateJavaScript("window.focusFormulaForKeyboard()") { [weak self] value, _ in
            guard let self, self.window === panel, self.web === view, panel.physicalKeyboardEnabled else { return }
            if (value as? Bool) != true && attemptsRemaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                    self?.focusFormula(attemptsRemaining: attemptsRemaining - 1)
                }
                return
            }
            self.refreshKeyboardStatus()
        }
    }
    private func refreshKeyboardStatus() {
        guard let panel = window, let view = web as? MathEditorView else { return }
        let responder = panel.firstResponder as? NSView
        let nativeReady = panel.physicalKeyboardEnabled && panel.isKeyWindow && !IsSecureEventInputEnabled() &&
            (responder === view || (responder?.isDescendant(of: view) ?? false))
        guard nativeReady else { view.evaluateJavaScript("window.keyboardReady(false)", completionHandler: nil); return }
        view.evaluateJavaScript("document.activeElement === document.querySelector('#formula') || document.activeElement === document.querySelector('#latex-source')") { [weak self] value, _ in
            guard let self, let panel = self.window, let view = self.web as? MathEditorView else { return }
            let responder = panel.firstResponder as? NSView
            let ready = (value as? Bool) == true && panel.physicalKeyboardEnabled && panel.isKeyWindow && !IsSecureEventInputEnabled() &&
                (responder === view || (responder?.isDescendant(of: view) ?? false))
            view.evaluateJavaScript("window.keyboardReady(\(ready ? "true" : "false"))", completionHandler: nil)
        }
    }
    private func disablePhysicalKeyboard() {
        window?.physicalKeyboardEnabled = false
        (web as? MathEditorView)?.physicalKeyboardEnabled = false
        web?.evaluateJavaScript("window.keyboardReady(false)", completionHandler: nil)
    }
    func windowDidBecomeKey(_ notification: Notification) {
        guard let panel = notification.object as? MathEditorPanel, window === panel else { return }
        refreshKeyboardStatus()
    }
    func windowDidResignKey(_ notification: Notification) {
        guard let panel = notification.object as? MathEditorPanel, window === panel else { return }
        // A non-activating panel can briefly resign while becoming key. Clear
        // the indicator immediately, but decide whether to disable the mode
        // after AppKit has completed that transition.
        web?.evaluateJavaScript("window.keyboardReady(false)", completionHandler: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self, weak panel] in
            guard let self, let panel, self.window === panel else { return }
            guard !panel.isKeyWindow else { self.refreshKeyboardStatus(); return }
            self.disablePhysicalKeyboard()
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        if url?.scheme == "http", url?.host == "127.0.0.1", url?.port == localPort.map(Int.init), url?.path == "/editor.html" { decisionHandler(.allow) }
        else { decisionHandler(.cancel) }
    }
    func windowWillClose(_ notification: Notification) { finish(nil) }
    private func finish(_ value: String?) {
        guard let panel = window else { return }
        window = nil
        server?.stop(); server = nil; localPort = nil
        web?.configuration.userContentController.removeScriptMessageHandler(forName: "editor")
        web?.navigationDelegate = nil; web = nil
        panel.delegate = nil; panel.orderOut(nil); panel.close()
        let done = completion; completion = nil; initial = ""; _ = done?(value, nil, nil)
    }
}

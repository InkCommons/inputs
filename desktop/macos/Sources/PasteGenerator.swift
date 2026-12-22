import AppKit
import WebKit

/// Local, nonpersistent handwriting generation for explicitly pasted text.
final class PasteGenerator: NSObject, WKNavigationDelegate {
    private struct Request {
        let text: String
        let kind: String
        let id: UInt64
        let deadline: Date
        let completion: ([[[String: Double]]]?, String?) -> Void
    }
    private let server: AssetServer
    private let web = WKWebView(frame: .zero, configuration: {
        let c = WKWebViewConfiguration(); c.websiteDataStore = .nonPersistent(); return c
    }())
    private var port: UInt16?
    private var timer: Timer?
    private var pending: Request?
    private var sent = false
    private var polling = false
    private var serial: UInt64 = 0

    init(resourceURL: URL) throws {
        server = try AssetServer(resourceURL: resourceURL, mathEditor: true)
        super.init(); web.navigationDelegate = self
        server.onReady = { [weak self] port in
            guard let self else { return }; self.port = port
            self.web.load(URLRequest(url: URL(string: "http://127.0.0.1:\(port)/paste.html")!))
        }
        server.onError = { [weak self] _ in self?.finish(nil, "Handwriting generator is unavailable.") }
        server.start()
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in self?.poll() }
    }
    deinit { timer?.invalidate(); server.stop() }

    func submit(text: String, kind: String, completion: @escaping ([[[String: Double]]]?, String?) -> Void) -> Bool {
        guard pending == nil, !text.isEmpty, ["text", "formula"].contains(kind) else { return false }
        serial &+= 1
        pending = Request(text: text, kind: kind, id: serial, deadline: Date(timeIntervalSinceNow: 20), completion: completion)
        sent = false; poll(); return true
    }
    func cancel() {
        serial &+= 1; pending = nil; sent = false
        web.evaluateJavaScript("window.inkPaste && window.inkPaste.cancel()", completionHandler: nil)
    }
    private func finish(_ strokes: [[[String: Double]]]?, _ error: String?) {
        let done = pending?.completion; pending = nil; sent = false; done?(strokes, error)
    }
    private func poll() {
        guard let request = pending, !polling else { return }
        if Date() > request.deadline { cancel(); request.completion(nil, "Handwriting generation timed out."); return }
        polling = true
        if !sent {
            guard let data = try? JSONSerialization.data(withJSONObject: [request.text, request.kind]),
                  let args = String(data: data, encoding: .utf8) else { polling = false; finish(nil, "Cannot prepare clipboard text."); return }
            web.evaluateJavaScript("window.inkPaste ? window.inkPaste.submit(...\(args), \(request.id)) : false") { [weak self] result, _ in
                guard let self else { return }; self.polling = false
                if self.pending?.id == request.id, (result as? Bool) == true { self.sent = true }
            }
        } else {
            web.evaluateJavaScript("window.inkPaste ? window.inkPaste.poll() : null") { [weak self] result, _ in
                guard let self else { return }; self.polling = false
                guard let current = self.pending, current.id == request.id, let value = result as? [String: Any],
                      (value["id"] as? NSNumber)?.uint64Value == request.id else { return }
                self.finish(value["strokes"] as? [[[String: Double]]], value["error"] as? String)
            }
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url
        if url?.scheme == "http", url?.host == "127.0.0.1", url?.port == port.map(Int.init), url?.path == "/paste.html" { decisionHandler(.allow) }
        else { decisionHandler(.cancel) }
    }
}

import AppKit
import WebKit

/// Hosts the existing on-device WASM recognizer. The page has no native bridge.
final class RecognitionEngine: NSObject, WKNavigationDelegate {
    private let server: AssetServer
    private let web = WKWebView(frame: .zero)
    private var localPort: UInt16?
    private var timer: Timer?
    private(set) var ready = false
    private(set) var busy = false
    var onState: ((Bool, String?) -> Void)?
    var onResult: ((UInt64, [String], [String: String], String?) -> Void)?

    init(resourceURL: URL) throws {
        server = try AssetServer(resourceURL: resourceURL)
        super.init()
        web.navigationDelegate = self
        server.onReady = { [weak self] port in
            self?.localPort = port
            self?.web.load(URLRequest(url: URL(string: "http://127.0.0.1:\(port)/engine.html")!))
        }
        server.onError = { [weak self] message in self?.onState?(false, message) }
        server.start()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.poll() }
    }

    deinit { timer?.invalidate(); server.stop() }

    func submit(strokes: [[[String: Double]]], generation: UInt64, outputType: String) {
        guard ready, !busy,
              let data = try? JSONSerialization.data(withJSONObject: strokes),
              let json = String(data: data, encoding: .utf8),
              let modeData = try? JSONSerialization.data(withJSONObject: [outputType]),
              let modeJSON = String(data: modeData, encoding: .utf8) else { return }
        busy = true
        web.evaluateJavaScript("window.inkEngine && window.inkEngine.submit(\(json), \(generation), \(modeJSON)[0])") { [weak self] result, error in
            if error != nil || (result as? Bool) != true {
                self?.busy = false
                self?.onResult?(generation, [], [:], "Recognition could not start")
            }
        }
    }

    func papers(_ completion: @escaping ([[String: String]]) -> Void) {
        web.evaluateJavaScript("window.inkEngine ? window.inkEngine.papers() : []") { result, _ in
            completion(result as? [[String: String]] ?? [])
        }
    }

    func paperGeometry(id: String, width: Int, height: Int, guideHeight: Int = 30, baseline: Double? = nil, completion: @escaping ([String: Any]?) -> Void) {
        guard let data = try? JSONSerialization.data(withJSONObject: [id]),
              let array = String(data: data, encoding: .utf8) else { completion(nil); return }
        let base = baseline.map { String($0) } ?? "undefined"
        let script = "window.inkEngine ? window.inkEngine.paperGeometry(\(array)[0], \(width), \(height), \(guideHeight), \(base)) : null"
        web.evaluateJavaScript(script) { result, _ in completion(result as? [String: Any]) }
    }

    private func poll() {
        web.evaluateJavaScript("window.inkEngine ? window.inkEngine.poll() : null") { [weak self] result, _ in
            guard let self, let state = result as? [String: Any] else { return }
            let newReady = state["ready"] as? Bool ?? false
            let error = state["error"] as? String
            if newReady != self.ready || error != nil {
                self.ready = newReady
                self.onState?(newReady, error)
            }
            if let result = state["result"] as? [String: Any], let revision = result["revision"] as? NSNumber {
                self.busy = false
                let candidates = (result["candidates"] as? [String] ?? []).filter { !$0.isEmpty }
                let entries = result["mathmls"] as? [[String: String]] ?? []
                var mathmls: [String: String] = [:]
                for entry in entries { if let latex = entry["latex"], let mathml = entry["mathml"] { mathmls[latex] = mathml } }
                self.onResult?(revision.uint64Value, Array(candidates.prefix(16)), mathmls, result["message"] as? String)
            }
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        decisionHandler(url?.scheme == "http" && url?.host == "127.0.0.1" && url?.port == localPort.map(Int.init) && url?.path == "/engine.html" ? .allow : .cancel)
    }
}

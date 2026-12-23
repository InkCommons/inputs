import Foundation
import Network

/// Serves only immutable bundled assets to a loopback WebView origin.
final class AssetServer {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "org.inkcommons.inputs.assets")
    private let assets: [String: (Data, String)]
    var onReady: ((UInt16) -> Void)?
    var onError: ((String) -> Void)?

    init(resourceURL: URL, mathEditor: Bool = false) throws {
        var files: [String: (Data, String)] = [:]
        var sources = [("engine.html", "text/html"), ("engine.js", "text/javascript"),
                             ("worker.js", "text/javascript"), ("mixed-reading.mjs", "text/javascript"), ("mathml-sanitize.mjs", "text/javascript"), ("rulings.mjs", "text/javascript")]
        if mathEditor {
            sources = [("editor.html", "text/html"), ("editor.mjs", "text/javascript"), ("mathml-sanitize.mjs", "text/javascript"), ("synthetic-formula.mjs", "text/javascript"), ("paste.html", "text/html"), ("paste.mjs", "text/javascript"), ("vendor/mathlive.min.mjs", "text/javascript"), ("vendor/cursive-formula.wasm", "application/wasm"), ("vendor/cursive-text.wasm", "application/wasm")]
            let fonts = resourceURL.appendingPathComponent("vendor/fonts", isDirectory: true)
            for name in try FileManager.default.contentsOfDirectory(atPath: fonts.path) where name.hasSuffix(".woff2") {
                sources.append(("vendor/fonts/" + name, "font/woff2"))
            }
        } else if FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("model.js").path) {
            sources += [("model.js", "text/javascript"), ("math.mjs", "text/javascript"),
                        ("recognizer.mjs", "text/javascript"), ("math.wasm", "application/wasm"),
                        ("recognizer.wasm", "application/wasm")]
            if FileManager.default.fileExists(atPath: resourceURL.appendingPathComponent("systems.mjs").path) {
                sources += [("systems.mjs", "text/javascript"), ("system-rows.mjs", "text/javascript"),
                            ("math-279.wasm", "application/wasm")]
            }
        }
        for (name, type) in sources {
            files["/" + name] = (try Data(contentsOf: resourceURL.appendingPathComponent(name)), type)
        }
        assets = files
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                if let port = self?.listener.port?.rawValue { DispatchQueue.main.async { self?.onReady?(port) } }
            case .failed(let error): DispatchQueue.main.async { self?.onError?(error.localizedDescription) }
            default: break
            }
        }
    }

    func start() { listener.start(queue: queue) }
    func stop() { listener.cancel() }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let first = request.components(separatedBy: "\r\n").first?.split(separator: " ") ?? []
            let entry = first.count == 3 && first[0] == "GET" ? self?.assets[String(first[1])] : nil
            let body = entry?.0 ?? Data("Not found".utf8)
            let status = entry == nil ? "404 Not Found" : "200 OK"
            let type = entry?.1 ?? "text/plain"
            let header = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\nContent-Length: \(body.count)\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(header.utf8) + body, completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}

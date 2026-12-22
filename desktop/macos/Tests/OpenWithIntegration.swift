import AppKit

private final class OpenTarget: InkFileOpenTarget {
    private var names: [String] = []
    func openInkMLFiles(_ urls: [URL], completion: @escaping (Bool) -> Void) -> Bool {
        names.append(contentsOf: urls.map(\.lastPathComponent))
        completion(true)
        if Set(names) == Set(["one.inkml", "two.inkml"]) {
            let marker = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("open-result.txt")
            try? Data("received both synthetic files\n".utf8).write(to: marker)
            NSApp.terminate(nil)
        }
        return true
    }
}

@main struct OpenWithIntegration {
    static func main() {
        let app = NSApplication.shared
        let coordinator = InkFileOpenCoordinator(noticesEnabled: false)
        let target = OpenTarget()
        coordinator.attach(target); app.delegate = coordinator
        withExtendedLifetime((coordinator, target)) { app.run() }
    }
}

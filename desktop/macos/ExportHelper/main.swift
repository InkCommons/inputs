import AppKit
import UniformTypeIdentifiers

// A separate accessory app can present a save panel for the background IME.
// Ink is received only through standard input and is written only on approval.
let data = FileHandle.standardInput.readDataToEndOfFile()
guard !data.isEmpty else { exit(1) }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let panel = NSSavePanel()
panel.title = "Export handwriting as InkML"
let timestamp = DateFormatter()
timestamp.locale = Locale(identifier: "en_US_POSIX")
timestamp.timeZone = TimeZone(secondsFromGMT: 0)
timestamp.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
panel.nameFieldStringValue = "handwriting-\(timestamp.string(from: Date())).inkml"
panel.allowedContentTypes = [UTType(filenameExtension: "inkml") ?? .xml]
panel.level = .modalPanel
panel.begin { response in
    if response == .OK, let url = panel.url {
        do { try data.write(to: url, options: .atomic) }
        catch {
            let alert = NSAlert(error: error)
            alert.messageText = "InkML export failed"
            alert.runModal()
        }
    }
    app.terminate(nil)
}
app.activate(ignoringOtherApps: true)
panel.makeKeyAndOrderFront(nil)
if ProcessInfo.processInfo.environment["INKCOMMONS_EXPORT_PANEL_TEST"] == "1" {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
        let visible = panel.isVisible && panel.windowNumber > 0 && NSRunningApplication.current.isActive
        exit(visible ? 0 : 1)
    }
}
app.run()

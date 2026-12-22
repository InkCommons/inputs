import AppKit

protocol InkFileOpenTarget: AnyObject {
    func openInkMLFiles(_ urls: [URL], completion: @escaping (Bool) -> Void) -> Bool
}

/// Routes Finder's Open With request to a writing session, without opening a
/// document or reading its contents until an input target is available.
final class InkFileOpenCoordinator: NSObject, NSApplicationDelegate {
    static let shared = InkFileOpenCoordinator()
    private weak var target: InkFileOpenTarget?
    private var pending: [URL] = []
    private var notice: NSPanel?
    private var inFlight = false
    private let noticesEnabled: Bool
    var pendingCount: Int { pending.count }

    init(noticesEnabled: Bool = true) { self.noticesEnabled = noticesEnabled; super.init() }

    func application(_ application: NSApplication, open urls: [URL]) { _ = enqueue(urls) }
    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        enqueue([URL(fileURLWithPath: filename)])
    }
    func attach(_ target: InkFileOpenTarget) { self.target = target; deliver() }
    func detach(_ target: InkFileOpenTarget) {
        if self.target === target { self.target = nil }
    }
    @discardableResult
    func enqueue(_ urls: [URL]) -> Bool {
        guard !urls.isEmpty, pending.count + urls.count <= 64,
              urls.allSatisfy({ $0.isFileURL && $0.pathExtension.lowercased() == "inkml" }) else {
            showNotice("Choose up to 64 local InkML files."); return false
        }
        pending.append(contentsOf: urls)
        deliver()
        return true
    }
    private func deliver() {
        guard !pending.isEmpty else { hideNotice(); return }
        guard !inFlight else { return }
        guard let target else {
            showNotice("Select a non-sensitive text field to open the InkML files in the writing sheet.")
            return
        }
        let files = pending
        pending.removeFirst(files.count)
        inFlight = true
        guard target.openInkMLFiles(files, completion: { [weak self] completed in
            guard let self else { return }; self.inFlight = false
            if !completed { self.pending.insert(contentsOf: files, at: 0); self.target = nil }
            self.deliver()
        }) else {
            inFlight = false
            pending.insert(contentsOf: files, at: 0)
            showNotice("Select a non-sensitive text field to open the InkML files in the writing sheet.")
            return
        }
        hideNotice()
    }
    @objc private func cancelPressed() { pending.removeAll(); hideNotice() }
    private func showNotice(_ message: String) {
        guard noticesEnabled else { return }
        if notice == nil {
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 110),
                                styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.title = "InkCommons handwriting"; panel.isFloatingPanel = true
            panel.becomesKeyOnlyIfNeeded = true; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
            let text = NSTextField(wrappingLabelWithString: "")
            text.identifier = NSUserInterfaceItemIdentifier("notice")
            text.frame = NSRect(x: 18, y: 42, width: 404, height: 54)
            panel.contentView?.addSubview(text)
            let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelPressed))
            cancel.frame = NSRect(x: 332, y: 9, width: 90, height: 26)
            panel.contentView?.addSubview(cancel); panel.center(); notice = panel
        }
        (notice?.contentView?.subviews.first { $0.identifier?.rawValue == "notice" } as? NSTextField)?.stringValue = message
        notice?.orderFrontRegardless()
    }
    private func hideNotice() { notice?.orderOut(nil) }
}

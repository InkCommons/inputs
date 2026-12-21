import AppKit

@main struct InkPanelTests {
    static func main() {
        _ = NSApplication.shared
        let suite = "org.inkcommons.inputs.panel-test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = InputPreferences(defaults: defaults)
        let panel = InkPanel(preferences: preferences)
        precondition(panel.becomesKeyOnlyIfNeeded)
        panel.showCandidates(["bonjour", "bonsoir"])
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
        guard let content = panel.contentView else { fatalError("No panel content") }
        func button(_ title: String) -> NSButton {
            guard let item = descendants(content).compactMap({ $0 as? NSButton }).first(where: { $0.title == title }) else {
                fatalError("Button not found: \(title)")
            }
            return item
        }
        let candidate = button("bonjour")
        precondition(!candidate.acceptsFirstResponder && !candidate.needsPanelToBecomeKey)
        var selected: String?
        panel.onSelect = { selected = $0 }
        candidate.performClick(nil)
        precondition(selected == "bonjour")
        var spaces = 0
        panel.onSpace = { spaces += 1 }
        let space = button("Space")
        precondition(space.frame.midY < scrollYBoundary(in: content))
        precondition(abs(space.frame.midX - content.bounds.midX) < 0.5 && space.frame.width >= 160)
        space.performClick(nil)
        precondition(spaces == 1)
        guard let scroll = descendants(content).compactMap({ $0 as? NSScrollView }).first else { fatalError("No writing sheet") }
        let initialX = scroll.contentView.bounds.origin.x
        button("Continue →").performClick(nil)
        precondition(scroll.contentView.bounds.origin.x > initialX)
        button("← Back").performClick(nil)
        precondition(scroll.contentView.bounds.origin.x == initialX)
        button("⚙").performClick(nil)
        let spaceSetting = button("Add a space after a single word")
        precondition(spaceSetting.state == .on)
        spaceSetting.performClick(nil)
        precondition(!preferences.space)
        panel.setPapers([["id":"test-paper", "name":"Test paper", "region":"Test", "level":"All"]])
        guard let paperMenu = descendants(content).compactMap({ $0 as? NSPopUpButton }).first(where: { $0.itemTitles.contains("Grid") }) else {
            fatalError("No paper menu")
        }
        precondition(paperMenu.itemTitles.contains(where: { $0.contains("Test paper") }))
        var paperChanges = 0
        panel.onPaperChanged = { paperChanges += 1 }
        paperMenu.selectItem(withTitle: "Grid")
        precondition(paperMenu.sendAction(paperMenu.action, to: paperMenu.target))
        precondition(preferences.paper == "grid" && paperChanges == 1)
        print("InkPanel controls and settings tests passed")
    }

    static func scrollYBoundary(in content: NSView) -> CGFloat {
        guard let scroll = content.subviews.compactMap({ $0 as? NSScrollView }).first else { fatalError("No writing sheet") }
        return scroll.frame.minY
    }
}

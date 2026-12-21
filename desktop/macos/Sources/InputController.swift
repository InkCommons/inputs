import AppKit
import InputMethodKit

@objc(InkInputController)
final class InkInputController: IMKInputController {
    private var session = InkSession()
    private let preferences = InputPreferences()
    private var panel: InkPanel?
    private var engine: RecognitionEngine?
    private var candidates: [String] = []
    private var candidateGeneration: UInt64?
    private var pending: DispatchWorkItem?
    private var isDrawing = false
    private var paperRevision = 0
    private var papersLoaded = false

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        NSLog("InkCommons: input session activated")
        session.activate()
        let panel = self.panel ?? InkPanel(preferences: preferences)
        self.panel = panel
        panel.onStrokeBegin = { [weak self] in
            self?.isDrawing = true; self?.pending?.cancel(); self?.session.beginStroke(); self?.invalidateCandidates()
        }
        panel.onStroke = { [weak self] stroke in
            guard let self else { return }
            self.isDrawing = false
            self.session.append(stroke)
            self.invalidateCandidates()
            self.panel?.update(strokes: self.session.strokes)
            self.scheduleRecognition()
        }
        panel.onUndo = { [weak self] in
            guard let self else { return }
            self.session.undo(); self.invalidateCandidates(); self.panel?.update(strokes: self.session.strokes)
            self.scheduleRecognition()
        }
        panel.onClear = { [weak self] in self?.clearInk() }
        panel.onRecognize = { [weak self] in self?.recognize() }
        panel.onSelect = { [weak self] text in self?.insert(text) }
        panel.onSpace = { [weak self] in self?.insertSpace() }
        panel.onBackspace = { [weak self] in self?.deletePrevious() }
        panel.onPreferencesChanged = { [weak self] in self?.scheduleRecognition() }
        panel.onPaperChanged = { [weak self] in self?.refreshPaper() }
        if engine == nil {
            do {
                let resources = Bundle.main.resourceURL!.appendingPathComponent("recognizer", isDirectory: true)
                let reader = try RecognitionEngine(resourceURL: resources)
                reader.onState = { [weak self] ready, error in
                    self?.panel?.showStatus(error ?? (ready ? "" : "Loading recognition…"))
                    if ready {
                        self?.loadPapers()
                        self?.refreshPaper()
                        self?.scheduleRecognition()
                    }
                }
                reader.onResult = { [weak self] generation, candidates, error in
                    guard let self, self.session.active, generation == self.session.generation else { return }
                    self.candidates = candidates; self.candidateGeneration = generation
                    self.panel?.showCandidates(candidates)
                    self.panel?.showStatus(error ?? (candidates.isEmpty ? "No reading found" : ""))
                }
                engine = reader
            } catch { panel.showStatus("Unable to start recognition: \(error.localizedDescription)") }
        }
        panel.update(strokes: session.strokes)
        panel.orderFrontRegardless()
    }

    override func deactivateServer(_ sender: Any!) {
        NSLog("InkCommons: input session deactivated")
        pending?.cancel(); isDrawing = false; session.deactivate(); invalidateCandidates()
        panel?.update(strokes: []); panel?.orderOut(nil)
        super.deactivateServer(sender)
    }

    private func invalidateCandidates() {
        candidateGeneration = nil; candidates = []; panel?.showCandidates([])
    }
    private func clearInk() {
        pending?.cancel(); session.clear(); invalidateCandidates(); panel?.update(strokes: []); panel?.resetSheet()
    }
    private func scheduleRecognition() {
        pending?.cancel()
        guard preferences.preview, session.active, !isDrawing, !session.strokes.isEmpty else { return }
        let work = DispatchWorkItem { [weak self] in self?.recognize() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + preferences.delay, execute: work)
    }
    private func recognize() {
        guard session.active, !session.sensitive, !isDrawing, !session.strokes.isEmpty else { return }
        if engine?.busy == true { scheduleRecognition(); return }
        guard engine?.ready == true else { panel?.showStatus("Loading recognition…"); return }
        panel?.showStatus("Recognizing…")
        engine?.submit(strokes: session.strokes, generation: session.generation)
    }
    private func insert(_ text: String) {
        guard let generation = candidateGeneration, candidates.contains(text),
              !isDrawing, session.mayCommit(generation: generation, text: text) else {
            panel?.showStatus("The writing session changed. Write again.")
            NSLog("InkCommons: rejected stale or inactive candidate")
            return
        }
        guard let target = client() else {
            panel?.showStatus("No active text field. Click a field and write again.")
            NSLog("InkCommons: no input client for candidate")
            return
        }
        NSLog("InkCommons: sending candidate to input client")
        let selection = target.selectedRange()
        let result = EditingPolicy.candidate(text, appendSpace: preferences.space, selection: selection, documentLength: target.length())
        target.insertText(result, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
        clearInk()
    }

    private func insertSpace() {
        guard session.active, !session.sensitive, let target = client() else { return }
        target.insertText(" ", replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
    }

    private func deletePrevious() {
        guard session.active, !session.sensitive, let target = client() else { return }
        let selection = target.selectedRange()
        guard selection.location != NSNotFound, selection.length != NSNotFound else {
            panel?.showStatus("This application does not provide the text selection."); return
        }
        let start = max(0, selection.location - 128)
        let before = selection.length == 0 && selection.location > 0
            ? target.attributedSubstring(from: NSRange(location: start, length: selection.location - start))?.string ?? ""
            : ""
        guard let range = EditingPolicy.backspaceRange(selection: selection, preceding: before, precedingStart: start) else { return }
        target.insertText("", replacementRange: range)
    }

    private func loadPapers() {
        guard !papersLoaded else { return }
        papersLoaded = true
        engine?.papers { [weak self] entries in
            guard let self else { return }
            if entries.isEmpty { self.papersLoaded = false }
            else { self.panel?.setPapers(entries) }
        }
    }

    private func refreshPaper() {
        guard let panel else { return }
        let id = preferences.paper
        paperRevision += 1
        let revision = paperRevision
        panel.setPaper(id, geometry: nil)
        if ["plain", "baseline", "lines", "grid"].contains(id) { return }
        let size = panel.paperSize
        guard size.width > 0, size.height > 0 else { return }
        engine?.paperGeometry(id: id, width: Int(size.width), height: Int(size.height)) { [weak self] json in
            guard let self, revision == self.paperRevision, self.preferences.paper == id else { return }
            if let json, let geometry = PaperGeometry(json) { self.panel?.setPaper(id, geometry: geometry) }
            else { self.panel?.showStatus("Could not display this paper") }
        }
    }
}

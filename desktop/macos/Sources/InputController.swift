import AppKit
import Carbon
import InputMethodKit

@objc(InkInputController)
final class InkInputController: IMKInputController {
    private var session = InkSession()
    private let preferences = InputPreferences()
    private var panel: InkPanel?
    private var engine: RecognitionEngine?
    private var candidates: [String] = []
    private var candidateGeneration: UInt64?
    private var candidateMathML: [String: String] = [:]
    private let mathEditor = MathEditor()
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
            self?.isDrawing = true; self?.pending?.cancel(); self?.session.beginStroke(); self?.markCandidatesStale()
        }
        panel.onStroke = { [weak self] stroke in
            guard let self else { return }
            self.isDrawing = false
            self.session.append(stroke)
            self.markCandidatesStale()
            self.panel?.update(strokes: self.session.strokes)
            self.scheduleRecognition()
        }
        panel.onUndo = { [weak self] in
            self?.undoStroke()
        }
        panel.onClear = { [weak self] in self?.clearInk() }
        panel.onRecognize = { [weak self] in self?.recognize() }
        panel.onSelect = { [weak self] text in self?.insert(text) }
        panel.onEditCandidate = { [weak self] text in self?.editCandidate(text) }
        panel.onSpace = { [weak self] in self?.insertSpace() }
        panel.onBackspace = { [weak self] in self?.deletePrevious() }
        panel.onPreferencesChanged = { [weak self] in self?.scheduleRecognition() }
        panel.onOutputTypeChanged = { [weak self] in
            guard let self else { return }
            self.session.beginStroke(); self.markCandidatesStale(); self.scheduleRecognition()
        }
        panel.onPaperChanged = { [weak self] in self?.refreshPaper() }
        panel.onExport = { [weak self] in self?.exportInk() }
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
                reader.onResult = { [weak self] generation, candidates, mathmls, error in
                    guard let self, self.session.active else { return }
                    guard generation == self.session.generation else { self.scheduleRecognition(); return }
                    self.candidates = candidates; self.candidateMathML = mathmls; self.candidateGeneration = candidates.isEmpty ? nil : generation
                    if !candidates.isEmpty { self.panel?.showCandidates(candidates, mathmls: mathmls, formulaMode: self.preferences.outputType == "formula") }
                    else { self.panel?.markCandidatesStale() }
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
        panel?.cancelAutomaticAdvance()
        panel?.cancelSettling()
        pending?.cancel(); isDrawing = false; session.deactivate(); invalidateCandidates()
        panel?.update(strokes: []); panel?.orderOut(nil)
        super.deactivateServer(sender)
    }

    private func invalidateCandidates() {
        candidateGeneration = nil; candidates = []; candidateMathML = [:]; panel?.showCandidates([])
    }
    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.union(.flagsChanged).rawValue)
    }
    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        if mathEditor.isOpen { return false }
        guard let event, InkUndoShortcut.matches(event, active: session.active, sensitive: session.sensitive,
                                                  drawing: isDrawing, hasInk: !session.strokes.isEmpty) else { return false }
        undoStroke()
        return true
    }
    private func undoStroke() {
        guard !isDrawing else { return }
        panel?.cancelAutomaticAdvance()
        session.undo()
        if session.strokes.isEmpty { invalidateCandidates() } else { markCandidatesStale() }
        panel?.update(strokes: session.strokes)
        scheduleRecognition()
    }
    private func markCandidatesStale() {
        candidateGeneration = nil; candidates = []
        if panel?.markCandidatesStale() == true {
            panel?.showStatus(preferences.preview ? "Updating reading…" : "Recognize to update")
        }
    }
    private func clearInk() {
        pending?.cancel(); session.clear(); invalidateCandidates(); panel?.update(strokes: []); panel?.resetSheet()
    }
    private func exportInk() {
        guard session.active, !session.sensitive, !isDrawing else { panel?.showStatus("Finish the stroke before exporting"); return }
        let data: Data
        do { data = Data(try InkMLExport.serialize(session.strokes).utf8) }
        catch { panel?.showStatus(error.localizedDescription); return }
        let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/InkCommons Export.app/Contents/MacOS/InkCommonsExport")
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { panel?.showStatus("InkML exporter is unavailable"); return }
        panel?.showStatus("Opening export dialog…")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let process = Process(), pipe = Pipe()
            process.executableURL = helper
            process.standardInput = pipe
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                try pipe.fileHandleForWriting.write(contentsOf: data)
                try pipe.fileHandleForWriting.close()
            } catch {
                try? pipe.fileHandleForWriting.close()
                DispatchQueue.main.async { self?.panel?.showStatus("Could not open InkML export") }
            }
        }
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
        engine?.submit(strokes: session.strokes, generation: session.generation, outputType: preferences.outputType)
    }
    private func editCandidate(_ candidate: String) {
        guard let generation = candidateGeneration, candidates.contains(candidate), !isDrawing,
              !IsSecureEventInputEnabled(), !mathEditor.isOpen, session.mayCommit(generation: generation, text: candidate) else { return }
        let parts = candidate.components(separatedBy: "$")
        let formula: String
        let mixed: Bool
        if preferences.outputType == "formula" { formula = candidate; mixed = false }
        else if parts.count == 3 { formula = parts[1]; mixed = true }
        else { panel?.showStatus("Hold a formula suggestion to edit it."); return }
        let mode = preferences.mathEditorReturn
        if mixed && mode == "ink" { panel?.showStatus("Handwriting return is available for Formula mode only."); return }
        mathEditor.open(latex: formula, mode: mode) { [weak self] edited, mathml, strokes in
            guard let edited else { return true }
            guard let self, self.candidateGeneration == generation,
                  self.candidates.contains(candidate), !self.isDrawing, !IsSecureEventInputEnabled(),
                  self.session.mayCommit(generation: generation, text: candidate) else {
                NSLog("InkCommons: editor result rejected because the writing session changed")
                return false
            }
            if mode == "ink" {
                guard let panel = self.panel, let strokes,
                      let placed = SyntheticFormulaInk.place(strokes, width: min(1800, Double(panel.visiblePaperWidth)),
                          height: Double(panel.paperSize.height), baseline: Double(panel.paperBaseline)),
                      self.session.replaceWithSynthetic(placed) else { return false }
                self.pending?.cancel(); panel.cancelAutomaticAdvance(); panel.resetSheet()
                self.invalidateCandidates(); panel.update(strokes: self.session.strokes)
                if self.engine?.busy == true { panel.showStatus("Recognize to update suggestions.") }
                else { self.recognize() }
                return true
            }
            let result = mixed ? parts[0] + "$" + edited + "$" + parts[2] : edited
            if let mathml { self.candidateMathML[edited] = mathml }
            self.candidates = [result] + self.candidates.filter { $0 != result && $0 != candidate }
            self.panel?.showCandidates(self.candidates, mathmls: self.candidateMathML, formulaMode: self.preferences.outputType == "formula")
            NSLog("InkCommons: editor result returned to suggestions")
            return true
        }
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
        let formatted = EditingPolicy.formula(text, outputType: preferences.outputType, delimiters: preferences.formulaDelimiters)
        let result = EditingPolicy.candidate(formatted, appendSpace: preferences.space && ["auto", "text"].contains(preferences.outputType), selection: selection, documentLength: target.length())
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
        engine?.paperGeometry(id: id, width: Int(size.width), height: Int(size.height), guideHeight: preferences.guideSize, baseline: Double(panel.paperBaseline)) { [weak self] json in
            guard let self, revision == self.paperRevision, self.preferences.paper == id else { return }
            if let json, let geometry = PaperGeometry(json) { self.panel?.setPaper(id, geometry: geometry) }
            else { self.panel?.showStatus("Could not display this paper") }
        }
    }
}

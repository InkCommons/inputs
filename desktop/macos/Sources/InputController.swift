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
    private var editedSuggestionGeneration: UInt64?
    private var candidateMathML: [String: String] = [:]
    private let mathEditor = MathEditor()
    private var selectedStrokes: [Int] = []
    private var selectedStrokeGeneration: UInt64?
    private var pasteGenerator: PasteGenerator?
    private var pasteEpoch: UInt64 = 0
    private var pending: DispatchWorkItem?
    private var isDrawing = false
    private var paperRevision = 0
    private var papersLoaded = false

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        NSLog("InkCommons: input session activated")
        resetSelection()
        isDrawing = false
        invalidateCandidates()
        session.activate()
        let panel = self.panel ?? InkPanel(preferences: preferences)
        self.panel = panel
        panel.onSelectionBegin = { [weak self] in self?.beginSelection() }
        panel.onSelection = { [weak self] rect in self?.selectInk(rect) }
        panel.onSelectionCancelled = { [weak self] in self?.cancelSelection() }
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
            self.resetSelection()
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
                    // A preview already in flight must not overwrite an editor correction.
                    guard self.editedSuggestionGeneration != self.session.generation else { return }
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
        resetSelection()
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
        resetSelection()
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
        resetSelection()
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
        guard (preferences.preview || !selectedStrokes.isEmpty), session.active, !isDrawing, !session.strokes.isEmpty else { return }
        let work = DispatchWorkItem { [weak self] in self?.recognize() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + preferences.delay, execute: work)
    }
    private func recognize() {
        guard session.active, !session.sensitive, !isDrawing, !session.strokes.isEmpty else { return }
        // A delayed whole-page preview must never appear as a selection result.
        if panel?.selectionEnabled == true && selectedStrokes.isEmpty { return }
        if engine?.busy == true { scheduleRecognition(); return }
        guard engine?.ready == true else { panel?.showStatus("Loading recognition…"); return }
        panel?.showStatus("Recognizing…")
        guard selectedStrokes.isEmpty || (selectedStrokeGeneration == session.generation &&
              selectedStrokes.allSatisfy({ session.strokes.indices.contains($0) })) else { return }
        let ink = selectedStrokes.isEmpty ? session.strokes : selectedStrokes.map { session.strokes[$0] }
        // The engine accepts only one request at a time.
        editedSuggestionGeneration = nil
        engine?.submit(strokes: ink, generation: session.generation, outputType: preferences.outputType)
    }
    private func cancelPaste() {
        pasteEpoch &+= 1
        pasteGenerator?.cancel()
    }
    private func resetSelection() {
        cancelPaste()
        pending?.cancel()
        selectedStrokes = []
        selectedStrokeGeneration = nil
        panel?.clearSelection()
    }
    private func cancelSelection() {
        resetSelection()
        session.beginStroke()
        invalidateCandidates()
        scheduleRecognition()
    }
    private func beginSelection() {
        // The user's next rectangle invalidates any running recognition,
        // pending replacement or open edit even if the same ink is selected.
        cancelPaste()
        pending?.cancel()
        selectedStrokes = []
        selectedStrokeGeneration = nil
        session.beginStroke()
        invalidateCandidates()
    }
    private func selectInk(_ rect: CGRect) {
        guard session.active, !session.sensitive, !isDrawing, !IsSecureEventInputEnabled() else { return }
        pending?.cancel()
        selectedStrokes = InkSelection.indices(in: session.strokes, rect: rect)
        guard !selectedStrokes.isEmpty else { panel?.showStatus("Drag around ink"); return }
        selectedStrokeGeneration = session.generation
        panel?.highlightSelection(selectedStrokes)
        recognize()
    }
    private func editCandidate(_ candidate: String) {
        guard let generation = candidateGeneration, candidates.contains(candidate), !isDrawing,
              !IsSecureEventInputEnabled(), !mathEditor.isOpen else { return }
        guard let edit = FormulaEdit(candidate, generation: generation, indices: selectedStrokes,
                                     outputType: preferences.outputType, returnMode: preferences.mathEditorReturn) else {
            panel?.showStatus("Hold a formula suggestion to edit it."); return
        }
        guard edit.isCurrent(in: session, selection: selectedStrokes, selectedGeneration: selectedStrokeGeneration) else { return }
        if edit.indices.isEmpty && preferences.outputType != "formula" && edit.mode == "ink" {
            panel?.showStatus("Handwriting return is available for Formula mode only."); return
        }
        let target = edit.indices.isEmpty ? nil : (client() as AnyObject?)
        if !edit.indices.isEmpty {
            guard target != nil else { return }
            cancelPaste()
        }
        let epoch = pasteEpoch
        mathEditor.open(latex: edit.latex, mode: edit.mode) { [weak self] edited, mathml, strokes in
            guard let edited else { return true }
            guard let self, self.candidateGeneration == generation,
                  self.candidates.contains(candidate), !self.isDrawing, !IsSecureEventInputEnabled(),
                  edit.isCurrent(in: self.session, selection: self.selectedStrokes, selectedGeneration: self.selectedStrokeGeneration),
                  edit.indices.isEmpty || (self.pasteEpoch == epoch && (self.client() as AnyObject?) === target) else {
                NSLog("InkCommons: editor result rejected because the writing session changed")
                return false
            }
            if edit.mode == "ink" {
                if !edit.indices.isEmpty {
                    guard let strokes else { return false }
                    return self.applySelectionReplacement(strokes, indices: edit.indices, generation: generation)
                }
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
            let result = edit.suggestion(edited)
            self.pending?.cancel()
            self.editedSuggestionGeneration = generation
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
        if !selectedStrokes.isEmpty {
            guard !mathEditor.isOpen else { return }
            replaceSelectedInk(with: text, generation: generation)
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

    private func replaceSelectedInk(with text: String, generation: UInt64) {
        guard let panel, !IsSecureEventInputEnabled(), let target = client() as AnyObject? else { return }
        let indices = selectedStrokes
        guard selectedStrokeGeneration == generation else { return }
        guard !FormulaEdit.isMixed(text, outputType: preferences.outputType) else {
            panel.showStatus("Select only the formula to redraw it. Ink unchanged."); return
        }
        if pasteGenerator == nil, let resources = Bundle.main.resourceURL {
            pasteGenerator = try? PasteGenerator(resourceURL: resources.appendingPathComponent("math-editor", isDirectory: true))
        }
        guard let generator = pasteGenerator else { panel.showStatus("Handwriting generator is unavailable."); return }
        cancelPaste(); let epoch = pasteEpoch
        let kind = InkPastePlan.classify(text, outputType: preferences.outputType)
        let formula = kind == .formula
        let source = formula ? InkPastePlan.formulaSource(text) : text
        let accepted = generator.submit(text: source, kind: formula ? "formula" : "text") { [weak self] raw, error in
            guard let self, self.pasteEpoch == epoch, self.session.active, !self.session.sensitive,
                  !self.isDrawing, !IsSecureEventInputEnabled(), self.session.generation == generation,
                  self.selectedStrokes == indices, let current = self.client() as AnyObject?, current === target else { return }
            guard let raw else { self.panel?.showStatus(error ?? "Could not generate replacement."); return }
            _ = self.applySelectionReplacement(raw, indices: indices, generation: generation)
        }
        panel.showStatus(accepted ? "Generating replacement…" : "Handwriting generation is busy.")
    }

    private func applySelectionReplacement(_ raw: [[[String: Double]]], indices: [Int], generation: UInt64) -> Bool {
        guard let panel, selectedStrokes == indices, selectedStrokeGeneration == generation else { return false }
        guard session.replaceGeneratedSelection(raw, indices: indices, generation: generation, paperSize: panel.paperSize) else {
            panel.showStatus("Replacement does not fit; ink unchanged."); return false
        }
        resetSelection()
        invalidateCandidates()
        panel.update(strokes: session.strokes); panel.showStatus("Ink replaced. Undo restores it.")
        scheduleRecognition()
        return true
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

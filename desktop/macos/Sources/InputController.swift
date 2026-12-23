import AppKit
import Carbon
import InputMethodKit

@objc(InkInputController)
final class InkInputController: IMKInputController, InkFileOpenTarget {
    private var session = InkSession()
    private let preferences = InputPreferences()
    private var panel: InkPanel?
    private var engine: RecognitionEngine?
    private var candidates: [String] = []
    private var candidateGeneration: UInt64?
    private var editedSuggestionGeneration: UInt64?
    private var candidateMathML: [String: String] = [:]
    private let mathEditor = MathEditor()
    private var pasteGenerator: PasteGenerator?
    private var pasteEpoch: UInt64 = 0
    private var pending: DispatchWorkItem?
    private var isDrawing = false
    private var paperRevision = 0
    private var papersLoaded = false
    private var selectedStrokes: [Int] = []
    private var selectedStrokeGeneration: UInt64?
    private var pendingLassoStroke: [[String: Double]]?

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        NSLog("InkCommons: input session activated")
        session.activate()
        let panel = self.panel ?? InkPanel(preferences: preferences)
        self.panel = panel
        panel.claimInput { [weak self] in self?.endWritingSession() }
        selectedStrokes = []; selectedStrokeGeneration = nil; pendingLassoStroke = nil
        isDrawing = false; panel.clearSelection(); invalidateCandidates()
        panel.onStrokeBegin = { [weak self] in
            guard let self else { return }
            if !self.selectedStrokes.isEmpty { self.panel?.clearSelection() }
            self.cancelPaste(); self.isDrawing = true; self.pending?.cancel(); self.session.beginStroke(); self.markCandidatesStale()
        }
        panel.onStroke = { [weak self] stroke in
            guard let self else { return }
            self.isDrawing = false
            switch self.session.applyGesture(stroke, spacingArea: self.panel?.paperSize,
                                             spacing: self.preferences.spacingGestures,
                                             scratch: self.preferences.scratchOutGesture,
                                             lasso: self.preferences.lassoGesture) {
            case .shift:
                self.panel?.suppressNextAutomaticAdvance()
                self.markCandidatesStale()
                self.panel?.update(strokes: self.session.strokes)
                self.panel?.showStatus("Spacing changed. Undo restores the previous position.")
                self.scheduleRecognition(); return
            case .erase:
                self.panel?.suppressNextAutomaticAdvance()
                if self.session.strokes.isEmpty { self.invalidateCandidates() } else { self.markCandidatesStale() }
                self.panel?.update(strokes: self.session.strokes)
                self.panel?.showStatus("Scratch-out erased ink. Undo restores it.")
                self.scheduleRecognition(); return
            case .select(let selected):
                let xs = stroke.compactMap { $0["x"] }, ys = stroke.compactMap { $0["y"] }
                if let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() {
                    self.selectedStrokes = selected; self.selectedStrokeGeneration = self.session.generation
                    self.pendingLassoStroke = stroke
                    self.panel?.suppressNextAutomaticAdvance()
                    let box = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                    self.showSelection(enclosing: box)
                    self.invalidateCandidates()
                    self.panel?.showStatus("Drag selection, choose a reading or Eraser; Undo keeps the loop.")
                    self.recognize(); return
                }
            case nil: break
            }
            self.session.append(stroke)
            self.markCandidatesStale()
            self.panel?.update(strokes: self.session.strokes)
            self.scheduleRecognition()
        }
        panel.onErase = { [weak self] x, y in
            guard let self, self.session.erase(x: x, y: y) else { return }
            if self.session.strokes.isEmpty { self.invalidateCandidates() } else { self.markCandidatesStale() }
            self.panel?.update(strokes: self.session.strokes)
        }
        panel.onEraseBegin = { [weak self] in self?.session.beginErase() }
        panel.onEraseEnd = { [weak self] in
            self?.session.endErase()
            self?.isDrawing = false
            self?.scheduleRecognition()
        }
        panel.onEraseSelection = { [weak self] in self?.deleteSelectedInk() ?? false }
        panel.canRedo = { [weak self] in self?.session.canRedo ?? false }
        panel.onUndo = { [weak self] in self?.undoStroke() }
        panel.onRedo = { [weak self] in self?.undoStroke(redo: true) }
        panel.onClear = { [weak self] in self?.clearInk() }
        panel.onRecognize = { [weak self] in self?.recognize() }
        panel.onSelect = { [weak self] text in self?.insert(text) }
        panel.onEditCandidate = { [weak self] text in self?.editCandidate(text) }
        panel.onSeparator = { [weak self] in self?.insertSeparator($0) }
        panel.onBackspace = { [weak self] in self?.deletePrevious() }
        panel.onPreferencesChanged = { [weak self] in self?.scheduleRecognition() }
        panel.onOutputTypeChanged = { [weak self] in
            guard let self else { return }
            self.panel?.clearSelection()
            self.session.beginStroke(); self.markCandidatesStale(); self.scheduleRecognition()
        }
        panel.onPaperChanged = { [weak self] in self?.refreshPaper() }
        panel.onExport = { [weak self] in self?.exportInk() }
        panel.onPaste = { [weak self] in self?.pasteIntoSheet() }
        panel.canCopyInk = { [weak self] in
            guard let self else { return false }
            return self.session.active && !self.session.sensitive && !self.isDrawing && !self.session.strokes.isEmpty && !IsSecureEventInputEnabled()
        }
        panel.canCopyCandidate = { [weak self] in
            guard let self, let generation = self.candidateGeneration, let candidate = self.candidates.first else { return false }
            return !self.isDrawing && !IsSecureEventInputEnabled() && self.session.mayCommit(generation: generation, text: candidate)
        }
        panel.onCopyInk = { [weak self] in self?.copyInk() }
        panel.onCopyCandidate = { [weak self] candidate in self?.copyCandidate(candidate) }
        panel.canAcceptDrop = { [weak self] in
            guard let self else { return false }
            return self.session.active && !self.session.sensitive && !self.isDrawing && !self.mathEditor.isOpen && !IsSecureEventInputEnabled() && self.client() != nil
        }
        panel.onDrop = { [weak self] board, point in self?.ingestIntoSheet(board, dropPoint: point) ?? false }
        panel.onSelectFile = { [weak self] id in self?.selectFileTab(id) }
        panel.onSelection = { [weak self] rect in self?.selectInk(rect) }
        panel.makeSelectionMenu = { [weak self] in self?.selectionMenu() }
        panel.onSelectionCancelled = { [weak self] in self?.cancelInkSelection() }
        panel.onSelectionDragBegin = { [weak self] in self?.beginSelectionDrag() ?? false }
        panel.onSelectionDragEnd = { [weak self] transform in self?.finishSelectionDrag(transform) }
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
                    let selectionHelp = self.pendingLassoStroke == nil
                        ? "Drag inside to move, corners to resize. Double-click for actions."
                        : "Drag corners to resize. Double-click for actions. Undo keeps the loop."
                    self.panel?.showStatus(error ?? (candidates.isEmpty ? "No reading found" : (self.selectedStrokes.isEmpty ? "" : selectionHelp)))
                }
                engine = reader
            } catch { panel.showStatus("Unable to start recognition: \(error.localizedDescription)") }
        }
        panel.setFileTabs(session.fileTabs, selected: session.selectedFile)
        panel.update(strokes: session.strokes)
        panel.orderFrontRegardless()
        InkFileOpenCoordinator.shared.attach(self)
    }

    override func deactivateServer(_ sender: Any!) {
        NSLog("InkCommons: input session deactivated")
        endWritingSession()
        super.deactivateServer(sender)
    }

    override func inputControllerWillClose() {
        endWritingSession()
        super.inputControllerWillClose()
    }

    private func endWritingSession() {
        guard session.active else { return }
        InkFileOpenCoordinator.shared.detach(self)
        panel?.cancelAutomaticAdvance()
        panel?.cancelSettling()
        cancelPaste()
        selectedStrokes = []; selectedStrokeGeneration = nil; pendingLassoStroke = nil; panel?.clearSelection()
        pending?.cancel(); isDrawing = false; session.deactivate(); invalidateCandidates()
        panel?.setFileTabs([], selected: nil); panel?.update(strokes: []); panel?.orderOut(nil)
    }

    private func invalidateCandidates() {
        candidateGeneration = nil; candidates = []; candidateMathML = [:]; panel?.showCandidates([])
    }
    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.union(.flagsChanged).rawValue)
    }
    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        // A non-key editor cannot safely intercept the client's keystrokes.
        // Once its panel is key, WebKit receives physical keys directly.
        if mathEditor.isOpen { return false }
        guard let event, InkUndoShortcut.matches(event, active: session.active, sensitive: session.sensitive,
                                                  drawing: isDrawing, hasInk: session.canUndo, canRedo: session.canRedo) else { return false }
        undoStroke(redo: event.modifierFlags.contains(.shift))
        return true
    }
    private func undoStroke(redo: Bool = false) {
        guard session.active, !session.sensitive, !isDrawing, !mathEditor.isOpen,
              (redo ? session.canRedo : session.canUndo) else { return }
        if !redo, let loop = pendingLassoStroke {
            pendingLassoStroke = nil; panel?.clearSelection(); cancelPaste(); pending?.cancel()
            session.append(loop); invalidateCandidates(); panel?.update(strokes: session.strokes)
            panel?.showStatus("Loop kept as ink."); scheduleRecognition(); return
        }
        panel?.clearSelection()
        cancelPaste()
        panel?.cancelAutomaticAdvance()
        if redo { session.redo() } else { session.undo() }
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
        panel?.clearSelection()
        cancelPaste()
        pending?.cancel(); session.clear(); invalidateCandidates(); panel?.update(strokes: []); panel?.resetSheet()
    }
    private func writeClipboard(_ text: String) {
        let board = NSPasteboard.general
        board.clearContents()
        panel?.showStatus(board.setString(text, forType: .string) ? "Copied." : "Could not copy.")
    }
    private func copyInk() {
        guard session.active, !session.sensitive, !isDrawing, !IsSecureEventInputEnabled() else { return }
        do { writeClipboard(try InkMLExport.serialize(session.strokes)) }
        catch { panel?.showStatus(error.localizedDescription) }
    }
    private func copyCandidate(_ candidate: String) {
        guard let generation = candidateGeneration, candidates.contains(candidate), !isDrawing,
              !IsSecureEventInputEnabled(), session.mayCommit(generation: generation, text: candidate) else { return }
        writeClipboard(EditingPolicy.formula(candidate, outputType: preferences.outputType, delimiters: preferences.formulaDelimiters))
    }
    private func cancelPaste() { pasteEpoch &+= 1; pasteGenerator?.cancel() }

    private func pasteIntoSheet() { _ = ingestIntoSheet(NSPasteboard.general, dropPoint: nil) }

    @discardableResult
    private func ingestIntoSheet(_ board: NSPasteboard, dropPoint: NSPoint?) -> Bool {
        guard session.active, !session.sensitive, !isDrawing, !IsSecureEventInputEnabled(), let target = client() as AnyObject? else {
            panel?.showStatus("Finish writing and choose a non-sensitive text field before pasting."); return false
        }
        let content: String
        if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [NSURL], !files.isEmpty {
            if dropPoint != nil || files.count > 1 {
                return importInkFiles(files.map { $0 as URL })
            }
            guard files.count == 1, let url = files[0] as URL?, url.isFileURL, url.pathExtension.lowercased() == "inkml",
                  let attributes = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  attributes.isRegularFile == true, let size = attributes.fileSize, size <= 4_000_000,
                  let data = try? Data(contentsOf: url), let xml = String(data: data, encoding: .utf8) else {
                panel?.showStatus("Choose one local InkML file to paste."); return false
            }
            content = xml
        } else {
            guard let text = board.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  text.utf8.count <= 4_000_000 else { panel?.showStatus("No supported text or InkML was supplied."); return false }
            content = text
        }
        cancelPaste()
        let epoch = pasteEpoch, generation = session.generation
        let valid = { [weak self] in
            guard let self, self.pasteEpoch == epoch, self.session.active, !self.session.sensitive,
                  !self.isDrawing, !IsSecureEventInputEnabled(), self.session.generation == generation,
                  let current = self.client() as AnyObject? else { return false }
            return current === target
        }
        let kind = InkPastePlan.classify(content, outputType: preferences.outputType)
        if kind == .inkML {
            panel?.showStatus("Importing InkML…")
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let result = try? InkMLImport.parse(content)
                DispatchQueue.main.async {
                    guard let self else { return }
                    guard valid() else {
                        if self.pasteEpoch == epoch { self.panel?.showStatus("The writing session changed; nothing was pasted.") }
                        return
                    }
                    guard let result else { self.panel?.showStatus("Unsupported or invalid InkML; the sheet is unchanged."); return }
                    self.applyPastedInk(result, dropPoint: dropPoint)
                }
            }
            return true
        }
        if pasteGenerator == nil {
            guard let resources = Bundle.main.resourceURL else { panel?.showStatus("Handwriting generator is unavailable."); return false }
            pasteGenerator = try? PasteGenerator(resourceURL: resources.appendingPathComponent("math-editor", isDirectory: true))
        }
        guard let generator = pasteGenerator else { panel?.showStatus("Handwriting generator is unavailable."); return false }
        let source = kind == .formula ? InkPastePlan.formulaSource(content) : content
        let accepted = generator.submit(text: source, kind: kind == .formula ? "formula" : "text") { [weak self] result, error in
            guard let self else { return }
            guard valid() else {
                if self.pasteEpoch == epoch { self.panel?.showStatus("The writing session changed; nothing was pasted.") }
                return
            }
            guard let result else { self.panel?.showStatus(error ?? "Could not generate handwriting; the sheet is unchanged."); return }
            self.applyPastedInk(result, dropPoint: dropPoint)
        }
        panel?.showStatus(accepted ? "Generating handwriting…" : "Handwriting generation is busy.")
        return accepted
    }

    private func importInkFiles(_ urls: [URL], completion: ((Bool) -> Void)? = nil) -> Bool {
        guard session.active, !session.sensitive, !isDrawing, !IsSecureEventInputEnabled(),
              let target = client() as AnyObject?, !urls.isEmpty, urls.count <= 64,
              urls.allSatisfy({ $0.isFileURL && $0.pathExtension.lowercased() == "inkml" }) else {
            panel?.showStatus("Choose local InkML files in an active writing session."); return false
        }
        cancelPaste()
        let epoch = pasteEpoch, generation = session.generation
        panel?.showStatus("Opening InkML files…")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var files: [(title: String, ink: [[[String: Double]]])] = []
            var totalBytes = 0
            for url in urls {
                guard let attributes = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                      attributes.isRegularFile == true, let size = attributes.fileSize, size <= 4_000_000 else { files.removeAll(); break }
                totalBytes += size
                guard totalBytes <= 16_000_000, let data = try? Data(contentsOf: url),
                      let xml = String(data: data, encoding: .utf8), let ink = try? InkMLImport.parse(xml) else { files.removeAll(); break }
                files.append((title: url.lastPathComponent, ink: ink))
            }
            DispatchQueue.main.async {
                guard let self, self.pasteEpoch == epoch, self.session.active, !self.session.sensitive,
                      !self.isDrawing, !IsSecureEventInputEnabled(), self.session.generation == generation,
                      let current = self.client() as AnyObject?, current === target, let panel = self.panel else { completion?(false); return }
                defer { completion?(true) }
                guard files.count == urls.count else { panel.showStatus("Unsupported or invalid InkML; no file opened."); return }
                let width = max(25, Double(panel.visiblePaperWidth) - (self.session.fileTabs.isEmpty ? 140 : 0))
                var placed: [(title: String, ink: [[[String: Double]]])] = []
                for file in files {
                    guard let ink = SyntheticFormulaInk.place(file.ink, width: width, height: Double(panel.paperSize.height),
                                                               baseline: Double(panel.paperBaseline)) else {
                        panel.showStatus("InkML does not fit; no file opened."); return
                    }
                    placed.append((title: file.title, ink: ink))
                }
                panel.clearSelection()
                guard self.session.openFiles(placed) else { panel.showStatus("Too many files or points; no file opened."); return }
                self.pending?.cancel(); self.invalidateCandidates()
                panel.setFileTabs(self.session.fileTabs, selected: self.session.selectedFile)
                panel.resetSheet(); panel.update(strokes: self.session.strokes)
                if self.engine?.busy == true { panel.showStatus("Files opened; recognize to update suggestions.") } else { self.recognize() }
            }
        }
        return true
    }

    func openInkMLFiles(_ urls: [URL], completion: @escaping (Bool) -> Void) -> Bool { importInkFiles(urls, completion: completion) }

    private func selectFileTab(_ id: UUID?) {
        guard !isDrawing else { panel?.showStatus("Finish the stroke before switching files."); return }
        panel?.clearSelection()
        cancelPaste(); pending?.cancel()
        guard session.selectFile(id) else { return }
        invalidateCandidates(); panel?.setFileTabs(session.fileTabs, selected: session.selectedFile)
        panel?.resetSheet(); panel?.update(strokes: session.strokes)
        if engine?.busy == true { panel?.showStatus("Recognize to update suggestions.") } else if !session.strokes.isEmpty { recognize() }
    }

    private func applyPastedInk(_ raw: [[[String: Double]]], dropPoint: NSPoint? = nil) {
        guard let panel else { return }
        panel.clearSelection()
        let oldPoints = session.strokes.flatMap { $0 }
        let maxX = oldPoints.compactMap { $0["x"] }.max()
        let visibleWidth = min(6000, Double(panel.visiblePaperWidth))
        let dropping = dropPoint != nil
        let start: Double
        let baseline: Double
        if let point = dropPoint, point.x.isFinite, point.y.isFinite {
            start = max(0, min(6000 - visibleWidth, Double(point.x) - visibleWidth / 2))
            baseline = max(0, min(Double(panel.paperSize.height), Double(point.y)))
        } else if dropPoint != nil { panel.showStatus("Invalid drop position; the sheet is unchanged."); return }
        else {
            start = max(Double(panel.visiblePaperOrigin), maxX.map { $0 + 16 } ?? 0)
            baseline = Double(panel.paperBaseline)
        }
        let width = min(Double(panel.visiblePaperWidth), 6000 - start)
        guard var placed = SyntheticFormulaInk.place(raw, width: width, height: Double(panel.paperSize.height),
                baseline: baseline, center: dropping || maxX == nil, xOffset: start) else {
            panel.showStatus("Pasted ink does not fit; the sheet is unchanged."); return
        }
        // Independent recordings may start at zero. Shift only when necessary
        // so their relative times follow the existing page's clock.
        if let last = oldPoints.compactMap({ $0["t"] }).max(),
           let first = placed.flatMap({ $0 }).compactMap({ $0["t"] }).min(), first <= last {
            let shift = last - first + 1
            for i in placed.indices { for j in placed[i].indices { if let t = placed[i][j]["t"] { placed[i][j]["t"] = t + shift } } }
        }
        guard session.appendPastedInk(placed) else { panel.showStatus("Pasted ink is invalid or too large; the sheet is unchanged."); return }
        pending?.cancel(); panel.cancelAutomaticAdvance(); markCandidatesStale(); panel.update(strokes: session.strokes)
        if let right = placed.flatMap({ $0 }).compactMap({ $0["x"] }).max() { panel.revealPastedInk(upTo: right) }
        if engine?.busy == true { panel.showStatus("Ink added; recognize to update suggestions.") } else { recognize() }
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
        if engine?.busy == true { scheduleRecognition(); return }
        guard engine?.ready == true else { panel?.showStatus("Loading recognition…"); return }
        panel?.showStatus("Recognizing…")
        guard selectedStrokes.isEmpty || (selectedStrokeGeneration == session.generation
              && selectedStrokes.allSatisfy({ session.strokes.indices.contains($0) })) else { return }
        let ink = selectedStrokes.isEmpty ? session.strokes : selectedStrokes.map { session.strokes[$0] }
        // The engine accepts only one request at a time.
        editedSuggestionGeneration = nil
        engine?.submit(strokes: ink, generation: session.generation, outputType: preferences.outputType)
    }
    private func selectInk(_ rect: CGRect) {
        guard session.active, !session.sensitive, !isDrawing else { return }
        pendingLassoStroke = nil
        cancelPaste(); pending?.cancel(); session.beginStroke(); invalidateCandidates()
        selectedStrokes = InkSelection.indices(in: session.strokes, rect: rect)
        selectedStrokeGeneration = selectedStrokes.isEmpty ? nil : session.generation
        guard !selectedStrokes.isEmpty else { panel?.showStatus("No strokes selected; drag again."); return }
        showSelection(enclosing: rect)
        panel?.showStatus("Drag selection, choose a reading, or use Eraser.")
        recognize()
    }
    private func showSelection(enclosing rect: CGRect) {
        let frame = InkSelection.frame(for: selectedStrokes, in: session.strokes, enclosing: rect)
        panel?.showGestureSelection(frame, indices: selectedStrokes)
    }
    private enum SelectionAction {
        case edit(String, FormulaEdit.Wrap?), redraw(String), recognize, rewrite, delete, deselect
    }

    private struct SelectionCommand {
        let generation: UInt64
        let indices: [Int]
        let action: SelectionAction
    }

    private func selectionMenu() -> NSMenu? {
        guard session.active, !session.sensitive, !isDrawing, !mathEditor.isOpen, !IsSecureEventInputEnabled(),
              !selectedStrokes.isEmpty, selectedStrokeGeneration == session.generation else { return nil }
        let menu = NSMenu()
        func add(_ title: String, _ action: SelectionAction) {
            let item = menu.addItem(withTitle: title, action: #selector(selectionPressed(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = SelectionCommand(generation: session.generation, indices: selectedStrokes, action: action)
        }
        if candidateGeneration == session.generation, let text = candidates.first {
            let heading = menu.addItem(withTitle: String(text.prefix(64)), action: nil, keyEquivalent: "")
            heading.isEnabled = false
            if FormulaEdit(text, generation: session.generation, indices: selectedStrokes,
                           outputType: preferences.outputType, returnMode: preferences.mathEditorReturn) != nil {
                add("Edit formula…", .edit(text, nil))
                if !FormulaEdit.isMixed(text, outputType: preferences.outputType) {
                    for wrap in FormulaEdit.Wrap.allCases {
                        add(wrap.rawValue + "…", .edit(text, wrap))
                    }
                }
            }
            if !FormulaEdit.isMixed(text, outputType: preferences.outputType) {
                add("Redraw as handwriting", .redraw(text))
            }
        } else { add("Recognize selection", .recognize) }
        menu.addItem(.separator())
        add("Rewrite by hand", .rewrite)
        add("Delete selection", .delete)
        add("Deselect", .deselect)
        return menu
    }

    // A menu can outlive the selection or the IMK session. Never route a
    // stale command through the whole-sheet insertion path.
    @objc private func selectionPressed(_ sender: NSMenuItem) {
        guard let command = sender.representedObject as? SelectionCommand,
              session.active, !session.sensitive, !isDrawing, !mathEditor.isOpen, !IsSecureEventInputEnabled(),
              session.generation == command.generation, selectedStrokeGeneration == command.generation,
              !selectedStrokes.isEmpty, selectedStrokes == command.indices else { return }
        switch command.action {
        case .edit(let text, let wrap): editCandidate(text, wrap: wrap)
        case .redraw(let text):
            guard candidateGeneration == command.generation, candidates.contains(text) else { return }
            replaceSelectedInk(with: text, generation: command.generation)
        case .recognize: recognize()
        case .deselect: panel?.clearSelection()
        case .rewrite, .delete:
            guard deleteSelectedInk() else { return }
            panel?.clearSelection()
            if case .rewrite = command.action { panel?.showStatus("Write in the gap. Undo restores the original ink.") }
        }
    }

    private func beginSelectionDrag() -> Bool {
        guard session.active, !session.sensitive, !isDrawing, !IsSecureEventInputEnabled(),
              !selectedStrokes.isEmpty, selectedStrokeGeneration == session.generation else { return false }
        cancelPaste(); pending?.cancel(); isDrawing = true; session.beginStroke()
        selectedStrokeGeneration = session.generation; invalidateCandidates()
        return true
    }
    private func finishSelectionDrag(_ transform: CGAffineTransform) {
        isDrawing = false
        guard let panel, let generation = selectedStrokeGeneration, !IsSecureEventInputEnabled() else { return }
        let resizing = transform.a != 1
        if session.transformSelection(indices: selectedStrokes, expectedGeneration: generation, by: transform,
                                      width: Double(panel.paperSize.width), height: Double(panel.paperSize.height)) {
            pendingLassoStroke = nil; selectedStrokeGeneration = session.generation
            panel.transformSelectionOutline(by: transform)
            panel.update(strokes: session.strokes)
            panel.showStatus(resizing ? "Ink resized. Undo restores its size." : "Ink moved. Undo restores its position.")
        } else if resizing || hypot(transform.tx, transform.ty) >= 1 {
            panel.showStatus("Keep the selected ink inside the sheet.")
        }
        scheduleRecognition()
    }
    private func cancelInkSelection() {
        guard !selectedStrokes.isEmpty else { return }
        selectedStrokes = []; selectedStrokeGeneration = nil; pendingLassoStroke = nil; cancelPaste(); pending?.cancel()
        session.beginStroke(); invalidateCandidates(); scheduleRecognition()
    }
    private func deleteSelectedInk() -> Bool {
        guard session.active, !session.sensitive, !isDrawing, !IsSecureEventInputEnabled(),
              let generation = selectedStrokeGeneration, !selectedStrokes.isEmpty,
              session.deleteSelection(indices: selectedStrokes, expectedGeneration: generation) else { return false }
        selectedStrokes = []; selectedStrokeGeneration = nil; pendingLassoStroke = nil; cancelPaste(); pending?.cancel()
        invalidateCandidates(); panel?.update(strokes: session.strokes)
        panel?.showStatus("Selected ink deleted. Undo restores it.")
        scheduleRecognition()
        return true
    }
    private func editCandidate(_ candidate: String, wrap: FormulaEdit.Wrap? = nil) {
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
        mathEditor.open(latex: wrap?.apply(edit.latex) ?? edit.latex, mode: edit.mode) { [weak self] edited, mathml, strokes in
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
        if !selectedStrokes.isEmpty { replaceSelectedInk(with: text, generation: generation); return }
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
        selectedStrokes = []; selectedStrokeGeneration = nil; pendingLassoStroke = nil; panel.clearSelection(); invalidateCandidates()
        panel.update(strokes: session.strokes); panel.showStatus("Ink replaced. Undo restores it.")
        scheduleRecognition()
        return true
    }

    private func insertSeparator(_ text: String) {
        guard session.active, !session.sensitive, !isDrawing, !mathEditor.isOpen,
              !IsSecureEventInputEnabled(), let target = client() else { return }
        // Insert a literal separator. A Return key event could submit a form.
        target.insertText(text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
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

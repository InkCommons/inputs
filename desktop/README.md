# Desktop input methods

The goal is a system input method, not clipboard-based text injection. The platform adapters must commit only to their active input client and discard pending recognition when that client changes. They must not send captured ink to a service.

## macOS: development prototype

`macos/` contains an InputMethodKit adapter with an AppKit handwriting panel and the existing InkCommons WebAssembly recognizer hosted in a WebKit view. A click on a candidate calls the active input client's `insertText`. A revision guard prevents an older recognition result from being inserted after ink or focus changes. The panel includes a scrollable writing sheet, undo, clear and space controls below it, a backspace control, and settings for automatic recognition, auto-advance, trailing space and paper. It uses the same 72 InkCommons Core rulings as Android. Use the macOS input menu to switch input sources.

The input type menu offers Auto, Text, Number, Alphanumeric, Inline math and Formula. Formula uses a separate experimental recognizer and inserts LaTeX; choose a compatible target application. Inline math is linear text, not a structured formula. The selected type is remembered. The auto-space option applies only to Auto and Text. Additional model files are downloaded the first time the mathematical modes are used.

For standalone Formula mode, **Formula insertion** selects raw LaTeX (the default), `$…$` or `$$…$$`. Mixed text and formula suggestions retain their own inline delimiters. This setting changes the inserted text, not the rendered suggestion.

When available, mathematical suggestions are shown using the recognizer's MathML. **Render formulas in suggestions** is enabled by default and can be disabled in settings to show the original LaTeX. The displayed form never changes the inserted text. The display is local, with scripts and network loading disabled. Command-Z or Control-Z requests undo of the last pending stroke; when there is no ink, the key is passed to the target application. Actual shortcut routing depends on the macOS client and should be tested there.

On macOS, hold a Formula suggestion or a reading containing one `$…$` expression to open **Edit formula**. Use the on-screen keyboard or turn on **Show and edit LaTeX source**. **After editing a formula** defaults to **Return to suggestions**. In Formula mode, **Redraw as handwriting** replaces the page in one undoable step. Unsupported formulas leave the ink intact. The editor uses bundled MathLive 0.111.4 and InkCommons Cursive assets. See `macos/MathEditor/vendor/` for licenses and Cursive revisions.

To correct part of a formula, choose **Select** and drag a rectangle over the ink. The highlighted whole strokes determine the suggestions. Hold a suggestion to open **Edit formula**. In Auto and Inline math this also accepts a single reading without `$` delimiters. With **Return to suggestions**, tap the corrected reading to replace only the selected strokes. With **Redraw as handwriting**, **Use formula** replaces them directly. A reading with surrounding prose can be edited and copied, but cannot be redrawn over the selection. **Undo stroke** restores the original ink. Choose **Select** again to return to writing without replacing anything. A new selection invalidates an open edit.

**Enable physical keyboard** can interrupt the input session. Wait for the focus confirmation before typing. Keys may reach the document if focus changes. After a session change the editor keeps the formula visible and refuses to apply it. **Copy LaTeX** lets you recover the source.

Auto may prioritize a mixed text and LaTeX candidate when it detects a stacked fraction on one line. The plain text reading remains available as an alternative. The segmentation and recognition are experimental and may miss or misread handwritten expressions. The panel can be resized in both dimensions; the baseline and existing coordinates remain fixed. Settings can remember or reset the window frame.

Settings offers **Export InkML…** to save the current strokes in a user-selected file. The export contains the captured coordinates, time and pressure when present, without a truth transcription. The system save dialog may change the active input session; choosing a synchronized folder can synchronize the exported file.

Guide size changes the ruling's intended lowercase height using Fine, Standard or Large, while preserving the baseline. It changes the background only and does not scale or move captured handwriting.

While writing continues, previous suggestions remain visible but dimmed and cannot be inserted; the next completed recognition replaces them. Clearing ink or changing the input field clears the suggestions. Linux follows the same rule.

On macOS, auto-advance waits for a brief pause and moves the sheet near the right edge by up to 80% of its visible width, leaving the end of the previous ink near the left edge; a new stroke or manual navigation cancels a pending move. After a sheet movement, a visible message asks the user to wait 0.7 seconds; a gesture started during this interval must be started again. Navigation currently assumes left-to-right writing. Right-to-left sheet navigation and recognition are not implemented. Supporting them would require a right-edge starting position, leftward extension without moving existing ink, mirrored controls and edge behavior, preservation of stroke order, and a separately validated recognizer for each target language and mixed-direction text.

The prototype was compiled and registered as an input source on macOS 26.6.2. The recognizer was exercised using generated ink. In TextEdit, a user confirmed insertion of two successive recognized words with an intervening space and reported that the controls worked. A user also confirmed that the guide-size setting can produce suitable Seyès squares. The retained-reading behavior still needs an interactive check. Other applications, focus transitions, password fields, accessibility, and different macOS versions are not yet validated. It remains an experimental prototype; do not use it for sensitive text.

Build on macOS with Xcode command-line tools:

```sh
desktop/macos/test.sh
desktop/macos/build.sh
```

The build is an ad-hoc signed application under `desktop/macos/build/`. It does not install or select an input source. Run `desktop/macos/smoke.sh` for an additional network-dependent recognition test using generated ink; the fixture provenance is documented alongside the file.

The engine and model are downloaded at startup from the public InkCommons demo and Hugging Face, as in the Android prototype. Ink is submitted to the recognizer inside WebKit, not intentionally sent to these servers; remote code and model versions are not pinned. The local HTTP listener binds only to loopback and serves fixed static files, never ink. This is not a security-audited or offline package.

## Linux: IBus development prototype

`linux/inkcommons_ibus.py` dynamically registers an IBus engine for the current IBus session. It uses a GTK writing panel and the same recognizer in WebKitGTK. IBus focus changes and ink revisions invalidate pending results; password and PIN purposes reported by IBus hide the panel and clear its ink. Ordinary physical key events pass through. The GTK window requests non-activating behavior, which needs validation under real window managers and Wayland compositors.

The adapter has been exercised in an isolated D-Bus/IBus and Xvfb session. With generated ink and a simulated candidate selection, the IBus client received `bonjour`. This is not yet a real desktop, stylus, accessibility or secure-field test. Test dependencies on Debian include `ibus`, `python3-gi`, `python3-gi-cairo`, `gir1.2-ibus-1.0`, `gir1.2-gtk-3.0`, `gir1.2-webkit2-4.1` and `xvfb`. Run:

```sh
/usr/bin/python3 -m unittest discover -s desktop/linux -p 'test_*.py'
desktop/linux/integration-test.sh  # network-dependent, isolated session, synthetic ink
```

The specific sandboxed CI-style host used for development lacked system WebKitGTK. The integration test there used temporarily extracted packages, an isolated mount namespace and WebKit's sandbox disabled inside that test namespace. It did not alter system packages. This is not evidence that the packaged application or its sandbox works on a normal desktop. The IBus service is not installed or selected automatically. Do not use the prototype for real or sensitive text.

## Windows

A Windows adapter is not implemented. It needs a Text Services Framework text service and an independently tested native writing panel. In particular it must manage the focused text context, reject stale results, respect protected fields, and be tested in both desktop and modern applications. A cross-platform UI alone cannot supply these guarantees.

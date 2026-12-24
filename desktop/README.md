# Desktop input methods

The goal is a system input method, not clipboard-based text injection. The platform adapters must commit only to their active input client and discard pending recognition when that client changes. They must not send captured ink to a service.

## macOS: development prototype

`macos/` contains an InputMethodKit adapter with an AppKit handwriting panel and the existing InkCommons WebAssembly recognizer hosted in a WebKit view. A click on a candidate calls the active input client's `insertText`. A revision guard prevents an older recognition result from being inserted after ink or focus changes. The panel includes a scrollable writing sheet, undo, clear and space controls below it, a backspace control, and settings for automatic recognition, auto-advance, trailing space and paper. It uses the same 72 InkCommons Core rulings as Android. Use the macOS input menu to switch input sources.

Tap **↵** next to **Space** to insert a line break in the active document. To finish a handwritten line, choose its suggestion first, then tap **↵**. The key leaves pending ink and suggestions in place. It inserts a line feed directly, so a single-line field may ignore it. It does not simulate pressing Return.

The eraser removes whole strokes touched by a gesture, including dots; select the pen to write again. Hold the eraser to choose **One gesture** or **Stay active**. The one-gesture option is also available in settings. On macOS, **Undo stroke** restores all strokes erased in one gesture.

Formula mode requests up to 16 candidate readings and removes duplicate LaTeX strings. The engine can return fewer; drag or scroll horizontally to see and select further suggestions. Reaching the end does not generate additional readings.

The input type menu offers Auto, Text, Number, Alphanumeric, Inline math and Formula. Formula uses a separate experimental recognizer and inserts LaTeX; choose a compatible target application. Inline math is linear text, not a structured formula. The selected type is remembered. The auto-space option applies only to Auto and Text. Additional model files are downloaded the first time the mathematical modes are used.

For standalone Formula mode, **Formula insertion** selects raw LaTeX (the default), `$…$` or `$$…$$`. Mixed text and formula suggestions retain their own inline delimiters. This setting changes the inserted text, not the rendered suggestion.

When available, mathematical suggestions are shown using the recognizer's MathML. **Render formulas in suggestions** is enabled by default and can be disabled in settings to show the original LaTeX. The displayed form never changes the inserted text. The display is local, with scripts and network loading disabled. Use **Undo stroke** to undo the last pending stroke. Control-Z has also been confirmed to undo ink in TextEdit, though shortcut routing may vary by client. In TextEdit, Command-Z undoes the document instead of the ink.

Auto may prioritize a mixed text and LaTeX candidate when it detects a stacked fraction on one line. The plain text reading remains available as an alternative. The segmentation and recognition are experimental and may miss or misread handwritten expressions. The panel can be resized in both dimensions; the baseline and existing coordinates remain fixed. Settings can remember or reset the window frame.

Settings offers **Export InkML…** to save the current strokes in a user-selected file. The export contains the captured coordinates, time and pressure when present, without a truth transcription. The system save dialog may change the active input session; choosing a synchronized folder can synchronize the exported file.

Guide size changes the ruling's intended lowercase height using Fine, Standard or Large, while preserving the baseline. It changes the background only and does not scale or move captured handwriting.

On macOS, **Suggestion size** offers Standard, Large and Extra large for both text and rendered formulas. The setting is remembered and increases the height reserved for the suggestion strip, leaving less vertical space for the writing sheet.

An experimental macOS formula editor opens on a long press of a Formula suggestion or a mixed suggestion containing one `$…$` formula. It uses the bundled MathLive 0.111.4 and its virtual keyboard locally. **Show and edit LaTeX source** displays a source view synchronized with the formula. In **After editing a formula**, choose **Return to suggestions** to offer the edited result as a suggestion, or **Redraw as handwriting** to replace a Formula-mode page with editable synthetic strokes centered in the visible sheet. Unsupported formulas leave the original page intact; Undo restores it after a redraw. Redrawing mixed text and maths is not yet supported. If the writing session changes while editing, the editor keeps the formula visible and refuses to return it. **Copy LaTeX** explicitly copies the current source for recovery. Direct insertion from the editor is not implemented. MathLive and InkCommons Cursive licence and revision information are included in `desktop/macos/MathEditor/vendor/`.

To correct part of a formula on macOS, choose **Select strokes**, drag around the part, then hold the desired suggestion to open **Edit formula**. With **Return to suggestions**, tap the corrected reading to replace the selection. With **Redraw as handwriting**, accepting replaces just the selected strokes in one undoable step. In Auto and Inline Math, holding a reading of selected ink also works for an undelimited symbol. A reading with surrounding prose returns to suggestions for copying. Select only the formula to redraw it. Cancelling leaves the ink alone. Changing the selection or the writing session invalidates an open edit.

Use the on-screen math keyboard, or explicitly choose **Enable physical keyboard** and wait for the focus confirmation before typing. Losing focus can send keys to the document behind the editor. Enabling the physical keyboard can interrupt the writing session; the editor refuses to return a result to an invalidated session, and **Copy LaTeX** provides an explicit fallback. This focus behavior needs interactive qualification in real input clients before release.

On macOS, **Paste** inserts clipboard text, LaTeX or a local `.inkml` file into the writing sheet. The sheet also accepts a copy drag of those types at the drop location while its input session remains active; cross-application focus changes still need qualification. Text and formulas are generated locally as editable strokes; in Auto, `$…$`, fractions, roots, powers and slash expressions are treated as formulas. Choose Text or Formula explicitly for ambiguous input. The text generator accepts at most 512 UTF-8 bytes at once. InkML import accepts flat absolute X/Y traces, with optional millisecond T and normalized F channels; unsupported encodings or channels are rejected without changing the sheet. Undo restores the previous page. The **Copy** icon offers InkML for the ink or text/LaTeX for any current suggestion. The panel cannot reliably intercept ⌘V from another application, so use **Paste**; the normal ⌘V remains with that application. Clipboard and drag contents are read only in response to the explicit action and are processed locally.

On macOS, **Select** lets you drag a rectangle around part of the ink. The recognizer reads the whole strokes touched by the rectangle; choosing a suggestion replaces those strokes with locally generated handwriting, leaving the other strokes in place. Choose **Eraser** to delete the selected strokes instead. **Undo stroke** restores the original ink after either action. Choose **Pen** to return to writing. This is experimental: a rectangle crossing a long stroke selects the entire stroke, and generated ink may not match the original handwriting style.

Drag a corner handle to resize the selected strokes together. The opposite corner stays fixed and the proportions stay the same. Drag the interior to move the selection. Both the rectangle and the lasso show the full extent of the selected strokes. Return to the starting point before lifting the pen to cancel. A change that would put ink outside the sheet is rejected. Undo and redo apply to the entire drag.

Touch outside a selection to deselect and return to the pen. This contact leaves no ink, even if you drag back across the selection. Lift the pen and touch again to write.

Double-click or double-tap inside a selection to open its actions. **Edit formula…** and **Redraw as handwriting** use the first compatible reading shown at the top of the menu. Hold a different suggestion to edit that reading. **Rewrite by hand** clears just the selection and returns to the pen. Undo new strokes first, then undo the removal to recover the original. Dragging moves the selection without opening the menu.

For a formula, the selection menu can also open a **Square root**, **Fraction**, **Power** or **Subscript** in the editor. The selected reading becomes the radicand, numerator or base. Edit the initial denominator (1), exponent (2) or index (1) before accepting. A reading containing surrounding prose does not offer these actions.

**Editing gestures on macOS**

Open **Settings → Gesture demos…** for seven offline InkML examples. Select one to watch the orange pen. Choose **Replay** to repeat the animation or draw directly on the practice surface. Every attempt starts from the same synthetic ink. The practice surface uses a temporary session and leaves your sheet, history and gesture preferences alone. With Reduce Motion, press **Replay** to start.

The panel tests replay each demo through the writing sheet’s gesture handler, first with the original InkML channels and again with synthetic pressure. They check the affected strokes and coordinates, then undo and redo the edit. For the loop they check the selection before deleting it.

Under **Settings → Gestures…**, hover over a gesture or highlight it with the arrow keys to preview the pen movement. The three **Practice spacing** commands open the corresponding exercise. **Make room** uses a pointed peak (∧), **Close gap** uses a flat bridge (⎴) and **Add space** uses a downward stroke (↓). Practice never enables spacing. Reduce Motion keeps the preview still until you open the exercise and choose **Replay**.

Enable individual gestures under **Settings → Gestures…** to use them on the writing sheet. [Play the synthetic InkML examples](https://inkcommons.github.io/inputs/#gestures) to see a short scratch, an oblique zigzag, a vertical scratch and a selection loop, or to try the spacing gestures.

- **Scratch out ink** — cross the target three times in a narrow band without lifting the pen. For a wider zigzag, use five or more passes. Horizontal, vertical and diagonal sweeps work. The scratch removes whole strokes it touches. A miss remains ink. **Undo stroke** restores the erased strokes together.
- **Circle ink to select** — draw a generous closed loop around whole strokes. Drag inside the frame to move them, double-tap inside for actions or tap the eraser to delete them. Touch outside the frame to deselect. **Undo stroke** immediately after circling recovers the loop as handwriting.
- **Make room** — draw a small caret (∧) in either direction without lifting to open at least 40 points. Keep its peak in the gap. Its feet can extend slightly past the edges.
- **Close gap** — draw a broad flat-topped bridge across most of the gap to pull the right side back to an eight-point gap.
- **Add space** — draw a straight downward stroke to add 24 points. Leave this off to write absolute values and norms.

These three spacing gestures are independent and off by default. If you previously enabled **Spacing gestures**, only **Make room** and **Close gap** carry over. A cut through existing ink or a move beyond the paper stays ordinary ink.

The two curved arrows undo and redo entire edits on the current tab. The last 128 undone edits are available to redo. Drawing or making another edit starts a new branch. **Clear ink** clears both histories. Switching tabs keeps separate histories until the input session ends. When the application forwards them, Control-Z or Command-Z undo, and adding Shift redoes. Use the arrows if the application handles shortcuts itself.

Dragging InkML files onto the sheet or choosing InkCommons Handwriting with **Open With** opens each file in its own tab beside the original writing sheet. Select a tab to switch pages. Files are read locally and are not overwritten. If no suitable input session is active, select a non-sensitive text field first. Imported pages remain available only for that input session. The importer supports a subset of InkML; unsupported files are rejected rather than silently converted.

While writing continues, previous suggestions remain visible but dimmed and cannot be inserted; the next completed recognition replaces them. Clearing ink or changing the input field clears the suggestions. Linux follows the same rule.

On macOS, auto-advance waits for a brief pause and moves the sheet near the right edge by up to 80% of its visible width, leaving the end of the previous ink near the left edge; a new stroke or manual navigation cancels a pending move. After a sheet movement, a visible message asks the user to wait 0.7 seconds; a gesture started during this interval must be started again. Navigation currently assumes left-to-right writing. Right-to-left sheet navigation and recognition are not implemented. Supporting them would require a right-edge starting position, leftward extension without moving existing ink, mirrored controls and edge behavior, preservation of stroke order, and a separately validated recognizer for each target language and mixed-direction text.

The prototype was compiled and registered as an input source on macOS 26.6.2. The recognizer was exercised using generated ink. In TextEdit, a user confirmed insertion of two successive recognized words with an intervening space and reported that the controls worked. A user also confirmed that the guide-size setting can produce suitable Seyès squares. The retained-reading behavior still needs an interactive check. Other applications, focus transitions, password fields, accessibility, and different macOS versions are not yet validated. It remains an experimental prototype; do not use it for sensitive text.

Build on macOS with Xcode command-line tools:

```sh
desktop/macos/test.sh
desktop/macos/build.sh
```

The build is an ad-hoc signed application under `desktop/macos/build/`. It does not install or select an input source. Run `desktop/macos/smoke.sh` for an additional network-dependent recognition test using generated ink; the fixture provenance is documented alongside the file.

When updating a development build, save pending ink and select a regular keyboard layout before stopping InkCommons. Once the installed bundle is ready, run `open -g "$HOME/Library/Input Methods/InkCommons Handwriting.app"`, select InkCommons again and refocus a text field. Avoid the `-j` option, which launches the app hidden. Check that exactly one writing panel appears and that switching between two text fields retires the previous panel. A running process and a selected source alone do not verify visibility.

For private testing with a trusted local reader, set `INKCOMMONS_RECOGNIZER_DIR` to a separate directory containing compatible `model.js`, `math.mjs`, `recognizer.mjs`, `math.wasm` and `recognizer.wasm` files before running the build or smoke test. These files are executable code. The build uses the repository worker and changes its model import to the local module. The reader can still download weights. Leave the variable unset for the public reader. Do not redistribute private builds.

### Experimental systems of equations (macOS)

In **Formula (LaTeX)**, draw one left brace and two to six well-separated equations. With **Render formulas in suggestions** enabled, the keyboard shows one stacked suggestion. The number beside ↕ tells you how many rows it contains. Drag vertically to review the rows without moving the writing sheet. Tap to insert one LaTeX `cases` block, or use **Copy suggestion** to copy it. The formula delimiter preference applies once to the whole block. As with other formulas, a stroke selection targets an ink replacement instead of document insertion.

This is an opt-in development build. Use a separate, trusted [demo directory](https://github.com/InkCommons/inkcommons.github.io/tree/9495dcbc591d280206195f447f27841ebb3300c8/recognition/demo) containing the five reader files above plus `system-rows.mjs`, `math-279.wasm` and `notices.txt`. Staging verifies both additional code hashes and bundles the notices. The optional module is separate from the ordinary `math.wasm`. A missing reading or runtime failure falls back to the ordinary reader. Auto and the other modes keep their existing readers.

From the Inputs root, run the network smoke test with synthetic ink before considering installation:

```sh
INKCOMMONS_RECOGNIZER_DIR=/path/to/recognition/demo \
INKCOMMONS_BUILD_DIR="$(mktemp -d)" \
INKCOMMONS_SYSTEMS_PREVIEW=1 sh desktop/macos/smoke.sh
```

This exercises the WKWebView bridge and sanitized system markup without registering an input method. Unset the preview variable and rebuild to remove the optional assets. This does not change an already installed keyboard.

The engine and model are downloaded at startup from the public InkCommons demo and Hugging Face, as in the Android prototype. Ink is submitted to the recognizer inside WebKit, not intentionally sent to these servers; remote code and model versions are not pinned. The local HTTP listener binds only to loopback and serves fixed static files, never ink. This is not a security-audited or offline package.

## Linux: Wayland and IBus development prototypes

On Wayland compositors that offer input-method-v2 and wlr-layer-shell, such as COSMIC and sway, `linux/inkcommons_wayland.py` becomes the session's input method while it runs. Its writing panel is a layer surface that never takes keyboard focus, and text is committed through the focused application's text-input-v3 support. Password and PIN fields hide the panel and clear its ink. The repository flake runs it for the current user without installing anything: `nix run github:InkCommons/inputs`. See [linux/DESIGN-WAYLAND.md](linux/DESIGN-WAYLAND.md) for the architecture and the GNOME, Plasma and X11 alternatives, and [linux/TEST-NIXOS.md](linux/TEST-NIXOS.md) for a manual test on a laptop. It has been tested only in a private headless sway session with synthetic pointer input.

`nix flake check` runs the Linux unit tests, the panel under Xvfb and that headless Wayland test. It uses synthetic input and no network.

`linux/inkcommons_ibus.py` dynamically registers an IBus engine for the current IBus session. It uses a GTK writing panel and the same recognizer in WebKitGTK. IBus focus changes and ink revisions invalidate pending results; password and PIN purposes reported by IBus hide the panel and clear its ink. Ordinary physical key events pass through. The GTK window requests non-activating behavior, which needs validation under real window managers and Wayland compositors.

The panel provides a stroke eraser and an optional **Once** setting to return to writing after one gesture. A long press opens the mode choice. **Undo stroke** restores all strokes erased in one gesture. The panel retains up to 128 erasures in memory and clears the history on focus changes or when the sheet is cleared. Linux is still an early prototype and its eraser needs interactive testing on a real desktop.

On Wayland, a handle on the panel's free edge resizes it and **⇅** moves it between the bottom and top edges. **⌄** minimizes the panel to a small **✎** tab that keeps the ink; the panel stays minimized in other fields until the tab is clicked.

**⚙** shows a settings row on the Linux panel, as on macOS: **Recognize automatically** (otherwise press **Recognize**) and **Space after a word**, which adds a space after a word candidate inserted at the end of the text, with no selection. Both are on by default. On Wayland, the end of the text is the end of what the application reports around the cursor, usually the current paragraph; when the application reports nothing, no space is added. With IBus the client must support surrounding text. The settings are saved with the panel size. The size and edge are kept in the user's configuration directory and restored at the next start.

**↵** next to **Space** inserts a line feed, as on macOS: it does not simulate Return, so a single-line field may ignore it, and pending ink and suggestions stay. **⌫**, at the end of the suggestion row, deletes the selection or the character before the cursor, including a letter with combining accents or an emoji sequence. On Wayland it deletes through the text the application reports around the cursor. At the start of a paragraph, or in an application that does not report its text, it presses BackSpace on a virtual keyboard that uses a copy of the seat's keymap, so the keyboard layout stays the same. With IBus it forwards a BackSpace key event.

The adapter has been exercised in an isolated D-Bus/IBus and Xvfb session. With generated ink and a simulated candidate selection, the IBus client received `bonjour`. This is not yet a real desktop, stylus, accessibility or secure-field test. Test dependencies on Debian include `ibus`, `python3-gi`, `python3-gi-cairo`, `gir1.2-ibus-1.0`, `gir1.2-gtk-3.0`, `gir1.2-webkit2-4.1` and `xvfb`. Run:

```sh
/usr/bin/python3 -m unittest discover -s desktop/linux -p 'test_*.py'
xvfb-run -a /usr/bin/python3 desktop/linux/tests/toolbar.py  # GTK with synthetic events and a stub WebView
desktop/linux/integration-test.sh  # network-dependent, isolated session, synthetic ink
```

The specific sandboxed CI-style host used for development lacked system WebKitGTK. The integration test there used temporarily extracted packages, an isolated mount namespace and WebKit's sandbox disabled inside that test namespace. It did not alter system packages. This is not evidence that the packaged application or its sandbox works on a normal desktop. The IBus service is not installed or selected automatically. Do not use the prototype for real or sensitive text.

## Windows

A Windows adapter is not implemented. It needs a Text Services Framework text service and an independently tested native writing panel. In particular it must manage the focused text context, reject stale results, respect protected fields, and be tested in both desktop and modern applications. A cross-platform UI alone cannot supply these guarantees.

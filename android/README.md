# Android handwriting input: experimental prototype

This debug-only prototype supplies a selectable Android input method. Its handwriting surface, controls and settings are native Kotlin views. It recognizes French handwriting on the device and inserts a result when the user taps a suggestion. The wide, centered Space button below the sheet inserts one space at the cursor. The ⌫ button deletes the selected text or the previous character. It is not a production keyboard. There are no normal letter keys or enter control yet; use the settings gear to return to another keyboard. Handwriting in password fields is disabled and a separate button offers a keyboard switch.

Settings offers Auto, Text, Number, Alphanumeric, Inline math and Formula input types. Formula uses a separate experimental recognizer and inserts LaTeX; choose a compatible target application. Inline math is linear text, not a structured formula. The selected type is remembered. The auto-space option applies only to Auto and Text. Additional model files are downloaded the first time the mathematical modes are used.

For standalone Formula mode, **Formula insertion** selects raw LaTeX (the default), `$…$` or `$$…$$`. Mixed text and formula suggestions retain their own inline delimiters. This setting changes the inserted text, not the rendered suggestion.

When available, mathematical suggestions are shown using the recognizer's MathML. **Render formulas in suggestions** is enabled by default and can be disabled in settings to show the original LaTeX. The displayed form never changes the inserted text. The display is local, with scripts and network loading disabled.

Auto may prioritize a mixed text and LaTeX candidate for a stacked fraction on one line; the plain reading is retained as an alternative. This segmentation is experimental and may miss or misread handwritten expressions. Settings also offers **Export ink as InkML…** through Android's file picker. It includes captured coordinates, time and pressure when present, without a truth transcription. The picker may change the active input session. Android's local-only request is advisory; the chosen provider may synchronize the file.

## Build and install

Requirements: Android SDK 36, a compatible JDK, Gradle 9.4.1 and Android Gradle Plugin 9.2.1. From `android/`, with `ANDROID_HOME` set:

```sh
gradle --no-daemon assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Open **InkCommons Inputs (prototype)**, enable **InkCommons handwriting (prototype)** in keyboard settings, then choose it. In the test field, write on the sheet. Tap Continue to move and extend it without losing ink, or Back to return to earlier strokes. The gear opens settings: auto-advance is initially off; recognition after a pause and adding a space after a single word are initially on. The extra space is added only at the end of a field without selected text, when the application reports the cursor context. The recognition preview is never inserted automatically. Tap the desired suggestion to insert it. Pending insertion is cancelled if the input field changes. Ink is cleared on insertion and when the focused field changes. To restore your regular keyboard, choose Switch keyboard in settings. Free-form editing of the recognition is not yet available inside this keyboard; choose an alternative or switch keyboards to edit inserted text. Do not use this experiment for sensitive text.

The Paper setting includes simple guides and the 72 rulings from InkCommons Core, including Seyès. Guide size offers Fine, Standard and Large: for rulings with a lowercase zone, it adjusts that zone's height while preserving the baseline. The bundled ruling definitions and geometry come from Core commit `6d768ce26049b9a8c68953a12b3f00f2bc58a5c8`; their MIT license is included in `app/src/main/assets/RULINGS-LICENSE.txt`. Paper and guide size only change the background, not the captured ink.

When writing continues, the previous suggestions stay visible but dimmed and cannot be inserted. New suggestions become available after recognition completes. Clearing the ink or changing input fields clears the suggestions.

When auto-advance is enabled, the sheet waits for a short pause and moves near the right edge by up to 80% of its visible width, leaving the end of the previous ink near the left edge. A new stroke or manual navigation cancels a pending move. After a sheet movement, a visible message asks the user to wait 0.7 seconds; a gesture started during this interval must be started again. Automatic and manual sheet navigation currently assume left-to-right writing; right-to-left input is not implemented.

## Network and limitations

An internal WebView runs the existing recognition worker; the interface and drawing are native Kotlin. At runtime the app downloads a JavaScript recognition wrapper and Wasm engine from the public InkCommons demo, and model files from Hugging Face. Recognition runs on-device and the current prototype does not intentionally send ink to those services; they receive download requests. The remote code is not pinned, and this prototype has not had a security audit. It requires internet at startup and must not be used for confidential input. There is no telemetry or automatic ink saving; an explicit InkML export writes to the user-selected destination. Do not treat this as an offline, reproducible, or production-ready package.

The prototype has been built on the Mac SDK and checked on a connected Pixel. A user confirmed that the centered Space bar is fully visible and leaves enough room to write on that device. Device-specific compatibility, password-field handling, interruptions, correct insertion and accessibility still require broader testing. No model was trained or promoted for this application.

In landscape, the input view avoids Android's full-screen extract mode, uses a shorter height and places the reading beside the sheet. Test actual device orientations and window sizes; the layout depends on the space Android gives the input method.

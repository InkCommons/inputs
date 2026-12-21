# Android handwriting input: experimental prototype

This debug-only prototype supplies a selectable Android input method. It embeds the browser sheet, recognizes French handwriting on the device and inserts a result when the user taps a suggestion. The Space button inserts one space at the cursor. The ⌫ button deletes the selected text or the previous character. It is not a production keyboard. There are no normal letter keys or enter control yet; use the settings gear to return to another keyboard. Handwriting in password fields is disabled and a separate button offers a keyboard switch.

## Build and install

Requirements: Android SDK 36, a compatible JDK, Gradle 9.4.1 and Android Gradle Plugin 9.2.1. From `android/`, with `ANDROID_HOME` set:

```sh
gradle --no-daemon assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Open **InkCommons Inputs (prototype)**, enable **InkCommons handwriting (prototype)** in keyboard settings, then choose it. In the test field, write on the sheet. Tap Continue to move and extend it without losing ink, or Back to return to earlier strokes. The gear opens settings: auto-advance is initially off; recognition after a pause and adding a space after a single word are initially on. The extra space is added only at the end of a field without selected text, when the application reports the cursor context. The recognition preview is never inserted automatically. Tap the desired suggestion to insert it. Pending insertion is cancelled if the input field changes. Ink is cleared on insertion and when the focused field changes. To restore your regular keyboard, choose Switch keyboard in settings. Free-form editing of the recognition is not yet available inside this keyboard; choose an alternative or switch keyboards to edit inserted text. Do not use this experiment for sensitive text.

## Network and limitations

The embedded page and drawing code are packaged with the app. At runtime the app downloads a JavaScript recognition wrapper and Wasm engine from the public InkCommons demo, and model files from Hugging Face. Recognition runs on-device and the current prototype does not intentionally send ink to those services; they receive download requests. The remote code is not pinned, and this prototype has not had a security audit. It requires internet at startup and must not be used for confidential input. No telemetry or ink saving is implemented in this repository. Do not treat this as an offline, reproducible, or production-ready package.

The prototype has been built on the Mac SDK and checked on a connected Pixel; device-specific compatibility, password-field handling, interruptions, correct insertion and accessibility still require broader testing. No model was trained or promoted for this application.

In landscape, the input view avoids Android's full-screen extract mode, uses a shorter height and places the reading beside the sheet. Test actual device orientations and window sizes; the layout depends on the space Android gives the input method.

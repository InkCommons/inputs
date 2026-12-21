# Desktop input methods

The goal is a system input method, not clipboard-based text injection. The platform adapters must commit only to their active input client and discard pending recognition when that client changes. They must not send captured ink to a service.

## macOS: development prototype

`macos/` contains an InputMethodKit adapter with an AppKit handwriting panel and the existing InkCommons WebAssembly recognizer hosted in a WebKit view. A click on a candidate calls the active input client's `insertText`. A revision guard prevents an older recognition result from being inserted after ink or focus changes. Physical keyboard events are not intercepted. The panel includes a scrollable writing sheet, undo, clear and space controls below it, a backspace control, and settings for automatic recognition, auto-advance, trailing space and paper. It uses the same 72 InkCommons Core rulings as Android. Use the macOS input menu to switch input sources.

The prototype was compiled and registered as an input source on macOS 26.6.2. The recognizer was exercised using generated ink. In TextEdit, a user confirmed insertion of two successive recognized words with an intervening space and reported that the controls worked. Other applications, focus transitions, password fields, accessibility, and different macOS versions are not yet validated. It remains an experimental prototype; do not use it for sensitive text.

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

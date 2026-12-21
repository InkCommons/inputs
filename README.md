# InkCommons Inputs

Handwriting input prototypes for phones and computers. Write at a comfortable size, use Continue to move and extend the sheet without losing ink, then review recognition before using the text.

## Browser prototype

Run `npx --yes serve .` in this directory (or use another static HTTP server), then open `/prototype/`. A phone must be able to reach the server over the local network. Copying requires HTTPS or localhost; otherwise the recognized text can be selected and copied manually.

At startup the prototype downloads the public InkCommons demo engine and model from inkcommons.github.io and Hugging Face. Recognition runs in the browser; this prototype does not send ink to those services. The services can see the download request. Internet access is currently required. The demo engine may change, so this is not yet a reproducible release. Ink and recognized text are not saved and are lost on reload; preferences are stored locally when browser storage is available.

## Android prototype

The experimental input method in `android/` provides a native Kotlin writing surface and uses the existing recognition engine. See [android/README.md](android/README.md) for build, installation, privacy and limitations. It is not a production keyboard.

![Android prototype showing the synthetic word bonjour on Seyès paper](docs/screenshots/android-kotlin-synthetic.png)

The screenshot shows an earlier Android layout, before the Space button moved below the sheet. It was captured on a Pixel using the generated `ecole-bonjour` fixture from [InkCommons Recognition](https://github.com/InkCommons/recognition/blob/ca27cf7a3e54502308ba87225b5e4c3daf58a3ea/eval/fixtures/ecole-bonjour.inkml) (InkCommons Cursive 0.1.0, seed 7); it contains no contributor handwriting. The system status icons were temporarily hidden for the capture.

## Desktop prototypes

Work on native system input methods for macOS, Linux and Windows is tracked in [desktop/README.md](desktop/README.md). The macOS InputMethodKit and Linux IBus adapters are early development prototypes; the Windows adapter is still to be implemented.

The recognition model is a research preview and must be checked by the user. Models and dependencies have their own licensing and provenance; do not promote new weights without validation and a pinned version.

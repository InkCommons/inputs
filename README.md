# InkCommons Inputs

Handwriting input prototypes for phones and computers. Write at a comfortable size, use Continue to move and extend the sheet without losing ink, then review recognition before using the text.

## Browser prototype

Run `npx --yes serve .` in this directory (or use another static HTTP server), then open `/prototype/`. A phone must be able to reach the server over the local network. Copying requires HTTPS or localhost; otherwise the recognized text can be selected and copied manually.

At startup the prototype downloads the public InkCommons demo engine and model from inkcommons.github.io and Hugging Face. Recognition runs in the browser; this prototype does not send ink to those services. The services can see the download request. Internet access is currently required. The demo engine may change, so this is not yet a reproducible release. Ink and recognized text are not saved and are lost on reload; preferences are stored locally when browser storage is available.

## Android prototype

The experimental input method in `android/` embeds the same sheet. See [android/README.md](android/README.md) for build, installation, privacy and limitations. It is not a production keyboard.

The recognition model is a research preview and must be checked by the user. Models and dependencies have their own licensing and provenance; do not promote new weights without validation and a pinned version.

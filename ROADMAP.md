# Handwriting keyboard roadmap

The next goal is to let writers change part of a formula with the pen while keeping the surrounding ink intact. This plan covers the writing sheet before insertion into the host application.

## Available today

The [macOS keyboard](desktop/README.md) supports whole-stroke selection, moving a selection, correcting a selected reading, undo and redo. The [gesture examples](https://inkcommons.github.io/inputs/#gestures) show scratch-out, lasso and spacing. The Mac menu and [web demo](https://inkcommons.github.io/recognition/demo/) preview the difference between making room (∧), closing a gap (a flat bridge) and adding space (↓). Spacing is opt-in.

The web demo and the standalone [browser prototype](README.md#browser-prototype) are separate clients. Track delivery and device checks per client. See the [Android](android/README.md) and [desktop](desktop/README.md) notes for current platform support.

## Next priorities

These three proposals are listed in suggested implementation order. Check each item when its interaction and device tests pass.

- [ ] **K1 · Resize selected ink.** Drag a corner handle to scale the selection around the opposite corner. Preserve proportions by default. Dragging the interior still moves the selection. Verify that resizing a fraction keeps the bar, numerator and denominator aligned, preserves timestamps and pressure, and leaves neighbouring strokes untouched.
- [ ] **K2 · Duplicate a selection.** Offer Duplicate in the selection menu and Option-drag on macOS. Leave the original in place, give the copy distinct stroke references and select it for further editing. Cancelling leaves no copy. One undo removes only the duplicate.
- [ ] **K3 · Select a mathematical symbol.** Double-tap an unselected symbol to select its strokes, including marks added later. Double-tapping inside an existing selection still opens its actions. Test a two-stroke plus next to an exponent. Use the current reading's stroke references and fall back to manual selection if the mapping is ambiguous or stale.

## Linux follow-ups

The Linux prototype has a Wayland input method for COSMIC and wlroots compositors and an IBus engine (see [desktop/linux/DESIGN-WAYLAND.md](desktop/linux/DESIGN-WAYLAND.md)). It offers writing, a stroke eraser, undo, space and candidate insertion. Its first goal is a real-desktop check on a laptop ([test steps](desktop/linux/TEST-NIXOS.md)). These macOS features are still missing on Linux:

- [ ] Confirm insertion, focus, protected fields and eraser in real applications on COSMIC, then on GNOME and Plasma.
- [ ] Input types: Auto, Text, Number, Alphanumeric, Inline math and Formula (LaTeX), with Formula insertion delimiters and rendered formula suggestions.
- [ ] **↵** line-break key next to Space, and a backspace key.
- [ ] Settings: automatic recognition, auto-advance, trailing space, paper and guide size, suggestion size, panel size and position.
- [ ] Scrollable sheet with Continue, as on the other clients.
- [ ] Paste of text, LaTeX and InkML; InkML export and copy.
- [ ] Editing gestures: scratch-out, lasso selection, move and resize, spacing gestures, undo/redo history, and the gesture demos.
- [ ] Draw pen pressure in the panel and check it with a pen tablet.
- [ ] A Plasma input-method-v1 front end, or an IBus Wayland setup, and a GNOME panel that cannot take focus.

## Further proposals

### Editing gestures

- [ ] Highlight the strokes a scratch-out would erase before pen-up. Cancelling the gesture must leave the ink intact.
- [ ] Spread two fingers in a gap to insert space and pinch to reduce it. Test how to distinguish spacing from viewport zoom, with a pen-only alternative.

### Formula correction

- [ ] Extend K3 to a fraction, radical or exponent. Let the writer see the proposed scope before confirming it.
- [ ] Show alternative readings next to the selected symbol without covering the writing area.
- [ ] Re-read only the affected region when the surrounding structure is stable. Compare against a full reading and fall back to it when grouping may have changed.

### Writing comfort

- [ ] Zoom and pan without changing exported coordinates.
- [ ] Make automatic scrolling follow the speed of writing. Keep manual navigation in control.
- [ ] Offer pen colour and width, and a partial eraser alongside whole-stroke erasing.
- [ ] Offer a left-handed layout and movable tool controls.

### History and recovery

- [ ] Show a visual history of edits on the current sheet.
- [ ] Investigate recovery after a screenshot or brief focus change. Require a verified return to the same non-sensitive field. Discard pending results on a target change and never insert automatically.
- [ ] Offer explicit local draft saving and deletion. Keep sensitive input out of drafts.
- [ ] Automate the [manual macOS update procedure](desktop/README.md#macos-development-prototype) with a verified backup and rollback. Check for exactly one visible panel after refocusing a test field without restarting the computer.

### Teaching and replay

- [ ] Replay the writer's own strokes with speed controls, pause and single stepping. Distinguish recorded timing from simulated timing.
- [ ] Export animated SVG and check that its final frame matches the sheet.
- [ ] Coordinate with PWO and Ardoisix on timed edits. Record moves, erasures and corrections against stable stroke identifiers so that seeking to a time restores the correct state.

### Recognition preferences

- [ ] Support a personal dictionary and preferred mathematical notation.
- [ ] Make learning from confirmed corrections optional, local and resettable.
- [ ] Compare contextual suggestions with the original ranking on text and formula examples. Use only context the writer has chosen to share.

## How to verify an edit

For each new gesture, publish a timed synthetic InkML example and replay that same example through the actual editing code. Compare the affected strokes and unchanged neighbours, then undo and redo the edit. Include a cancelled gesture and ordinary writing that must remain ink. Test the preview and the writing sheet separately. Record the platform, input device and implementation link when marking work complete.

## Related work

The [Recognition roadmap](https://github.com/InkCommons/inkcommons-recognition/blob/main/ROADMAP.md) tracks gesture classification and editor integration (M4.6 and M4.6b), local adaptation (M5.1), school replay (M5.3b), and mathematical stroke references and parsing (M8.2 and M8.9). The [formula editing proposal](https://github.com/InkCommons/inkcommons-recognition/blob/main/docs/adr/0036-formula-editing-gestures.md) describes how to map a reading back to the ink. Inputs tracks keyboard interactions and their device tests here.

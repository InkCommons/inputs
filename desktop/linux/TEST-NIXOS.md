# Trying the handwriting input method on a NixOS laptop

These steps are for a laptop running NixOS with the COSMIC desktop on Wayland, with no other input method (IBus or Fcitx) running. Nothing is installed system-wide and no setting is changed. The input method only lives while the command runs. See [DESIGN-WAYLAND.md](DESIGN-WAYLAND.md) for the reasons.

This is an experimental prototype. Do not use it for real or sensitive text.

## Start

Open a terminal **in the graphical session** (not over ssh), then run:

```sh
nix --extra-experimental-features 'nix-command flakes' run github:InkCommons/inputs
```

The first run downloads about 460 MiB of libraries (WebKitGTK, GTK) from the NixOS binary cache. When the terminal prints "InkCommons handwriting is the input method of this session", focus a text field. The handwriting panel then appears at the bottom of the screen. The first recognition downloads the public demo reader and model, as on Android and macOS.

For a known-good field, start the sample editor from a second terminal:

```sh
nix --extra-experimental-features 'nix-command flakes' run github:InkCommons/inputs#sample-editor
```

It has a multi-line area, a single-line field and a password field.

## What to check

Write with the touchpad or mouse (hold the button while drawing), or with a pen tablet if one is connected.

1. **Insertion.** In the sample editor, write a short word, wait for the suggestions (or press **Recognize**), click one. The word appears at the cursor followed by a space, and the sheet clears. **Space** inserts a space. In the middle of a text, or for a candidate such as `x+1`, no space is added.
2. **Focus.** Clicking or drawing on the panel must not take the focus from the text field: the cursor keeps blinking in the field and the panel stays visible. Pending ink must survive a click on the panel.
3. **Changing field.** With ink on the sheet, click another text field: the ink and suggestions are discarded and nothing is inserted into either field.
4. **Password field.** Focus the password field: the panel must disappear, and come back in an ordinary field.
5. **Eraser and undo.** Select the eraser, cross a stroke: it disappears. **Undo stroke** brings back everything erased in that gesture. **Once** returns to the pen after one gesture. A long press on the eraser opens the same choice.
6. **Other applications.** Repeat 1–3 in Firefox (a form field or the address bar), the COSMIC text editor and the COSMIC terminal. Note which ones receive text: applications must support the Wayland text-input-v3 protocol. Chromium-based applications need `--enable-wayland-ime --wayland-text-input-version=3`.
7. **Line break and backspace.** In the multi-line area, **↵** starts a new line without inserting pending ink. **⌫** deletes the character before the cursor, a selected range as a whole, and, at the start of a line, the line break (the two lines join). After using **⌫** at the start of a line, type on the physical keyboard: the layout (for example AZERTY) must be unchanged. In the password field neither key may do anything. Repeat **⌫** in Firefox and the COSMIC text editor.
8. **Panel position and size.** **⇅** moves the panel between the bottom and top edges when it covers the field. Drag the handle on the panel's free edge: away from the screen edge makes it taller, outwards makes it wider on both sides, and it cannot grow beyond the screen. Stop and restart the input method: the panel comes back on the same edge with the same size. Drawing still works after a resize. **⌄** shrinks the panel to a small **✎** tab without losing the ink; clicking another field keeps it minimized; clicking the tab brings the panel back at its size, and the text field keeps the focus throughout.
9. **Settings.** **⚙** shows two settings. With **Recognize automatically** off, suggestions only appear after **Recognize**. With **Space after a word** off, no space follows an inserted word. Opening the settings must not take the focus from the text field. Both settings are kept after a restart.
10. **Pen tablet (when one is connected).** Strokes should follow the pen tip. Pressure is recorded with the ink but not drawn; it is not yet visible in the panel.

Please note for each check: application, result, and anything unexpected (e.g. focus lost, panel not shown, text inserted twice).

If the terminal prints "Another input method is already active on this seat", stop IBus or Fcitx first, or skip the test.

## Stop and remove

- Stop: press **Ctrl+C** in the terminal that runs the input method, or close that terminal. The compositor releases the input method and the panel disappears; applications go back to plain keyboard input.
- Nothing remains in the system configuration or in your settings. The downloaded packages stay in the Nix store until the next garbage collection (`nix-collect-garbage`).

## Other desktops

- GNOME: GNOME Shell runs IBus itself. `nix run github:InkCommons/inputs#ibus` registers the engine in that IBus session (untested; the panel may take the focus when clicked).
- Plasma 6 and X11: see the table in [DESIGN-WAYLAND.md](DESIGN-WAYLAND.md).

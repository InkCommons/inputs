# Linux input method on Wayland: design note

Status: prototype, December 2026. Primary target: a laptop running NixOS with the COSMIC desktop (cosmic-comp, Smithay-based) on Wayland, a keyboard and a touchpad. GNOME, Plasma and X11 are secondary.

## Problem

A handwriting input method needs two things from the desktop:

1. a channel that commits text to the text field focused now, and that reports when that field loses focus or is a password field;
2. a writing panel that receives pointer and pen input **without taking keyboard focus**. If clicking the panel moved the focus, the text field would be deactivated, and the revision guard would correctly discard the pending ink. The panel would be unusable.

The existing IBus engine (`inkcommons_ibus.py`) solves 1 through IBus. For 2, it uses an ordinary GTK window that requests non-activating behaviour (`accept_focus = False`). It was only tested under Xvfb. On Wayland a client cannot position itself or refuse activation unless it uses a protocol made for that purpose.

## What the COSMIC compositor offers

A COSMIC 1.0 session (cosmic-comp 1.0.13) advertised these relevant globals to an ordinary client, as listed by `wayland-info`:

- `zwp_input_method_manager_v2` (input-method-unstable-v2), `zwp_text_input_manager_v3`, `zwp_virtual_keyboard_manager_v1`;
- `zwlr_layer_shell_v1` (wlr-layer-shell, version 5);
- `zwp_tablet_manager_v2` (pen tablets);
- no `zwp_input_method_v1`/`zwp_input_panel_v1`, so the Plasma path below does not apply.

The cosmic-comp source confirms the behaviour we rely on:

- `src/state.rs` creates `InputMethodManagerState` with the `client_not_sandboxed` filter: any unsandboxed client in the session may become the input method; there is no settings page to choose one.
- `src/input/mod.rs`, focus on pointer press: for a layer surface under the pointer, "Don't change keyboard focus if in input region of layer shell surface, but surface doesn't have keyboard interactivity."
- `src/shell/mod.rs` `map_layer`: a layer surface takes focus on map only when its keyboard interactivity is not `None`.

Protocol references:

- input-method-unstable-v2 (`protocol/input-method-unstable-v2.xml` in wlroots): `activate`/`deactivate`/`content_type` are double-buffered and applied by `done`; `commit_string` is applied by `commit(serial)`, where the serial is the number of `done` events received. Only one input method may exist per seat; a second one receives `unavailable`.
- text-input-unstable-v3 (wayland-protocols): "the text-input focus follows the keyboard focus". GTK 3/4 applications use it on Wayland when `GTK_IM_MODULE` is unset, and so does Firefox. Chromium-based applications need `--enable-wayland-ime --wayland-text-input-version=3`.
- wlr-layer-shell: with `keyboard_interactivity = none` "the compositor should never assign it the keyboard focus".

## Decision

On compositors that offer input-method-v2 and layer-shell (COSMIC, and wlroots compositors such as sway), `inkcommons_wayland.py` becomes the session's input method directly:

- `wayland_im.py` is a small pure-Python client for input-method-v2. It needs no compiled binding and only implements `commit_string`, `delete_surrounding_text` and `commit`. It treats the password and PIN purposes, as well as the hidden-text and sensitive-data hints, as protected. A batch that contains `activate` starts a new session even when the previous one was active, so ink never moves from one field to another. A commit waits until the client has answered the previous one: on the test laptop, a space committed immediately after a word was dropped by the GTK client. Text still queued when the field changes or becomes protected is discarded; a 250 ms fallback sends it to clients that never answer.
- **⌫** deletes the selection or the last grapheme cluster before the cursor with `delete_surrounding_text`, using the byte offsets of the last `surrounding_text`. A deletion waits for the client's answer to the previous commit, because it needs the updated text. GTK reports only the current paragraph, so at its start (cursor 0) the character before may be a line break that the protocol cannot reach. There, and for clients that report no text, the input method presses BackSpace on a `zwp_virtual_keyboard_v1` device. That device uses a copy of the keymap the seat sends to the input method's `wl_keyboard`, so applications never see another layout. **↵** commits a literal `\n`, as on macOS, rather than a Return key that could submit a form.
- The writing panel is a GTK 3 window turned into a layer surface by gtk-layer-shell. It is anchored to the bottom edge with keyboard mode `NONE` and the `TOP` layer. Clicks, touchpad and tablet input reach it; the focused text field keeps the keyboard and its text-input session. A ⇅ button moves the panel to the top edge, because layer surfaces cannot be dragged. They have no window frame either, so a handle on the free edge resizes the panel: it stays centered, and the handle sets its contents' size request, which the layer surface follows (`gtk_window_resize` has no effect there). The edge and size are saved in `$XDG_CONFIG_HOME/inkcommons-inputs/linux-panel.json` and restored, within the monitor, at the next start. **⌄** hides the sheet and leaves a small ✎ tab on the same layer surface; the recognizer's WebView stays mapped outside the sheet. **⚙** reveals an inline settings row rather than a popup menu, because a popup's grab could move the keyboard focus. The trailing space follows the macOS rule (a word candidate, no selection, cursor at the end of the text). It is added only when the last `surrounding_text` reflects every edit already sent.
- The recognizer and the session logic (`controller.py`, `session.py`) are shared with the IBus engine unchanged: same WebKitGTK worker, same pinned public reader URLs, same revision guard, eraser and undo.
- Pen pressure: GTK 3 on Wayland receives tablet-v2 events, and `WritingPanel.point()` records `Gdk.AxisUse.PRESSURE` when the device reports it. With a mouse or touchpad no pressure is recorded.

This needs **no system change and no settings change**. `nix run` in a terminal of the session starts the input method; stopping the process (Ctrl+C) gives the seat back. Running it requires that no other input method holds the seat (none is configured on the target laptop).

Rejected for COSMIC:

- **IBus.** IBus's Wayland front end (`ibus-ui-gtk3 --enable-wayland-im`) implements input-method-v1 for Plasma. Without it, applications would need `GTK_IM_MODULE=ibus`, a GTK IM module that the NixOS system does not provide, and per-application environment changes. The panel would still need layer-shell.
- **Fcitx 5.** Its Wayland front end speaks input-method-v2, but the engine would have to become a Fcitx 5 add-on (C++); a Python engine cannot be loaded. This requires a system package and configuration.
- **An XWayland panel** (`GDK_BACKEND=x11` with no-input hints): focus behaviour then depends on the compositor's X11 window manager rules. The panel would also lose native tablet-v2 input. Layer-shell is explicit.
- **The input popup surface** of input-method-v2 (a panel near the cursor). This is possible later. A fixed panel is simpler and does not cover the text being edited unpredictably.

## Other desktops

| Desktop | Path | Panel focus |
|---|---|---|
| COSMIC, sway, other wlroots compositors | `nix run …#wayland` (this note) | layer surface, never focused |
| GNOME (Wayland or X11) | GNOME Shell runs IBus itself; `nix run …#ibus` registers the engine in that IBus session | GNOME offers no layer-shell: the panel is an ordinary window and clicking it may take focus. A GNOME Shell extension or the input-method-v1 path would be needed. Untested. |
| Plasma 6 Wayland | KWin starts **one** input method chosen in System Settings → Keyboard → Virtual Keyboard. It launches the program with `WAYLAND_SOCKET` (`src/inputmethod.cpp`) and speaks input-method-v1. IBus ≥ 1.5.29 provides the "IBus Wayland" entry for it ([IBus wiki: WaylandDesktop](https://github.com/ibus/ibus/wiki/WaylandDesktop)). Our engine could then be registered in that IBus session, or a future input-method-v1 front end could use `zwp_input_panel_surface_v1` (overlay or keyboard panels, shown only while a text input is active). | KWin places input-panel surfaces itself. Untested. |
| X11 sessions | Run `ibus-daemon` and `nix run …#ibus`; applications need `GTK_IM_MODULE=ibus`, `QT_IM_MODULE=ibus`, `XMODIFIERS=@im=ibus` | GTK `accept_focus = False` sets the ICCCM input hint; window managers generally honour it, but this has not been checked on a real window manager. |

## Verification

- `nix flake check` runs the unit tests (including a scripted fake compositor for the wire protocol), the GTK panel under Xvfb, and `wayland-test.sh`. The last one starts a private **headless sway** session, which offers the same three protocols as COSMIC. It checks activation, the layer-shell panel, a synthetic pointer stroke that leaves the focus in the editor, insertion through text-input-v3, a line break removed by a virtual BackSpace at the paragraph start, a combining accent deleted with its letter through the surrounding text, the protected-field rule, and growing, moving and shrinking the panel with its saved settings. sway is wlroots, not Smithay: the COSMIC-specific behaviour is covered by the source reading above and must be confirmed on the laptop (see `TEST-NIXOS.md`).
- The network-dependent recognizer is exercised by the existing IBus integration test under Xvfb.
- cosmic-comp has no supported headless mode for CI, so there is no automated COSMIC test yet.

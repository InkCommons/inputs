#!/usr/bin/python3
"""Experimental Wayland input method (input-method-unstable-v2).

For compositors that offer zwp_input_method_manager_v2 and wlr-layer-shell,
such as COSMIC and wlroots-based compositors. The compositor activates the
input method when a text-input-v3 client is focused; text is committed only to
that client. Run it inside the user's Wayland session; it installs nothing.
"""
import os
import sys

os.environ.setdefault("GDK_BACKEND", "wayland")

from controller import InkController  # noqa: E402  (selects GTK versions)
from gi.repository import GLib, Gtk  # noqa: E402
from editing import at_end  # noqa: E402
from wayland_im import InputMethod, ProtocolError  # noqa: E402


class WaylandInk(InkController):
    def __init__(self, display=None):
        self.flush_source = None
        self.init_controller()
        self.im = InputMethod(display, on_state=self.state_changed, on_unavailable=self.unavailable)
        if self.panel.layer is None:
            print("Warning: the compositor does not offer wlr-layer-shell; the panel is an ordinary "
                  "window and clicking it may take the focus from the text field.", file=sys.stderr)
        self.watch = GLib.io_add_watch(self.im.fileno(), GLib.PRIORITY_DEFAULT,
                                       GLib.IOCondition.IN | GLib.IOCondition.HUP | GLib.IOCondition.ERR,
                                       self.readable)

    def readable(self, _fd, condition):
        try:
            alive = self.im.dispatch() and not condition & (GLib.IOCondition.HUP | GLib.IOCondition.ERR)
        except ProtocolError as error:
            print(error, file=sys.stderr); alive = False
        if not alive:
            self.watch = None
            Gtk.main_quit()
        return alive

    def state_changed(self, active, sensitive, activated=False):
        if active and activated and self.session.active:
            self.focus_out()  # A new text field: never carry ink across fields.
        if active and not self.session.active:
            self.content_sensitive = sensitive
            self.focus_in()
        elif not active and self.session.active:
            self.focus_out()
        elif active and sensitive != self.content_sensitive:
            self.set_content_sensitive(sensitive)

    def unavailable(self):
        print("Another input method is already active on this seat; stop it first.", file=sys.stderr)
        if self.session.active:
            self.focus_out()
        Gtk.main_quit()

    def commit(self, text):
        if not self.im.commit_string(text):
            self.panel.status.set_text("No active text field; the text was not inserted")
        elif self.im.queued and self.flush_source is None:
            # Clients that never answer a commit must not hold queued text forever.
            self.flush_source = GLib.timeout_add(250, self.flush)

    def cursor_at_end(self):
        surrounding = self.im.fresh_surrounding
        return surrounding is not None and at_end(*surrounding)

    def delete_previous(self):
        if not self.im.delete_before_cursor():
            self.panel.status.set_text("This field does not report its text; nothing was deleted")
        elif self.im.queued and self.flush_source is None:
            self.flush_source = GLib.timeout_add(250, self.flush)

    def flush(self):
        self.flush_source = None
        self.im.flush()
        return False

    def close(self):
        if self.watch is not None:
            GLib.source_remove(self.watch); self.watch = None
        if self.flush_source is not None:
            GLib.source_remove(self.flush_source); self.flush_source = None
        self.close_controller()
        self.im.close()


def main():
    if not os.environ.get("WAYLAND_DISPLAY"):
        sys.exit("WAYLAND_DISPLAY is not set; run this inside a Wayland session")
    try:
        ink = WaylandInk()
    except (OSError, ProtocolError) as error:
        sys.exit("Cannot start the Wayland input method: %s" % error)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, 2, lambda: (Gtk.main_quit(), False)[1])
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, 15, lambda: (Gtk.main_quit(), False)[1])
    print("InkCommons handwriting is the input method of this session. Focus a text field; "
          "press Ctrl+C here to stop.", flush=True)
    try:
        Gtk.main()
    finally:
        ink.close()


if __name__ == "__main__":
    main()

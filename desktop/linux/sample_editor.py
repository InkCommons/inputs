#!/usr/bin/python3
"""Small GTK 3 editor for trying the handwriting input method.

It offers a multi-line text area, a single-line field and a password field.
With ``--report`` it prints one JSON line per change to standard output and
accepts ``focus text|entry|password`` commands on standard input (tests only).
"""
import json
import sys

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402


class SampleEditor(Gtk.Window):
    def __init__(self, report=False):
        super().__init__(title="InkCommons sample editor")
        self.report = report
        self.set_default_size(560, 360)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        box.set_border_width(12)
        self.add(box)
        box.pack_start(Gtk.Label(label="Multi-line text", xalign=0), False, False, 0)
        self.text = Gtk.TextView()
        self.text.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        scroll = Gtk.ScrolledWindow()
        scroll.set_min_content_height(140)
        scroll.add(self.text)
        box.pack_start(scroll, True, True, 0)
        box.pack_start(Gtk.Label(label="Single-line field", xalign=0), False, False, 0)
        self.entry = Gtk.Entry()
        box.pack_start(self.entry, False, False, 0)
        box.pack_start(Gtk.Label(label="Password field (the handwriting panel must hide)", xalign=0), False, False, 0)
        self.password = Gtk.Entry()
        self.password.set_visibility(False)
        self.password.set_input_purpose(Gtk.InputPurpose.PASSWORD)
        box.pack_start(self.password, False, False, 0)
        self.widgets = {"text": self.text, "entry": self.entry, "password": self.password}
        self.text.get_buffer().connect("changed", self.changed)
        for name, widget in self.widgets.items():
            widget.connect("focus-in-event", self.changed)
            if name != "text":
                widget.connect("changed", self.changed)
        self.connect("destroy", Gtk.main_quit)
        if report:
            GLib.io_add_watch(sys.stdin.fileno(), GLib.IOCondition.IN | GLib.IOCondition.HUP, self.command)

    def state(self):
        buffer = self.text.get_buffer()
        focus = next((name for name, widget in self.widgets.items() if widget.has_focus()), None)
        return {"focus": focus, "text": buffer.get_text(buffer.get_start_iter(), buffer.get_end_iter(), False),
                "entry": self.entry.get_text(), "password_length": len(self.password.get_text())}

    def changed(self, *_args):
        if self.report:
            GLib.idle_add(lambda: (print(json.dumps(self.state()), flush=True), False)[1])
        return False

    def command(self, _fd, condition):
        line = sys.stdin.readline()
        if not line:
            Gtk.main_quit(); return False
        words = line.split()
        if len(words) == 2 and words[0] == "focus" and words[1] in self.widgets:
            self.widgets[words[1]].grab_focus()
        return True


def main():
    editor = SampleEditor(report="--report" in sys.argv[1:])
    editor.show_all()
    editor.text.grab_focus()
    Gtk.main()


if __name__ == "__main__":
    main()

#!/usr/bin/python3
"""Experimental IBus input method. Run manually on an IBus desktop only."""
import sys

import gi
gi.require_version("IBus", "1.0")
from controller import InkController  # noqa: E402
from panel import WritingPanel  # noqa: E402,F401  (re-exported for tests)
from session import Session  # noqa: E402,F401
from gi.repository import Gtk, IBus  # noqa: E402


BACKSPACE_KEYCODE = 14  # Linux evdev code, as used by IBus key events.


class InkEngine(InkController, IBus.Engine):
    __gtype_name__ = "InkCommonsIBusEngine"

    def __init__(self, **kwargs):
        IBus.Engine.__init__(self, **kwargs)
        self.capabilities = 0
        self.init_controller()

    def do_set_capabilities(self, capabilities):
        self.capabilities = capabilities

    def cursor_at_end(self):
        if not self.capabilities & IBus.Capabilite.SURROUNDING_TEXT:
            return False
        text, cursor, anchor = self.get_surrounding_text()
        return cursor == anchor == len(text.get_text())

    def do_destroy(self):
        self.close_controller()
        IBus.Engine.do_destroy(self)

    def commit(self, text):
        self.commit_text(IBus.Text.new_from_string(text))

    def delete_previous(self):
        # IBus clients handle a forwarded BackSpace like a typed one, including
        # selections and multi-code-point characters.
        for state in (0, IBus.ModifierType.RELEASE_MASK):
            self.forward_key_event(IBus.KEY_BackSpace, BACKSPACE_KEYCODE, state)

    def do_focus_in(self):
        self.focus_in()

    def do_focus_out(self):
        self.focus_out()

    def do_set_content_type(self, purpose, _hints):
        self.set_content_sensitive(purpose in (IBus.InputPurpose.PASSWORD, IBus.InputPurpose.PIN))

    def do_process_key_event(self, _keyval, _keycode, _state):
        return False


def main():
    IBus.init()
    bus = IBus.Bus()
    if not bus.is_connected():
        sys.exit("No IBus session is running")
    factory = IBus.Factory.new(bus.get_connection())
    factory.add_engine("inkcommons-handwriting", InkEngine.__gtype__)
    component = IBus.Component.new("org.inkcommons.IBus.Handwriting", "InkCommons handwriting", "0.1", "Unspecified", "InkCommons", "https://inkcommons.github.io", "", "")
    descriptor = IBus.EngineDesc.new("inkcommons-handwriting", "InkCommons handwriting", "Experimental handwriting", "fr", "Unspecified", "InkCommons", "", "default")
    component.add_engine(descriptor)
    if not bus.register_component(component):
        sys.exit("Could not register the IBus component")
    bus.connect("disconnected", lambda *_: Gtk.main_quit())
    Gtk.main()


if __name__ == "__main__":
    main()

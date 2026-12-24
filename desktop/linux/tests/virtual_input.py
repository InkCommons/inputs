"""Virtual keyboard and pointer for headless Wayland tests.

A headless compositor has no input devices, so clients would never get
keyboard or pointer focus. These devices give the seat both capabilities and
send synthetic pointer input; they never type keys.
"""
import os
import socket
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from wayland_im import Connection, ProtocolError  # noqa: E402

BTN_LEFT = 0x110


class VirtualKeyboard(Connection):
    """Keyboard device from zwp_virtual_keyboard_v1; it sends no key events.

    Its keymap stands in for the user's: the input method copies the seat's
    keymap for its own BackSpace key.
    """

    KEYMAP = (b'xkb_keymap { xkb_keycodes "k" { minimum = 8; maximum = 255; <AC01> = 38; <BKSP> = 22; }; '
              b'xkb_types "k" { include "complete" }; xkb_compatibility "k" { include "complete" }; '
              b'xkb_symbols "k" { key <AC01> { [ a, A ] }; key <BKSP> { [ BackSpace ] }; }; };\0')

    def __init__(self, display=None):
        self.connect(display)
        seat = self._bind("wl_seat", 1)
        manager = self._bind("zwp_virtual_keyboard_manager_v1", 1)
        if seat is None or manager is None:
            raise ProtocolError("The compositor does not offer zwp_virtual_keyboard_manager_v1")
        self.keyboard = self._new("zwp_virtual_keyboard_v1")
        self._send(manager, 0, struct.pack("=II", seat, self.keyboard))  # create_virtual_keyboard
        fd = os.memfd_create("inkcommons-keymap")
        try:
            os.write(fd, self.KEYMAP)
            message = struct.pack("=III", self.keyboard, ((8 + 8) << 16) | 0, 1)  # keymap: format xkb_v1
            message += struct.pack("=I", len(self.KEYMAP))
            socket.send_fds(self.sock, [message], [fd])
        finally:
            os.close(fd)
        self.roundtrip()

    def close(self):
        self.sock.close()



class VirtualPointer(Connection):
    """Pointer device from zwlr_virtual_pointer_v1 with absolute motion."""

    def __init__(self, width, height, display=None):
        self.connect(display)
        self.size = (width, height)
        self.time = 0
        seat = self._bind("wl_seat", 1)
        manager = self._bind("zwlr_virtual_pointer_manager_v1", 1)
        if seat is None or manager is None:
            raise ProtocolError("The compositor does not offer zwlr_virtual_pointer_manager_v1")
        self.pointer = self._new("zwlr_virtual_pointer_v1")
        self._send(manager, 0, struct.pack("=II", seat, self.pointer))  # create_virtual_pointer
        self.roundtrip()

    def _tick(self):
        self.time += 8
        return self.time

    def move(self, x, y):
        self._send(self.pointer, 1, struct.pack("=IIIII", self._tick(), x, y, *self.size))  # motion_absolute
        self._send(self.pointer, 4)  # frame

    def button(self, pressed):
        self._send(self.pointer, 2, struct.pack("=III", self._tick(), BTN_LEFT, 1 if pressed else 0))
        self._send(self.pointer, 4)
        self.roundtrip()

    def close(self):
        self.sock.close()

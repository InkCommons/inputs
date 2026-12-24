"""Exercise the input-method-v2 client against a scripted fake compositor."""
import os
import socket
import struct
import threading
import unittest

import wayland_im
from wayland_im import InputMethod, ProtocolError, _read_string, _string


def message(object_id, opcode, payload=b""):
    return struct.pack("=II", object_id, ((8 + len(payload)) << 16) | opcode) + payload


class FakeCompositor(threading.Thread):
    """Serves wl_display/wl_registry and records input method requests."""

    def __init__(self, server, globals_=("wl_seat", "zwp_input_method_manager_v2")):
        super().__init__(daemon=True)
        self.server = server
        self.globals = list(globals_)
        self.requests = []
        self.bound = {}
        self.im = None
        self.ready = threading.Event()
        self.keymap = b"xkb_keymap { user layout };\0"
        self.received_keymaps = []

    def send(self, data):
        self.server.sendall(data)

    def run(self):
        buffer = b""
        while True:
            try:
                data, fds, _flags, _address = socket.recv_fds(self.server, 65536, 4)
            except OSError:
                return
            for fd in fds:
                with os.fdopen(fd, "rb") as keymap:
                    self.received_keymaps.append(os.pread(fd, 4096, 0))
            if not data:
                return
            buffer += data
            while len(buffer) >= 8:
                object_id, header = struct.unpack_from("=II", buffer)
                size = header >> 16
                if len(buffer) < size:
                    break
                payload, buffer = buffer[8:size], buffer[size:]
                self.request(object_id, header & 0xFFFF, payload)

    def request(self, object_id, opcode, payload):
        if object_id == 1 and opcode == 1:  # get_registry
            (registry,) = struct.unpack_from("=I", payload)
            for name, interface in enumerate(self.globals, 1):
                self.send(message(registry, 0, struct.pack("=I", name) + _string(interface) + struct.pack("=I", 1)))
        elif object_id == 1 and opcode == 0:  # sync
            (callback,) = struct.unpack_from("=I", payload)
            self.send(message(callback, 0, struct.pack("=I", 0)) + message(1, 1, struct.pack("=I", callback)))
        elif object_id == 2 and opcode == 0:  # bind
            (name,) = struct.unpack_from("=I", payload)
            interface, offset = _read_string(payload, 4)
            _version, new_id = struct.unpack_from("=II", payload, offset)
            self.bound[interface] = new_id
            if interface == "wl_seat":
                self.send(message(new_id, 0, struct.pack("=I", 3)))  # capabilities: pointer, keyboard
        elif object_id == self.bound.get("wl_seat") and opcode == 1:  # get_keyboard
            (keyboard,) = struct.unpack_from("=I", payload)
            fd = os.memfd_create("keymap")
            try:
                os.write(fd, self.keymap)
                socket.send_fds(self.server, [message(keyboard, 0, struct.pack("=II", 1, len(self.keymap)))], [fd])
            finally:
                os.close(fd)
        elif object_id == self.bound.get("zwp_virtual_keyboard_manager_v1") and opcode == 0:
            _seat, self.virtual_keyboard = struct.unpack_from("=II", payload)
        elif object_id == self.bound.get("zwp_input_method_manager_v2") and opcode == 0:
            seat, self.im = struct.unpack_from("=II", payload)
            assert seat == self.bound["wl_seat"]
            self.ready.set()
        else:
            self.requests.append((object_id, opcode, payload))


class InputMethodTest(unittest.TestCase):
    def connect(self, **kwargs):
        client, server = socket.socketpair()
        self.addCleanup(server.close)
        fake = FakeCompositor(server, **kwargs)
        fake.start()
        states = []
        im = InputMethod(on_state=lambda *state: states.append(state), connection=client)
        self.addCleanup(im.close)
        return fake, im, states

    def deliver(self, fake, im, *events):
        fake.send(b"".join(message(fake.im, opcode, payload) for opcode, payload in events))
        im.dispatch(block=True)

    def test_activation_commit_and_protected_fields(self):
        fake, im, states = self.connect()
        self.assertTrue(fake.ready.wait(5))
        self.assertFalse(im.commit_string("ignored"))  # Not active yet.
        self.deliver(fake, im, (0, b""), (4, struct.pack("=II", 0, 0)), (5, b""))
        self.assertEqual(states[-1], (True, False, True))
        self.assertTrue(im.commit_string("bonjour é"))
        self.deliver(fake, im, (4, struct.pack("=II", 0, wayland_im.PURPOSE_PASSWORD)), (5, b""))
        self.assertEqual(states[-1], (True, True, False))
        self.assertFalse(im.commit_string("secret"))
        self.deliver(fake, im, (1, b""), (5, b""))
        self.assertFalse(states[-1][0])
        self.assertFalse(im.commit_string("late"))
        # A field switch can arrive as deactivate + activate in one batch.
        self.deliver(fake, im, (1, b""), (0, b""), (5, b""))
        self.assertEqual(states[-1], (True, False, True))
        im.close()
        fake.join(5)
        commits = [(opcode, payload) for object_id, opcode, payload in fake.requests if object_id == fake.im]
        self.assertEqual(commits[0], (0, _string("bonjour é")))
        self.assertEqual(commits[1], (3, struct.pack("=I", 1)))  # Serial = number of done events.
        self.assertEqual(commits[2], (6, b""))  # destroy
        self.assertEqual(len(commits), 3)

    def test_commits_wait_for_the_client(self):
        fake, im, _states = self.connect()
        self.assertTrue(fake.ready.wait(5))
        self.deliver(fake, im, (0, b""), (5, b""))
        self.assertTrue(im.commit_string("bonjour"))
        self.assertTrue(im.commit_string(" "))  # Queued until the next done.
        self.assertTrue(im.queued)
        self.deliver(fake, im, (2, _string("bonjour") + struct.pack("=II", 7, 7)), (5, b""))
        self.assertFalse(im.queued)
        self.assertTrue(im.commit_string("lost"))  # Waits for the client's answer to " ".
        # Switching field discards queued text instead of moving it.
        self.deliver(fake, im, (1, b""), (0, b""), (5, b""))
        self.assertFalse(im.queued)
        im.close()
        fake.join(5)
        texts = [payload for object_id, opcode, payload in fake.requests if object_id == fake.im and opcode == 0]
        self.assertEqual(texts, [_string("bonjour"), _string(" ")])

    def edits(self, fake, im):
        im.close()
        fake.join(5)
        names = {0: "text", 2: "delete", 3: "commit"}
        return [(names[opcode], payload) for object_id, opcode, payload in fake.requests
                if object_id == fake.im and opcode in names]

    def test_backspace_uses_the_reported_surrounding_text(self):
        fake, im, _states = self.connect()
        self.assertTrue(fake.ready.wait(5))
        self.deliver(fake, im, (0, b""), (5, b""))
        self.assertFalse(im.delete_before_cursor())  # The client reports no text.
        text = "x e\u0301".encode()
        self.deliver(fake, im, (2, _string(text.decode()) + struct.pack("=II", len(text), len(text))), (5, b""))
        self.assertEqual(im.surrounding, (text, len(text), len(text)))
        self.assertEqual(im.fresh_surrounding, im.surrounding)
        self.assertTrue(im.delete_before_cursor())  # The whole accented letter.
        self.assertIsNone(im.fresh_surrounding)  # Until the client reports the result.
        # The next deletion waits for the client's new surrounding text.
        self.assertTrue(im.delete_before_cursor())
        self.assertTrue(im.queued)
        self.deliver(fake, im, (2, _string("x ") + struct.pack("=II", 2, 0)), (5, b""))  # Selection "x ".
        self.assertFalse(im.queued)
        self.deliver(fake, im, (2, _string("") + struct.pack("=II", 0, 0)), (5, b""))
        self.assertTrue(im.delete_before_cursor())  # Nothing before the cursor: no request.
        self.assertFalse(im.queued)
        self.assertEqual(self.edits(fake, im), [
            ("delete", struct.pack("=II", 3, 0)), ("commit", struct.pack("=I", 2)),
            ("delete", struct.pack("=II", 2, 0)), ("commit", struct.pack("=I", 3))])

    def test_line_break_and_backspace_keep_their_order(self):
        fake, im, _states = self.connect()
        self.assertTrue(fake.ready.wait(5))
        self.deliver(fake, im, (0, b""), (2, _string("ab") + struct.pack("=II", 2, 2)), (5, b""))
        self.assertTrue(im.commit_string("c"))
        self.assertTrue(im.delete_before_cursor())
        self.assertTrue(im.commit_string("\n"))
        # Without an answer from the client, the fallback sends the text but
        # drops the deletion: the surrounding text it would use is stale.
        im.flush()
        self.deliver(fake, im, (2, _string("abc\n") + struct.pack("=II", 4, 4)), (5, b""))
        self.assertTrue(im.delete_before_cursor())
        # A new field discards a queued deletion.
        self.assertTrue(im.delete_before_cursor())
        self.deliver(fake, im, (1, b""), (0, b""), (5, b""))
        self.assertIsNone(im.surrounding)
        self.assertFalse(im.queued)
        self.assertEqual(self.edits(fake, im), [
            ("text", _string("c")), ("commit", struct.pack("=I", 1)),
            ("text", _string("\n")), ("commit", struct.pack("=I", 1)),
            ("delete", struct.pack("=II", 1, 0)), ("commit", struct.pack("=I", 2))])

    def test_backspace_key_at_a_paragraph_start(self):
        fake, im, _states = self.connect(globals_=("wl_seat", "zwp_input_method_manager_v2",
                                                   "zwp_virtual_keyboard_manager_v1"))
        self.assertTrue(fake.ready.wait(5))
        while im.keymap is None:
            im.dispatch(block=True)
        # GTK reports the paragraph after a line break: the cursor is at 0.
        self.deliver(fake, im, (0, b""), (2, _string("") + struct.pack("=II", 0, 0)), (5, b""))
        self.assertTrue(im.delete_before_cursor())
        self.assertIsNone(im.fresh_surrounding)
        self.assertTrue(im.delete_before_cursor())  # Stale text: another key press.
        self.assertFalse(im.queued)
        self.deliver(fake, im, (2, _string("ab") + struct.pack("=II", 2, 2)), (5, b""))
        self.assertTrue(im.delete_before_cursor())  # Fresh text again: a deletion request.
        im.close()
        fake.join(5)
        self.assertEqual(fake.received_keymaps, [fake.keymap])  # Uploaded once, unchanged.
        keys = [struct.unpack("=III", payload)[1:] for object_id, opcode, payload in fake.requests
                if object_id == fake.virtual_keyboard and opcode == 1]
        self.assertEqual(keys, [(14, 1), (14, 0)] * 2)
        deletions = [payload for object_id, opcode, payload in fake.requests if object_id == fake.im and opcode == 2]
        self.assertEqual(deletions, [struct.pack("=II", 1, 0)])

    def test_unavailable_and_missing_protocol(self):
        fake, im, _states = self.connect()
        unavailable = []
        im.on_unavailable = lambda: unavailable.append(True)
        self.assertTrue(fake.ready.wait(5))
        self.deliver(fake, im, (6, b""))
        self.assertEqual(unavailable, [True])
        self.assertFalse(im.commit_string("text"))
        with self.assertRaises(ProtocolError):
            self.connect(globals_=("wl_seat",))

    def test_sensitive_hints(self):
        self.assertTrue(wayland_im.is_sensitive(0, wayland_im.PURPOSE_PIN))
        self.assertTrue(wayland_im.is_sensitive(wayland_im.HINT_SENSITIVE_DATA, 0))
        self.assertTrue(wayland_im.is_sensitive(wayland_im.HINT_HIDDEN_TEXT, 0))
        self.assertFalse(wayland_im.is_sensitive(0x200, 0))


if __name__ == "__main__":
    unittest.main()

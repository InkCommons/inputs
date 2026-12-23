"""Exercise the input-method-v2 client against a scripted fake compositor."""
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

    def send(self, data):
        self.server.sendall(data)

    def run(self):
        buffer = b""
        while True:
            try:
                data = self.server.recv(65536)
            except OSError:
                return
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

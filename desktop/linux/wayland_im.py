"""Minimal pure-Python client for the Wayland input-method-unstable-v2 protocol.

Only the requests needed to commit text are implemented. The protocol is
defined in wlroots' protocol/input-method-unstable-v2.xml (MIT licence) and is
implemented by wlroots compositors and by Smithay-based compositors such as
cosmic-comp. Opcodes below follow the order of that XML file.
"""
import os
import socket
import struct

# wl_display
_DISPLAY_SYNC, _DISPLAY_GET_REGISTRY = 0, 1
_DISPLAY_ERROR, _DISPLAY_DELETE_ID = 0, 1
# wl_registry
_REGISTRY_BIND = 0
_REGISTRY_GLOBAL, _REGISTRY_GLOBAL_REMOVE = 0, 1
# zwp_input_method_manager_v2
_MANAGER_GET_INPUT_METHOD = 0
# zwp_input_method_v2 requests
_IM_COMMIT_STRING, _IM_SET_PREEDIT, _IM_DELETE_SURROUNDING, _IM_COMMIT = 0, 1, 2, 3
_IM_DESTROY = 6
# zwp_input_method_v2 events
(_IM_ACTIVATE, _IM_DEACTIVATE, _IM_SURROUNDING_TEXT, _IM_TEXT_CHANGE_CAUSE,
 _IM_CONTENT_TYPE, _IM_DONE, _IM_UNAVAILABLE) = range(7)

# zwp_text_input_v3 enums used by content_type.
PURPOSE_PASSWORD, PURPOSE_PIN = 8, 9
HINT_HIDDEN_TEXT, HINT_SENSITIVE_DATA = 0x40, 0x80


def is_sensitive(hint, purpose):
    return purpose in (PURPOSE_PASSWORD, PURPOSE_PIN) or bool(hint & (HINT_HIDDEN_TEXT | HINT_SENSITIVE_DATA))


class ProtocolError(RuntimeError):
    pass


def _string(value):
    data = value.encode("utf-8") + b"\0"
    return struct.pack("=I", len(data)) + data + b"\0" * (-len(data) % 4)


def _read_string(payload, offset):
    (length,) = struct.unpack_from("=I", payload, offset)
    offset += 4
    text = payload[offset:offset + max(0, length - 1)].decode("utf-8", "replace")
    return text, offset + length + (-length % 4)


class Connection:
    """Wire-level Wayland client with a registry and object ids."""

    def connect(self, display=None, connection=None):
        if connection is None:
            connection = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            connection.connect(self._path(display))
        self.sock = connection
        self._buffer = b""
        self._next_id = 2
        self._globals = {}
        self._objects = {1: "wl_display"}
        self.registry = self._new("wl_registry")
        self._send(1, _DISPLAY_GET_REGISTRY, struct.pack("=I", self.registry))
        self.roundtrip()

    @staticmethod
    def _path(display):
        name = display or os.environ.get("WAYLAND_DISPLAY") or "wayland-0"
        if name.startswith("/"):
            return name
        runtime = os.environ.get("XDG_RUNTIME_DIR")
        if not runtime:
            raise ProtocolError("XDG_RUNTIME_DIR is not set")
        return os.path.join(runtime, name)

    def fileno(self):
        return self.sock.fileno()

    def _new(self, interface):
        object_id = self._next_id
        self._next_id += 1
        self._objects[object_id] = interface
        return object_id

    def _send(self, object_id, opcode, payload=b""):
        size = 8 + len(payload)
        self.sock.sendall(struct.pack("=II", object_id, (size << 16) | opcode) + payload)

    def _bind(self, interface, version):
        for name, (found, available) in self._globals.items():
            if found == interface:
                object_id = self._new(interface)
                payload = struct.pack("=I", name) + _string(interface) + struct.pack("=II", min(version, available), object_id)
                self._send(self.registry, _REGISTRY_BIND, payload)
                return object_id
        return None

    def roundtrip(self):
        callback = self._new("wl_callback")
        self._send(1, _DISPLAY_SYNC, struct.pack("=I", callback))
        while callback in self._objects:
            self.dispatch(block=True)

    def dispatch(self, block=False):
        """Read and handle pending events. Returns False when the socket closed."""
        self.sock.setblocking(block)
        try:
            data = self.sock.recv(65536)
        except BlockingIOError:
            return True
        finally:
            self.sock.setblocking(True)
        if not data:
            return False
        self._buffer += data
        while len(self._buffer) >= 8:
            object_id, header = struct.unpack_from("=II", self._buffer)
            size = header >> 16
            if size < 8:
                raise ProtocolError("Malformed Wayland message")
            if len(self._buffer) < size:
                break
            payload, self._buffer = self._buffer[8:size], self._buffer[size:]
            self._event(object_id, header & 0xFFFF, payload)
        return True

    def _event(self, object_id, opcode, payload):
        interface = self._objects.get(object_id)
        if interface == "wl_display":
            if opcode == _DISPLAY_ERROR:
                _, code = struct.unpack_from("=II", payload)
                message, _ = _read_string(payload, 8)
                raise ProtocolError("Wayland error %d: %s" % (code, message))
            if opcode == _DISPLAY_DELETE_ID:
                self._objects.pop(struct.unpack_from("=I", payload)[0], None)
        elif interface == "wl_registry":
            if opcode == _REGISTRY_GLOBAL:
                (name,) = struct.unpack_from("=I", payload)
                found, offset = _read_string(payload, 4)
                (version,) = struct.unpack_from("=I", payload, offset)
                self._globals[name] = (found, version)
            elif opcode == _REGISTRY_GLOBAL_REMOVE:
                self._globals.pop(struct.unpack_from("=I", payload)[0], None)
        elif interface == "wl_callback":
            self._objects.pop(object_id, None)
        else:
            self._object_event(interface, object_id, opcode, payload)

    def _object_event(self, interface, object_id, opcode, payload):
        pass


class InputMethod(Connection):
    """Input method bound to the default seat.

    Callbacks receive the state applied by each ``done`` event:
    ``on_state(active, sensitive, activated)`` and ``on_unavailable()``.
    ``activated`` is true when the batch contained an ``activate`` event, which
    starts a new text input session even if the previous one was active.
    """

    def __init__(self, display=None, on_state=None, on_unavailable=None, connection=None):
        self.on_state = on_state or (lambda active, sensitive, activated: None)
        self.on_unavailable = on_unavailable or (lambda: None)
        self.done_count = 0
        self.active = False
        self.sensitive = False
        self.available = True
        self._pending = {"active": False, "activated": False, "hint": 0, "purpose": 0}
        # Text committed before the client answered the previous commit waits
        # here: a client may drop a commit that races its own state update.
        self._queue = []
        self._awaiting_done = False
        self.connect(display, connection)
        seat = self._bind("wl_seat", 1)
        manager = self._bind("zwp_input_method_manager_v2", 1)
        if seat is None or manager is None:
            raise ProtocolError("The compositor does not offer zwp_input_method_manager_v2")
        self.im = self._new("zwp_input_method_v2")
        self._send(manager, _MANAGER_GET_INPUT_METHOD, struct.pack("=II", seat, self.im))
        self.roundtrip()

    def _object_event(self, interface, object_id, opcode, payload):
        if interface == "zwp_input_method_v2":
            self._input_method_event(opcode, payload)

    def _input_method_event(self, opcode, payload):
        pending = self._pending
        if opcode == _IM_ACTIVATE:
            # Activation resets the double-buffered text input state.
            pending.update(active=True, activated=True, hint=0, purpose=0)
        elif opcode == _IM_DEACTIVATE:
            pending["active"] = False
        elif opcode == _IM_CONTENT_TYPE:
            pending["hint"], pending["purpose"] = struct.unpack_from("=II", payload)
        elif opcode == _IM_DONE:
            self.done_count += 1
            self.active = pending["active"]
            self.sensitive = is_sensitive(pending["hint"], pending["purpose"])
            activated, pending["activated"] = pending["activated"], False
            self._awaiting_done = False
            if activated or not self.active or self.sensitive:
                self._queue.clear()  # Never deliver queued text to another field.
            self.on_state(self.active, self.sensitive, activated)
            self.flush()
        elif opcode == _IM_UNAVAILABLE:
            self.available = False
            self.active = False
            self._queue.clear()
            self.on_unavailable()

    def commit_string(self, text):
        """Insert text into the focused text input. Returns False if inactive."""
        if not self.available or not self.active or self.sensitive or not text:
            return False
        self._queue.append(text)
        if not self._awaiting_done:
            self.flush()
        return True

    @property
    def queued(self):
        return bool(self._queue)

    def flush(self):
        """Send queued text now; also used as a fallback if no done arrives."""
        if not self._queue or not self.available or not self.active or self.sensitive:
            self._queue.clear()
            return
        text = "".join(self._queue)
        self._queue.clear()
        self._send(self.im, _IM_COMMIT_STRING, _string(text))
        self._send(self.im, _IM_COMMIT, struct.pack("=I", self.done_count))
        self._awaiting_done = True

    def close(self):
        try:
            if self.im in self._objects:
                self._send(self.im, _IM_DESTROY)
        except OSError:
            pass
        self.sock.close()


"""Minimal pure-Python client for the Wayland input-method-unstable-v2 protocol.

Only the requests needed to commit and delete text are implemented. The protocol is
defined in wlroots' protocol/input-method-unstable-v2.xml (MIT licence) and is
implemented by wlroots compositors and by Smithay-based compositors such as
cosmic-comp. Opcodes below follow the order of that XML file. A backspace that
the surrounding text cannot express uses virtual-keyboard-unstable-v1 with a
copy of the seat's own keymap.
"""
import mmap
import os
import socket
import struct
import time as time_module

from editing import backspace_span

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

# wl_seat and wl_keyboard (version 1)
_SEAT_GET_KEYBOARD = 1
_SEAT_CAPABILITIES = 0
_SEAT_CAPABILITY_KEYBOARD = 2
_KEYBOARD_KEYMAP = 0
_KEYMAP_FORMAT_XKB_V1 = 1
# zwp_virtual_keyboard_manager_v1 and zwp_virtual_keyboard_v1 requests
_VK_MANAGER_CREATE = 0
_VK_KEYMAP, _VK_KEY, _VK_DESTROY = 0, 1, 3
_KEY_BACKSPACE = 14  # Linux evdev code.

# zwp_text_input_v3 enums used by content_type.
PURPOSE_PASSWORD, PURPOSE_PIN = 8, 9
HINT_HIDDEN_TEXT, HINT_SENSITIVE_DATA = 0x40, 0x80


def is_sensitive(hint, purpose):
    return purpose in (PURPOSE_PASSWORD, PURPOSE_PIN) or bool(hint & (HINT_HIDDEN_TEXT | HINT_SENSITIVE_DATA))


_BACKSPACE = object()  # Queued deletion of the selection or previous character.


class ProtocolError(RuntimeError):
    pass


def _string(value):
    data = value.encode("utf-8") + b"\0"
    return struct.pack("=I", len(data)) + data + b"\0" * (-len(data) % 4)


def _read_bytes(payload, offset):
    (length,) = struct.unpack_from("=I", payload, offset)
    offset += 4
    return payload[offset:offset + max(0, length - 1)], offset + length + (-length % 4)


def _read_string(payload, offset):
    data, offset = _read_bytes(payload, offset)
    return data.decode("utf-8", "replace"), offset


class Connection:
    """Wire-level Wayland client with a registry and object ids."""

    def connect(self, display=None, connection=None):
        if connection is None:
            connection = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            connection.connect(self._path(display))
        self.sock = connection
        self._buffer = b""
        self._fds = []  # Received file descriptors, in event order.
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

    def _send(self, object_id, opcode, payload=b"", fd=None):
        size = 8 + len(payload)
        message = struct.pack("=II", object_id, (size << 16) | opcode) + payload
        if fd is None:
            self.sock.sendall(message)
        else:
            socket.send_fds(self.sock, [message], [fd])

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
            data, fds, _flags, _address = socket.recv_fds(self.sock, 65536, 8)
        except BlockingIOError:
            return True
        finally:
            self.sock.setblocking(True)
        self._fds.extend(fds)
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
    ``surrounding`` is ``(utf8_bytes, cursor, anchor)`` when the client reports
    the text around the cursor, otherwise None.
    """

    def __init__(self, display=None, on_state=None, on_unavailable=None, connection=None):
        self.on_state = on_state or (lambda active, sensitive, activated: None)
        self.on_unavailable = on_unavailable or (lambda: None)
        self.done_count = 0
        self.active = False
        self.sensitive = False
        self.available = True
        self.surrounding = None
        self._pending = {"active": False, "activated": False, "hint": 0, "purpose": 0, "surrounding": None}
        # Text committed before the client answered the previous commit waits
        # here: a client may drop a commit that races its own state update.
        self._queue = []
        self._awaiting_done = False
        # True once a key was pressed since the client last reported its text.
        self._surrounding_stale = False
        self._keyboard = None
        self.keymap = None
        self._virtual_keyboard = None
        self._virtual_keymap = None
        self.connect(display, connection)
        self.seat = self._bind("wl_seat", 1)
        manager = self._bind("zwp_input_method_manager_v2", 1)
        if self.seat is None or manager is None:
            raise ProtocolError("The compositor does not offer zwp_input_method_manager_v2")
        self._keyboard_manager = self._bind("zwp_virtual_keyboard_manager_v1", 1)
        self.im = self._new("zwp_input_method_v2")
        self._send(manager, _MANAGER_GET_INPUT_METHOD, struct.pack("=II", self.seat, self.im))
        self.roundtrip()

    def _object_event(self, interface, object_id, opcode, payload):
        if interface == "zwp_input_method_v2":
            self._input_method_event(opcode, payload)
        elif interface == "wl_seat" and opcode == _SEAT_CAPABILITIES:
            (capabilities,) = struct.unpack_from("=I", payload)
            if capabilities & _SEAT_CAPABILITY_KEYBOARD and self._keyboard is None and self._keyboard_manager:
                # Only for the keymap: this client never has the keyboard focus.
                self._keyboard = self._new("wl_keyboard")
                self._send(self.seat, _SEAT_GET_KEYBOARD, struct.pack("=I", self._keyboard))
        elif interface == "wl_keyboard" and opcode == _KEYBOARD_KEYMAP:
            keymap_format, size = struct.unpack_from("=II", payload)
            if not self._fds:
                raise ProtocolError("wl_keyboard.keymap arrived without a file descriptor")
            fd = self._fds.pop(0)
            try:
                if keymap_format == _KEYMAP_FORMAT_XKB_V1 and size > 0:
                    with mmap.mmap(fd, size, mmap.MAP_PRIVATE, mmap.PROT_READ) as data:
                        self.keymap = bytes(data)
            finally:
                os.close(fd)

    @property
    def fresh_surrounding(self):
        """The surrounding text if it reflects every edit sent so far, else None."""
        if self._awaiting_done or self._surrounding_stale or self._queue:
            return None
        return self.surrounding

    @property
    def can_press_keys(self):
        return self._keyboard_manager is not None and self.keymap is not None

    def _press_backspace(self):
        """Press and release BackSpace with the seat's own keymap."""
        if self._virtual_keyboard is None:
            self._virtual_keyboard = self._new("zwp_virtual_keyboard_v1")
            self._send(self._keyboard_manager, _VK_MANAGER_CREATE,
                       struct.pack("=II", self.seat, self._virtual_keyboard))
        if self._virtual_keymap != self.keymap:
            # The same keymap as the user's keyboard, so that switching between
            # the two devices never changes the layout seen by applications.
            fd = os.memfd_create("inkcommons-keymap")
            try:
                os.write(fd, self.keymap)
                self._send(self._virtual_keyboard, _VK_KEYMAP,
                           struct.pack("=II", _KEYMAP_FORMAT_XKB_V1, len(self.keymap)), fd)
            finally:
                os.close(fd)
            self._virtual_keymap = self.keymap
        time = int(time_module.monotonic() * 1000) & 0xFFFFFFFF
        for state in (1, 0):
            self._send(self._virtual_keyboard, _VK_KEY, struct.pack("=III", time, _KEY_BACKSPACE, state))
        self._surrounding_stale = True

    def _input_method_event(self, opcode, payload):
        pending = self._pending
        if opcode == _IM_ACTIVATE:
            # Activation resets the double-buffered text input state.
            pending.update(active=True, activated=True, hint=0, purpose=0, surrounding=None)
        elif opcode == _IM_DEACTIVATE:
            pending["active"] = False
        elif opcode == _IM_SURROUNDING_TEXT:
            text, offset = _read_bytes(payload, 0)
            cursor, anchor = struct.unpack_from("=II", payload, offset)
            pending["surrounding"] = (text, cursor, anchor)
        elif opcode == _IM_CONTENT_TYPE:
            pending["hint"], pending["purpose"] = struct.unpack_from("=II", payload)
        elif opcode == _IM_DONE:
            self.done_count += 1
            self.active = pending["active"]
            self.sensitive = is_sensitive(pending["hint"], pending["purpose"])
            self.surrounding = pending["surrounding"]
            activated, pending["activated"] = pending["activated"], False
            self._awaiting_done = False
            self._surrounding_stale = False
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
        self._enqueue(text)
        return True

    def delete_before_cursor(self):
        """Delete the selection or the character before the cursor.

        The deletion is expressed with the surrounding text when possible.
        Otherwise, for instance at the start of a paragraph or in a client that
        does not report its text, BackSpace is pressed on a virtual keyboard.
        Returns False when no field is active or neither way is available.
        """
        if not self.available or not self.active or self.sensitive:
            return False
        if self.surrounding is None and not self._awaiting_done and not self.can_press_keys:
            return False
        self._enqueue(_BACKSPACE)
        return True

    def _enqueue(self, item):
        self._queue.append(item)
        if not self._awaiting_done:
            self.flush()

    @property
    def queued(self):
        return bool(self._queue)

    def flush(self):
        """Send the next queued edit; also used as a fallback if no done arrives.

        Text is sent at once. A deletion is computed from the surrounding text,
        so it waits until the client has reported the result of the previous
        commit. When that text is unknown or stale, a deletion becomes a
        BackSpace key press, which needs no text, or is dropped.
        """
        if not self.available or not self.active or self.sensitive:
            self._queue.clear()
            return
        while self._queue:
            if self._queue[0] is _BACKSPACE:
                self._queue.pop(0)
                fresh = not self._awaiting_done and not self._surrounding_stale
                span = backspace_span(*self.surrounding) if fresh and self.surrounding else None
                if not span or span == (0, 0):
                    # The character before the reported text, if any, may be
                    # a line break: GTK reports only the current paragraph.
                    if self.can_press_keys:
                        self._press_backspace()
                    continue
                self._send(self.im, _IM_DELETE_SURROUNDING, struct.pack("=II", *span))
            else:
                count = next((i for i, item in enumerate(self._queue) if item is _BACKSPACE), len(self._queue))
                text = "".join(self._queue[:count])
                del self._queue[:count]
                self._send(self.im, _IM_COMMIT_STRING, _string(text))
            self._send(self.im, _IM_COMMIT, struct.pack("=I", self.done_count))
            self._awaiting_done = True
            return

    def close(self):
        try:
            if self._virtual_keyboard is not None:
                self._send(self._virtual_keyboard, _VK_DESTROY)
            if self.im in self._objects:
                self._send(self.im, _IM_DESTROY)
        except OSError:
            pass
        for fd in self._fds:
            os.close(fd)
        self._fds.clear()
        self.sock.close()


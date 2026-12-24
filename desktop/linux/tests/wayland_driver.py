"""Drive the Wayland input method in a headless compositor with synthetic input.

Run by ``wayland-test.sh`` inside a private headless sway session. The
recognizer is replaced by a stub, so no network or handwriting is used: the
test checks activation, the non-focusing layer panel, a synthetic pointer
stroke, insertion through text-input-v3, the line break and backspace keys and
the protected-field rule.
"""
import json
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
os.environ.setdefault("GDK_BACKEND", "wayland")

import panel as panel_module  # noqa: E402
from gi.repository import GLib, GObject, Gtk  # noqa: E402
import controller  # noqa: E402
import inkcommons_wayland as app  # noqa: E402
from virtual_input import VirtualKeyboard, VirtualPointer  # noqa: E402


class StubWebView(Gtk.DrawingArea):
    __gsignals__ = {"decide-policy": (GObject.SignalFlags.RUN_LAST, bool, (object, object))}

    def load_uri(self, _uri):
        pass

    def run_javascript(self, *_args):
        pass


class StubServer:
    origin = "http://127.0.0.1:9"

    def close(self):
        pass


# INKCOMMONS_REAL_RECOGNIZER=1 keeps WebKit and the public reader (network).
REAL = os.environ.get("INKCOMMONS_REAL_RECOGNIZER") == "1"
if not REAL:
    panel_module.WebKit2.WebView = StubWebView
    controller.AssetServer = StubServer
FIXTURE = HERE.parent / "macos/Tests/fixtures/bonjour.json"
expected = {}


def output_size():
    outputs = json.loads(subprocess.run(["swaymsg", "-r", "-t", "get_outputs"], check=True,
                                        capture_output=True, text=True).stdout)
    rect = outputs[0]["rect"]
    return rect["width"], rect["height"]


# A headless seat has no input devices; without them no client gets focus.
keyboard = VirtualKeyboard()
pointer = VirtualPointer(*output_size())

editor = subprocess.Popen([sys.executable, str(HERE / "sample_editor.py"), "--report"],
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
editor_state = {}


def read_editor(_fd, _condition):
    line = editor.stdout.readline()
    if not line:
        return False
    editor_state.update(json.loads(line))
    return True


GLib.io_add_watch(editor.stdout.fileno(), GLib.IOCondition.IN | GLib.IOCondition.HUP, read_editor)


ink = app.WaylandInk()
failures = []
steps = []


def check(condition, message):
    print(("ok: " if condition else "FAILED: ") + message, flush=True)
    if not condition:
        failures.append(message)


def step(function):
    steps.append(function)
    return function


@step
def wait_for_activation():
    if not (ink.session.active and editor_state.get("focus") == "text" and ink.panel.get_mapped()):
        return False
    check(ink.panel.layer is not None, "the panel is a wlr-layer-shell surface")
    return True


@step
def draw_stroke():
    width, height = output_size()
    allocation = ink.panel.get_allocation()
    canvas = ink.panel.canvas.get_allocation()
    # Bottom-anchored and horizontally centered with a 12 px bottom margin.
    left = (width - allocation.width) // 2 + canvas.x
    top = height - 12 - allocation.height + canvas.y
    x, y = left + 60, top + canvas.height // 2
    pointer.move(x, y)
    pointer.button(True)
    for dx in range(0, 120, 10):
        pointer.move(x + dx, y + (dx % 20))
    pointer.button(False)
    return True


@step
def stroke_kept_focus():
    if not ink.session.strokes:
        return False
    points = [len(stroke) for stroke in ink.session.strokes]
    # GTK may merge motion events sent in one burst; the ends always remain.
    check(len(points) == 1 and points[0] >= 2, "a synthetic pointer stroke reached the sheet (%s points)" % points)
    check(ink.session.active and editor_state.get("focus") == "text", "clicking the panel kept the editor focused")
    if REAL:
        ink.clear()
        for stroke in json.loads(FIXTURE.read_text()):
            ink.session.append(stroke)
        ink.schedule()
        return True
    # Stand in for the recognizer: offer one reading for the current ink.
    ink.candidates = ["bonjour"]
    ink.candidate_generation = ink.session.generation
    expected["text"] = "bonjour "
    ink.insert("bonjour")
    ink.insert_space()
    return True


@step
def recognized():
    if not REAL:
        return True
    if not ink.candidates:
        return False
    print("Wayland synthetic recognition:", ", ".join(ink.candidates), flush=True)
    expected["text"] = ink.candidates[0] + " "
    ink.insert(ink.candidates[0])
    ink.insert_space()
    return True


@step
def inserted():
    if editor_state.get("text") != expected.get("text"):
        return False
    check(not ink.session.strokes, "insertion cleared the ink")
    # The deletions wait for the editor's surrounding text after each commit.
    ink.panel.line_break.clicked()
    ink.panel.backspace.clicked()
    ink.panel.backspace.clicked()
    expected["text"] = expected["text"][:-1]
    return True


@step
def line_break_and_backspace():
    if editor_state.get("text") != expected["text"]:
        return False
    check(True, "line break and two backspaces left %r" % expected["text"])
    ink.commit("xe\u0301")
    ink.panel.backspace.clicked()
    expected["text"] += "x"
    return True


@step
def backspace_deletes_a_whole_character():
    if editor_state.get("text") != expected["text"]:
        return False
    check(True, "backspace deleted a letter with its combining accent")
    editor.stdin.write("focus password\n")
    return True


@step
def password_hides_panel():
    if editor_state.get("focus") != "password" or ink.panel.get_mapped():
        return False
    check(ink.session.sensitive, "a password field marks the session protected")
    ink.insert_space(); ink.insert_line_break(); ink.backspace()
    editor.stdin.write("focus entry\n")
    return True


@step
def entry_shows_panel():
    if editor_state.get("focus") != "entry" or not ink.panel.get_mapped() or ink.session.sensitive:
        return False
    check(editor_state.get("password_length") == 0, "nothing was inserted into the password field")
    return True


started = [GLib.get_monotonic_time()]


def advance():
    if not steps:
        Gtk.main_quit(); return False
    if GLib.get_monotonic_time() - started[0] > (180 if REAL else 60) * 1_000_000:
        failures.append("timed out in " + steps[0].__name__)
        print("FAILED: timed out in", steps[0].__name__, "editor:", editor_state, flush=True)
        Gtk.main_quit(); return False
    if steps[0]():
        steps.pop(0)
        started[0] = GLib.get_monotonic_time()  # Each step has its own time limit.
    return True


GLib.timeout_add(200, advance)
Gtk.main()
editor.terminate()
ink.close()
keyboard.close()
pointer.close()
sys.exit(1 if failures else 0)

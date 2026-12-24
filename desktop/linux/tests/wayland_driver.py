"""Drive the Wayland input method in a headless compositor with synthetic input.

Run by ``wayland-test.sh`` inside a private headless sway session. The
recognizer is replaced by a stub, so no network or handwriting is used: the
test checks activation, the non-focusing layer panel, a synthetic pointer
stroke, insertion through text-input-v3, the line break and backspace keys,
the protected-field rule, resizing, moving and minimizing the panel, and the
trailing space setting.
"""
import json
import os
import subprocess
import sys
import traceback
from pathlib import Path

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
os.environ.setdefault("GDK_BACKEND", "wayland")

import panel as panel_module  # noqa: E402
import panel_settings  # noqa: E402
from editing import is_word  # noqa: E402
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
    ink.insert("bonjour")  # The trailing space setting adds the space.
    return True


@step
def recognized():
    if not REAL:
        return True
    if not ink.candidates:
        return False
    print("Wayland synthetic recognition:", ", ".join(ink.candidates), flush=True)
    candidate = ink.candidates[0]
    expected["text"] = candidate + " "
    ink.insert(candidate)
    if not is_word(candidate):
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
    check(not panel_settings.path().exists(), "no panel settings are written before a change")
    width, height = output_size()
    panel = ink.panel.get_allocation()
    grip = ink.panel.grip.get_allocation()
    # The handle is on the panel's free (top) edge; drag it up and outwards.
    x = width // 2 + 150
    y = height - panel_module.MARGIN - panel.height + grip.y + grip.height // 2
    expected["size"] = (panel.width + 80, panel.height + 60)
    pointer.move(x, y)
    pointer.button(True)
    for i in range(1, 11):
        pointer.move(x + 4 * i, y - 6 * i)
    pointer.button(False)
    return True


def near(size, target):
    return all(abs(a - b) <= 2 for a, b in zip(size, target))


@step
def resized():
    size = (ink.panel.get_allocated_width(), ink.panel.get_allocated_height())
    if not near(size, expected["size"]) or not panel_settings.path().exists():
        return False
    saved = panel_settings.load()
    check(True, "dragging the handle resized the panel to %s" % (size,))
    check(saved["edge"] == "bottom" and near((saved["width"], saved["height"]), size),
          "the new size was saved: %s" % saved)
    ink.panel.move_edge.clicked()
    return True


@step
def moved_to_top():
    if panel_settings.load()["edge"] != "top":
        return False
    children = ink.panel.box.get_children()
    check(ink.panel.layer.get_anchor(ink.panel, ink.panel.layer.Edge.TOP)
          and not ink.panel.layer.get_anchor(ink.panel, ink.panel.layer.Edge.BOTTOM),
          "the panel moved to the top edge and saved it")
    check(children.index(ink.panel.grip) > children.index(ink.panel.status),
          "the resize handle moved to the panel's lower edge")
    # Settings apply to the next panel: the saved size and edge are restored.
    restored = panel_module.WritingPanel(ink)
    check(restored.box.get_size_request() == (panel_settings.load()["width"], panel_settings.load()["height"])
          and restored.layer.get_anchor(restored, restored.layer.Edge.TOP), "a new panel restores them")
    restored.destroy()
    return True


@step
def shrink_at_top():
    grip = ink.panel.grip.get_allocation()
    if grip.y < ink.panel.get_allocated_height() // 2:
        return False  # Not laid out with the handle at the bottom yet.
    width, _height = output_size()
    size = (ink.panel.get_allocated_width(), ink.panel.get_allocated_height())
    x, y = width // 2 - 150, panel_module.MARGIN + grip.y + grip.height // 2
    expected["size"] = (size[0] - 60, size[1] - 40)
    pointer.move(x, y)
    pointer.button(True)
    for i in range(1, 11):
        pointer.move(x + 3 * i, y - 4 * i)
    pointer.button(False)
    return True


@step
def shrunk():
    size = (ink.panel.get_allocated_width(), ink.panel.get_allocated_height())
    saved = panel_settings.load()
    if not near(size, expected["size"]) or not near((saved["width"], saved["height"]), size):
        return False
    check(saved["edge"] == "top", "dragging the handle towards the top edge shrank the panel to %s" % (size,))
    ink.session.append([dict(x=30, y=30, t=0)])
    ink.panel.minimize.clicked()
    return True


@step
def minimized():
    width, height = ink.panel.get_allocated_width(), ink.panel.get_allocated_height()
    if width > 100 or height > 80:
        return False
    check(len(ink.session.strokes) == 1, "minimizing shrank the panel to %dx%d and kept the ink" % (width, height))
    # Click the small tab at the top center with the pointer.
    x, y = output_size()[0] // 2, panel_module.MARGIN + height // 2
    pointer.move(x, y)
    pointer.button(True)
    pointer.button(False)
    return True


@step
def restored_from_tab():
    size = (ink.panel.get_allocated_width(), ink.panel.get_allocated_height())
    if ink.panel.minimized or not near(size, expected["size"]):
        return False
    check(editor_state.get("focus") == "entry" and ink.session.active and len(ink.session.strokes) == 1,
          "the tab restored the panel at %s with its ink, and the field kept the focus" % (size,))
    ink.panel.show_settings.clicked()
    ink.panel.setting_checks["trailing_space"].set_active(False)
    ink.candidates, ink.candidate_generation = ["ok"], ink.session.generation
    ink.insert("ok")
    return True


@step
def no_trailing_space_when_disabled():
    if editor_state.get("entry") != "ok":
        return False
    check(not panel_settings.load()["trailing_space"] and editor_state.get("focus") == "entry",
          "with the setting off, a word is inserted without a space and the setting is saved")
    return True


started = [GLib.get_monotonic_time()]


def advance():
    if not steps:
        Gtk.main_quit(); return False
    if GLib.get_monotonic_time() - started[0] > (180 if REAL else 60) * 1_000_000:
        failures.append("timed out in " + steps[0].__name__)
        print("FAILED: timed out in", steps[0].__name__, "editor:", editor_state, flush=True)
        Gtk.main_quit(); return False
    try:
        done = steps[0]()
    except Exception:  # An exception would remove this timer and hang the test.
        traceback.print_exc()
        failures.append("error in " + steps[0].__name__)
        Gtk.main_quit(); return False
    if done:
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

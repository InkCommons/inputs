import json, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'linux'))
import inkcommons_ibus as app
from gi.repository import GLib, Gtk, IBus
IBus.init()
bus = IBus.Bus()
engine = app.InkEngine(connection=bus.get_connection(), object_path='/org/inkcommons/Test')
engine.do_focus_in()
with open(ROOT / 'macos/Tests/fixtures/bonjour.json') as f:
    for stroke in json.load(f):
        engine.session.append(stroke)
started = GLib.get_monotonic_time()
def check():
    if engine.candidates:
        print('Linux synthetic recognition:', ', '.join(engine.candidates), flush=True)
        Gtk.main_quit(); return False
    if GLib.get_monotonic_time() - started > 60_000_000:
        print('FAILED: recognition timed out', flush=True)
        Gtk.main_quit(); return False
    return True
GLib.timeout_add(250, check)
Gtk.main()
assert engine.candidates

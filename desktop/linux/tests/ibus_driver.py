import json, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "linux"))
import inkcommons_ibus as app
from gi.repository import GLib
class TestEngine(app.InkEngine):
    __gtype_name__ = 'InkCommonsIBusTestEngine'
    def do_focus_in(self):
        super().do_focus_in()
        with open(ROOT / 'macos/Tests/fixtures/bonjour.json') as f:
            for stroke in json.load(f): self.session.append(stroke)
        GLib.timeout_add(300, self.try_insert)
    def try_insert(self):
        if self.candidates:
            self.insert(self.candidates[0]); self.insert_space(); return False
        return self.session.active
app.InkEngine = TestEngine
app.main()

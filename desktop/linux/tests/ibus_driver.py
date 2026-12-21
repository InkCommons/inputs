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
        self.continued = False
        with open(ROOT / 'macos/Tests/fixtures/bonjour.json') as f:
            for stroke in json.load(f): self.session.append(stroke)
        GLib.timeout_add(300, self.try_insert)
    def try_insert(self):
        if self.candidates:
            if not self.continued:
                previous = self.candidates[0]
                buttons = self.panel.candidates.get_children()
                assert buttons and buttons[0].get_sensitive()
                self.session.begin_stroke(); self.mark_candidates_stale()
                assert self.panel.candidates.get_children()[0] is buttons[0]
                assert not buttons[0].get_sensitive()
                self.insert(previous)  # A stale reading must never be committed.
                point = dict(self.session.strokes[-1][-1]); point['x'] += 10; point['t'] += 10
                self.session.append([point]); self.continued = True; self.schedule()
                return True
            self.insert(self.candidates[0]); self.insert_space(); return False
        return self.session.active
app.InkEngine = TestEngine
app.main()

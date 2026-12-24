import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import panel_settings
from panel_settings import DEFAULTS, drag_size


class PanelSettingsTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.file = Path(directory.name) / "config" / "linux-panel.json"
        patcher = patch.object(panel_settings, "path", lambda: self.file)
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_defaults_then_saved_values(self):
        self.assertEqual(panel_settings.load(), DEFAULTS)
        changed = dict(DEFAULTS, edge="top", width=900, height=260, trailing_space=False)
        self.assertTrue(panel_settings.save(dict(changed, other=1)))
        self.assertEqual(json.loads(self.file.read_text()), changed)
        self.assertEqual(panel_settings.load(), changed)

    def test_invalid_files_and_values_fall_back_to_defaults(self):
        self.file.parent.mkdir(parents=True)
        for content in ("{", "[]", json.dumps({"edge": "left", "width": True, "height": 50}),
                        json.dumps({"width": "800", "height": 10 ** 6})):
            self.file.write_text(content)
            self.assertEqual(panel_settings.load(), DEFAULTS, content)
        self.file.write_text(json.dumps({"height": 420, "auto_recognize": False, "trailing_space": 0}))
        self.assertEqual(panel_settings.load(), dict(DEFAULTS, height=420, auto_recognize=False))

    def test_unwritable_directory(self):
        self.file.parent.write_text("not a directory")
        self.assertFalse(panel_settings.save(DEFAULTS))

    def test_drag_resizes_around_the_center_and_the_anchored_edge(self):
        limits = ((500, 250), (1280, 776))
        # Bottom edge: dragging up makes the panel taller, outwards makes it wider on both sides.
        self.assertEqual(drag_size((700, 300), (100, -290), (140, -350), True, *limits), (780, 360))
        self.assertEqual(drag_size((700, 300), (-100, -290), (-140, -350), True, *limits), (780, 360))
        self.assertEqual(drag_size((700, 300), (100, -290), (60, -260), True, *limits), (620, 270))
        # Top edge: dragging down makes it taller.
        self.assertEqual(drag_size((700, 300), (0, 290), (0, 330), False, *limits), (700, 340))
        # Limits: contents minimum and screen size.
        self.assertEqual(drag_size((700, 300), (100, -290), (0, 0), True, *limits), (500, 250))
        self.assertEqual(drag_size((700, 300), (100, -290), (900, -900), True, *limits), (1280, 776))


if __name__ == "__main__":
    unittest.main()

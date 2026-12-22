"""Exercise the GTK panel with synthetic events and no IBus or model connection."""
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import inkcommons_ibus as app


def event(x, y):
    return SimpleNamespace(x=x, y=y, time=10, button=1, get_axis=lambda axis: (False, 0))


class ToolbarTests(unittest.TestCase):
    def setUp(self):
        self.engine = Mock(session=app.Session(), content_sensitive=False)
        self.engine.session.activate()
        with patch.object(app, "WebKit2", SimpleNamespace(WebView=app.Gtk.DrawingArea)):
            self.panel = app.WritingPanel(self.engine)
        self.engine.panel = self.panel
        self.addCleanup(self.panel.destroy)

    def test_tool_buttons_and_erase_crossing(self):
        panel = self.panel
        session = self.engine.session
        session.append([dict(x=50, y=30)])
        session.append([dict(x=50, y=90)])
        panel.eraser.clicked()
        self.assertTrue(panel.eraser.get_active())
        self.assertFalse(panel.pen.get_active())
        panel.down(None, event(5, 30))
        panel.up(None, event(100, 30))
        self.assertEqual(session.strokes, [[dict(x=50, y=90)]])
        self.assertTrue(panel.eraser.get_active())
        panel.eraser_once.set_active(True)
        panel.down(None, event(50, 90))
        panel.up(None, event(50, 90))
        self.assertEqual(session.strokes, [])
        self.assertFalse(panel.eraser.get_active())
        self.assertTrue(panel.pen.get_active())
        session.undo()
        self.assertEqual(session.strokes, [[dict(x=50, y=90)]])
        session.undo()
        self.assertEqual(session.strokes, [[dict(x=50, y=30)], [dict(x=50, y=90)]])
        panel.eraser.clicked()
        panel.pen.clicked()
        self.assertFalse(panel.eraser.get_active())
        self.assertTrue(panel.pen.get_active())

    def test_interrupted_eraser_cannot_follow_focus(self):
        panel = self.panel
        panel.eraser.set_active(True)
        self.assertTrue(self.panel.eraser.get_active())
        panel.down(None, event(10, 10))
        app.InkEngine.do_focus_out(self.engine)
        self.assertIsNone(panel.erase_previous)
        app.InkEngine.do_focus_in(self.engine)
        self.engine.session.append([dict(x=20, y=10)])
        panel.move(None, event(30, 10))
        self.assertEqual(self.engine.session.strokes, [[dict(x=20, y=10)]])

    def test_protected_field_interrupts_eraser(self):
        self.panel.eraser.set_active(True)
        self.assertTrue(self.panel.eraser.get_active())
        self.panel.down(None, event(10, 10))
        app.InkEngine.do_set_content_type(self.engine, app.IBus.InputPurpose.PASSWORD, 0)
        self.assertIsNone(self.panel.erase_previous)
        self.assertFalse(self.panel.down(None, event(10, 10)))

    def test_clear_discards_unfinished_stroke(self):
        self.panel.down(None, event(10, 10))
        app.InkEngine.clear(self.engine)
        self.panel.up(None, event(20, 20))
        self.engine.stroke_finished.assert_not_called()


if __name__ == "__main__":
    unittest.main()

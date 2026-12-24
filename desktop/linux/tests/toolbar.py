"""Exercise the GTK panel with synthetic events and no IBus or model connection."""
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import inkcommons_ibus as app
import panel as panel_module


def event(x, y):
    return SimpleNamespace(x=x, y=y, time=10, button=1, get_axis=lambda axis: (False, 0))


class ToolbarTests(unittest.TestCase):
    def setUp(self):
        self.engine = Mock(session=app.Session(), content_sensitive=False)
        self.engine.session.activate()
        with patch.object(panel_module, "WebKit2", SimpleNamespace(WebView=app.Gtk.DrawingArea)):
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
        app.InkController.focus_out(self.engine)
        self.assertIsNone(panel.erase_previous)
        app.InkController.focus_in(self.engine)
        self.engine.session.append([dict(x=20, y=10)])
        panel.move(None, event(30, 10))
        self.assertEqual(self.engine.session.strokes, [[dict(x=20, y=10)]])

    def test_protected_field_interrupts_eraser(self):
        self.panel.eraser.set_active(True)
        self.assertTrue(self.panel.eraser.get_active())
        self.panel.down(None, event(10, 10))
        app.InkController.set_content_sensitive(self.engine, True)
        self.assertIsNone(self.panel.erase_previous)
        self.assertFalse(self.panel.down(None, event(10, 10)))

    def test_ibus_protected_purposes(self):
        for purpose, sensitive in ((app.IBus.InputPurpose.PASSWORD, True), (app.IBus.InputPurpose.PIN, True),
                                   (app.IBus.InputPurpose.FREE_FORM, False)):
            engine = Mock()
            app.InkEngine.do_set_content_type(engine, purpose, 0)
            engine.set_content_sensitive.assert_called_once_with(sensitive)

    def test_pressure_shapes(self):
        for returned, expected in (((False, 0.0), None), (None, None), (False, None), ((True, 0.4), 0.4), (0.7, 0.7)):
            pen = SimpleNamespace(x=1, y=2, time=3, get_axis=lambda axis, value=returned: value)
            self.assertEqual(app.WritingPanel.point(pen).get("pressure"), expected, returned)

    def test_line_break_and_backspace_keys(self):
        panel = self.panel
        for button in (panel.space, panel.line_break, panel.backspace):
            self.assertFalse(button.get_can_focus())
        self.assertIs(panel.line_break.get_parent(), panel.space.get_parent())
        separators = panel.space.get_parent().get_children()
        self.assertEqual(separators.index(panel.line_break), separators.index(panel.space) + 1)
        self.assertEqual(panel.line_break.get_accessible().get_name(), "Insert line break")
        panel.line_break.clicked()
        panel.backspace.clicked()
        self.engine.insert_line_break.assert_called_once_with()
        self.engine.backspace.assert_called_once_with()

    def test_separators_keep_pending_ink(self):
        engine = self.engine
        engine.insert_separator = lambda text: app.InkController.insert_separator(engine, text)
        engine.session.append([dict(x=10, y=10)])
        generation = engine.session.generation
        app.InkController.insert_line_break(engine)
        app.InkController.backspace(engine)
        engine.commit.assert_called_once_with("\n")
        engine.delete_previous.assert_called_once_with()
        self.assertTrue(engine.session.may_commit(generation, "bonjour"))
        engine.session.set_sensitive(True)
        app.InkController.insert_line_break(engine)
        app.InkController.backspace(engine)
        engine.commit.assert_called_once_with("\n")
        engine.delete_previous.assert_called_once_with()

    def test_ibus_backspace_is_a_forwarded_key(self):
        engine = Mock()
        app.InkEngine.delete_previous(engine)
        self.assertEqual(engine.forward_key_event.call_args_list, [
            ((app.IBus.KEY_BackSpace, app.BACKSPACE_KEYCODE, 0),),
            ((app.IBus.KEY_BackSpace, app.BACKSPACE_KEYCODE, app.IBus.ModifierType.RELEASE_MASK),)])

    def test_minimized_panel_keeps_ink_across_fields(self):
        panel, engine = self.panel, self.engine
        engine.session.append([dict(x=10, y=10)])
        panel.reveal()
        self.assertTrue(panel.box.get_visible())
        self.assertFalse(panel.restore.get_visible())
        self.assertFalse(panel.minimize.get_can_focus() or panel.restore.get_can_focus())
        panel.down(None, event(20, 20))
        panel.minimize.clicked()
        self.assertTrue(panel.minimized)
        self.assertEqual(panel.current, [])  # An unfinished stroke is dropped.
        self.assertFalse(panel.box.get_visible())
        self.assertTrue(panel.restore.get_visible())
        self.assertEqual(engine.session.strokes, [[dict(x=10, y=10)]])
        self.assertTrue(panel.web.get_visible())  # The recognizer host stays mapped.
        # Another field: the panel comes back minimized.
        app.InkController.focus_out(engine)
        self.assertFalse(panel.get_visible())
        app.InkController.focus_in(engine)
        self.assertTrue(panel.get_visible())
        self.assertFalse(panel.box.get_visible())
        self.assertTrue(panel.restore.get_visible())
        panel.restore.clicked()
        self.assertFalse(panel.minimized)
        self.assertTrue(panel.box.get_visible())
        self.assertFalse(panel.restore.get_visible())

    def test_clear_discards_unfinished_stroke(self):
        self.panel.down(None, event(10, 10))
        app.InkEngine.clear(self.engine)
        self.panel.up(None, event(20, 20))
        self.engine.stroke_finished.assert_not_called()


if __name__ == "__main__":
    unittest.main()

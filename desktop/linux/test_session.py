import unittest
from session import Session


class SessionTest(unittest.TestCase):
    def test_one_undo_per_eraser_gesture(self):
        session = Session()
        session.activate()
        original = [[dict(x=x, y=0)] for x in (10, 50, 90)]
        for stroke in original:
            session.append(stroke)
        session.begin_erase()
        session.erase(10, 0)
        session.erase(90, 0)
        session.end_erase()
        self.assertEqual(session.strokes, original[1:2])
        session.append([dict(x=200, y=0)])
        session.undo()
        self.assertEqual(session.strokes, original[1:2])
        session.begin_erase()
        session.erase(200, 0)
        session.end_erase()
        generation = session.generation
        session.undo()
        self.assertEqual(session.strokes, original)
        self.assertFalse(session.may_commit(generation, 'previous'))
        session.undo()
        self.assertEqual(session.strokes, original[:2])

    def test_no_undo_across_session_boundaries(self):
        for operation in ("activate", "deactivate", "clear", "sensitive"):
            session = Session()
            session.activate()
            session.append([dict(x=10, y=10)])
            session.begin_erase()
            session.erase(10, 10)
            session.end_erase()
            session.append([dict(x=20, y=20)])
            session.begin_erase()
            session.erase(20, 20)
            if operation == "sensitive":
                session.set_sensitive(True)
                session.set_sensitive(False)
            else:
                getattr(session, operation)()
            session.end_erase()
            session.undo()
            self.assertEqual(session.strokes, [], operation)

    def test_eraser_removes_segments_and_dots_and_invalidates_reading(self):
        session = Session()
        session.activate()
        session.append([{'x': 0, 'y': 0}, {'x': 100, 'y': 0}])
        session.append([{'x': 50, 'y': 50}])
        generation = session.generation
        self.assertFalse(session.erase(50, 30, 5))
        self.assertEqual(generation, session.generation)
        self.assertTrue(session.erase(50, 3, 5))
        self.assertFalse(session.may_commit(generation, 'old'))
        self.assertEqual(1, len(session.strokes))
        self.assertTrue(session.erase(50, 50, 5))
        self.assertEqual([], session.strokes)

    def test_stale_focus_ink_and_sensitive(self):
        session = Session()
        session.activate()
        session.append([{"x": 1, "y": 2, "t": 3}])
        first = session.generation
        self.assertTrue(session.may_commit(first, "bonjour"))
        session.begin_stroke()
        self.assertFalse(session.may_commit(first, "bonjour"))
        session.append([{"x": 3, "y": 4, "t": 5}])
        self.assertFalse(session.may_commit(first, "bonjour"))
        second = session.generation
        session.deactivate()
        session.activate()
        session.append([{"x": 1, "y": 2, "t": 3}])
        self.assertFalse(session.may_commit(second, "bonjour"))
        session.set_sensitive(True)
        session.append([{"x": 1, "y": 2, "t": 3}])
        self.assertFalse(session.strokes)
        self.assertFalse(session.may_commit(session.generation, "secret"))


if __name__ == "__main__":
    unittest.main()

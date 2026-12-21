import unittest
from session import Session


class SessionTest(unittest.TestCase):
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

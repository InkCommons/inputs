import unittest

from editing import at_end, backspace_span, is_word, last_cluster_length


class BackspaceTest(unittest.TestCase):
    def test_previous_character_is_a_whole_grapheme(self):
        for before, length in (("abc", 1), ("e\u0301", 3), ("a👩\u200d💻", 11), ("x👍🏽", 8),
                               ("🇫🇷🇫🇷", 8), ("🇫🇷🇫", 4), ("a\r\n", 2), ("é", 2), ("", 0)):
            self.assertEqual(last_cluster_length(before), length, repr(before))

    def test_span_relative_to_the_cursor(self):
        text = "née x²".encode()
        self.assertEqual(backspace_span(text, 3, 3), (2, 0))  # "é"
        self.assertEqual(backspace_span(text, len(text), len(text)), (2, 0))  # "²"
        self.assertEqual(backspace_span(text, 0, 0), (0, 0))
        # A selection is deleted as a whole, whichever end holds the cursor.
        self.assertEqual(backspace_span(text, 1, 4), (0, 3))
        self.assertEqual(backspace_span(text, 4, 1), (3, 0))

    def test_inconsistent_state_deletes_nothing(self):
        text = "é".encode()
        self.assertIsNone(backspace_span(text, 3, 3))  # Past the end.
        self.assertIsNone(backspace_span(text, 1, 1))  # Inside a character.
        self.assertIsNone(backspace_span(text, 2, 1))  # Selection splits a character.


class TrailingSpaceTest(unittest.TestCase):
    def test_words_take_a_trailing_space(self):
        for text in ("bonjour", "l’été", "aujourd'hui", "peut-être", "e\u0301te\u0301", "42", "x²"):
            self.assertTrue(is_word(text), text)
        for text in ("", "a b", "x+1", "-a", "a-", "\\frac{1}{2}", "👍", "bonjour."):
            self.assertFalse(is_word(text), text)

    def test_only_at_the_end_without_selection(self):
        self.assertTrue(at_end(b"", 0, 0))
        self.assertTrue(at_end("le ".encode(), 3, 3))
        self.assertFalse(at_end("le ".encode(), 2, 2))
        self.assertFalse(at_end("le ".encode(), 3, 0))


if __name__ == "__main__":
    unittest.main()

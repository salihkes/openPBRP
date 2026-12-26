"""Tests how chat text is cleaned before it is relayed."""

import unittest

from server.world.chat_text import clean_text


class ChatTextTest(unittest.TestCase):
    def test_text_is_cleaned(self):
        self.assertEqual(clean_text(" a \x00b\x07 \n\t c\u202e\u2066d  "), "a b cd")
        self.assertEqual(clean_text("\x00\x01 \n"), "")
        self.assertEqual(clean_text("zażółć 🇵🇱 <b>&amp;"), "zażółć 🇵🇱 <b>&amp;")

if __name__ == "__main__":
    unittest.main()

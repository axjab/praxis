"""Tests for TLDR's file age helper."""

from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "skills" / "tldr"))

from file_age import format_age  # noqa: E402


class FormatAgeTest(unittest.TestCase):
    def test_uses_largest_whole_unit(self):
        self.assertEqual(format_age(0), "0 seconds ago")
        self.assertEqual(format_age(1), "1 second ago")
        self.assertEqual(format_age(59.9), "59 seconds ago")
        self.assertEqual(format_age(60), "1 minute ago")
        self.assertEqual(format_age(3 * 3600 + 59), "3 hours ago")
        self.assertEqual(format_age(86400), "1 day ago")
        self.assertEqual(format_age(364 * 86400), "364 days ago")
        self.assertEqual(format_age(2 * 365 * 86400), "2 years ago")

    def test_future_modification_time_is_unavailable(self):
        self.assertTrue(format_age(-1).startswith("unavailable"))


if __name__ == "__main__":
    unittest.main()

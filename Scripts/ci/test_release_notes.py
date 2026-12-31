import unittest

from release_notes import render


class ReleaseNotesTests(unittest.TestCase):
    top = "## 1.2.0（2026-12-01）\n"
    notes = "### 中文\n\n- 新版\n\n### English\n\n- New version\n"

    def test_ci_and_release_select_the_same_notes(self):
        text = self.top + self.notes + "## 1.1.0（2026-10-01）\n- 旧版\n"
        result = render(text)
        self.assertEqual(render(text, "1.2.0"), result)
        zh, en = result.split("### English")
        self.assertIn("- 新版", zh)
        self.assertIn("- New version", en)
        self.assertNotIn("旧版", result)
        for part in (zh, en):
            self.assertIn("Proxi-macos.dmg", part)
            self.assertIn("ZIP", part)
            self.assertIn("Developer ID", part)

    def test_release_uses_exact_tag_and_rejects_duplicates(self):
        first = self.top + self.notes
        second = first.replace("1.2.0", "1.1.0").replace("New version", "Previous")
        self.assertIn("Previous", render(first + second, "1.1.0"))
        for version in (None, "1.2", "1.2.1", "1.2.0"):
            with self.assertRaises(ValueError):
                render(first + first, version)

    def test_invalid_or_incomplete_translations_fail(self):
        for body in ("", "- 只有中文", "### English\n- Only", self.notes * 2,
                     self.notes.replace("- 新版", " "), self.notes.replace("- New version", ""),
                     "前言\n" + self.notes, self.notes.replace("### English", "### english")):
            with self.subTest(body=body), self.assertRaises(ValueError):
                render(self.top + body)

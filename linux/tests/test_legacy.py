import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from burnrate import legacy


class LegacyMigrationTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        patcher = mock.patch.dict(os.environ, {"XDG_CONFIG_HOME": str(self.root)})
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_moves_settings_and_autostart(self):
        (self.root / "usageai-bar").mkdir()
        (self.root / "usageai-bar" / "settings.json").write_text('{"currency": "TRY"}')
        (self.root / "autostart").mkdir()
        old_entry = self.root / "autostart" / "io.github.kutluhangil.UsageAIBar.desktop"
        old_entry.write_text("[Desktop Entry]")

        legacy.migrate()

        self.assertEqual((self.root / "burnrate" / "settings.json").read_text(), '{"currency": "TRY"}')
        self.assertFalse((self.root / "usageai-bar").exists())
        self.assertFalse(old_entry.exists())
        new_entry = (self.root / "autostart" / "io.github.kutluhangil.Burnrate.desktop").read_text()
        self.assertIn("Exec=burnrate --background", new_entry)

    def test_keeps_existing_new_settings(self):
        for name, body in (("usageai-bar", "old"), ("burnrate", "new")):
            (self.root / name).mkdir()
            (self.root / name / "settings.json").write_text(body)

        legacy.migrate()

        self.assertEqual((self.root / "burnrate" / "settings.json").read_text(), "new")
        self.assertTrue((self.root / "usageai-bar").exists())

    def test_nothing_to_move(self):
        legacy.migrate()
        self.assertFalse((self.root / "burnrate").exists())
        self.assertFalse((self.root / "autostart").exists())


if __name__ == "__main__":
    unittest.main()

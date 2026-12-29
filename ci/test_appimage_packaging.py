"""The Hub AppImage is a portable Linux package beside the .deb."""

from __future__ import annotations

import os
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "packaging" / "linux" / "build_appimage.sh"


class AppImagePackagingTest(unittest.TestCase):
    def test_desktop_file_stays_inside_the_image(self) -> None:
        desktop = (ROOT / "packaging" / "linux" / "appimage" / "blazium-hub.desktop").read_text(encoding="utf-8")
        self.assertIn("Exec=blazium-hub %u", desktop)
        self.assertIn("Icon=blazium-hub", desktop)
        self.assertIn("x-scheme-handler/blazium", desktop)
        self.assertNotIn("/opt/blazium", desktop)
        self.assertTrue((ROOT / "packaging" / "linux" / "appimage" / "blazium-hub.png").is_file())

    def test_stage_only_puts_the_programs_side_by_side(self) -> None:
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = root / "bin"
            source.mkdir()
            for name in ("blazium-hub", "blazium-cli", "crash_reporter", "blazium"):
                path = source / name
                path.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
                path.chmod(0o755)
            (source / "VERSION").write_text("0.1.50\n", encoding="utf-8")
            (source / "crash_reporter.version").write_text("0.1.50\n", encoding="utf-8")
            staged = root / "AppDir"
            done = subprocess.run(
                [str(SCRIPT), "--source", str(source), "--version", "0.1.50", "--output", str(staged), "--stage-only"],
                check=False,
                capture_output=True,
                text=True,
            )
            self.assertEqual(done.returncode, 0, done.stderr)
            self.assertTrue((staged / "usr/bin/.blazium-appimage").is_file())
            for name in ("blazium-hub", "blazium-cli", "crash_reporter", "blazium"):
                program = staged / "usr" / "bin" / name
                self.assertTrue(program.is_file(), name)
                self.assertTrue(program.stat().st_mode & stat.S_IXUSR)
            self.assertEqual((staged / "usr" / "bin" / "VERSION").read_text(encoding="utf-8"), "0.1.50\n")
            self.assertTrue(os.access(staged / "AppRun", os.X_OK))
            self.assertIn("Exec=blazium-hub %u", (staged / "blazium-hub.desktop").read_text(encoding="utf-8"))
            self.assertTrue((staged / "usr" / "share" / "doc" / "blazium-hub" / "LICENSE.txt").is_file())

    def test_release_uploads_the_appimage_without_replacing_the_deb(self) -> None:
        workflow = (ROOT / ".github" / "workflows" / "cicd.yml").read_text(encoding="utf-8")
        self.assertIn("packaging/linux/build_appimage.sh", workflow)
        self.assertIn("BlaziumHub-${{ needs.resolve-engine.outputs.version }}-x86_64.AppImage", workflow)
        self.assertIn("appimage.json", workflow)
        register = workflow.split("register \"Blazium Hub\" linux x86_64", 1)[0]
        self.assertNotIn("AppImage", register.split("Register with Cerebro", 1)[1])


if __name__ == "__main__":
    unittest.main()

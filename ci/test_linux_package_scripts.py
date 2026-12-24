"""Run the Debian package scripts in a scratch folder and check that they send nothing."""
from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

LINUX = Path(__file__).resolve().parent.parent / "packaging" / "linux"
SH = shutil.which("sh")
NETWORK = ("curl", "wget", "nc", "python3", "python", "perl", "busybox", "openssl")


@unittest.skipUnless(SH, "needs a POSIX shell")
class PackageScriptsTest(unittest.TestCase):
    def run_script(self, name: str, *args: str) -> str:
        """Run a copy whose system paths point into a scratch root. Returns the commands it called."""
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        rel = root.as_posix()
        text = (LINUX / name).read_text(encoding="utf-8")
        for path in ("/opt/blazium", "/usr/", "/etc/"):
            text = text.replace(path, rel + path)
        (root / "script").write_text(text, encoding="utf-8", newline="\n")
        for d in ("opt/blazium/bin", "usr/bin", "usr/share/applications", "etc", "stub", "home"):
            (root / d).mkdir(parents=True)
        log = root / "calls"
        log.touch()
        stub = f'#!/bin/sh\necho "${{0##*/}} $*" >> "{log.as_posix()}"\n'
        # The first stub folder wins, so a network command never runs for real.
        for command in NETWORK + ("dpkg-query", "dpkg", "update-desktop-database", "xdg-mime"):
            self.write_program(root / "stub" / command, stub)
        for program in ("blazium-cli", "blazium-hub"):
            self.write_program(root / "opt/blazium/bin" / program, stub)
        env = {k: v for k, v in os.environ.items() if not k.startswith("BLAZIUM_")}
        # postrm deletes a file under HOME.
        env.pop("SUDO_USER", None)
        env["HOME"] = (root / "home").as_posix()
        env["PATH"] = str(root / "stub") + os.pathsep + env["PATH"]
        done = subprocess.run([SH, (root / "script").as_posix(), *args], env=env, capture_output=True, text=True, timeout=60)
        self.assertEqual(done.returncode, 0, done.stderr)
        return log.read_text(encoding="utf-8")

    @staticmethod
    def write_program(path: Path, text: str) -> None:
        path.write_text(text, encoding="utf-8", newline="\n")
        path.chmod(0o755)

    def assert_no_network(self, calls: str) -> None:
        for line in calls.splitlines():
            self.assertNotIn(line.split()[0], NETWORK, calls)
            self.assertNotIn("update apply", line)

    def test_install_and_upgrade_send_nothing(self) -> None:
        for args in (("configure", ""), ("configure", "0.1.0")):
            with self.subTest(args=args):
                calls = self.run_script("postinst", *args)
                self.assert_no_network(calls)
                # The rest of the script still ran.
                self.assertIn("--ensure-hub-remote", calls)
                self.assertIn("x-scheme-handler/blazium", calls)

    def test_removal_sends_nothing(self) -> None:
        for name, arg in (("prerm", "remove"), ("postrm", "remove"), ("postrm", "purge")):
            with self.subTest(script=name, arg=arg):
                calls = self.run_script(name, arg)
                self.assert_no_network(calls)


if __name__ == "__main__":
    unittest.main()

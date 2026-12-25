#!/usr/bin/env python3
"""Offline tests for the engine build choice."""

from __future__ import annotations

import io
import json
import unittest
import urllib.error
from contextlib import redirect_stderr
from unittest import mock

import resolve_engine_build as rb


class Service:
    """A CDN and GitHub with the builds a test adds."""

    def __init__(self) -> None:
        self.pages: dict[str, str] = {f"{rb.CDN}/catalog/versions/{c}.json": "[]" for c in ("release", "nightly", "prerelease")}

    def add(self, channel: str, version: str, day: int, branch: str = rb.BRANCH, status: str = "ahead", draft: bool = False) -> str:
        sha = f"{len(self.pages):040x}"
        base = f"{rb.CDN}/{channel}/{version}"
        catalog = f"{rb.CDN}/catalog/versions/{channel}.json"
        self.pages[catalog] = json.dumps(
            json.loads(self.pages[catalog]) + [{"version": version, "released_on": f"2026-12-{day:02}T08:00:00.0379Z"}]
        )
        names = [f"BlaziumEditor_v{version}{s}" for s in ("_linux.mono.x86_64.zip", "_linux.x86_64.zip", "_windows.64bit.zip")]
        self.pages[f"{base}/editors.json"] = json.dumps(
            [{"filename": n, "download_url": f"{base}/{n}", "reference": branch} for n in names]
        )
        for name in names:
            self.pages[f"{base}/{name}"] = ""
        self.pages[f"{base}/changelog.txt"] = f"Changelog: {'a' * 40} -> {sha}\n\nSummary:\n"
        tag = f"v{version}" + {"release": "", "nightly": "-nightly", "prerelease": "-prerelease"}[channel]
        if not draft:
            self.pages[f"{rb.API}/releases/tags/{tag}"] = json.dumps({"draft": False, "prerelease": channel != "release"})
        self.pages[f"{rb.API}/compare/{sha}...{rb.BRANCH}?per_page=1"] = json.dumps({"status": status})
        return sha

    def request(self, url: str, method: str = "GET") -> str:
        if url not in self.pages:
            raise rb.Missing(url)
        return self.pages[url]

    def resolve(self) -> dict[str, str]:
        with mock.patch.object(rb, "request", self.request), redirect_stderr(io.StringIO()):
            return rb.resolve()


class ChoiceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.service = Service()
        self.old = self.service.add("nightly", "0.9.36", 12)

    def test_newer_release_wins_over_nightly(self) -> None:
        sha = self.service.add("release", "0.9.83", 19)
        build = self.service.resolve()
        self.assertEqual((build["channel"], build["version"], build["sha"]), ("release", "0.9.83", sha))
        self.assertEqual(build["linux_url"], f"{rb.CDN}/release/0.9.83/BlaziumEditor_v0.9.83_linux.x86_64.zip")
        self.assertEqual(build["windows_url"], f"{rb.CDN}/release/0.9.83/BlaziumEditor_v0.9.83_windows.64bit.zip")

    def test_newer_nightly_wins_over_release(self) -> None:
        self.service.add("release", "0.9.83", 19)
        self.service.add("nightly", "0.9.90", 20)
        self.assertEqual(self.service.resolve()["version"], "0.9.90")

    def test_blazium_dev_is_never_used(self) -> None:
        # Also when its commit was merged into blazium_4.8 later.
        self.service.add("release", "0.6.1001", 20, branch="blazium-dev", status="ahead")
        self.assertEqual(self.service.resolve()["sha"], self.old)

    def test_commit_outside_the_branch_is_skipped(self) -> None:
        for day, status in enumerate(("diverged", "behind"), 20):
            self.service.add("release", f"0.9.{day}", day, status=status)
        self.assertEqual(self.service.resolve()["sha"], self.old)

    def test_draft_is_skipped(self) -> None:
        self.service.add("release", "0.9.99", 20, draft=True)
        self.assertEqual(self.service.resolve()["sha"], self.old)

    def test_prerelease_channel_is_not_used(self) -> None:
        self.service.add("prerelease", "0.9.99", 20)
        self.assertEqual(self.service.resolve()["sha"], self.old)

    def test_missing_files_are_skipped(self) -> None:
        for name in ("editors.json", "changelog.txt", "BlaziumEditor_v0.9.99_linux.x86_64.zip", "BlaziumEditor_v0.9.99_windows.64bit.zip"):
            with self.subTest(name):
                self.setUp()
                self.service.add("release", "0.9.99", 20)
                del self.service.pages[f"{rb.CDN}/release/0.9.99/{name}"]
                self.assertEqual(self.service.resolve()["sha"], self.old)

    def test_changelog_without_a_commit_is_skipped(self) -> None:
        self.service.add("release", "0.9.99", 20)
        self.service.pages[f"{rb.CDN}/release/0.9.99/changelog.txt"] = "no commit here"
        self.assertEqual(self.service.resolve()["sha"], self.old)

    def test_nothing_usable_stops_the_run(self) -> None:
        self.service.pages[f"{rb.CDN}/catalog/versions/nightly.json"] = "[]"
        with self.assertRaises(SystemExit):
            self.service.resolve()


class RequestTests(unittest.TestCase):
    def ask(self, url: str, code: int) -> None:
        error = urllib.error.HTTPError(url, code, "", None, None)  # type: ignore[arg-type]
        with mock.patch.object(rb.urllib.request, "urlopen", side_effect=error), mock.patch.object(rb.time, "sleep"):
            rb.request(url)

    def test_missing_file(self) -> None:
        for code in (403, 404):
            with self.assertRaises(rb.Missing):
                self.ask(f"{rb.CDN}/x", code)

    def test_outage_or_rate_limit_stops_the_run(self) -> None:
        for url, code in ((f"{rb.CDN}/x", 503), (f"{rb.API}/x", 403)):
            with self.assertRaises(SystemExit):
                self.ask(url, code)


if __name__ == "__main__":
    unittest.main()

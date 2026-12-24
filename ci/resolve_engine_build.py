#!/usr/bin/env python3
"""Pick the newest published engine build that belongs to blazium_4.8.

Releases and nightlies count the same: the newest one wins. A build is used only when
- its GitHub release is published (a draft is not visible under its tag),
- the catalog files say it was built from blazium_4.8, never blazium-dev,
- its commit is on blazium_4.8,
- the Linux and Windows x86_64 editors can be downloaded.

An unusable build is skipped with a reason. A network or server error stops the run, so an
outage never picks an older engine by accident.
"""

from __future__ import annotations

import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime
from typing import Any

CDN = "https://cdn.blazium.app"
API = "https://api.github.com/repos/blazium-games/blazium"
BRANCH = "blazium_4.8"
CHANNELS = {"release": "", "nightly": "-nightly"}
EDITORS = {"linux_url": "_linux.x86_64.zip", "windows_url": "_windows.64bit.zip"}
CHANGELOG_RE = re.compile(r"^Changelog:\s*[0-9a-fA-F]{7,40}\s*->\s*([0-9a-fA-F]{40})\s*$", re.MULTILINE)
VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")


class Missing(Exception):
    """The file or release is not there."""


class Skip(Exception):
    """This build cannot be used."""


def request(url: str, method: str = "GET", attempts: int = 4) -> str:
    headers = {"Cache-Control": "no-cache", "User-Agent": "blazium-hub-ci"}
    github = url.startswith(API)
    if github and os.environ.get("GH_TOKEN"):
        headers["Authorization"] = f"Bearer {os.environ['GH_TOKEN']}"
    for attempt in range(1, attempts + 1):
        try:
            req = urllib.request.Request(url, headers=headers, method=method)
            with urllib.request.urlopen(req, timeout=30) as resp:
                return resp.read().decode("utf-8", "replace")
        except urllib.error.HTTPError as exc:
            # The CDN answers 403 for a file that was uploaded without public access.
            if exc.code == 404 or (exc.code == 403 and not github):
                raise Missing(url) from exc
            error: Exception = exc
        except OSError as exc:
            error = exc
        if attempt < attempts:
            time.sleep(attempt * 3)
    raise SystemExit(f"cannot read {url}: {error}")


def published_at(entry: dict[str, Any]) -> datetime:
    # UTC. Python 3.10 on the runner cannot read the catalog's odd fractions, so keep whole seconds.
    return datetime.strptime(str(entry["released_on"])[:19], "%Y-%m-%dT%H:%M:%S")


def candidates() -> list[tuple[str, str]]:
    """Return (channel, version) of every catalog build, newest first."""
    found = []
    for channel in CHANNELS:
        for entry in json.loads(request(f"{CDN}/catalog/versions/{channel}.json")):
            version = str(entry.get("version") or "")
            if VERSION_RE.match(version):
                found.append((published_at(entry), channel, version))
    return [(channel, version) for _, channel, version in sorted(found, reverse=True)]


def inspect(channel: str, version: str) -> dict[str, str]:
    tag = f"v{version}{CHANNELS[channel]}"
    base = f"{CDN}/{channel}/{version}"
    try:
        editors = json.loads(request(f"{base}/editors.json"))
        by_name = {str(item.get("filename")): item for item in editors}
        build = {"channel": channel, "version": version}
        for key, suffix in EDITORS.items():
            item = by_name.get(f"BlaziumEditor_v{version}{suffix}")
            if not item or not item.get("download_url"):
                raise Skip(f"no {suffix[1:]} editor")
            if item.get("reference") != BRANCH:
                raise Skip(f"built from {item.get('reference') or 'an unknown branch'}")
            build[key] = str(item["download_url"])
        if json.loads(request(f"{API}/releases/tags/{tag}")).get("draft"):
            raise Skip("the GitHub release is a draft")
        match = CHANGELOG_RE.search(request(f"{base}/changelog.txt"))
        if not match:
            raise Skip("the changelog names no commit")
        build["sha"] = match.group(1).lower()
        status = json.loads(request(f"{API}/compare/{build['sha']}...{BRANCH}?per_page=1")).get("status")
        if status not in ("ahead", "identical"):
            raise Skip(f"commit {build['sha']} is not on {BRANCH} ({status})")
        for key in EDITORS:
            request(build[key], method="HEAD")
    except Missing as exc:
        raise Skip(f"missing {exc}") from exc
    return build


def resolve() -> dict[str, str]:
    for channel, version in candidates():
        try:
            return inspect(channel, version)
        except Skip as exc:
            print(f"skipping {channel} {version}: {exc}", file=sys.stderr)
    raise SystemExit(f"no published engine build of {BRANCH} can be used")


def main() -> int:
    lines = "".join(f"{key}={value}\n" for key, value in resolve().items())
    print(lines, end="")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as fh:
            fh.write(lines)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

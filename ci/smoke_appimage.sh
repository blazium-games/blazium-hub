#!/usr/bin/env bash
set -euo pipefail
profile=$(mktemp -d)
trap 'rm -rf "$profile"' EXIT
export HOME="$profile" XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache"
timeout 60 "$1" --appimage-extract-and-run --headless --self-test --quit 2>&1 | tee "$profile/start.log"
grep -Fq "hub self-test: ok" "$profile/start.log"

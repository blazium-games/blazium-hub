#!/usr/bin/env bash
# Exercise the same packager on pull requests without signing credentials
# or a private editor. Never install the reference package on the runner.
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
version=0.1.51
curl -fsSL --retry 3 --proto '=https' \
  "https://github.com/blazium-games/blazium-hub/releases/download/v0.1.51/blazium-hub_0.1.51_amd64.deb" -o "$work/ref.deb"
echo "2a37f5d1776d560f50d03c93df9c9673a89fd6648dae96bc41984f5175a19b3c  $work/ref.deb" | sha256sum --check -
dpkg-deb -x "$work/ref.deb" "$work/ref"
tree="$work/ref/opt/blazium"
src="$work/test files"
mkdir -p "$src"
cp -a "$tree/bin/." "$src/"
cp "$tree/engine/blazium-hub" "$src/"
image="$work/BlaziumHub-x86_64.AppImage"
packaging/linux/build_appimage.sh --source "$src" --version "$version" --output "$image"
ci/smoke_appimage.sh "$image"

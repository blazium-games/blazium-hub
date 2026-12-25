#!/usr/bin/env bash
# Silent-ish dpkg install + full uninstall smoke for Blazium Hub .deb
set -euo pipefail

DEB="${1:?usage: smoke_install_linux.sh <path-to.deb>}"
test -f "$DEB"

# Up to 0.1.43 the installed version deleted the new files during an upgrade.
echo "=== Install 0.1.43, to upgrade from it ==="
OLD="$(mktemp -d)/blazium-hub_0.1.43_amd64.deb"
curl -fsSL --retry 3 https://cdn.blazium.app/hub/linux/0.1.43/blazium-hub_0.1.43_amd64.deb -o "$OLD"
sudo dpkg -i "$OLD" || sudo apt-get install -f -y
test -x /opt/blazium/engine/blazium-hub

echo "=== Upgrade to $DEB, then install it once more ==="
sudo dpkg -i "$DEB"
sudo dpkg -i "$DEB" || sudo apt-get install -f -y

echo "=== Assert install layout ==="
test -x /opt/blazium/engine/blazium-hub
test -x /opt/blazium/bin/blazium-cli
test -x /opt/blazium/bin/crash_reporter
test -s /opt/blazium/bin/crash_reporter.version
test -s /opt/blazium/VERSION
test -e /opt/blazium/bin/blazium
test -L /usr/bin/blazium-hub || test -e /usr/bin/blazium-hub
test -L /usr/bin/blazium-cli || test -e /usr/bin/blazium-cli
test -L /usr/bin/blazium || test -e /usr/bin/blazium
test -f /etc/profile.d/blazium.sh
grep -q 'BLAZIUM=/opt/blazium' /etc/profile.d/blazium.sh

# shellcheck disable=SC1091
source /etc/profile.d/blazium.sh
test "${BLAZIUM}" = "/opt/blazium"
command -v blazium-cli >/dev/null
command -v blazium >/dev/null
echo "=== blazium-cli version ==="
VER_OUT="$(/opt/blazium/bin/blazium-cli version)"
test -n "$VER_OUT"
echo "$VER_OUT"

echo "=== Hub --headless --self-test --quit ==="
/opt/blazium/engine/blazium-hub --headless --self-test --quit

echo "=== Seed user markers ==="
mkdir -p "$HOME/.config/blazium" "$HOME/.local/share/blazium"
echo smoke > "$HOME/.config/blazium/hub.json"
echo smoke > "$HOME/.local/share/blazium/marker"

echo "=== Purge ==="
sudo dpkg --purge blazium-hub

# Hub-only: no BlaziumLauncher and no chauffeur, so the CLI, profile script, and BLAZIUM go away.
echo "=== Assert Hub removal leaves the shared root and user data ==="
test ! -e /opt/blazium/engine
test ! -e /opt/blazium/bin/blazium-cli
test ! -e /opt/blazium/bin/crash_reporter
test ! -e /etc/profile.d/blazium.sh
test ! -e /usr/bin/blazium-hub
test ! -e /usr/bin/blazium-cli
test ! -e /usr/bin/blazium
test ! -e /etc/blazium/hub_remote.json
test -f "$HOME/.config/blazium/hub.json"
test ! -e "$HOME/.config/blazium/hub_remote.json"
test -f "$HOME/.local/share/blazium/marker"

echo "Linux install/uninstall smoke OK"

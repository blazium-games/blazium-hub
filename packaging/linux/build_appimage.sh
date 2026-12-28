#!/bin/sh
# Build a portable Blazium Hub AppImage from the staged Linux package tree.
# The .deb remains the system install. This image runs without root.
#
#   packaging/linux/build_appimage.sh --source build/package/linux/bin --version 0.1.50 --output dist/BlaziumHub-0.1.50-x86_64.AppImage
#   packaging/linux/build_appimage.sh --source build/package/linux/bin --version 0.1.50 --output /tmp/out --stage-only
set -eu

SOURCE=""
VERSION=""
OUTPUT=""
STAGE_ONLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --source) SOURCE="$2"; shift 2 ;;
    --version) VERSION="$2"; shift 2 ;;
    --output) OUTPUT="$2"; shift 2 ;;
    --stage-only) STAGE_ONLY=1; shift ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$SOURCE" ] || [ -z "$VERSION" ] || [ -z "$OUTPUT" ]; then
  echo "usage: build_appimage.sh --source DIR --version VER --output FILE [--stage-only]" >&2
  exit 2
fi

ROOT="$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)"
PACKAGING="${ROOT}/packaging/linux"
SOURCE="$(CDPATH= cd -- "$SOURCE" && pwd)"

need() {
  if [ ! -f "$1" ]; then
    echo "AppImage source is missing $1" >&2
    exit 1
  fi
}

need "${SOURCE}/blazium-hub"
need "${SOURCE}/blazium-cli"
need "${SOURCE}/crash_reporter"
need "${SOURCE}/blazium"
need "${SOURCE}/VERSION"
need "${SOURCE}/crash_reporter.version"
need "${PACKAGING}/appimage/blazium-hub.desktop"
need "${PACKAGING}/appimage/blazium-hub.png"
need "${PACKAGING}/appimage/AppRun"
need "${ROOT}/LICENSE"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
APPDIR="${WORK}/AppDir"
mkdir -p "${APPDIR}/usr/bin" "${APPDIR}/usr/share/applications" "${APPDIR}/usr/share/doc/blazium-hub" "${APPDIR}/usr/share/icons/hicolor/256x256/apps"

install -m 0755 "${SOURCE}/blazium-hub" "${APPDIR}/usr/bin/blazium-hub"
install -m 0755 "${SOURCE}/blazium-cli" "${APPDIR}/usr/bin/blazium-cli"
install -m 0755 "${SOURCE}/crash_reporter" "${APPDIR}/usr/bin/crash_reporter"
install -m 0755 "${SOURCE}/blazium" "${APPDIR}/usr/bin/blazium"
install -m 0644 "${SOURCE}/VERSION" "${APPDIR}/usr/bin/VERSION"
install -m 0644 "${SOURCE}/crash_reporter.version" "${APPDIR}/usr/bin/crash_reporter.version"
install -m 0755 "${PACKAGING}/appimage/AppRun" "${APPDIR}/AppRun"
install -m 0644 "${PACKAGING}/appimage/blazium-hub.desktop" "${APPDIR}/blazium-hub.desktop"
install -m 0644 "${PACKAGING}/appimage/blazium-hub.desktop" "${APPDIR}/usr/share/applications/blazium-hub.desktop"
install -m 0644 "${PACKAGING}/appimage/blazium-hub.png" "${APPDIR}/blazium-hub.png"
install -m 0644 "${PACKAGING}/appimage/blazium-hub.png" "${APPDIR}/usr/share/icons/hicolor/256x256/apps/blazium-hub.png"
install -m 0644 "${ROOT}/LICENSE" "${APPDIR}/usr/share/doc/blazium-hub/LICENSE.txt"

desktop="${APPDIR}/blazium-hub.desktop"
grep -q '^Exec=blazium-hub %u$' "$desktop"
grep -q '^Icon=blazium-hub$' "$desktop"
grep -q 'x-scheme-handler/blazium' "$desktop"
if grep -q '/opt/blazium' "$desktop"; then
  echo "AppImage desktop file points at the system install" >&2
  exit 1
fi
if ! grep -Fxq "$VERSION" "${APPDIR}/usr/bin/VERSION"; then
  echo "VERSION file is not ${VERSION}" >&2
  exit 1
fi

if [ "$STAGE_ONLY" -eq 1 ]; then
  rm -rf "$OUTPUT"
  mkdir -p "$(dirname "$OUTPUT")"
  cp -a "$APPDIR" "$OUTPUT"
  echo "Staged AppDir at $OUTPUT"
  exit 0
fi

if ! command -v patchelf >/dev/null 2>&1; then
  echo "patchelf is required to bundle libraries into the AppImage" >&2
  exit 1
fi

# Pinned bytes. Replace the hash only after reviewing a new upstream file.
LINUXDEPLOY_URL="https://github.com/linuxdeploy/linuxdeploy/releases/download/1-alpha-20251107-1/linuxdeploy-x86_64.AppImage"
LINUXDEPLOY_SHA256="c20cd71e3a4e3b80c3483cef793cda3f4e990aca14014d23c544ca3ce1270b4d"
APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
APPIMAGETOOL_SHA256="e8c1169c4af66c3184d7ee110713d4be04befe671fa358e2c1591ee840553b03"

fetch_tool() {
  url="$1"
  dest="$2"
  want="$3"
  if [ -f "$dest" ]; then
    got="$(sha256sum "$dest" | awk '{print $1}')"
    if [ "$got" = "$want" ]; then
      chmod +x "$dest"
      return
    fi
    rm -f "$dest"
  fi
  curl -fsSL -o "${dest}.partial" -L "$url"
  got="$(sha256sum "${dest}.partial" | awk '{print $1}')"
  if [ "$got" != "$want" ]; then
    echo "Refusing ${url}: SHA-256 is ${got}, expected ${want}" >&2
    rm -f "${dest}.partial"
    exit 1
  fi
  mv "${dest}.partial" "$dest"
  chmod +x "$dest"
}

cache="${XDG_CACHE_HOME:-${HOME}/.cache}/blazium-appimage"
mkdir -p "$cache"
fetch_tool "$LINUXDEPLOY_URL" "${cache}/linuxdeploy-x86_64.AppImage" "$LINUXDEPLOY_SHA256"
fetch_tool "$APPIMAGETOOL_URL" "${cache}/appimagetool-x86_64.AppImage" "$APPIMAGETOOL_SHA256"

export APPIMAGE_EXTRACT_AND_RUN=1
export ARCH=x86_64
"${cache}/linuxdeploy-x86_64.AppImage" --appdir "$APPDIR" \
  --executable "${APPDIR}/usr/bin/blazium-hub" \
  --executable "${APPDIR}/usr/bin/blazium-cli" \
  --executable "${APPDIR}/usr/bin/crash_reporter" \
  --desktop-file "${APPDIR}/blazium-hub.desktop" \
  --icon-file "${APPDIR}/blazium-hub.png"

# linuxdeploy copies the binaries. Put the CLI wrapper back beside them.
install -m 0755 "${SOURCE}/blazium" "${APPDIR}/usr/bin/blazium"

mkdir -p "$(dirname "$OUTPUT")"
"${cache}/appimagetool-x86_64.AppImage" --no-appstream "$APPDIR" "$OUTPUT"
test -s "$OUTPUT"
echo "Wrote $OUTPUT"

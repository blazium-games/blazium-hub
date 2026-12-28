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

install -m 0644 "${SOURCE}/VERSION" "${APPDIR}/usr/VERSION"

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

# Scope manual updates to the portable installation, even when extracted.
touch "$APPDIR/usr/bin/.blazium-appimage"
if [ -e "$OUTPUT" ] || [ -L "$OUTPUT" ]; then
  echo "Choose a new output path: $OUTPUT" >&2
  exit 1
fi
mkdir -p "$(dirname "$OUTPUT")"
if [ "$STAGE_ONLY" -eq 1 ]; then
  cp -a "$APPDIR" "$OUTPUT"
  exit 0
fi

# Pin the runtime too. Without --runtime-file the tool fetches another
# executable at build time. Leave embedded packs and helper binaries intact.
fetch() {
  curl --fail --silent --show-error --location --retry 3 --proto '=https' "$1" -o "$2"
  printf '%s  %s\n' "$3" "$2" | sha256sum --check -
}
fetch https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage \
  "$WORK/appimagetool" e8c1169c4af66c3184d7ee110713d4be04befe671fa358e2c1591ee840553b03
fetch https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64 \
  "$WORK/runtime" 617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46
chmod +x "$WORK/appimagetool"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$WORK/appimagetool" \
  --no-appstream --runtime-file "$WORK/runtime" "$APPDIR" "$WORK/app.AppImage"
chmod +x "$WORK/app.AppImage"

# Inspect the final filesystem, including every helper and version marker.
(cd "$WORK" && ./app.AppImage --appimage-extract >/dev/null)
for file in "$APPDIR"/usr/bin/*; do
  cmp "$file" "$WORK/squashfs-root/usr/bin/$(basename "$file")"
done
test -x "$WORK/squashfs-root/AppRun"
test -f "$WORK/squashfs-root/usr/bin/.blazium-appimage"
mv "$WORK/app.AppImage" "$OUTPUT"
echo "Wrote $OUTPUT"

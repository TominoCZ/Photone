#!/usr/bin/env bash
# Install Photone for this user: on Linux the `photone` command and its entry in the desktop's
# menu, on macOS Photone.app in Applications; on both, "Open with" for raw files and pictures.
#   ./install.sh               install, or bring an installed one up to this folder's state
#   ./install.sh --uninstall   take it away again (the catalog and the settings stay)
# The program is copied: this folder is not needed afterwards.
# macOS needs nothing installed first, not even this folder (the README has this line):
#   curl -fsSL https://raw.githubusercontent.com/TominoCZ/Photone/main/install.sh | bash
#   (to uninstall: the same with `bash -s -- --uninstall`, or drag Photone to the Trash)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"

# ---- macOS -------------------------------------------------------------------------------------
# Everything is inside Photone.app: its own Python (Contents/Resources/python), the packages
# (…/lib) and a launcher. It is made in a temporary folder with a temporary uv, as install.bat
# does on Windows, and moved into place whole: a failed install leaves the old one as it was.
if [ "$(uname)" = Darwin ]; then
  stop() { echo "install.sh: $1" >&2; exit 1; }
  apps=/Applications
  [ -w "$apps" ] || apps="$HOME/Applications"  # (an account that may not write to the shared one)
  if [ "${1:-}" = "--uninstall" ]; then
    rm -rf /Applications/Photone.app "$HOME/Applications/Photone.app"
    echo "Photone is uninstalled. Your photos were never touched; the catalog of your edits"
    echo "stays in ~/.local/share/photone, should you install Photone again."
    exit
  fi
  [ "$(uname -m)" = arm64 ] || stop "Photone needs a Mac with an Apple chip (M1 or later)."
  work="$(mktemp -d)"
  trap 'rm -rf "$work"' EXIT
  if [ ! -f "$here/pyproject.toml" ]; then  # run by the one line: there is no folder around it
    echo "Downloading Photone ..."
    curl -fsSL https://github.com/TominoCZ/Photone/archive/refs/heads/main.tar.gz | tar -xz -C "$work" \
      || stop "the download failed. Is this computer online?"
    here="$work/Photone-main"
  fi
  echo "Getting the build tool (uv: temporary, removed again at the end) ..."
  curl -fsSL https://github.com/astral-sh/uv/releases/latest/download/uv-aarch64-apple-darwin.tar.gz \
    | tar -xz -C "$work" --strip-components 1 || stop "the build tool could not be downloaded."
  export UV_CACHE_DIR="$work/cache"
  app="$work/Photone.app"
  inside="$app/Contents/Resources"
  mkdir -p "$app/Contents/MacOS" "$inside"
  echo "Installing Photone: Python, Qt, the raw decoder and the denoiser's ONNX Runtime are"
  echo "downloaded, some 300 MB. This takes a few minutes; each download is shown."
  # (--no-bin: no `python3.13` command is left in ~/.local/bin)
  UV_PYTHON_INSTALL_DIR="$inside/python" "$work/uv" python install --no-bin "$(cat "$here/.python-version")"
  for python in "$inside"/python/cpython-*/bin/python3; do break; done
  links=()
  for link in $(sed -n 's/^find-links = \[\(.*\)\]/\1/p' "$here/pyproject.toml" | tr -d '",'); do
    links+=(--find-links "$link")
  done
  "$work/uv" pip install --python "$python" --target "$inside/lib" --link-mode copy "${links[@]}" "$here"
  # The icon, from the program's own drawing, by the Qt that was just installed.
  QT_QPA_PLATFORM=offscreen PYTHONPATH="$inside/lib" "$python" -c '
import sys
from PySide6.QtCore import QSize
from PySide6.QtGui import QGuiApplication, QImageReader
application = QGuiApplication([])
drawing = QImageReader(sys.argv[1])
drawing.setScaledSize(QSize(1024, 1024))
sys.exit(not drawing.read().save(sys.argv[2]))' "$here/photone/ui/icon.svg" "$inside/Photone.icns" \
    || echo "install.sh: the icon could not be made: Photone gets the plain one." >&2
  # (The folder is found at each start: the app still runs after it is moved or renamed.)
  cat > "$app/Contents/MacOS/Photone" <<'END'
#!/bin/bash
inside="$(cd "$(dirname "$0")/../Resources" && pwd)"
for python in "$inside"/python/cpython-*/bin/python3; do break; done
PYTHONPATH="$inside/lib" exec "$python" -m photone "$@"
END
  chmod +x "$app/Contents/MacOS/Photone"
  version="$(sed -n 's/^version = "\(.*\)"/\1/p' "$here/pyproject.toml")"
  kinds=""
  for kind in arw cr2 cr3 dng nef orf pef raf rw2 jpg jpeg png tif tiff; do kinds="$kinds<string>$kind</string>"; done
  # (LSArchitecturePriority: a launcher that is a script says nothing of the chip it is for.
  # LSHandlerRank Alternate: offered in "Open with", never made the default by itself.)
  cat > "$app/Contents/Info.plist" <<END
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Photone</string>
  <key>CFBundleDisplayName</key><string>Photone</string>
  <key>CFBundleIdentifier</key><string>io.github.tominocz.photone</string>
  <key>CFBundleExecutable</key><string>Photone</string>
  <key>CFBundleIconFile</key><string>Photone</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.photography</string>
  <key>LSArchitecturePriority</key><array><string>arm64</string></array>
  <key>CFBundleDocumentTypes</key><array><dict>
    <key>CFBundleTypeName</key><string>Photo</string>
    <key>CFBundleTypeRole</key><string>Editor</string>
    <key>LSHandlerRank</key><string>Alternate</string>
    <key>CFBundleTypeExtensions</key><array>$kinds</array>
  </dict></array>
</dict></plist>
END
  mkdir -p "$apps"
  rm -rf "$apps/Photone.app"
  mv "$app" "$apps/Photone.app"
  # (Told to the system now, so that "Open with" knows Photone before its first start.)
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
    -f "$apps/Photone.app" 2>/dev/null || true
  echo "Photone is installed: it is in $apps, and in Launchpad and Spotlight."
  exit
fi

# ---- Linux -------------------------------------------------------------------------------------
command -v uv >/dev/null || { echo "install.sh: uv is not installed: https://docs.astral.sh/uv/" >&2; exit 1; }
data="${XDG_DATA_HOME:-$HOME/.local/share}"
entry="$data/applications/photone.desktop"
icon="$data/icons/hicolor/scalable/apps/photone.svg"
menu() { command -v update-desktop-database >/dev/null && update-desktop-database -q "$data/applications" || true; }

if [ "${1:-}" = "--uninstall" ]; then
  uv tool uninstall photone || true
  rm -f "$entry" "$icon"
  menu
  echo "Photone is uninstalled."
  exit
fi

echo "Installing Photone: Python, Qt, the raw decoder, and the denoiser's ONNX Runtime with"
echo "NVIDIA's CUDA libraries. A first install downloads some 2 GB; uv shows each download."
# (`uv tool install` ignores pyproject's [tool.uv]: its find-links, where the rawpy fork's
# wheels are, are passed by hand, as scripts/build_windows.py does)
links=()
for link in $(sed -n 's/^find-links = \[\(.*\)\]/\1/p' "$here/pyproject.toml" | tr -d '",'); do
  links+=(--find-links "$link")
done
uv tool install --force --reinstall --python "$(cat "$here/.python-version")" "${links[@]}" "$here"
command="$(uv tool dir --bin)/photone"  # in full: a desktop's menu may not have it on its PATH
echo "Adding Photone to the desktop's menu ..."
install -Dm644 "$here/photone/ui/icon.svg" "$icon"
mkdir -p "$(dirname "$entry")"
cat > "$entry" <<END
[Desktop Entry]
Type=Application
Name=Photone
GenericName=Raw Photo Editor
Comment=A raw photo editor built around a color wheel
Exec="$command" %F
Icon=photone
Terminal=false
Categories=Graphics;Photography;2DGraphics;RasterGraphics;
MimeType=image/x-sony-arw;image/x-canon-cr2;image/x-canon-cr3;image/x-adobe-dng;image/x-nikon-nef;image/x-olympus-orf;image/x-pentax-pef;image/x-fuji-raf;image/x-panasonic-rw2;image/jpeg;image/png;image/tiff;
StartupWMClass=photone
END
menu
echo "Photone is installed: it is in the desktop's menu, and \`photone\` starts it from a terminal"
echo "(if that is not found, add $(dirname "$command") to PATH: uv tool update-shell)."

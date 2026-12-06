#!/bin/bash
# Builds "build/Deep Breath.app" from the Swift package. Needs Xcode (Swift comes with it).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"

if ! xcodebuild -version >/dev/null 2>&1; then
  echo "Xcode is not set up. Install it from the App Store, open it once, then run:"
  echo "  sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
  exit 1
fi

echo "Compiling…"
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

APP="$ROOT/build/Deep Breath.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/DeepBreath" "$APP/Contents/MacOS/DeepBreath"
cp -R "$ROOT/Resources/Fonts" "$APP/Contents/Resources/"
cp -R "$ROOT/Resources/BrowserExtension" "$APP/Contents/Resources/"

ICON_KEY=""
for f in logo.png logo-tree.png AppIcon.png; do
  if [ -f "$ROOT/Resources/$f" ]; then cp "$ROOT/Resources/$f" "$APP/Contents/Resources/$f"; fi
done
if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  # The power-tree icon, drawn by scripts/make-app-icon.py
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
  ICON_KEY="<key>CFBundleIconFile</key><string>AppIcon</string>"
elif [ -f "$ROOT/Resources/logo.png" ]; then
  ICONSET="$ROOT/build/AppIcon.iconset"
  rm -rf "$ICONSET"; mkdir -p "$ICONSET"
  if sips -p 200 200 --padColor F7F5F0 "$ROOT/Resources/logo.png" --out "$ROOT/build/logo-square.png" >/dev/null 2>&1; then
    for s in 16 32 128 256 512; do
      sips -z $s $s "$ROOT/build/logo-square.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
      d=$((s * 2))
      sips -z $d $d "$ROOT/build/logo-square.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" && ICON_KEY="<key>CFBundleIconFile</key><string>AppIcon</string>"
  fi
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Deep Breath</string>
  <key>CFBundleDisplayName</key><string>Deep Breath</string>
  <key>CFBundleIdentifier</key><string>local.deepbreath.DeepBreath</string>
  <key>CFBundleExecutable</key><string>DeepBreath</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><false/>
  <key>NSHighResolutionCapable</key><true/>
  $ICON_KEY
</dict>
</plist>
PLIST

# Ad-hoc signature so macOS runs it locally. Not sandboxed: it needs to see and quit other apps.
codesign --force --sign - "$APP"
# Tell Finder and the Dock to pick up the new icon.
touch "$APP"
echo "Built: $APP"

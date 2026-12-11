#!/bin/sh
# Construit PinchMute.app (Apple Silicon, icône de barre de menus, sans Dock).
#   ./build.sh       -> build/PinchMute.app
#   ./build.sh dmg   -> build/PinchMute-<version>.dmg en plus
set -e
cd "$(dirname "$0")"
VERSION=${VERSION:-1.0.0}  # surchargé par la CI à partir du tag
APP=build/PinchMute.app
rm -rf build && mkdir -p "$APP/Contents/MacOS"

swiftc -O -target arm64-apple-macos13 Sources/main.swift -o "$APP/Contents/MacOS/PinchMute"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.pinchmute</string>
  <key>CFBundleName</key><string>PinchMute</string>
  <key>CFBundleExecutable</key><string>PinchMute</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

# Signature ad hoc avec exigence fixée sur l'identifiant :
# l'autorisation Accessibilité survit aux recompilations.
codesign --force --sign - -r='designated => identifier "local.pinchmute"' "$APP"
echo "OK -> $APP"

if [ "$1" = "dmg" ]; then
  STAGE=build/dmg
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -quiet -volname PinchMute -srcfolder "$STAGE" -format UDZO -ov "build/PinchMute-$VERSION.dmg"
  rm -rf "$STAGE"
  echo "OK -> build/PinchMute-$VERSION.dmg"
fi

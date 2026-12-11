#!/bin/sh
# Construit PinchMute.app (app d'arrière-plan, sans icône dans le Dock).
set -e
cd "$(dirname "$0")"
APP=build/PinchMute.app
rm -rf build && mkdir -p "$APP/Contents/MacOS"
swiftc -O Sources/main.swift -o "$APP/Contents/MacOS/PinchMute"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.pinchmute</string>
  <key>CFBundleName</key><string>PinchMute</string>
  <key>CFBundleExecutable</key><string>PinchMute</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
# Exigence fixée sur l'identifiant : l'autorisation Accessibilité survit aux recompilations.
codesign --force --sign - -r='designated => identifier "local.pinchmute"' "$APP"
echo "OK -> $APP"

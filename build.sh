#!/bin/bash
# Builds ZTStatus.app and installs it in ~/Applications
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/ZTStatus.app"

mkdir -p "$APP/Contents/MacOS"
swiftc -O ZTStatus.swift -o "$APP/Contents/MacOS/ZTStatus"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>ZTStatus</string>
  <key>CFBundleIdentifier</key><string>local.ztstatus</string>
  <key>CFBundleExecutable</key><string>ZTStatus</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppTransportSecurity</key>
  <dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict>
</plist>
EOF

codesign --force --sign - "$APP"
echo "Installed: $APP"
open "$APP"

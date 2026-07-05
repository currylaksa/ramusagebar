#!/bin/bash
# RAMBar installer — compile, bundle, launch at login.
# Usage: bash install.sh   (run from the folder containing RAMBar.swift)
set -euo pipefail

APP_NAME="RAMBar"
BUNDLE_ID="com.wilderfarer.rambar"
APP_DIR="$HOME/Applications/$APP_NAME.app"
AGENT="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"

echo "==> Compiling (native arch, optimized)..."
swiftc -O RAMBar.swift -o "$APP_NAME"

echo "==> Creating app bundle at $APP_DIR..."
mkdir -p "$APP_DIR/Contents/MacOS"
mv "$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>LSMinimumSystemVersion</key><string>12.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

echo "==> Registering launch-at-login LaunchAgent..."
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$BUNDLE_ID</string>
    <key>ProgramArguments</key>
    <array><string>$APP_DIR/Contents/MacOS/$APP_NAME</string></array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><false/>
    <key>ProcessType</key><string>Background</string>
</dict>
</plist>
PLIST

# (Re)load the agent and start it now
launchctl unload "$AGENT" 2>/dev/null || true
launchctl load "$AGENT"

echo "==> Done. RAMBar should now be in your menu bar."
echo "    Uninstall: launchctl unload \"$AGENT\" && rm -rf \"$APP_DIR\" \"$AGENT\""

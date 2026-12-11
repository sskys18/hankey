#!/bin/bash
# Build HanKey.app, bind "Select previous input source" to F19, start at login.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="/Applications/HanKey.app"
LABEL="local.hankey"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"

mkdir -p "$APP/Contents/MacOS" "$ROOT/backup"
swiftc -O "$ROOT/main.swift" -o "$APP/Contents/MacOS/HanKey"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$LABEL</string>
<key>CFBundleName</key><string>HanKey</string>
<key>CFBundleExecutable</key><string>HanKey</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
EOF
# Stable identity keeps the Accessibility grant valid across rebuilds (ad-hoc cdhash changes every build).
codesign --force --sign "SpaceDrag Local Signing" "$APP"

# Back up the original shortcut once, then bind it to F19 (keycode 80, Fn mask as macOS stores F-keys).
[ -f "$ROOT/backup/hotkey60.xml" ] || plutil -extract AppleSymbolicHotKeys.60 xml1 -o "$ROOT/backup/hotkey60.xml" \
  "$HOME/Library/Preferences/com.apple.symbolichotkeys.plist"
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 \
  '<dict><key>enabled</key><true/><key>value</key><dict><key>type</key><string>standard</string><key>parameters</key><array><integer>65535</integer><integer>80</integer><integer>8388608</integer></array></dict></dict>'
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u

cat > "$AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$LABEL</string>
<key>ProgramArguments</key><array><string>$APP/Contents/MacOS/HanKey</string></array>
<key>RunAtLoad</key><true/>
<key>KeepAlive</key><true/>
<key>ProcessType</key><string>Interactive</string>
<key>StandardOutPath</key><string>$ROOT/tmp/hankey.log</string>
<key>StandardErrorPath</key><string>$ROOT/tmp/hankey.log</string>
</dict></plist>
EOF
mkdir -p "$ROOT/tmp"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$AGENT"
echo "installed. grant Accessibility to $APP if prompted."

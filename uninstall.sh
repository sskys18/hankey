#!/bin/bash
# Stop the agent, clear the Right Command -> F19 mapping, restore the original shortcut.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="local.hankey"

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "/Applications/HanKey.app"
hidutil property --set '{"UserKeyMapping":[]}' >/dev/null
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 60 "$(sed '1,3d;$d' "$ROOT/backup/hotkey60.xml")"
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
echo "uninstalled."

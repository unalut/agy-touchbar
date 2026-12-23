#!/usr/bin/env bash
set -euo pipefail

PLIST_PATH="$HOME/Library/LaunchAgents/de.sumaberlin.AGYTouchBar.plist"
GUI_DOMAIN="gui/$(id -u)"

launchctl bootout "$GUI_DOMAIN" "$PLIST_PATH" 2>/dev/null || true
rm -f "$PLIST_PATH"
echo "Uninstalled de.sumaberlin.AGYTouchBar LaunchAgent"

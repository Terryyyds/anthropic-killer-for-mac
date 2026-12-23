#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sudo /bin/bash setup
p="$HOME/Library/LaunchAgents"
mkdir -p "$p"
id=local.claude.menu
domain=gui/$(id -u)
launchctl bootout "$domain/$id" 2>/dev/null || :
install -m 644 "$id.plist" "$p/$id.plist"
if launchctl print-disabled "$domain" | grep '"local.claude.menu" => disabled'; then
 open '/Applications/Anthropic Killer for Mac.app'
else
 launchctl bootstrap "$domain" "$p/$id.plist"
fi
sleep 3
cat /var/db/local.claude.menu/status

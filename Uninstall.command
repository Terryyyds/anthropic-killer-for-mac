#!/bin/bash
set -eu
d=/var/db/local.claude.menu
sudo /bin/bash <<'ROOT'
set -eu
d=/var/db/local.claude.menu
exec 9> /var/run/local.claude.tasks
/usr/bin/lockf -st 5 9 || { echo "正在更新，稍后重试"; exit 1; }
exec 8> /var/run/local.claude.pf-lock
/usr/bin/lockf -st 5 8 || exit 1
"$d/guard" uninstall
for id in local.claude.control local.claude.update local.claude.monitor; do
 launchctl bootout system/$id || true
 rm -f /Library/LaunchDaemons/$id.plist
done
rm -f "/var/run/local.claude.menu.$(sysctl -n kern.bootsessionuuid).until"{,.quit,.seen,.tmp}
mv "$d" "$d.removed.$(date +%s)"
app='/Applications/Anthropic Killer for Mac.app'
if [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == local.claude.menu ]]; then rm -rf "$app"; fi
ROOT
launchctl bootout gui/$(id -u)/local.claude.menu || true
rm -f "$HOME/Library/LaunchAgents/local.claude.menu.plist"

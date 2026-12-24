#!/bin/bash
# Evidence run on a throwaway CI Mac: install from the DMG, connect with one click,
# send events exactly as Claude Code would, and take screenshots.
set -u
[ "${CI:-}" = "true" ] || { echo "CI only" >&2; exit 1; }
APPEARANCE="$1"
ROOT="$PWD"
OUT="$ROOT/build/images"
WID="$RUNNER_TEMP/window-id"
AX="$RUNNER_TEMP/hig-ax"
DOMAIN=com.claudewatch.ClaudeWatch
mkdir -p "$OUT"
swiftc -O Scripts/hig-ax.swift -o "$AX" || exit 1
swiftc -O Scripts/window-id.swift -o "$WID" || exit 1
[ "$APPEARANCE" = dark ] && DARK=true || DARK=false
osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $DARK"

# Install the way a user does: open the DMG, drag the app to Applications.
Scripts/make-dmg.sh build/DerivedData/Build/Products/Release/ClaudeWatch.app "$ROOT/build/ClaudeWatch.dmg" || exit 1
hdiutil attach build/ClaudeWatch.dmg -nobrowse -mountpoint "$RUNNER_TEMP/dmg" || exit 1
ditto "$RUNNER_TEMP/dmg/ClaudeWatch.app" /Applications/ClaudeWatch.app
ls -l /Applications/ClaudeWatch.app/Contents/Resources/claude-watch-hook.sh | tee "$OUT/$APPEARANCE-install.txt"
hdiutil detach "$RUNNER_TEMP/dmg"

# A user who already has own Claude Code settings.
mkdir -p "$HOME/.claude"
echo '{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"true"}]}]}}' > "$HOME/.claude/settings.json"

window() { local id; if id="$("$WID" ClaudeWatch)"; then screencapture -x -l "$id" "$OUT/$APPEARANCE-$1.png"; else echo "no window for $1"; fi; }
full() { screencapture -x "$OUT/$APPEARANCE-$1.png"; }
go() { open "claudewatch://$1"; sleep 2; }
press() { "$AX" press "$1"; sleep 2; }
key() { osascript -e "tell application \"System Events\" to $1" || true; sleep 1; }
menubar() {
  osascript -e 'tell application "System Events" to click menu bar item 1 of menu bar 2 of process "ClaudeWatch"' || true
  sleep 2
}
# Runs the hook command from settings.json like Claude Code does.
hook() {
  local command
  command="$(python3 -I -c 'import json,os;print(json.load(open(os.path.expanduser("~/.claude/settings.json")))["hooks"]["SessionStart"][-1]["hooks"][0]["command"])')"
  printf '%s' "$1" | sh -c "$command"
  sleep 1
}

open /Applications/ClaudeWatch.app
sleep 10
go section/overview; window 01-first-start-overview
go section/settings; window 02-settings-not-connected
press "Connect Claude Code"; sleep 3
window 03-settings-connected
full 04-permission-prompt
# Answer the macOS permission prompt, if it can be reached.
AX_BUNDLE=com.apple.notificationcenterui "$AX" dump > "$OUT/$APPEARANCE-ax-notificationcenter.txt" 2>&1 || true
AX_BUNDLE=com.apple.notificationcenterui "$AX" press "Allow" || true
sleep 3
cp "$HOME/.claude/settings.json" "$OUT/$APPEARANCE-settings.json.txt"

CWD="$HOME/Projects/backend-api"
hook "{\"hook_event_name\":\"SessionStart\",\"session_id\":\"real-1\",\"cwd\":\"$CWD\",\"source\":\"startup\"}"
hook "{\"hook_event_name\":\"PermissionRequest\",\"session_id\":\"real-1\",\"cwd\":\"$CWD\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm test\"}}"
sleep 2
full 05-notification-arrives
go section/overview; window 06-first-event-overview
go section/notifications; window 07-notifications

# A busy day with long, similar project names.
python3 -I Scripts/seed-demo-sessions.py
for i in $(seq 1 14); do
  hook "{\"hook_event_name\":\"PermissionRequest\",\"session_id\":\"long-$i\",\"cwd\":\"$HOME/Projects/customer-portal-backend-service-$i\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"ls\"}}"
done
sleep 8
go section/sessions; window 08-sessions-long-names
menubar; full 09-menubar; "$AX" dump > /dev/null 2>&1; key 'key code 53'
FAILED=9b8a7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c52
go "session/$FAILED"; window 10-failed-session
press "Mark as Seen"; window 11-failed-session-seen
go section/overview; window 12-overview-busy
go section/notifications
"$AX" dump > "$OUT/$APPEARANCE-ax-notifications.txt" 2>&1
window 13-notifications-events
"$AX" set "30-character user key" "uQiRzpo4DXghDmr9QzzfQu27cmVRsG"; sleep 1
"$AX" set "30-character API token" "azGDORePK8gMaC0QOYAMyEEuzJnyUi"; sleep 1
press "Save"
window 14-notifications-with-keys
press "Remove Credentials…"; full 15-remove-confirmation
key 'key code 53'
go section/accounts; window 16-accounts
osascript -e 'tell application "ClaudeWatch" to quit' || true
ls -la "$OUT"

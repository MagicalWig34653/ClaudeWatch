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

# Install the way a user does: a downloaded (quarantined) DMG, app dragged to Applications.
Scripts/make-dmg.sh build/DerivedData/Build/Products/Release/ClaudeWatch.app "$ROOT/build/ClaudeWatch.dmg" || exit 1
xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;" build/ClaudeWatch.dmg
hdiutil attach build/ClaudeWatch.dmg -nobrowse -mountpoint "$RUNNER_TEMP/dmg" || exit 1
ditto "$RUNNER_TEMP/dmg/ClaudeWatch.app" /Applications/ClaudeWatch.app
hdiutil detach "$RUNNER_TEMP/dmg"
ls -l /Applications/ClaudeWatch.app/Contents/Resources/claude-watch-hook.sh > "$OUT/$APPEARANCE-install.txt"
{ xattr -l /Applications/ClaudeWatch.app; spctl --assess -vv /Applications/ClaudeWatch.app; codesign -dv /Applications/ClaudeWatch.app; } >> "$OUT/$APPEARANCE-install.txt" 2>&1

cat > "$RUNNER_TEMP/click.swift" <<'SWIFT'
import CoreGraphics
import Foundation
let point = CGPoint(x: Double(CommandLine.arguments[1])!, y: Double(CommandLine.arguments[2])!)
for type in [CGEventType.leftMouseDown, .leftMouseUp] {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    usleep(100_000)
}
SWIFT
swiftc -O "$RUNNER_TEMP/click.swift" -o "$RUNNER_TEMP/click" || exit 1
mkdir -p "$HOME/.claude"
echo '{"model":"opus","hooks":{"Stop":[{"hooks":[{"type":"command","command":"true"}]}]}}' > "$HOME/.claude/settings.json"

window() { local id; if id="$("$WID" ClaudeWatch)"; then screencapture -x -l "$id" "$OUT/$APPEARANCE-$1.png"; else echo "no window for $1"; fi; }
full() { screencapture -x "$OUT/$APPEARANCE-$1.png"; }
go() { open "claudewatch://$1"; sleep 2; }
press() { "$AX" press "$1"; sleep 2; }
key() { osascript -e "tell application \"System Events\" to $1" || true; sleep 1; }
click() { key "click at {$1, $2}"; }
menubar() {
  osascript -e 'tell application "System Events" to click menu bar item 1 of menu bar 2 of process "ClaudeWatch"' || true
  sleep 2
}
hook() {
  local command
  command="$(python3 -I -c 'import json,os;print(json.load(open(os.path.expanduser("~/.claude/settings.json")))["hooks"]["SessionStart"][-1]["hooks"][0]["command"])')"
  printf '%s' "$1" | sh -c "$command"
  sleep 1
}
unified_log() {
  /usr/bin/log show --last "$2" --info --style compact --predicate 'process == "usernoted" OR process == "NotificationCenter" OR process == "UserNotificationCenter" OR subsystem CONTAINS[c] "claudewatch" OR (process == "ClaudeWatch" AND subsystem CONTAINS "UserNotifications") OR eventMessage CONTAINS[c] "com.claudewatch"' 2>/dev/null | tail -400 > "$OUT/$APPEARANCE-log-$1.txt"
}
# Clicks an "Allow" button or action of a notification banner, wherever it is hosted.
allow_banner() {
  osascript <<'OSA' 2>&1
tell application "System Events"
  repeat with p in {"NotificationCenter", "UserNotificationCenter"}
    if exists process p then
      tell process p
        repeat with w in windows
          repeat with e in (entire contents of w)
            try
              if (name of e as text) is "Allow" then
                click e
                return "clicked in " & p
              end if
            end try
            try
              repeat with act in actions of e
                if (description of act as text) contains "Allow" then
                  perform act
                  return "action in " & p
                end if
              end repeat
            end try
          end repeat
        end repeat
      end tell
    end if
  end repeat
  return "no Allow button found"
end tell
OSA
}

# First start of the downloaded app: what Gatekeeper shows.
# `open` does not return while the Gatekeeper dialog is up.
open /Applications/ClaudeWatch.app > "$OUT/$APPEARANCE-first-open.txt" 2>&1 &
OPENER=$!
sleep 8; full 00-gatekeeper
osascript -e 'tell application "System Events" to tell process "CoreServicesUIAgent" to click button "Done" of window 1' >> "$OUT/$APPEARANCE-first-open.txt" 2>&1 || key 'key code 53'
sleep 2
kill "$OPENER" 2>/dev/null || true
# The documented way for this ad-hoc signed build (release notes).
xattr -dr com.apple.quarantine /Applications/ClaudeWatch.app

# GitHub runners do not start the process that draws banners and permission alerts.
NC="$OUT/$APPEARANCE-notificationcenter.txt"
{ echo "before:"; pgrep -lf "NotificationCenter|usernoted"
  launchctl print "gui/$(id -u)/com.apple.notificationcenterui.agent" | head -15
  launchctl kickstart -p "gui/$(id -u)/com.apple.notificationcenterui.agent"
  pgrep -x NotificationCenter >/dev/null || open -g /System/Library/CoreServices/NotificationCenter.app
  sleep 10; echo "after:"; pgrep -lf "NotificationCenter|usernoted"; sw_vers; } > "$NC" 2>&1

# Control: can this machine show any banner at all?
osascript -e 'display notification "Control banner from the runner" with title "Runner check"'; sleep 3; full 00-control-banner
sleep 8

open /Applications/ClaudeWatch.app; sleep 10
window 01-first-start-overview
go section/settings; window 02-settings-not-connected
press "Connect Claude Code"; full 04-permission-1s; sleep 3; full 04-permission-5s
osascript -e 'tell application "System Events" to tell process "NotificationCenter" to get entire contents of windows' > "$OUT/$APPEARANCE-ax-permission.txt" 2>&1
allow_banner > "$OUT/$APPEARANCE-allow.txt"; sleep 3; full 04-permission-after-allow
unified_log connect 2m
{ pgrep -lf "usernoted|NotificationCenter|UserNotificationCenter"; /usr/bin/log show --last 2m --info --debug --style compact --predicate 'subsystem == "com.claudewatch.ClaudeWatch" OR (process == "ClaudeWatch" AND eventMessage CONTAINS[c] "notification")'; echo "--- system"; /usr/bin/log show --last 2m --info --style compact --predicate '(process == "usernoted" OR process == "NotificationCenter") AND eventMessage CONTAINS[c] "claudewatch"' | head -80; } > "$OUT/$APPEARANCE-log-permission.txt" 2>&1
window 03-settings-connected
go section/notifications; window 07-notifications-after-connect

CWD="$HOME/Projects/backend-api"
hook "{\"hook_event_name\":\"SessionStart\",\"session_id\":\"real-1\",\"cwd\":\"$CWD\",\"source\":\"startup\"}"
open -a Finder; sleep 1
hook "{\"hook_event_name\":\"PermissionRequest\",\"session_id\":\"real-1\",\"cwd\":\"$CWD\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm test\"}}"
sleep 2; full 05-event-banner; sleep 4; full 05-event-banner-later
unified_log event 1m
go section/overview; window 06-first-event-overview

python3 -I Scripts/seed-demo-sessions.py
for i in $(seq 1 6); do
  hook "{\"hook_event_name\":\"PermissionRequest\",\"session_id\":\"long-$i\",\"cwd\":\"$HOME/Projects/customer-portal-backend-service-$i\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"ls\"}}"
done
hook "{\"hook_event_name\":\"StopFailure\",\"session_id\":\"failed-1\",\"cwd\":\"$HOME/Projects/data-export\",\"error\":\"rate_limit\",\"error_details\":\"5-hour limit reached\"}"
sleep 6
go section/overview; window 12-overview-failed-card
press "Mark as Seen"; window 12b-overview-after-seen

go session/long-3; osascript -e 'tell application "ClaudeWatch" to activate'; sleep 1
"$RUNNER_TEMP/click" 370 335; sleep 1; window 08-selected-focused; full 08-selected-focused-screen
open -a Finder; sleep 1; window 08-selected-unfocused
go session/real-1; window 10-session-detail
go section/accounts; window 16-accounts

go section/notifications
"$AX" dump > "$OUT/$APPEARANCE-ax-notifications.txt" 2>&1
"$AX" set "30-character user key" "uQiRzpo4DXghDmr9QzzfQu27cmVRsG"; sleep 1
"$AX" set "30-character API token" "azGDORePK8gMaC0QOYAMyEEuzJnyUi"; sleep 1
press "Save"
window 14-notifications-with-keys
press "Remove Credentials…"; full 15-remove-confirmation
key 'key code 53'

go section/settings; window 17-settings-connected-later
press "Disconnect Claude Code…"; full 18-disconnect-confirmation
press "Disconnect"; window 19-settings-disconnected
cp "$HOME/.claude/settings.json" "$OUT/$APPEARANCE-settings-after-disconnect.json.txt"

# What macOS recorded about the notification permission.
defaults export com.apple.ncprefs - > "$OUT/$APPEARANCE-ncprefs.txt" 2>&1 || true
osascript -e 'tell application "ClaudeWatch" to quit' || true
ls -la "$OUT"

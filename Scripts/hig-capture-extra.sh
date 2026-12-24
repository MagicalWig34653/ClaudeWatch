#!/bin/bash
# Second pass for the HIG audit: dialog, popover, form errors, listener failure and
# the accessibility tree. Throwaway CI Mac only.
# Usage: hig-capture-extra.sh light|dark
set -u
[ "${CI:-}" = "true" ] || { echo "CI only" >&2; exit 1; }

APPEARANCE="$1"
APP="$PWD/build/DerivedData/Build/Products/Release/ClaudeWatch.app"
OUT="$PWD/build/images"
AX="$RUNNER_TEMP/hig-ax"
DOMAIN=com.claudewatch.ClaudeWatch
mkdir -p "$OUT"
swiftc -O Scripts/hig-ax.swift -o "$AX" || exit 1

[ "$APPEARANCE" = dark ] && DARK=true || DARK=false
osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $DARK"
sleep 3

launch() {
  open "$APP"
  for _ in $(seq 30); do pgrep -x ClaudeWatch >/dev/null && break; sleep 1; done
  sleep 8
  open "claudewatch://open"
  sleep 2
}
quit_app() {
  osascript -e 'tell application "ClaudeWatch" to quit' || true
  for _ in $(seq 20); do pgrep -x ClaudeWatch >/dev/null || return 0; sleep 1; done
  echo "app did not quit"
}
key() { osascript -e "tell application \"System Events\" to $1" || true; sleep 1; }
go() { open "claudewatch://$1"; sleep 2; }
full() { screencapture -x "$OUT/$APPEARANCE-$1.png"; }
window() {
  local id
  if id="$("$RUNNER_TEMP/window-id" ClaudeWatch)"; then screencapture -x -l "$id" "$OUT/$APPEARANCE-$1.png"; fi
}
dump() { "$AX" dump > "$OUT/$APPEARANCE-ax-$1.txt" 2>&1; }

defaults write $DOMAIN nativeNotificationsEnabled -bool false
defaults write $DOMAIN showMenuBarItem -bool true
launch
python3 -I Scripts/seed-demo-sessions.py
sleep 3

go section/overview; dump overview
go session/5f1d7c2e-0b1a-4c55-9d3e-7a2b1c9e0f11; dump session-finished
"$AX" press "Delete Session…"; sleep 2
full dialog-delete
key 'key code 53'

go section/notifications; dump notifications
"$AX" press "Content options"; sleep 2
full popover-options
dump popover
key 'key code 53'
"$AX" set "30-character user key" "abc"; sleep 1
"$AX" press "Save"; sleep 2
"$AX" press "Send Test Notification"; sleep 1
"$RUNNER_TEMP/window-id" ClaudeWatch >/dev/null && full error-pushover-key
"$AX" press "Allow Notifications…"; sleep 3
full permission-prompt
key 'key code 53'

go section/accounts; dump accounts
go section/settings; dump settings
"$AX" set "17831" "80"; sleep 2
window error-port-invalid
key 'keystroke "," using command down'
window settings-command-comma

# Menu bar extra, with its accessibility tree.
osascript -e 'tell application "System Events" to click menu bar item 1 of menu bar 2 of process "ClaudeWatch"' || true
sleep 2
dump menubar
full menubar-screen
key 'key code 53'

# A grouped and a single native notification need permission, which CI cannot grant.

# Listener failure: a fresh port that another process already holds.
quit_app
defaults write $DOMAIN listenerPort -int 18999
python3 -I -c 'import socket,time; s=socket.socket(); s.bind(("127.0.0.1",18999)); s.listen(); print("blocking",flush=True); time.sleep(90)' &
BLOCKER=$!
sleep 2
launch
go section/overview; window error-listener-overview
go section/settings; window error-listener-settings
"$AX" press "Send Test Event"; sleep 3
window error-testevent
osascript -e 'tell application "System Events" to click menu bar item 1 of menu bar 2 of process "ClaudeWatch"' || true
sleep 2
full error-listener-menubar
key 'key code 53'
quit_app
kill "$BLOCKER" || true
ls -la "$OUT"

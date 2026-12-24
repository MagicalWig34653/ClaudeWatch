#!/bin/bash
# Screenshots for the HIG audit. Runs on a throwaway CI Mac only: it changes the
# system appearance and the app's preferences.
# Usage: hig-capture.sh light|dark
set -u
[ "${CI:-}" = "true" ] || { echo "CI only" >&2; exit 1; }

APPEARANCE="$1"
APP="$PWD/build/DerivedData/Build/Products/Release/ClaudeWatch.app"
OUT="$PWD/build/images"
WID="$RUNNER_TEMP/window-id"
DOMAIN=com.claudewatch.ClaudeWatch
STORE="$HOME/Library/Application Support/ClaudeWatch"
mkdir -p "$OUT"

[ "$APPEARANCE" = dark ] && DARK=true || DARK=false
osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $DARK"
sleep 3

cat > "$RUNNER_TEMP/scroll.swift" <<'SWIFT'
import CoreGraphics
import Foundation
let a = CommandLine.arguments
let point = CGPoint(x: Double(a[1])!, y: Double(a[2])!)
CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
usleep(300_000)
for _ in 0..<40 {
    CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: Int32(a[3])!, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
    usleep(20_000)
}
SWIFT
swiftc -O "$RUNNER_TEMP/scroll.swift" -o "$RUNNER_TEMP/scroll"

se() { osascript -e "tell application \"System Events\" to tell process \"ClaudeWatch\" to $1"; }

launch() {
  open "$APP"
  for _ in $(seq 30); do pgrep -x ClaudeWatch >/dev/null && break; sleep 1; done
  sleep 8
  open "claudewatch://open"
  sleep 2
}

MAIN='(first window whose subrole is "AXStandardWindow")'

front() { osascript -e 'tell application "ClaudeWatch" to activate' || true; sleep 1; }

# Clicks the first element of the main window whose name, description or help equals $1.
click_named() {
  front
  osascript <<OSA || true
tell application "System Events" to tell process "ClaudeWatch"
  repeat with e in (entire contents of $MAIN)
    set hit to false
    try
      if (name of e as text) is "$1" then set hit to true
    end try
    try
      if (help of e as text) is "$1" then set hit to true
    end try
    if hit then
      click e
      return "clicked"
    end if
  end repeat
  return "not found: $1"
end tell
OSA
  sleep 2
}

quit_app() {
  osascript -e 'tell application "ClaudeWatch" to quit' || true
  for _ in $(seq 20); do pgrep -x ClaudeWatch >/dev/null || return 0; sleep 1; done
  echo "app did not quit" >&2
}

resize() { se "set position of $MAIN to {40, 40}" || true; se "set size of $MAIN to {$1, $2}" || true; sleep 2; }

shot() { # name
  local id
  if id="$("$WID" ClaudeWatch)"; then screencapture -x -l "$id" "$OUT/$APPEARANCE-$1.png"; else echo "no window for $1"; fi
}

go() { open "claudewatch://$1"; sleep 2; }

page() { go "section/$1"; shot "$2"; }

scroll_shot() { # name, pixel delta (negative scrolls down)
  "$RUNNER_TEMP/scroll" 640 420 "$2"
  sleep 2
  shot "$1"
}

menu_shot() { # name
  if osascript -e 'tell application "System Events" to click menu bar item 1 of menu bar 2 of process "ClaudeWatch"'; then
    sleep 2
    local id
    if id="$("$WID" ClaudeWatch --any-layer)"; then screencapture -x -l "$id" "$OUT/$APPEARANCE-$1.png"; fi
    se 'key code 53' || true
    sleep 1
  fi
}

ax_dump() { # name: accessible roles and names of the front window
  osascript > "$OUT/$APPEARANCE-ax-$1.txt" 2>&1 <<'OSA' || true
tell application "System Events" to tell process "ClaudeWatch"
  set out to ""
  repeat with e in (entire contents of (first window whose subrole is "AXStandardWindow"))
    try
      set r to role of e
      set n to ""
      try
        set n to n & " name=" & (name of e as text)
      end try
      try
        set n to n & " desc=" & (description of e as text)
      end try
      try
        set n to n & " help=" & (help of e as text)
      end try
      try
        set s to size of e
        set n to n & " size=" & (item 1 of s as text) & "x" & (item 2 of s as text)
      end try
      set out to out & r & n & linefeed
    end try
  end repeat
  return out
end tell
OSA
}

# --- 1. First launch, empty, no cswap -----------------------------------------
defaults write $DOMAIN nativeNotificationsEnabled -bool false
defaults write $DOMAIN showMenuBarItem -bool true
launch
resize 1120 700
page overview empty-overview
page sessions empty-sessions
page accounts empty-accounts-nocswap
page notifications empty-notifications
scroll_shot empty-notifications-bottom -600
page settings empty-settings
ax_dump settings
scroll_shot empty-settings-bottom -600
menu_shot empty-menubar

# --- 2. Demo data -------------------------------------------------------------
python3 -m venv "$RUNNER_TEMP/cswap"
"$RUNNER_TEMP/cswap/bin/pip" install -q claude-swap==0.26.0
mkdir -p "$HOME/.local/bin"
ln -sf "$RUNNER_TEMP/cswap/bin/cswap" "$HOME/.local/bin/cswap"
CSWAP="$HOME/.local/bin/cswap"
# Placeholder API keys; nothing is ever sent with them.
echo "sk-ant-api03-demo-work-0000000000000000000000000000000000000000" | "$CSWAP" add-token - --email work@example.com || true
echo "sk-ant-api03-demo-personal-00000000000000000000000000000000000" | "$CSWAP" add-token - --email me@example.org || true
"$CSWAP" alias 1 work || true
"$CSWAP" alias 2 personal || true
"$CSWAP" switch 1 || true

quit_app
launch
resize 1120 700
python3 -I Scripts/seed-demo-sessions.py
sleep 3
page overview full-overview
ax_dump overview
scroll_shot full-overview-bottom -900
page sessions full-sessions-active
ax_dump sessions
go session/6f1c2b8e-4d3a-4e5f-9a7b-1c2d3e4f5a6b
shot full-session-detail
scroll_shot full-session-list-after-scroll -600
go session/5f1d7c2e-0b1a-4c55-9d3e-7a2b1c9e0f11
shot full-session-finished
click_named "Delete Session…"
screencapture -x "$OUT/$APPEARANCE-dialog-delete-screen.png"
se 'key code 53' || true
sleep 1
page accounts full-accounts
ax_dump accounts
page notifications full-notifications
ax_dump notifications
click_named "Content options"
screencapture -x "$OUT/$APPEARANCE-popover-screen.png"
front; se 'key code 53' || true
scroll_shot full-notifications-bottom -900
menu_shot full-menubar

# Invalid Pushover credentials.
page notifications pushover-before
"$RUNNER_TEMP/scroll" 640 420 -900
sleep 1
click_named "User Key"
front; se 'keystroke "abc"' || true
click_named "Save"
shot error-pushover-key

# --- 3. Smallest window -------------------------------------------------------
resize 600 400
se "get size of $MAIN" > "$OUT/$APPEARANCE-min-window.txt" 2>&1 || true
page overview min-overview
go session/6f1c2b8e-4d3a-4e5f-9a7b-1c2d3e4f5a6b
shot min-session-detail
page notifications min-notifications
page accounts min-accounts
resize 1120 700

# --- 4. Many sessions with long texts -----------------------------------------
python3 -I - <<'PY'
import json, time, urllib.request
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
def post(payload):
    request = urllib.request.Request("http://127.0.0.1:17831/v1/events", data=json.dumps(payload).encode(),
                                     headers={"Content-Type": "application/json"}, method="POST")
    opener.open(request, timeout=5).read()
for i in range(14):
    base = {"session_id": f"00000000-0000-4000-8000-{i:012d}",
            "cwd": f"/Users/runner/Projects/customer-portal-backend-migration-and-reporting-service-{i:02d}",
            "prompt_id": f"long-{i}", "permission_mode": "default"}
    post({**base, "hook_event_name": "SessionStart", "source": "startup"})
    post({**base, "hook_event_name": "PermissionRequest", "tool_name": "Bash", "tool_input": {
        "command": "docker compose -f deploy/production.yml run --rm api ./manage.py migrate --database reporting --fake-initial && ./scripts/notify.sh --channel releases --verbose",
        "description": "Migrate"}})
    time.sleep(0.2)
PY
sleep 8
page overview many-overview
page sessions many-sessions
menu_shot many-menubar

# --- 5. Test event, pause, destructive setup ----------------------------------
front
se 'keystroke "t" using {command down, shift down}' || true
sleep 3
page settings testevent-settings
front
se 'keystroke "p" using {command down, shift down}' || true
sleep 2
page notifications paused-notifications
menu_shot paused-menubar
se 'keystroke "r" using {command down, shift down}' || true
# Keyboard only: where does Tab put the focus?
front
page settings focus-settings
se 'key code 48' || true
se 'key code 48' || true
sleep 1
shot focus-settings-tab

# --- 6. Listener error: port already taken ------------------------------------
quit_app
python3 -I -c 'import socket,time; s=socket.socket(); s.bind(("127.0.0.1",17831)); s.listen(); time.sleep(120)' &
BLOCKER=$!
sleep 1
launch
resize 1120 700
page overview error-overview
page settings error-settings
menu_shot error-menubar
quit_app
kill "$BLOCKER" || true

# --- 7. cswap present but failing ---------------------------------------------
printf '#!/bin/sh\necho "simulated cswap failure" >&2\nexit 3\n' > "$RUNNER_TEMP/broken-cswap"
chmod +x "$RUNNER_TEMP/broken-cswap"
defaults write $DOMAIN cswapPathOverride "$RUNNER_TEMP/broken-cswap"
launch
resize 1120 700
page accounts error-accounts-cswap
quit_app
defaults delete $DOMAIN cswapPathOverride

# --- 8. Store cannot be opened ------------------------------------------------
rm -rf "$STORE"
mkdir -p "$STORE"
head -c 4096 /dev/urandom > "$STORE/ClaudeWatch.store"
launch
resize 1120 700
page overview error-store-overview
quit_app
ls -la "$OUT"

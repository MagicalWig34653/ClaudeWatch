#!/bin/bash
# HIG audit: the Notifications page in the shipped default state (no preference
# overrides for the notification channels). Throwaway CI Mac only.
# Usage: hig-capture-defaults.sh light|dark
set -u
[ "${CI:-}" = "true" ] || { echo "CI only" >&2; exit 1; }

APPEARANCE="$1"
APP="$PWD/build/DerivedData/Build/Products/Release/ClaudeWatch.app"
OUT="$PWD/build/images"
DOMAIN=com.claudewatch.ClaudeWatch
mkdir -p "$OUT"

[ "$APPEARANCE" = dark ] && DARK=true || DARK=false
osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $DARK"
sleep 3

cat > "$RUNNER_TEMP/scroll.swift" <<'SWIFT'
import CoreGraphics
import Foundation
let point = CGPoint(x: 600, y: 400)
CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
usleep(300_000)
for _ in 0..<40 {
    CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -600, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
    usleep(20_000)
}
SWIFT
swiftc -O "$RUNNER_TEMP/scroll.swift" -o "$RUNNER_TEMP/scroll" || exit 1

window() {
  local id
  if id="$("$RUNNER_TEMP/window-id" ClaudeWatch)"; then screencapture -x -l "$id" "$OUT/$APPEARANCE-$1.png"; fi
}

defaults delete $DOMAIN >/dev/null 2>&1 || true
open "$APP"
for _ in $(seq 30); do pgrep -x ClaudeWatch >/dev/null && break; sleep 1; done
sleep 8
open "claudewatch://open"
sleep 2
open "claudewatch://section/notifications"
sleep 3
window default-notifications
"$RUNNER_TEMP/scroll"
sleep 2
window default-notifications-bottom
osascript -e 'tell application "ClaudeWatch" to quit' || true
ls -la "$OUT"

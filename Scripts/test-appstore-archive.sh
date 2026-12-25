#!/bin/bash
# End-to-end check: archiving the way Xcode does it (Product > Archive runs the shared scheme's
# archive action) and Scripts/archive-appstore.sh must produce the same sandboxed app.
#
# Usage: Scripts/test-appstore-archive.sh
#   REAL_SIGNING=1     sign with the project's team identity (default: ad hoc, needs no account)
#   DERIVED_DATA_PATH  optional derived data folder, also used by archive-appstore.sh
#   OUT_DIR            where the Xcode-style archive goes (default: build/AppStoreTest)
set -euo pipefail

cd "$(dirname "$0")/.."
OUT_DIR="${OUT_DIR:-$PWD/build/AppStoreTest}"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-$OUT_DIR/DerivedData}"
export DERIVED_DATA_PATH
mkdir -p "$OUT_DIR"

if [ "${REAL_SIGNING:-0}" != 1 ]; then
  printf 'CODE_SIGN_IDENTITY = -\nCODE_SIGN_STYLE = Manual\nDEVELOPMENT_TEAM =\n' > "$OUT_DIR/adhoc.xcconfig"
  export XCODE_XCCONFIG_FILE="$OUT_DIR/adhoc.xcconfig"
fi

fail() { echo "FAIL: $*" >&2; exit 1; }

# Prints the facts that have to match between the two archives.
describe() {
  local app="$1/Products/Applications/ClaudeWatch.app"
  [ -d "$app" ] || fail "no app in $1"
  codesign --verify --strict "$app" || fail "invalid signature in $1"
  echo "bundle-id $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")"
  codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -convert xml1 -o - -
  codesign -dv "$app" 2>&1 | grep -E '^TeamIdentifier='
}

rm -rf "$OUT_DIR/xcode.xcarchive"
xcodebuild archive -project ClaudeWatch.xcodeproj -scheme ClaudeWatch \
  -destination 'generic/platform=macOS' -archivePath "$OUT_DIR/xcode.xcarchive" \
  -derivedDataPath "$DERIVED_DATA_PATH" -quiet
describe "$OUT_DIR/xcode.xcarchive" > "$OUT_DIR/xcode.txt"

Scripts/archive-appstore.sh --no-upload 1
describe build/AppStore/ClaudeWatch.xcarchive > "$OUT_DIR/script.txt"

cat "$OUT_DIR/xcode.txt"
diff "$OUT_DIR/xcode.txt" "$OUT_DIR/script.txt" || fail "Xcode and script archives differ"
grep -qx 'bundle-id de.linolaske.ClaudeWatch' "$OUT_DIR/xcode.txt" || fail "wrong bundle ID"
for key in app-sandbox network.client network.server; do
  grep -A1 "<key>com.apple.security.$key</key>" "$OUT_DIR/xcode.txt" | grep -q '<true/>' \
    || fail "entitlement $key missing"
done

# The DMG build (-configuration Release) has to stay unsandboxed.
if xcodebuild -showBuildSettings -project ClaudeWatch.xcodeproj -scheme ClaudeWatch \
  -configuration Release -derivedDataPath "$DERIVED_DATA_PATH" 2>/dev/null \
  | grep -q ' CODE_SIGN_ENTITLEMENTS = '; then
  fail "Release configuration has entitlements"
fi

echo "PASS: Xcode and script archives are the same sandboxed build"

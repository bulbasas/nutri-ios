#!/bin/zsh
# Puts nutri on the iPhone that is connected to this Mac: checks what is missing, builds, installs, opens.
#   ios-app/scripts/phone.sh              everything
#   ios-app/scripts/phone.sh --check      only say what is missing
#   ios-app/scripts/phone.sh --simulator  no iPhone at hand: the same in the newest simulator
# The first build takes about ten minutes, and the Keychain asks for the signing key in a window: run it in Terminal on the Mac itself,
# not in a remote session.
set -euo pipefail
APP=${0:A:h:h}
OUT=$APP/build
MODE=${1:-}
cd "$APP"

problems=0
missing() { print -r -- "✗ $1"; print -r -- "  → $2"; problems=$((problems + 1)); }
fine() { print -r -- "✓ $1"; }

print "== What is here"
MACOS=$(sw_vers -productVersion)
XCODE=$(xcodebuild -version 2>/dev/null | sed -n 's/^Xcode \([0-9.]*\).*/\1/p') || true
if [[ -z $XCODE ]]; then
  missing "Xcode (macOS $MACOS)" "install Xcode from the App Store, open it once, then: sudo xcode-select -s /Applications/Xcode.app"
elif (( ${XCODE%%.*} < 26 )); then
  missing "Xcode $XCODE is too old" "Xcode 26 or newer, from the App Store"
else
  fine "macOS $MACOS, Xcode $XCODE"
  xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1 || missing "Xcode has not been set up" "sudo xcodebuild -license accept && sudo xcodebuild -runFirstLaunch"
  SDK=iphoneos; [[ $MODE == --simulator ]] && SDK=iphonesimulator
  # Not `| grep -q`: it stops reading at the first match, xcodebuild fails on the closed pipe, and pipefail calls the platform missing.
  [[ "$(xcodebuild -showsdks 2>/dev/null)" == *$SDK* ]] || missing "The iOS platform" "xcodebuild -downloadPlatform iOS"
fi
for tool in xcodegen node; do
  if (( $+commands[$tool] )); then fine "$tool"; else
    missing "$tool" "$( (( $+commands[brew] )) && print "brew install $tool" || print "install Homebrew (https://brew.sh), then: brew install $tool")"
  fi
done

TEAM=${APPLE_TEAM_ID:-$(sed -n 's/^ *DEVELOPMENT_TEAM *= *\([A-Z0-9]*\).*/\1/p' Signing.local.xcconfig 2>/dev/null || true)}
if [[ $MODE != --simulator ]]; then
  if [[ -n $TEAM ]]; then fine "the team $TEAM"; else
    missing "The team that signs" "echo 'DEVELOPMENT_TEAM = <Team ID>' > ios-app/Signing.local.xcconfig   (the ID: developer.apple.com/account, Membership details)"
  fi
fi

# The iPhone: paired, with iOS 18 and the developer mode.
DEVICE=
if [[ $MODE != --simulator && -n $XCODE ]] && (( $+commands[node] )); then
  mkdir -p "$OUT"
  xcrun devicectl list devices --json-output "$OUT/devices.json" >/dev/null 2>&1 || true
  FOUND=$(node -e '
    let all = [];
    try { all = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).result.devices; } catch {}
    const phones = all.filter((d) => d.hardwareProperties?.deviceType === "iPhone" && d.hardwareProperties?.reality !== "simulated");
    // A phone that is connected now before one that was here some day.
    const near = (d) => (d.connectionProperties?.tunnelState === "unavailable" ? 1 : 0);
    const d = phones.sort((a, b) => near(a) - near(b))[0];
    if (d) console.log([d.hardwareProperties.udid, near(d) ? "away" : d.connectionProperties?.pairingState, d.deviceProperties?.developerModeStatus,
      d.deviceProperties?.osVersionNumber, d.hardwareProperties.marketingName].map((v) => v || "?").join("\t"));' "$OUT/devices.json") || true
  IFS=$'\t' read -r UDID PAIRING DEVELOPER IOS MODEL <<< "$FOUND"
  if [[ -z $UDID || $PAIRING == away ]]; then
    missing "No iPhone is connected" "connect it with a cable, unlock it, tap Trust"
  elif [[ $PAIRING != paired ]]; then
    missing "$MODEL does not trust this Mac" "unlock the iPhone and tap Trust; if it does not ask, connect the cable again"
  elif [[ $DEVELOPER != enabled ]]; then
    missing "$MODEL: the developer mode is off" "on the iPhone: Settings > Privacy & Security > Developer Mode, it restarts"
  elif [[ $IOS != "?" ]] && (( ${IOS%%.*} < 18 )); then
    missing "$MODEL has iOS $IOS" "the app needs iOS 18"
  else
    DEVICE=$UDID; fine "$MODEL, iOS $IOS"
  fi
fi

(( problems == 0 )) || { print "\n$problems to do, then run this again."; exit 1; }
[[ $MODE == --check ]] && { print "\nEverything is here."; exit 0; }

print "\n== Build"
node scripts/static-check.mjs
xcodegen generate --quiet
mkdir -p "$OUT"
LOG=$OUT/phone.log
if [[ $MODE == --simulator ]]; then
  SIM=$(xcrun simctl list devices available --json | node -e '
    const of = (r) => { const v = /\.iOS-(\d+)-(\d+)/.exec(r); return v ? v[1] * 100 + +v[2] : 0; };
    const all = Object.entries(JSON.parse(require("fs").readFileSync(0, "utf8")).devices).flatMap(([r, l]) => l.map((d) => ({ ...d, v: of(r) })));
    console.log(all.filter((d) => d.v && /^iPhone \d+( Pro)?$/.test(d.name)).sort((a, b) => b.v - a.v)[0]?.udid ?? "");')
  [[ -n $SIM ]] || { print "no iPhone simulator: Xcode > Settings > Components"; exit 1; }
  SIGN=(-destination "id=$SIM"); BUNDLE=$OUT/dd/Build/Products/Debug-iphonesimulator/Nutri.app
else
  SIGN=(-destination "id=$DEVICE" -allowProvisioningUpdates -allowProvisioningDeviceRegistration DEVELOPMENT_TEAM="$TEAM"); BUNDLE=$OUT/dd/Build/Products/Debug-iphoneos/Nutri.app
fi
print "the whole log: $LOG"
if ! xcodebuild -project Nutri.xcodeproj -scheme Nutri -configuration Debug "${SIGN[@]}" -derivedDataPath "$OUT/dd" build > "$LOG" 2>&1; then
  grep -E "error:" "$LOG" | sort -u | head -20 || true
  # What these mostly mean; the first one that fits.
  if grep -qiE "No Account for Team|no accounts? with App Store Connect|No signing certificate" "$LOG"; then
    print "→ Xcode > Settings > Accounts: sign in with the Apple ID of the team $TEAM"
  elif grep -qi "application-groups\|App Groups" "$LOG"; then
    print "→ open Nutri.xcodeproj once: target Nutri > Signing & Capabilities > App Groups > refresh; the same for NutriWidgets. Then run this again"
  elif grep -qi "download and install the platform\|is not installed" "$LOG"; then
    print "→ xcodebuild -downloadPlatform iOS"
  elif grep -qi "errSecInternalComponent" "$LOG"; then
    print "→ the Keychain did not give the key: run this in Terminal on the Mac itself and press Always Allow"
  fi
  exit 1
fi

print "\n== Install"
if [[ $MODE == --simulator ]]; then
  xcrun simctl bootstatus "$SIM" -b >/dev/null
  open -a Simulator
  xcrun simctl install "$SIM" "$BUNDLE"
  xcrun simctl launch "$SIM" lt.impulsera.nutri
else
  xcrun devicectl device install app --device "$DEVICE" "$BUNDLE" > "$OUT/install.log" 2>&1 || { tail -15 "$OUT/install.log"; exit 1; }
  # A locked iPhone does not open apps; the app is there all the same.
  xcrun devicectl device process launch --device "$DEVICE" lt.impulsera.nutri > "$OUT/launch.log" 2>&1 \
    || print "installed; unlock the iPhone and open nutri yourself"
fi
print "nutri is on the iPhone."

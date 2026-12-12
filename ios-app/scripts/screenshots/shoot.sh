#!/bin/bash
# Takes the raw App Store screenshots on simulators: every frame of captions.json, for every store, in the two sizes Apple asks for.
#   bash scripts/screenshots/shoot.sh <Nutri.app, a Debug build for the simulator> <out folder>        (from ios-app, on a Mac with Xcode)
# The app opens straight on the frame's screen with the demo data, no sign-in and no network (-UITestDemo, Nutri/App/Demo/Demo.swift).
# Out: <out>/<store>/<width>x<height>/<id>.png; compose.py puts the captions on them. A simulator is chosen by the size of its screenshot,
# not by its name: names of the same size change from year to year.
set -euo pipefail
APP=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
OUT=$2
HERE=$(cd "$(dirname "$0")" && pwd)
BUNDLE=lt.impulsera.nutri
NOW=2026-12-10T19:04:00+02:00    # every frame shows the same Thursday evening; the lunch was logged at 13:12
SIZES=(1206x2622 1320x2868)
# store  language  locale; "lt" is for our own site and posts, in the first size only
STORES=("en-US en en_US" "en-GB en en_GB" "ru ru ru_RU" "lt lt lt_LT")
mkdir -p "$OUT"

# The frames as lines: id screen theme ui-language-for-en-GB
FRAMES=$(node -e '
  for (const s of JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")))
    console.log([s.id, s.screen, s.theme ?? "light", (s.ui ?? {})["en-GB"] ?? "-"].join(" "));' "$HERE/captions.json")

RUNTIME=$(xcrun simctl list runtimes available --json | node -e '
  const r = JSON.parse(require("fs").readFileSync(0, "utf8")).runtimes.filter((r) => r.platform === "iOS" && r.isAvailable)
    .sort((a, b) => b.version.localeCompare(a.version, undefined, { numeric: true }));
  if (!r.length) throw Error("no iOS runtime"); console.log(r[0].identifier);')
TYPES=$(xcrun simctl list devicetypes --json | node -e '
  // The newest iPhones first: the Pro and Pro Max of a year have the two sizes we need.
  const t = JSON.parse(require("fs").readFileSync(0, "utf8")).devicetypes.filter((t) => /^iPhone \d+/.test(t.name))
    .sort((a, b) => parseInt(b.name.slice(7)) - parseInt(a.name.slice(7)) || /Pro/.test(b.name) - /Pro/.test(a.name));
  for (const x of t) console.log(x.identifier);')
echo "runtime $RUNTIME"

RUNNER_TEMP=${RUNNER_TEMP:-$(mktemp -d)}
size_of() { sips -g pixelWidth -g pixelHeight "$1" | awk '/pixelWidth/ {w=$2} /pixelHeight/ {h=$2} END {print w "x" h}'; }

# A booted simulator whose screenshots are exactly $1 pixels, made for this run.
simulator_for() {
  local want=$1 type udid got
  for type in $TYPES; do
    udid=$(xcrun simctl create "nutri-shots-$want" "$type" "$RUNTIME" 2>/dev/null) || continue
    xcrun simctl boot "$udid" && xcrun simctl bootstatus "$udid" -b > /dev/null
    xcrun simctl io "$udid" screenshot --type=png "$RUNNER_TEMP/probe.png" > /dev/null 2>&1 || true
    got=$(size_of "$RUNNER_TEMP/probe.png")
    if [ "$got" = "$want" ]; then echo "$udid"; return; fi
    xcrun simctl delete "$udid"
  done
  echo "no simulator makes $want screenshots" >&2; return 1
}

# The picture is taken once the screen has stood still for two seconds and is not empty: a list still loading, a scroll still running or
# an app still on its launch screen would be in it. 12.12.2026 two white frames in a row passed (76 KB); a real frame is over 250 KB.
bytes() { local n; n=$(wc -c < "$1"); echo $((n)); }
shoot() {   # <udid> <file>; fails if the screen stayed empty
  local again=$RUNNER_TEMP/again.png tries=0
  xcrun simctl io "$1" screenshot --type=png "$2" < /dev/null > /dev/null
  while [ $tries -lt 8 ]; do
    sleep 2
    xcrun simctl io "$1" screenshot --type=png "$again" < /dev/null > /dev/null
    if cmp -s "$2" "$again" && [ "$(bytes "$2")" -gt 150000 ]; then return 0; fi
    mv "$again" "$2"; tries=$((tries + 1))
  done
  [ "$(bytes "$2")" -gt 150000 ] || return 1
  echo "$2: the screen did not stand still, the last picture is kept" >&2
}
# The frame's screen, in its language and theme.
open_frame() {
  xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE" -UITestDemo -UITestScreen "$screen" -UITestNow "$NOW" \
    -AppleLanguages "($l)" -AppleLocale "$loc" ${dark[@]+"${dark[@]}"} < /dev/null > /dev/null
}

first=1
for size in "${SIZES[@]}"; do
  udid=$(simulator_for "$size")
  echo "$size: $(xcrun simctl list devices --json | node -e 'const d = Object.values(JSON.parse(require("fs").readFileSync(0, "utf8")).devices).flat().find((d) => d.udid === process.argv[1]); console.log(d.name)' "$udid")"
  xcrun simctl install "$udid" "$APP"
  # Not the usual 9:41: the diary already has a lunch at 13:12. A full battery without the bolt of the charger, as Apple shows it.
  xcrun simctl status_bar "$udid" override --time 19:04 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
  # A simulator that has just booted is still busy, and the first store paid for it (12.12.2026, en-US: a frame not scrolled, a spinner
  # instead of the nutrients, "Ready for Apple Intelligence" over a frame). One launch of the app, and a minute for the system to settle.
  xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE" -UITestDemo -UITestScreen nutrients -UITestNow "$NOW" < /dev/null > /dev/null
  sleep 60
  xcrun simctl terminate "$udid" "$BUNDLE" < /dev/null > /dev/null 2>&1 || true
  sleep 3
  for store in "${STORES[@]}"; do
    read -r name lang locale <<< "$store"
    if [ "$name" = lt ] && [ "$first" = 0 ]; then continue; fi
    mkdir -p "$OUT/$name/$size"
    while read -r id screen theme gb; do
      l=$lang; loc=$locale
      if [ "$name" = en-GB ] && [ "$gb" != - ]; then l=$gb; loc=${gb}_LT; fi   # in the Lithuanian store en-GB is what people read
      dark=(); xcrun simctl ui "$udid" appearance "$theme" < /dev/null
      [ "$theme" = dark ] && dark=(-UITestDark)
      open_frame
      sleep 5   # the screen and its pictures are drawn; the first launch of a simulator needs longer
      [ -f "$OUT/$name/$size/.warm" ] || { sleep 6; touch "$OUT/$name/$size/.warm"; }
      if ! shoot "$udid" "$OUT/$name/$size/$id.png"; then
        echo "$name/$size/$id: the screen stayed empty, the app is opened again" >&2
        open_frame; sleep 10
        shoot "$udid" "$OUT/$name/$size/$id.png" || { echo "$name/$size/$id: still empty" >&2; exit 1; }
      fi
      got=$(size_of "$OUT/$name/$size/$id.png")
      [ "$got" = "$size" ] || { echo "$name/$size/$id is $got" >&2; exit 1; }
      echo "$name $size $id ($l, $theme)"
    done <<< "$FRAMES"
    rm -f "$OUT/$name/$size/.warm"
  done
  xcrun simctl shutdown "$udid"; xcrun simctl delete "$udid"
  first=0
done

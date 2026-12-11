#!/bin/bash
# Checks Nutri/Platform, Nutri/Intents, Shared and NutriWidgets without a Mac: types against stubs of Apple's frameworks and the real NutriKit, then the tests of NutriTests that
# need no Apple framework. It does not replace Xcode: the stubs are ours, and the macros (@Generable, @Guide, @Entry) are written out by sed.
#   docker run --rm -v "$PWD/ios-app:/src:ro" -v nutri-platform-check:/build swift:6.0 bash /src/scripts/typecheck/platform.sh
# The frameworks are in stubs/, one file per module. SwiftUI and UIKit in platform/ are the few names these folders need.
set -euo pipefail
HERE=/src/scripts/typecheck
P=/build/pkg
MODS="FoundationMissing CoreGraphics ImageIO UniformTypeIdentifiers Security UIKit SwiftUI PhotosUI AVFoundation Vision VisionKit AuthenticationServices HealthKit UserNotifications Network BackgroundTasks AppIntents WidgetKit FoundationModels"

rm -rf "$P/Sources" "$P/Tests" "$P/NutriKit"
mkdir -p "$P/Sources/Nutri" "$P/Sources/NutriWidgets" "$P/Tests/NutriTests"
cp -r /src/NutriKit "$P/NutriKit"
DEPS=""; TARGETS=""
for m in $MODS; do
  f=$HERE/platform/$m.swift; [ -f "$f" ] || f=$HERE/stubs/$m.swift
  mkdir -p "$P/Sources/$m"; cp "$f" "$P/Sources/$m/"
  uses=$(grep -oE "import (FoundationMissing|CoreGraphics|ImageIO|UIKit|SwiftUI|Vision|AppIntents)$" "$f" | awk '{print "\""$2"\""}' | sort -u | paste -sd, || true)
  DEPS="$DEPS\"$m\", "; TARGETS="$TARGETS .target(name: \"$m\", dependencies: [$uses], swiftSettings: quiet),"
done
cat > "$P/Package.swift" <<PKG
// swift-tools-version: 6.0
import PackageDescription
let quiet: [SwiftSetting] = [.swiftLanguageMode(.v5), .unsafeFlags(["-suppress-warnings"])]
let app: [SwiftSetting] = [.swiftLanguageMode(.v${1:-5})]
let package = Package(name: "Check", dependencies: [.package(path: "NutriKit")], targets: [$TARGETS
  .target(name: "Nutri", dependencies: [$DEPS.product(name: "NutriKit", package: "NutriKit")], swiftSettings: app),
  .target(name: "NutriWidgets", dependencies: [$DEPS.product(name: "NutriKit", package: "NutriKit")], swiftSettings: app),
  .testTarget(name: "NutriTests", dependencies: ["Nutri", .product(name: "NutriKit", package: "NutriKit")], swiftSettings: quiet)])
PKG

cp /src/Nutri/Platform/*.swift /src/Nutri/Intents/*.swift /src/Shared/*.swift "$HERE/platform/Missing.swift" "$P/Sources/Nutri/"
cp /src/NutriWidgets/*.swift /src/Shared/*.swift /src/Nutri/Platform/StorageFolders.swift "$HERE/platform/Missing.swift" "$P/Sources/NutriWidgets/"
# Previews are macros too; they stand at the end of a file.
sed -i "/^#Preview/,\$d" "$P"/Sources/Nutri/*.swift "$P"/Sources/NutriWidgets/*.swift
# A package has no main of its own here.
sed -i "s/^@main$//" "$P/Sources/NutriWidgets/NutriWidgetsBundle.swift"
cd "$P/Sources/Nutri"
sed -i 's/@Entry var platform: PlatformServices = .live/var platform: PlatformServices { get { .live } set {} }/' PlatformServices.swift
sed -i -e '/@Generable(/d' -e '/@Guide(/d' -e 's/struct PhraseAnswer {/struct PhraseAnswer: Generable {/' -e 's/struct PhraseFood {/struct PhraseFood: Generable {/' PhraseDrafter.swift
# Toll-free bridging does not exist on Linux.
sed -i -E 's/as CF(Dictionary|Data|String)/as! CF\1/g; s/(kSec[A-Za-z]+) as String/String(describing: \1)/g' ./*.swift
sed -i 's/CGImageDestinationCreateWithData(out,/CGImageDestinationCreateWithData(out as! CFMutableData,/' PhotoInput.swift

cd "$P/Tests/NutriTests"
cp /src/NutriTests/ReminderPlanTests.swift /src/NutriTests/DayRulerLayoutTests.swift /src/NutriTests/DiaryFaceTests.swift .
# The tests after "MARK: Photos" and three before it need the real frameworks.
awk '/\/\/ MARK: Photos/{exit} {print}' /src/NutriTests/PlatformLogicTests.swift | grep -vE "^import (HealthKit|ImageIO|UIKit)" > Logic.swift
echo "}" >> Logic.swift
perl -0pi -e 's/    func (testHealthUnits|testModelIsNotOffered|testHealthTypes).*?\n    \}\n//sg' Logic.swift

cd "$P"
if ! swift build --build-tests > /build/platform.log 2>&1; then
  grep -E "error:" /build/platform.log | sort -u
  echo "types FAILED"; exit 1
fi
grep -E "Sources/Nutri(Widgets)?/[A-Za-z]+\.swift.*warning:" /build/platform.log | grep -vE "forced (down)?cast|unrelated type" | sort -u || true
if ! swift test --skip-build > /build/platform-tests.log 2>&1; then
  grep -E "error:" /build/platform-tests.log
  echo "tests FAILED"; exit 1
fi
echo "Platform, Intents, Shared, NutriWidgets: types and $(grep -oE "Executed [0-9]+ tests" /build/platform-tests.log | tail -1 | grep -oE "[0-9]+") tests passed"

#!/bin/bash
# Type-checks the whole app and the widgets without a Mac, against stubs of Apple's frameworks and the real NutriKit. About 20 seconds.
#
#   docker run --rm -v "$PWD/ios-app:/src:ro" -v nutri-typecheck:/build swift:6.0 bash /src/scripts/typecheck/check.sh
#
# It reads the files as they are on the disk; several people may run it at once, the runs wait for each other.
#   check.sh Nutri/UI/Recipes     prints only what is wrong in these folders or files (everything is compiled anyway)
#   check.sh --test               then runs the tests of NutriTests that need no Apple framework
#
# What it catches: misspelt names and labels, wrong types, missing imports and arguments, something of iOS 26 without `#available`, previews
# that do not compile, code that compiles only with or only without DEBUG. What it does not: looks, behaviour, texts without a translation
# (scripts/static-check.mjs), and everything the stubs do not know.
#
# "has no member", "cannot find ... in scope" for something of Apple's: it is either wrong or not in stubs/ yet. Ask the documentation,
#   node scripts/typecheck/apple.mjs swiftui 'view/badge(_:)'      node scripts/typecheck/apple.mjs swiftui --find badge
# and add the declaration to stubs/<Module>.swift exactly as it is printed. Never from memory: the check is worth what the stubs are worth.
# For what is newer than iOS 18 put `@available(*, deprecated, message: "iOS 26.0")` before it.
# platform/ and platform.sh next to this file are the separate check of Nutri/Platform with its own small stubs.
set -uo pipefail
SRC=/src; HERE=$SRC/scripts/typecheck; B=/build
TEST=0; ONLY=()
for a in "$@"; do if [ "$a" = --test ]; then TEST=1; else ONLY+=("${a%/}"); fi; done
mkdir -p "$B/mod" "$B/work"
exec 9>"$B/lock"; flock 9

# Order: a module after those it imports. `Module+Anything.swift` is compiled into the module.
MODS="FoundationExtras CoreGraphics ImageIO UniformTypeIdentifiers Security UIKit Accessibility SwiftUI PhotosUI AVFoundation Vision VisionKit AuthenticationServices SafariServices HealthKit UserNotifications Network BackgroundTasks WidgetKit AppIntents Charts FoundationModels"
stamp() { cat "$@" | sha256sum | cut -c1-20; }

# 1. The stubs, only when one of them has changed.
now=$(stamp "$HERE"/stubs/*.swift "$HERE/check.sh")
if [ "$(cat "$B/mod/stamp" 2>/dev/null)" != "$now" ]; then
  rm -rf "$B/mod"; mkdir -p "$B/mod"
  for m in $MODS; do
    if ! swiftc -swift-version 5 -suppress-warnings -parse-as-library -emit-module -module-name "$m" -emit-module-path "$B/mod/$m.swiftmodule" \
         -I "$B/mod" "$HERE/stubs/$m.swift" $(ls "$HERE"/stubs/"$m"+*.swift 2>/dev/null) > "$B/stub.log" 2>&1; then
      echo "The stub $m does not compile:"; grep -E "error:" "$B/stub.log" | sed "s|$SRC/||" | sort -u | head -20; exit 2
    fi
  done
  echo "$now" > "$B/mod/stamp"
fi

# 2. NutriKit. While it is being written it may not compile: then the last good one is used, and that is said.
now=$(find "$SRC/NutriKit/Sources" -name '*.swift' | sort | xargs cat | sha256sum | cut -c1-20)
if [ "$(cat "$B/kit/stamp" 2>/dev/null)" != "$now" ]; then
  rm -rf "$B/kit.new"; mkdir -p "$B/kit.new"
  if swiftc -swift-version 6 -suppress-warnings -parse-as-library -emit-module -module-name NutriKit -emit-module-path "$B/kit.new/NutriKit.swiftmodule" \
       $(find "$SRC/NutriKit/Sources" -name '*.swift' | sort) > "$B/kit.log" 2>&1; then
    echo "$now" > "$B/kit.new/stamp"; rm -rf "$B/kit"; mv "$B/kit.new" "$B/kit"
  elif [ -d "$B/kit" ]; then echo "NOTE: NutriKit does not compile at this moment, its last good version is used."
  else echo "NutriKit does not compile:"; grep -E "error:" "$B/kit.log" | sed "s|$SRC/||" | head -10; exit 2; fi
fi

# 3. The code, with what only Xcode can expand written out. Line numbers stay.
rm -rf "$B/work"; mkdir -p "$B/work"
(cd "$SRC" && find Shared Nutri NutriWidgets -name '*.swift' 2>/dev/null | while read -r f; do mkdir -p "$B/work/$(dirname "$f")"; cp "$f" "$B/work/$f"; done)
cd "$B/work"
find . -name '*.swift' | sort | xargs perl -0777 -pi -e '
  # Previews of widgets have their own builder; the others become functions.
  s/#Preview\(([^()]|\([^()]*\))*\bas:.*//sg;
  s/\@Previewable\s+//g;
  s/#Preview(\((?:[^()]|\([^()]*\))*\))?\s*\{/"\@MainActor \@ViewBuilder private func _preview" . (++$n) . "() -> some View {"/ge;
  s/\@Entry\s+(public\s+)?var\s+(\w+)\s*:\s*([^=\n]+?)\s*=\s*([^\n]+)/($1||"") . "var $2: $3 { get { $4 } set {} }"/ge;
  # Foundation Models.
  s/\@Generable(\((?:[^()]|\([^()]*\))*\))?([ \t\n]*(?:private |fileprivate )?struct \w+)/$2: Generable/g;
  s/\@Guide\((?:[^()"]|"(?:[^"\\]|\\.)*"|\([^()]*\))*\)//g;
  # Toll-free bridging does not exist on Linux.
  s/\bas CF(Dictionary|Data|String)\b/as! CF$1/g; s/\b(kSec\w+) as String\b/String(describing: $1)/g; s/CGImageDestinationCreateWithData\(out,/CGImageDestinationCreateWithData(out as! CFMutableData,/g;
'

# 4. The targets of project.yml, each with and without DEBUG.
check() { # name, flags, files
  local name=$1 flags=$2; shift 2
  swiftc -typecheck -diagnostic-style llvm -swift-version 5 -parse-as-library -module-name "$name" $flags -I "$B/mod" -I "$B/kit" \
    -Xfrontend -import-module -Xfrontend FoundationExtras "$@" 2>&1
}
APP=$(find Shared Nutri -name '*.swift' | sort)
WIDGETS=$( (find Shared NutriWidgets -name '*.swift'; echo Nutri/Platform/StorageFolders.swift) | sort)
: > "$B/out.log"
[ -n "$APP" ] && { check Nutri "-D DEBUG" $APP; check Nutri "" $APP; } >> "$B/out.log"
ls NutriWidgets/*.swift > /dev/null 2>&1 && check NutriWidgets "-D DEBUG" $WIDGETS >> "$B/out.log"

# 5. iOS 26: every use has to be inside `if #available(iOS 26, *) {`, after a `guard #available`, or in something marked `@available(iOS 26, *)`.
grep -E "is deprecated: iOS [0-9.]+" "$B/out.log" | sort -u | perl -ne '
  next unless m{^(?:/build/work/)?(\S+?):(\d+):(\d+): warning: (.*) is deprecated: iOS ([\d.]+)}; my ($file, $line, $column, $what, $need) = ($1, $2, $3, $4, $5);
  open my $h, "<", $file or next; my @lines = <$h>; close $h;
  my $before = join("", @lines[0 .. $line - 2]) . substr($lines[$line - 1], 0, $column - 1);
  $before =~ s{//[^\n]*}{}g; $before =~ s{"(?:[^"\\\n]|\\.)*"}{""}g;
  # One entry for every open brace: the iOS version that is certain inside it.
  my @sure = (0); my $text = ""; my $guard = 0;
  for my $c (split //, $before) {
    $text .= $c;
    if ($c eq "{") {
      my ($v) = $text =~ /available\(iOS ([\d.]+)[^{]*\{$/; my $else = $text =~ /\belse\s*\{$/;
      $guard = ($else && $text =~ /\bguard\b[^{}]*\{$/) ? $v // 0 : 0;
      push @sure, $else ? 0 : $v // 0; push @guards, $guard; $text = "";
    } elsif ($c eq "}") { pop @sure; my $g = pop @guards; $sure[-1] = $g if $g; $text = "" }
    elsif ($c eq ";" || ($c eq "\n" && $text =~ /\S/ && $text !~ /available|\bguard\b|\bif\b/)) { $text = "" }
  }
  next if grep { $_ >= $need } @sure, $text =~ /\@available\(iOS ([\d.]+)/ ? $1 : 0;
  print "$file:$line:$column: error: $what is new in iOS $need: put it inside `if #available(iOS $need, *)`\n";
' > "$B/ios26.log"

# 6. The answer.
grep -E "^([^ |]+: )?(error|warning): |^<unknown>.*error: " "$B/out.log" | grep -vE "is deprecated: iOS|forced (down)?cast|conditional cast|always (succeeds|fails)|unrelated type" | cat - "$B/ios26.log" \
  | sed -e "s|^/build/work/||" -e "s|^\./||" | sort -u > "$B/all.log"
if [ ${#ONLY[@]} -gt 0 ]; then
  : > "$B/mine.log"; for o in "${ONLY[@]}"; do grep -F "$o" "$B/all.log" >> "$B/mine.log"; done
  other=$(( $(grep -c "error: " "$B/all.log") - $(sort -u "$B/mine.log" | grep -c "error: ") ))
  sort -u "$B/mine.log" > "$B/all.log"
  [ "$other" -gt 0 ] && echo "NOTE: $other more errors in other folders. An error elsewhere can hide errors here."
fi
cat "$B/all.log"
errors=$(grep -c "error: " "$B/all.log")
if [ "$errors" -gt 0 ]; then echo "Types: $errors errors"; exit 1; fi
echo "Types: fine ($(echo "$APP" | wc -l) files of the app, $(ls NutriWidgets/*.swift 2>/dev/null | wc -l) of the widgets)"

# 7. The tests that need no Apple framework, with the stubs linked in: a test that draws something or asks the system would stop with a fatal error.
if [ $TEST = 1 ]; then
  T=$B/test; rm -rf "$T/Sources" "$T/Tests"; mkdir -p "$T/Sources/Nutri" "$T/Tests/NutriTests"
  cp -r Shared Nutri "$T/Sources/Nutri/"; sed -i 's/^@main$//' "$T/Sources/Nutri/Nutri/App/NutriApp.swift"
  for f in $(grep -LE "^import (SwiftUI|UIKit|HealthKit|WidgetKit|ImageIO|UserNotifications)" "$SRC"/NutriTests/*.swift); do cp "$f" "$T/Tests/NutriTests/"; done
  targets=""; names=""
  for m in $MODS; do
    mkdir -p "$T/Sources/$m"; cp "$HERE/stubs/$m.swift" $(ls "$HERE"/stubs/"$m"+*.swift 2>/dev/null) "$T/Sources/$m/"
    uses=$(for o in $MODS; do [ "$o" != "$m" ] && cat "$T/Sources/$m"/*.swift | grep -qE "^(@_exported )?import $o\$" && printf '"%s", ' "$o"; done)
    targets="$targets .target(name: \"$m\", dependencies: [$uses], swiftSettings: quiet),"; names="$names\"$m\", "
  done
  cat > "$T/Package.swift" <<PKG
// swift-tools-version: 6.0
import PackageDescription
let quiet: [SwiftSetting] = [.unsafeFlags(["-suppress-warnings"])]
let app: [SwiftSetting] = [.define("DEBUG"), .unsafeFlags(["-suppress-warnings", "-Xfrontend", "-import-module", "-Xfrontend", "FoundationExtras"])]
let package = Package(name: "App", dependencies: [.package(path: "/src/NutriKit")], targets: [$targets
  .target(name: "Nutri", dependencies: [$names.product(name: "NutriKit", package: "NutriKit")], swiftSettings: app),
  .testTarget(name: "NutriTests", dependencies: ["Nutri", .product(name: "NutriKit", package: "NutriKit")], swiftSettings: app),
], swiftLanguageModes: [.v5])
PKG
  cd "$T"; if swift test --scratch-path "$B/test-build" > "$B/test.log" 2>&1; then grep -oE "Executed [0-9]+ tests, with [0-9]+ failures" "$B/test.log" | tail -1
  else grep -E "error:|Fatal error" "$B/test.log" | sed "s|$T/||" | sort -u | head -40; echo "Tests FAILED"; exit 1; fi
fi

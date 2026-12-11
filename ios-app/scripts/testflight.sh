#!/bin/zsh
# Archives nutri (the app with its widgets) and uploads it to App Store Connect, where it appears in TestFlight.
#   ios-app/scripts/testflight.sh              archive and upload
#   ios-app/scripts/testflight.sh --archive    only archive: to look for signing and validation problems
#   ios-app/scripts/testflight.sh --ipa        archive and sign for the App Store into build/testflight/Nutri.ipa, no upload
# Needs the app record with the bundle id lt.impulsera.nutri in App Store Connect, the ID of the team (Signing.xcconfig says where, or APPLE_TEAM_ID),
# and one of two ways to sign:
#   - the paid developer team signed in to Xcode (Settings > Accounts). The Keychain asks for the signing key in a window: run it in Terminal on
#     the Mac itself, not in a remote session;
#   - an App Store Connect API key (a team key with the role Admin) in ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID: cloud signing. GitHub Actions signs with a certificate of its own instead (fastlane/Fastfile).
#     Nothing is in the Keychain then: the archive is signed ad hoc, as Xcode Cloud does it, and Apple signs the export in its cloud.
# The build number is the current time in UTC, so every upload has its own; the version is MARKETING_VERSION in project.yml.
set -euo pipefail
APP=${0:A:h:h}
OUT=$APP/build/testflight
BUILD=$(date -u +%Y%m%d%H%M)
TEAM=${APPLE_TEAM_ID:-$(sed -n 's/^ *DEVELOPMENT_TEAM *= *\([A-Z0-9]*\).*/\1/p' "$APP/Signing.local.xcconfig" 2>/dev/null || true)}
MODE=${1:-}
cd "$APP"

[[ $TEAM =~ ^[A-Z0-9]{10}$ ]] || { echo "no team: put DEVELOPMENT_TEAM = <Team ID> into ios-app/Signing.local.xcconfig, or set APPLE_TEAM_ID"; exit 1; }
if [[ -n ${ASC_KEY_PATH:-} ]]; then
  [[ -s $ASC_KEY_PATH && -n ${ASC_KEY_ID:-} && -n ${ASC_ISSUER_ID:-} ]] || { echo "ASC_KEY_PATH must be a file, ASC_KEY_ID and ASC_ISSUER_ID must be set too"; exit 1; }
  ARCHIVE_SIGN=(CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES)
  EXPORT_SIGN=(-allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
else
  ARCHIVE_SIGN=(-allowProvisioningUpdates)
  EXPORT_SIGN=(-allowProvisioningUpdates)
fi

XCODE=$(xcodebuild -version | sed -n 's/^Xcode \([0-9]*\).*/\1/p')
(( XCODE >= 26 )) || { echo "Xcode $XCODE: App Store Connect takes builds only from Xcode 26 or newer"; exit 1; }
node scripts/static-check.mjs

failed() { grep -E "error:|ARCHIVE FAILED|EXPORT FAILED" "$1" || tail -40 "$1"; echo "log: $1"; exit 1; }
# The manifests and the rights of the app and of the widgets: a build without them installs and then has no Health or empty widgets.
check_bundle() {
  local bundle=$1 widgets=$1/PlugIns/NutriWidgets.appex f rights
  for f in $bundle $widgets; do [[ -f $f/PrivacyInfo.xcprivacy ]] || { echo "$f has no PrivacyInfo.xcprivacy"; exit 1; }; done
  rights=$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null) || true
  for f in com.apple.developer.healthkit com.apple.developer.applesignin com.apple.developer.associated-domains group.lt.impulsera.nutri; do
    [[ $rights == *$f* ]] || { echo "the app is signed without $f"; exit 1; }
  done
  rights=$(codesign -d --entitlements - --xml "$widgets" 2>/dev/null) || true
  [[ $rights == *group.lt.impulsera.nutri* ]] || { echo "the widgets are signed without the App Group"; exit 1; }
}

rm -rf "$OUT" && mkdir -p "$OUT"
xcodegen generate --quiet
# The whole log stays in a file; here only the errors and the result.
xcodebuild archive -project Nutri.xcodeproj -scheme Nutri -configuration Release -destination 'generic/platform=iOS' \
  -archivePath "$OUT/Nutri.xcarchive" CURRENT_PROJECT_VERSION="$BUILD" DEVELOPMENT_TEAM="$TEAM" "${ARCHIVE_SIGN[@]}" > "$OUT/archive.log" 2>&1 || failed "$OUT/archive.log"
check_bundle "$OUT/Nutri.xcarchive/Products/Applications/Nutri.app"
echo "archived: $OUT/Nutri.xcarchive (build $BUILD)"
[[ $MODE == --archive ]] && exit 0

cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$([[ $MODE == --ipa ]] && echo export || echo upload)</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$OUT/Nutri.xcarchive" -exportOptionsPlist "$OUT/ExportOptions.plist" \
  -exportPath "$OUT/export" "${EXPORT_SIGN[@]}" > "$OUT/export.log" 2>&1 || failed "$OUT/export.log"

if [[ $MODE == --ipa ]]; then
  # The signature that goes to Apple, not the one of the archive.
  mv "$OUT"/export/*.ipa "$OUT/Nutri.ipa"
  unzip -q "$OUT/Nutri.ipa" -d "$OUT/signed"
  check_bundle "$OUT/signed/Payload/Nutri.app"
  echo "signed: $OUT/Nutri.ipa (build $BUILD)"
else
  echo "uploaded build $BUILD: it shows up in App Store Connect > TestFlight in 10 to 30 minutes"
fi

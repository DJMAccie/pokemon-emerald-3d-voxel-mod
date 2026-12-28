#!/bin/bash
# Make the iPhone and iPad app: app/build_ios.sh -> dist/Emerald-3D-ios.ipa, NOT signed: AltStore or SideStore signs it for the player.
# = LÖVE 12 + the file picker of the engine (mobile/ios at the tag) with our name, icon, plist, launch screen and game.love in it.
# app/build_ios.sh --device <udid> --team <id> [options for xcodebuild]: signs with that team and installs on that iPhone, makes no ipa.
#   Xcode has no profile for the app yet? Add -allowProvisioningUpdates: that registers the app in the Apple account of the team.
# app/build_ios.sh --testflight <file> [build number]: signs for the App Store and sends it to App Store Connect, for INTERNAL testers only.
#   <file> sets TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH (API key, role App Manager). The app must exist in App Store Connect.
#   The upload is signed with the Apple ID that is signed in to Xcode. Same version again? Give a build number that is not used yet, like 302.1
# Needs Xcode, python3 with Pillow and app/love-12-ios (see below). dist/ios-work stays, so the next build is quick. Full output: dist/ios-work/xcodebuild.log
set -eu
E="$(cd "$(dirname "$0")/.." && pwd)"; TAG=$("$E/app/assemble.sh" --tag); ID=com.petyabouianov.emerald3d
LOVE=ffdd3f4816c99d2da6279851f38c69a0a20e3c4c; LIBS=a5522634f1e581a1ebab73bf3ab4bd7a853b7a3e; D="$E/app/love-12-ios"
DEVICE=; TEAM=; ASC=; BUILD=; USAGE="usage: $0 [--device <udid> --team <id> [options for xcodebuild] | --testflight <file> [build number]]"
case "${1:-}" in
  --device) [ $# -ge 4 ] && [ "$3" = --team ] || { echo "$USAGE"; exit 2; }
    DEVICE=$2; TEAM=$4; shift 4 ;;
  --testflight) [ -f "${2:-}" ] || { echo "$USAGE"; exit 2; }
    ASC=$2; BUILD=${3:-}; . "$ASC"; TEAM=$TEAM_ID; : "$ASC_KEY_ID" "$ASC_ISSUER_ID"; [ -f "$ASC_KEY_PATH" ] ;;
  "") ;; *) echo "$USAGE"; exit 2 ;;
esac
at() { [ "$(git -C "$1" rev-parse --show-toplevel 2>/dev/null)" = "$1" ] && [ "$(git -C "$1" rev-parse HEAD)" = "$2" ]; }
at "$D/love" $LOVE && at "$D/love-apple-dependencies" $LIBS || { cat <<HELP
app/love-12-ios needs LÖVE 12 and its libraries at these two commits:
  git clone https://github.com/love2d/love "$D/love" && git -C "$D/love" checkout $LOVE
  git clone https://github.com/love2d/love-apple-dependencies "$D/love-apple-dependencies" && git -C "$D/love-apple-dependencies" checkout $LIBS
HELP
exit 1; }
VERSION=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "$E/mod/manifest.json")
IFS=. read -r major minor patch <<< "$VERSION"; CODE=${BUILD:-$((major * 10000 + minor * 100 + patch))}
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
B="$E/dist/ios-work"; I="$B/ios"; X="$I/love-src/platform/xcode"; LOG="$B/xcodebuild.log"; IPA="$E/dist/Emerald-3D-ios.ipa"

"$E/app/assemble.sh" "$WORK/game"

# a fresh source tree each time; the unchanged files keep their date, so Xcode compiles only what changed
rm -rf "${I:?}"; mkdir -p "$I/love-src"
git -C "$E/gen1recomp" archive "$TAG" mobile/ios | tar -x -C "$I" --strip-components 2
git -C "$D/love" archive $LOVE | tar -x -C "$I/love-src"
mkdir -p "$X/ios/libraries" "$X/shared"
cp -Rp "$D/love-apple-dependencies/iOS/libraries/." "$X/ios/libraries"; cp -Rp "$D/love-apple-dependencies/shared/." "$X/shared"

patch() { A_="$2" B_="$3" perl -0777 -pi -e '$n += s/\Q$ENV{A_}\E/$ENV{B_}/g; END { exit !$n }' "$I/$1" || { echo "$1: the engine changed, not found: $2"; exit 1; }; }   # as in assemble.sh
PY=patch_love_src.py; PICK=native/GRPickerBridge.swift; BOOT=native/GRBootstrap.m
patch $PICK '"pokemon-love2d"' '"emerald-3d"'                          # our save folder, as in assemble.sh
patch $PICK com.theboisclub.gen1recompplusplus $ID                     # names of the engine: not ours to use
for f in $PICK $BOOT; do patch $f gen1recomp++ emerald3d; patch $f gen1recomp Emerald3D; done
patch $PY gen1recomp++ Emerald3D; patch $PY gen1recomp Emerald3D
patch $PY '"GRHealthBridge.swift", "GRBootstrap.m")' '"GRBootstrap.m")'   # no step counter, so no HealthKit
patch $PY '    ("GRHealthBridge.swift", ID_FILE_HEALTH, ID_BUILD_HEALTH, "sourcecode.swift"),
' ''
patch $PY "            '\\t\\t\\t\\tCODE_SIGN_ENTITLEMENTS = \"ios/native/love-ios.entitlements\";\\n'
" ''
python3 -I "$I/$PY"
OURS=(game.love PrivacyInfo.xcprivacy LICENSE.MD LICENSES-Emerald-3D.md license.txt)
python3 -I "$E/app/ios/project.py" "$X/love.xcodeproj/project.pbxproj" "${OURS[@]}"
cp "$E/app/ios/PrivacyInfo.xcprivacy" "$WORK/game/LICENSE.MD" "$WORK/game/LICENSES-Emerald-3D.md" "$I/love-src/license.txt" "$X/ios/"
cp "$E/app/ios/Info.plist" "$X/ios/love-ios.plist"; cp "$E/app/ios/Launch Screen.xib" "$X/ios/"

# our icon: one square picture without alpha, on the colour of its own card; Xcode makes the other sizes
rm -rf "$X/Images.xcassets/"*.iconset "$X/Images.xcassets/"*.appiconset; ICON="$X/Images.xcassets/iOS AppIcon.appiconset"; mkdir "$ICON"
python3 - "$E/app/icon/icon.png" "$ICON/icon.png" <<'PY'
import sys
from PIL import Image
icon = Image.open(sys.argv[1]).convert("RGBA")
square = Image.new("RGBA", icon.size, "#ECE7D8")
square.alpha_composite(icon)
square.convert("RGB").resize((1024, 1024)).save(sys.argv[2])
PY
echo '{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}' > "$ICON/Contents.json"

(cd "$WORK/game" && zip -qr9 -X "$X/ios/game.love" .)

SET=(PRODUCT_BUNDLE_IDENTIFIER=$ID MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$CODE" IPHONEOS_DEPLOYMENT_TARGET=15.0 ONLY_ACTIVE_ARCH=NO)
check() { for f in "${OURS[@]}"; do cmp "$X/ios/$f" "$1/$f"; done
  for s in pickFile createFile; do strings -a "$1/Emerald3D" | grep -x $s >/dev/null || { echo "no $s in the app: patch_love_src.py did not work"; exit 1; }; done; }

if [ -n "$ASC" ]; then
  ARCHIVE="$B/Emerald3D.xcarchive"; OUT="$B/testflight"; rm -rf "${ARCHIVE:?}" "${OUT:?}"
  auth=(-allowProvisioningUpdates -authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
  xcodebuild -project "$X/love.xcodeproj" -scheme love-ios -configuration Release -destination generic/platform=iOS -archivePath "$ARCHIVE" \
    -derivedDataPath "$B/derived" "${auth[@]}" "${SET[@]}" CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$TEAM" archive > "$LOG" 2>&1 \
    || { grep -E 'error:|FAILED' "$LOG" | head -20; echo "the archive failed, see $LOG"; exit 1; }
  check "$ARCHIVE"/Products/Applications/*.app
  # testFlightInternalTestingOnly: Apple refuses this build for outside testers and for the App Store
  cat > "$B/export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string><key>destination</key><string>export</string>
  <key>teamID</key><string>$TEAM</string><key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/><key>testFlightInternalTestingOnly</key><true/>
</dict></plist>
PLIST
  xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$B/export.plist" -exportPath "$OUT" -allowProvisioningUpdates >> "$LOG" 2>&1 \
    || { grep -E '^error|EXPORT FAILED' "$LOG" | tail -5; echo "signing for the App Store failed, see $LOG"; exit 1; }
  echo "$OUT: version $VERSION ($CODE), signed; now to App Store Connect"
  xcrun altool --upload-app -f "$OUT"/*.ipa -t ios --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" > "$OUT/upload.log" 2>&1 \
    || { grep ERROR "$OUT/upload.log" | tail -5; echo "the upload failed, see $OUT/upload.log"; exit 1; }
  echo "sent: Apple checks it for some minutes and can still refuse it (App Store Connect, TestFlight, Build Uploads)"; exit 0
fi

SIGN=(CODE_SIGNING_ALLOWED=NO)
[ -z "$DEVICE" ] || SIGN=(CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM="$TEAM" "$@")
APP="$B/build/Release-iphoneos/love.app"; rm -rf "${APP:?}"
xcodebuild -project "$X/love.xcodeproj" -target love-ios -configuration Release -sdk iphoneos -destination generic/platform=iOS \
  SYMROOT="$B/build" OBJROOT="$B/build/obj" "${SET[@]}" "${SIGN[@]}" > "$LOG" 2>&1 \
  || { grep -E 'error:|FAILED' "$LOG" | head -20; echo "xcodebuild failed, see $LOG"; exit 1; }
check "$APP"

if [ -n "$DEVICE" ]; then
  xcrun devicectl device install app --device "$DEVICE" "$APP"
  echo "$APP is on the iPhone, version $VERSION ($CODE)"; exit 0
fi
mkdir "$WORK/Payload"; cp -R "$APP" "$WORK/Payload/Emerald3D.app"; rm -f "$IPA"
(cd "$WORK" && zip -qr9 -X "$IPA" Payload)
echo "$IPA: $(du -h "$IPA" | cut -f1), version $VERSION ($CODE), NOT signed: AltStore or SideStore does that"

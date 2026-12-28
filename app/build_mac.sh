#!/bin/bash
# Make the Mac app: app/build_mac.sh [--notarize <keychain profile>]
# -> dist/Emerald 3D.app and dist/Emerald-3D-<version>-mac.dmg, signed with the Developer ID in the keychain.
# --notarize also sends both to Apple (xcrun notarytool) and staples the answer to them.
# LÖVE: app/love-11.5/love.app (the official LÖVE 11.5, see .gitignore). LOVE_APP=<path of an untouched love.app> takes another.
set -eu
E="$(cd "$(dirname "$0")/.." && pwd)"; cd "$E"
PROFILE=; [ "${1:-}" != --notarize ] || PROFILE=${2:?--notarize <keychain profile>}
VERSION=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' mod/manifest.json)
LOVE_APP=${LOVE_APP:-$E/app/love-11.5/love.app}
[ -x "$LOVE_APP/Contents/MacOS/love" ] || { echo "no LÖVE at $LOVE_APP: unzip love-11.5-macos.zip (github.com/love2d/love, tag 11.5) there"; exit 1; }
LOVE_VERSION=$(plutil -extract CFBundleShortVersionString raw "$LOVE_APP/Contents/Info.plist")
ID=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)
[ -n "$ID" ] || { echo "no Developer ID in the keychain"; exit 1; }
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Emerald 3D.app"; DMG="$E/dist/Emerald-3D-$VERSION-mac.dmg"

app/assemble.sh "$WORK/game"
cp -R "$LOVE_APP" "$APP"; xattr -cr "$APP"; R="$APP/Contents/Resources"
(cd "$WORK/game" && zip -qr9 -X "$R/game.love" .)

cp "$WORK/game/LICENSE.MD" "$WORK/game/LICENSES-Emerald-3D.md" "$R/"          # next to the license.txt of LÖVE

# our own icon instead of the one of LÖVE or the engine
rm -f "$R/Assets.car" "$R/GameIcon.icns" "$R/OS X AppIcon.icns"; mkdir "$WORK/i.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s app/icon/icon.png --out "$WORK/i.iconset/icon_${s}x$s.png" >/dev/null
  sips -z $((s*2)) $((s*2)) app/icon/icon.png --out "$WORK/i.iconset/icon_${s}x$s@2x.png" >/dev/null
done
iconutil -c icns "$WORK/i.iconset" -o "$R/Emerald3D.icns"

P="$APP/Contents/Info.plist"; set_() { plutil -replace "$1" -string "$2" "$P"; }
set_ CFBundleName "Emerald 3D"; set_ CFBundleDisplayName "Emerald 3D"; set_ CFBundleIdentifier com.petyabouianov.emerald3d
set_ CFBundleShortVersionString "$VERSION"; set_ CFBundleVersion "$VERSION"; set_ CFBundleIconFile Emerald3D
set_ NSHumanReadableCopyright "GPL-3.0. Made with LÖVE, © 2006-2024 LÖVE Development Team"
set_ NSLocalNetworkUsageDescription "To find trainers on your network and to trade and battle with them."   # macOS 15 asks this at the first look around
for k in CFBundleIconName CFBundleDocumentTypes UTExportedTypeDeclarations; do plutil -remove "$k" "$P" 2>/dev/null || true; done

# from the inside out; LuaJIT needs the entitlements of the engine
rm -rf "$APP/Contents/CodeResources" "$APP/Contents/_CodeSignature"
sign() { codesign --force --options runtime --timestamp --sign "$ID" "$@"; }
find "$APP/Contents/Frameworks" -maxdepth 1 -name '*.framework' -print0 | while IFS= read -r -d '' f; do sign "$f" 2>/dev/null; done
sign --entitlements gen1recomp/scripts/macos-entitlements.plist "$APP" 2>/dev/null
codesign --verify --deep --strict "$APP"

notarize() { xcrun notarytool submit "$1" --keychain-profile "$PROFILE" --wait; }
if [ -n "$PROFILE" ]; then
  ditto -c -k --keepParent "$APP" "$WORK/app.zip"; notarize "$WORK/app.zip"; xcrun stapler staple -q "$APP"
fi
mkdir "$WORK/dmg"; cp -R "$APP" "$WORK/dmg/"; ln -s /Applications "$WORK/dmg/Applications"
mkdir "$WORK/dmg/Licences"; cp "$R/LICENSE.MD" "$R/LICENSES-Emerald-3D.md" "$R/license.txt" "$WORK/dmg/Licences/"
mkdir -p dist; rm -rf "dist/Emerald 3D.app"; find dist -maxdepth 1 -name 'Emerald-3D-*-mac.dmg' -delete
hdiutil create -quiet -volname "Emerald 3D" -srcfolder "$WORK/dmg" -format UDZO "$DMG"; sign "$DMG" 2>/dev/null
if [ -n "$PROFILE" ]; then notarize "$DMG"; xcrun stapler staple -q "$DMG"; fi
cp -R "$APP" dist/
echo "$DMG: $(du -h "$DMG" | cut -f1), LÖVE $LOVE_VERSION from $LOVE_APP, $([ -n "$PROFILE" ] && echo notarized || echo 'NOT notarized: other Macs refuse it')"

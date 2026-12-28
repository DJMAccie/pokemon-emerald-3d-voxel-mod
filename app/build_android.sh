#!/bin/bash
# Make the Android app: app/build_android.sh --release -> dist/Emerald-3D-android.apk
# = love-android 11.5a of the engine (mobile/android at the tag) with our name, icon, manifest and game.love in it.
# Without --release: a debug build, for tests only -> dist/Emerald-3D-android-debug.apk. --release: signed with the key that these four lines point to in
#   ~/.config/emerald-3d/android-signing.env (outside the repo, never commit it): GEN1RECOMP_ANDROID_KEYSTORE=<file>,
#   GEN1RECOMP_ANDROID_KEYSTORE_PASSWORD=, GEN1RECOMP_ANDROID_KEY_ALIAS=, GEN1RECOMP_ANDROID_KEY_PASSWORD=
# Needs JDK 17 and the Android SDK with platform 36, build-tools 36.0.0 and NDK 25.2.9519653. JAVA_HOME and ANDROID_HOME take others.
# dist/android-work stays, so the next build is quick (half a minute instead of 4). Full output: dist/android-work/gradle.log
set -eu
E="$(cd "$(dirname "$0")/.." && pwd)"; TAG=$("$E/app/assemble.sh" --tag); ID=com.petyabouianov.emerald3d
VARIANT=debug; TASK=Debug; NAME="Emerald 3D"; KEYS=~/.config/emerald-3d/android-signing.env
case "${1:-}" in --release) VARIANT=release; TASK=Release ;; "") ;; *) echo "usage: $0 [--release]"; exit 2 ;; esac
[ $VARIANT = release ] || { ID=$ID.test; NAME="$NAME Test"; }                # an app of its own: it never touches the real one and its saves
if [ $VARIANT = release ]; then
  [ -f "$KEYS" ] || { echo "no $KEYS: a release needs the signing key, see the top of $0"; exit 1; }
  set -a; . "$KEYS"; set +a
  for v in KEYSTORE KEYSTORE_PASSWORD KEY_ALIAS KEY_PASSWORD; do
    n=GEN1RECOMP_ANDROID_$v; [ -n "${!n:-}" ] || { echo "$KEYS does not set $n"; exit 1; }
  done
  [ -f "$GEN1RECOMP_ANDROID_KEYSTORE" ] || { echo "no key file at GEN1RECOMP_ANDROID_KEYSTORE of $KEYS"; exit 1; }
fi
export JAVA_HOME=${JAVA_HOME:-/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home} ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}
for d in "$JAVA_HOME/bin" "$ANDROID_HOME/platforms/android-36" "$ANDROID_HOME/build-tools/36.0.0" "$ANDROID_HOME/ndk/25.2.9519653"; do
  [ -d "$d" ] || { echo "not installed: $d"; exit 1; }
done
VERSION=$(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "$E/mod/manifest.json")
IFS=. read -r major minor patch <<< "$VERSION"; CODE=$((major * 10000 + minor * 100 + patch))
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT
B="$E/dist/android-work"; A="$WORK/mobile/android"; APK="$E/dist/Emerald-3D-android$([ $VARIANT = release ] || echo -debug).apk"

"$E/app/assemble.sh" "$WORK/game"
git -C "$E/gen1recomp" archive "$TAG" mobile/android | tar -x -C "$WORK"

patch() { A_="$2" B_="$3" perl -0777 -pi -e '$n += s/\Q$ENV{A_}\E/$ENV{B_}/g; END { exit !$n }' "$A/$1" || { echo "$1: the engine changed, not found: $2"; exit 1; }; }   # as in assemble.sh
JAVA=love/src/main/java/org/love2d/android/GameActivity.java; CPP=love/src/jni/love/src/common/android.cpp
patch $JAVA '"pokemon-love2d"' '"emerald-3d"'                          # our save folder, as in assemble.sh
patch $JAVA gen1recomp++ emerald3d; patch $JAVA gen1recomp emerald3d; patch $JAVA Gen1Recomp "Emerald 3D"   # names of the engine: not ours to use
patch $CPP '"gen1recomp"' '"Emerald3D"'
patch app/build.gradle 'minSdk 19' 'minSdk 21'                         # from 21 on the file picker needs no permission
patch love/build.gradle 'minSdk 19' 'minSdk 21'
patch love/build.gradle "abiFilters += 'x86_64'" ''                    # phones are ARM
for g in app love; do patch $g/build.gradle "ndkVersion '25.2.9519653'" "ndkVersion '25.2.9519653'
    buildToolsVersion '36.0.0'"; done
cat > "$A/gradle.properties" <<PROPS
app.name=$NAME
app.application_id=$ID
app.orientation=fullUser
app.version_code=$CODE
app.version_name=$VERSION
android.enableJetifier=false
android.useAndroidX=true
android.nonTransitiveRClass=true
android.nonFinalResIds=true
android.builder.sdkDownload=false
PROPS
echo "sdk.dir=$ANDROID_HOME" > "$A/local.properties"

# our manifest and icon instead of all pictures of the engine
RES="$A/app/src/main/res"; rm -r "${RES:?}"; cp -R "$E/app/android/res" "$RES"; cp "$E/app/android/AndroidManifest.xml" "$A/app/src/main/"
for s in mdpi:4 hdpi:6 xhdpi:8 xxhdpi:12 xxxhdpi:16; do                # 48 dp for old phones, 108 dp for the adaptive icon
  d=${s%:*}; n=${s#*:}; mkdir "$RES/mipmap-$d" "$RES/drawable-$d"
  sips -z $((n*12)) $((n*12)) "$E/app/icon/icon.png" --out "$RES/mipmap-$d/ic_launcher.png" >/dev/null
  sips -z $((n*27)) $((n*27)) "$E/app/icon/icon.png" --out "$RES/drawable-$d/ic_launcher_foreground.png" >/dev/null
done
cp "$A/license.txt" "$WORK/game/"                                      # of LÖVE and its libraries: LICENSES-Emerald-3D.md names it
mkdir -p "$A/app/src/embed/assets"; (cd "$WORK/game" && zip -qr9 -X "$A/app/src/embed/assets/game.love" .)

# only what changed goes to the work folder: gradle and the NDK then keep the rest of the last build
mkdir -p "$B"
rsync -a --checksum --delete --exclude /.gradle --exclude /build --exclude /app/build --exclude /love/build --exclude /love/.cxx "$A/" "$B/android/"
rm -rf "${B:?}/android/app/build/outputs" "${B:?}/android/app/build/intermediates/incremental"   # a patched old apk keeps the holes: 20 MB too big
echo "gradle: assembleEmbedNoRecord$TASK (log: $B/gradle.log)"
"$B/android/gradlew" --no-daemon -p "$B/android" "assembleEmbedNoRecord$TASK" > "$B/gradle.log" 2>&1 || { tail -30 "$B/gradle.log"; exit 1; }
cp "$B/android/app/build/outputs/apk/embedNoRecord/$VARIANT/app-embed-noRecord-$VARIANT.apk" "$APK"
"$ANDROID_HOME/build-tools/36.0.0/apksigner" verify "$APK" >> "$B/gradle.log" 2>&1 || { tail -5 "$B/gradle.log"; exit 1; }
echo "$APK: $(du -h "$APK" | cut -f1), $ID $VERSION ($CODE), $([ $VARIANT = release ] && echo release || echo 'DEBUG: for tests, do not publish')"

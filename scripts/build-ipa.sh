#!/bin/bash
# Builds an unsigned Adaptiv.ipa on a macOS machine (GitHub Actions macos-26) and ad-hoc signs each
# target with its entitlements, so SideStore can read the requested App Group from the code signature.
# Usage: scripts/build-ipa.sh [build-number]
# Needs ADAPTIV_ENV, ADAPTIV_API_URL, ADAPTIV_SUPABASE_URL and ADAPTIV_SUPABASE_ANON_KEY (scripts/make-config.mjs).
# Output: build/Adaptiv.ipa
set -euo pipefail

cd "$(dirname "$0")/.."
BUILD_NUMBER="${1:-1}"
GROUP="group.io.github.patrickmenninger.adaptiv"
APP_ENT="Adaptiv/Adaptiv.entitlements"
EXT_ENT="AdaptivWidgets/AdaptivWidgets.entitlements"
ICON="Adaptiv/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

# SideStore only offers an update when CFBundleShortVersionString increases (it ignores the build number),
# so the patch component is the build number: <major>.<minor> from project.yml + "." + build.
BASE=$(awk '/MARKETING_VERSION:/ {print $2; exit}' project.yml | tr -d '"' | cut -d. -f1,2)
VERSION="${BASE}.${BUILD_NUMBER}"
echo "Version $VERSION, build $BUILD_NUMBER"

# Validates the public configuration values and writes Config.xcconfig; fails here on a bad or secret value.
node scripts/make-config.mjs

# Entitlements used for codesign must be literal: SideStore rejects unexpanded $(...) variables.
for f in "$APP_ENT" "$EXT_ENT"; do
  if grep -q '\$(' "$f"; then echo "ERROR: $f contains an unexpanded variable" >&2; exit 1; fi
  grep -q "$GROUP" "$f" || { echo "ERROR: $f lacks $GROUP" >&2; exit 1; }
done

# Single-size iOS icons must be 1024x1024 and without alpha. Upscale if smaller, then drop alpha via a JPEG round trip.
width=$(sips -g pixelWidth "$ICON" | awk '/pixelWidth/ {print $2}')
if [ "$width" -lt 1024 ]; then sips -z 1024 1024 "$ICON" >/dev/null; fi
mkdir -p build
sips -s format jpeg "$ICON" --out build/icon-flat.jpg >/dev/null
sips -s format png build/icon-flat.jpg --out "$ICON" >/dev/null
rm -f build/icon-flat.jpg

xcodegen generate

rm -rf build/DerivedData build/ipa build/Adaptiv.ipa
xcodebuild \
  -project Adaptiv.xcodeproj \
  -scheme Adaptiv \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  build

APP_SRC="build/DerivedData/Build/Products/Release-iphoneos/Adaptiv.app"
[ -d "$APP_SRC" ] || { echo "ERROR: $APP_SRC not found" >&2; exit 1; }

mkdir -p build/ipa/Payload
cp -R "$APP_SRC" build/ipa/Payload/Adaptiv.app
APP="build/ipa/Payload/Adaptiv.app"
APPEX="$APP/PlugIns/AdaptivWidgets.appex"
[ -d "$APPEX" ] || { echo "ERROR: $APPEX missing; the extension was not embedded" >&2; exit 1; }

# The built app must hold exactly the values that went in. The key is compared without printing it.
plist_value() {
  plutil -extract "$1" raw -o - "$APP/Info.plist" || { echo "ERROR: $1 is missing from the app's Info.plist" >&2; return 1; }
}
for pair in \
  "AdaptivEnvironment:ADAPTIV_ENV" \
  "AdaptivAPIURL:ADAPTIV_API_URL" \
  "AdaptivSupabaseURL:ADAPTIV_SUPABASE_URL" \
  "AdaptivSupabaseAnonKey:ADAPTIV_SUPABASE_ANON_KEY"; do
  key="${pair%%:*}"
  variable="${pair#*:}"
  actual=$(plist_value "$key")
  if [ -z "$actual" ] || [ "$actual" != "${!variable}" ]; then
    echo "ERROR: $key in the app's Info.plist does not equal $variable" >&2
    exit 1
  fi
done
widget_plist=$(plutil -convert xml1 -o - "$APPEX/Info.plist")
if grep -qF -e "AdaptivSupabaseAnonKey" -e "$ADAPTIV_SUPABASE_ANON_KEY" <<<"$widget_plist"; then
  echo "ERROR: the widget's Info.plist holds the anon key" >&2
  exit 1
fi
echo "Configuration verified in the app's Info.plist ($ADAPTIV_ENV)"

# The UI-test mock is compiled into Debug builds only. These names are in that code and are longer than the
# 15 bytes Swift can keep out of the binary's string data; the UI-test job checks that a Debug build has them.
for marker in ADAPTIV_UITEST_SCENARIO ADAPTIV_UITEST_FIXTURES ADAPTIV_UITEST_ROUTES; do
  if grep -raqF "$marker" "$APP"; then
    echo "ERROR: the UI-test mock is in the Release app ($marker)" >&2
    exit 1
  fi
done

# Ad-hoc sign: extension first, then the app.
codesign -f -s - --entitlements "$EXT_ENT" "$APPEX"
codesign -f -s - --entitlements "$APP_ENT" "$APP"

for target in "$APPEX" "$APP"; do
  echo "=== Entitlements embedded in $target ==="
  ents=$(codesign -d --entitlements :- "$target" 2>/dev/null)
  echo "$ents"
  if ! echo "$ents" | grep -q "$GROUP"; then
    echo "ERROR: $GROUP missing from the signature of $target" >&2
    exit 1
  fi
done

(cd build/ipa && zip -qry ../Adaptiv.ipa Payload)
echo "=== ipa contents (top) ==="
unzip -l build/Adaptiv.ipa | grep -E 'Payload/Adaptiv.app/(Info.plist|Adaptiv$|PlugIns/AdaptivWidgets.appex/(Info.plist|AdaptivWidgets$))'
unzip -l build/Adaptiv.ipa | grep -q 'Payload/Adaptiv.app/PlugIns/AdaptivWidgets.appex/' || { echo "ERROR: appex not in ipa" >&2; exit 1; }
echo "Built build/Adaptiv.ipa ($(stat -f%z build/Adaptiv.ipa) bytes)"

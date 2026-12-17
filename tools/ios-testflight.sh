#!/usr/bin/env bash
# TILTOTIL!! iOS build: Godot export -> archive -> signed IPA -> optional TestFlight upload.
#
# Run by .github/workflows/ios-testflight.yml on a macOS runner. Everything that
# needs a credential is read from the environment; nothing secret lives in this file.
#
#   SIGNING  none | automatic | manual   (default automatic)
#   UPLOAD   yes | no                    (default no)
#   APP_STORE_CONNECT_KEY_ID, APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_PRIVATE_KEY
#   IOS_TEAM_ID
#   IOS_DIST_CERT_P12_BASE64, IOS_DIST_CERT_PASSWORD,
#   IOS_PROVISIONING_PROFILE_NAME, IOS_PROVISIONING_PROFILE_BASE64   (manual only)
set -euo pipefail

SIGNING="${SIGNING:-automatic}"
UPLOAD="${UPLOAD:-no}"
BUNDLE_ID="${BUNDLE_ID:-jp.signlink.Tiltotil}"
MARKETING_VERSION="${MARKETING_VERSION:-1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-8}"
GODOT_VERSION="4.8-stable"
GODOT_EXACT="4.8.stable.official.6b1d9928d"
WORK="${RUNNER_TEMP:-/tmp}"
ART="$WORK/artifacts"
mkdir -p "$ART"

step() { printf '\n== %s ==\n' "$1"; }

step "Resolve inputs"
echo "repo=$(basename "$PWD") commit=$(git rev-parse --short HEAD)"
echo "bundle=$BUNDLE_ID version=$MARKETING_VERSION build=$BUILD_NUMBER signing=$SIGNING upload=$UPLOAD"
: "${IOS_TEAM_ID:?IOS_TEAM_ID secret is not set}"

step "Install the Godot editor and the iOS export template"
case "$(uname -m)" in
  arm64) ASSET="macos.arm64" ;;
  *)     ASSET="macos.x86_64" ;;
esac
BASE="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}"
mkdir -p "$WORK/godot" "$WORK/templates"
curl -fsSL -o "$WORK/godot/editor.zip" "$BASE/Godot_v${GODOT_VERSION}_${ASSET}.zip"
unzip -q "$WORK/godot/editor.zip" -d "$WORK/godot"
GODOT_PATH=$(find "$WORK/godot" -type f -name Godot | head -1)
test -n "$GODOT_PATH"
chmod +x "$GODOT_PATH"
TPL_DIR="$HOME/Library/Application Support/Godot/export_templates/4.8.stable"
mkdir -p "$TPL_DIR"
curl -fsSL -o "$WORK/templates/templates.tpz" "$BASE/Godot_v${GODOT_VERSION}_export_templates.tpz"
unzip -q -j "$WORK/templates/templates.tpz" "templates/ios.zip" -d "$TPL_DIR"
ls -lh "$TPL_DIR/ios.zip"
FOUND=$("$GODOT_PATH" --version)
echo "godot=$FOUND"
test "$FOUND" = "$GODOT_EXACT"

step "Preflight the source and export the Xcode project"
python3 tools/prepare_testflight.py --check-only
grep -qx 'textures/vram_compression/import_etc2_astc=true' project.godot
OUT="$WORK/ios-export"
python3 tools/prepare_testflight.py \
  --id "$BUNDLE_ID" --team "$IOS_TEAM_ID" \
  --version "$MARKETING_VERSION" --build "$BUILD_NUMBER" \
  --out "$OUT" --godot "$GODOT_PATH"
PROJECT=$(cd "$OUT" && ls -d *.xcodeproj | head -1)
test -n "$PROJECT"
XCODE_PROJECT="$OUT/$PROJECT"
XCODE_SCHEME="${PROJECT%.xcodeproj}"
echo "project=$XCODE_PROJECT scheme=$XCODE_SCHEME"

if [ "$SIGNING" != "none" ]; then
  step "Write the App Store Connect key"
  : "${APP_STORE_CONNECT_PRIVATE_KEY:?APP_STORE_CONNECT_PRIVATE_KEY secret is not set}"
  KEY_DIR="$HOME/.appstoreconnect/private_keys"
  mkdir -p "$KEY_DIR"
  printf '%s\n' "$APP_STORE_CONNECT_PRIVATE_KEY" > "$KEY_DIR/AuthKey_${APP_STORE_CONNECT_KEY_ID}.p8"
  chmod 600 "$KEY_DIR/AuthKey_${APP_STORE_CONNECT_KEY_ID}.p8"
  ASC_KEY_PATH="$KEY_DIR/AuthKey_${APP_STORE_CONNECT_KEY_ID}.p8"
fi

if [ "$SIGNING" = "manual" ]; then
  step "Install the distribution certificate"
  : "${IOS_DIST_CERT_P12_BASE64:?IOS_DIST_CERT_P12_BASE64 secret is not set}"
  : "${IOS_DIST_CERT_PASSWORD:?IOS_DIST_CERT_PASSWORD secret is not set}"
  KEYCHAIN="$WORK/signing.keychain-db"
  KEYCHAIN_PASSWORD="$(uuidgen)"
  security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
  security set-keychain-settings -lut 21600 "$KEYCHAIN"
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
  echo "$IOS_DIST_CERT_P12_BASE64" | base64 -D > "$WORK/distribution.p12"
  security import "$WORK/distribution.p12" -k "$KEYCHAIN" -P "$IOS_DIST_CERT_PASSWORD" \
    -T /usr/bin/codesign -T /usr/bin/security
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
  security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')
  SIGNING_KEYCHAIN="$KEYCHAIN"

  step "Install the provisioning profile"
  : "${IOS_PROVISIONING_PROFILE_BASE64:?IOS_PROVISIONING_PROFILE_BASE64 secret is not set}"
  mkdir -p "$HOME/Library/MobileDevice/Provisioning Profiles"
  echo "$IOS_PROVISIONING_PROFILE_BASE64" | base64 -D > "$WORK/profile.mobileprovision"
  security cms -D -i "$WORK/profile.mobileprovision" > "$WORK/profile.plist"
  UUID=$(/usr/libexec/PlistBuddy -c 'Print UUID' "$WORK/profile.plist")
  NAME=$(/usr/libexec/PlistBuddy -c 'Print Name' "$WORK/profile.plist")
  APPID=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$WORK/profile.plist")
  echo "profile=$NAME uuid=$UUID appid=$APPID"
  test "$APPID" = "$IOS_TEAM_ID.$BUNDLE_ID"
  cp "$WORK/profile.mobileprovision" "$HOME/Library/MobileDevice/Provisioning Profiles/$UUID.mobileprovision"
fi

step "Archive"
if [ "$SIGNING" = "automatic" ]; then
  # The Godot template pins CODE_SIGN_IDENTITY="Apple Distribution" while asking for
  # Automatic signing, which xcodebuild rejects as a conflict. Drop the pinned
  # identity from the generated project (build output only, not this repository) so
  # Xcode cloud-signs with a certificate it manages for the team.
  python3 - "$XCODE_PROJECT/project.pbxproj" <<'PYEOF'
import re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
trimmed, count = re.subn(r'[ \t]*CODE_SIGN_IDENTITY = "[^"]*";\n', "", text)
open(path, "w", encoding="utf-8").write(trimmed)
print(f"cleared {count} pinned CODE_SIGN_IDENTITY line(s)")
PYEOF
fi
COMMON=(-project "$XCODE_PROJECT" -scheme "$XCODE_SCHEME" -configuration Release
        -destination 'generic/platform=iOS'
        -archivePath "$WORK/TILTOTIL.xcarchive"
        PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID"
        MARKETING_VERSION="$MARKETING_VERSION"
        CURRENT_PROJECT_VERSION="$BUILD_NUMBER")
if [ "$SIGNING" = "none" ]; then
  xcodebuild "${COMMON[@]}" CODE_SIGNING_ALLOWED=NO archive
elif [ "$SIGNING" = "automatic" ]; then
  xcodebuild "${COMMON[@]}" DEVELOPMENT_TEAM="$IOS_TEAM_ID" CODE_SIGN_STYLE=Automatic \
    -allowProvisioningUpdates \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$APP_STORE_CONNECT_KEY_ID" \
    -authenticationKeyIssuerID "$APP_STORE_CONNECT_ISSUER_ID" archive
else
  xcodebuild "${COMMON[@]}" DEVELOPMENT_TEAM="$IOS_TEAM_ID" \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="Apple Distribution" \
    PROVISIONING_PROFILE_SPECIFIER="$IOS_PROVISIONING_PROFILE_NAME" \
    OTHER_CODE_SIGN_FLAGS="--keychain $SIGNING_KEYCHAIN" archive
fi

step "Verify the archive and its Info.plist"
APP="$WORK/TILTOTIL.xcarchive/Products/Applications/TILTOTIL.app"
test -f "$APP/TILTOTIL"
test -f "$APP/TILTOTIL.pck"
test -f "$APP/PrivacyInfo.xcprivacy"
test -f "$APP/Assets.car"
BID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist")
BLD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist")
ENC=$(/usr/libexec/PlistBuddy -c 'Print :ITSAppUsesNonExemptEncryption' "$APP/Info.plist")
test "$BID" = "$BUNDLE_ID"
test "$VER" = "$MARKETING_VERSION"
test "$BLD" = "$BUILD_NUMBER"
test "$ENC" = "false"
{
  echo "commit=$(git rev-parse HEAD)"
  echo "bundle_id=$BID"
  echo "marketing_version=$VER"
  echo "build_number=$BLD"
  echo "ITSAppUsesNonExemptEncryption=$ENC"
  echo "display_name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$APP/Info.plist")"
  echo "signing=$SIGNING"
  echo "pck_bytes=$(stat -f%z "$APP/TILTOTIL.pck")"
  echo "product=$(du -sh "$APP" | cut -f1)"
} | tee "$ART/verification.txt"
if [ "$SIGNING" != "none" ]; then
  codesign -dv --verbose=2 "$APP" 2>&1 | tee "$ART/codesign.txt"
  grep -q "Authority=Apple Distribution" "$ART/codesign.txt"
else
  ditto -c -k --keepParent "$APP" "$ART/TILTOTIL-unsigned.app.zip"
fi

if [ "$SIGNING" != "none" ]; then
  step "Export the IPA"
  STYLE="manual"
  if [ "$SIGNING" = "automatic" ]; then STYLE="automatic"; fi
  cat > "$WORK/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>signingStyle</key><string>$STYLE</string>
  <key>teamID</key><string>$IOS_TEAM_ID</string>
  <key>uploadSymbols</key><true/>
  <key>destination</key><string>export</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
PLIST
  if [ "$STYLE" = "manual" ]; then
    /usr/libexec/PlistBuddy -c "Add :provisioningProfiles dict" \
      -c "Add :provisioningProfiles:$BUNDLE_ID string $IOS_PROVISIONING_PROFILE_NAME" \
      "$WORK/ExportOptions.plist"
  fi
  cat "$WORK/ExportOptions.plist"
  mkdir -p "$WORK/ipa"
  xcodebuild -exportArchive \
    -archivePath "$WORK/TILTOTIL.xcarchive" \
    -exportOptionsPlist "$WORK/ExportOptions.plist" \
    -exportPath "$WORK/ipa" \
    -allowProvisioningUpdates \
    -authenticationKeyPath "$ASC_KEY_PATH" \
    -authenticationKeyID "$APP_STORE_CONNECT_KEY_ID" \
    -authenticationKeyIssuerID "$APP_STORE_CONNECT_ISSUER_ID"
  ls -lh "$WORK/ipa"
  cp "$WORK"/ipa/*.ipa "$ART/"
  echo "ipa_bytes=$(stat -f%z "$WORK"/ipa/*.ipa)" | tee -a "$ART/verification.txt"
fi

if [ "$UPLOAD" = "yes" ]; then
  test "$SIGNING" != "none"
  step "Upload to TestFlight (internal only)"
  IPA=$(ls "$WORK"/ipa/*.ipa | head -1)
  echo "uploading $IPA"
  xcrun altool --upload-app --type ios --file "$IPA" \
    --apiKey "$APP_STORE_CONNECT_KEY_ID" \
    --apiIssuer "$APP_STORE_CONNECT_ISSUER_ID" \
    --verbose | tee "$ART/upload.txt"
fi

step "Done"
ls -lh "$ART"

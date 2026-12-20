#!/usr/bin/env bash
# TILTOTIL!! iOS build: Godot export -> archive -> signed IPA -> optional TestFlight upload.
#
# Run by .github/workflows/ios-testflight.yml on a macOS runner. Everything that
# needs a credential is read from the environment; nothing secret lives in this file.
#
#   SIGNING  none | manual   (default manual; "automatic" is refused — see below)
#   UPLOAD   yes | no                    (default no)
#   APP_STORE_CONNECT_KEY_ID, APP_STORE_CONNECT_ISSUER_ID, APP_STORE_CONNECT_PRIVATE_KEY
#   IOS_TEAM_ID
#   IOS_DIST_CERT_P12_BASE64, IOS_DIST_CERT_PASSWORD   (manual only)
#   IOS_PROVISIONING_PROFILE_NAME, IOS_PROVISIONING_PROFILE_BASE64   (optional; the
#     profile is otherwise fetched from App Store Connect by IOS_PROVISIONING_PROFILE_ID)
set -euo pipefail

SIGNING="${SIGNING:-manual}"
UPLOAD="${UPLOAD:-no}"
BUNDLE_ID="${BUNDLE_ID:-jp.signlink.Tiltotil}"
MARKETING_VERSION="${MARKETING_VERSION:-1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-8}"
IOS_PROVISIONING_PROFILE_ID="${IOS_PROVISIONING_PROFILE_ID:-XGW47S33CA}"  # TILTOTIL App Store CI
GODOT_VERSION="4.8-stable"
GODOT_EXACT="4.8.stable.official.6b1d9928d"
WORK="${RUNNER_TEMP:-/tmp}"
ART="$WORK/artifacts"
mkdir -p "$ART"

step() { printf '\n== %s ==\n' "$1"; }

if [ "$SIGNING" = "automatic" ]; then
  echo "automatic signing is disabled for this project." >&2
  echo "It created a new Apple Development certificate on every attempt and exhausted" >&2
  echo "the team's 10 development certificate slots. Use signing=manual, which signs" >&2
  echo "with the existing Apple Distribution certificate (9NQH4S4YRU)." >&2
  exit 2
fi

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

step "Embed the StoreKit InAppStore bridge"
# Permanent fix for "PROモードができない": the Godot iOS template ships no StoreKit
# plugin, so scripts/inapp_store.gd (registered as the InAppStore singleton on iOS)
# talks to a Swift StoreKit 2 helper through JSON files in user:// (Documents).
# dummy.swift and dummy.cpp are already compiled by the generated Xcode project, so
# the exported copies are replaced in the build output only (no repo/template edit).
STOREKIT_SWIFT="tools/ios_storekit/TiltotilStoreKit.swift"
test -f "$STOREKIT_SWIFT"
test -f "$OUT/TILTOTIL/dummy.swift"
test -f "$OUT/TILTOTIL/dummy.cpp"
cp "$STOREKIT_SWIFT" "$OUT/TILTOTIL/dummy.swift"
python3 - "$OUT/TILTOTIL/dummy.cpp" <<'PYEOF'
import sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
if "tiltotil_storekit_boot" not in text:
    marker = "// Godot Plugins\n"
    old = "void godot_apple_embedded_plugins_initialize() {\n}"
    new = ("void godot_apple_embedded_plugins_initialize() {\n"
           "\ttiltotil_storekit_boot();\n"
           "}")
    if marker not in text or old not in text:
        raise SystemExit("dummy.cpp: plugin init hook not found (Godot template changed?)")
    text = text.replace(marker, marker + "extern \"C\" void tiltotil_storekit_boot(void);\n", 1)
    text = text.replace(old, new, 1)
    open(path, "w", encoding="utf-8").write(text)
print("StoreKit bridge embedded: dummy.swift + dummy.cpp boot hook")
PYEOF
grep -q 'tiltotil_storekit_boot' "$OUT/TILTOTIL/dummy.cpp"
grep -q 'import StoreKit' "$OUT/TILTOTIL/dummy.swift"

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
  mkdir -p "$HOME/Library/MobileDevice/Provisioning Profiles"
  if [ -n "${IOS_PROVISIONING_PROFILE_BASE64:-}" ]; then
    echo "$IOS_PROVISIONING_PROFILE_BASE64" | base64 -D > "$WORK/profile.mobileprovision"
  else
    # Fetch the App Store profile that already exists in App Store Connect with the
    # same API key, so the profile never has to live in a repository secret.
    python3 -m pip install --quiet --disable-pip-version-check cryptography
    python3 - "$IOS_PROVISIONING_PROFILE_ID" "$WORK/profile.mobileprovision" <<'PYEOF'
import base64, json, os, sys, time, urllib.request
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature

profile_id, out = sys.argv[1], sys.argv[2]
key_id = os.environ["APP_STORE_CONNECT_KEY_ID"]
issuer = os.environ["APP_STORE_CONNECT_ISSUER_ID"]
pem = os.environ["APP_STORE_CONNECT_PRIVATE_KEY"].strip() + "\n"
b64u = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()
now = int(time.time())
head = b64u(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}, separators=(",", ":")).encode())
body = b64u(json.dumps({"iss": issuer, "iat": now, "exp": now + 900,
                        "aud": "appstoreconnect-v1"}, separators=(",", ":")).encode())
signing_input = f"{head}.{body}"
key = serialization.load_pem_private_key(pem.encode(), password=None)
der = key.sign(signing_input.encode(), ec.ECDSA(hashes.SHA256()))
r, s = decode_dss_signature(der)
token = signing_input + "." + b64u(r.to_bytes(32, "big") + s.to_bytes(32, "big"))
req = urllib.request.Request(
    f"https://api.appstoreconnect.apple.com/v1/profiles/{profile_id}",
    headers={"Authorization": "Bearer " + token})
with urllib.request.urlopen(req, timeout=60) as resp:
    data = json.load(resp)["data"]
open(out, "wb").write(base64.b64decode(data["attributes"]["profileContent"]))
print("fetched profile", data["attributes"]["name"], data["attributes"]["uuid"])
PYEOF
  fi
  security cms -D -i "$WORK/profile.mobileprovision" > "$WORK/profile.plist"
  UUID=$(/usr/libexec/PlistBuddy -c 'Print UUID' "$WORK/profile.plist")
  NAME=$(/usr/libexec/PlistBuddy -c 'Print Name' "$WORK/profile.plist")
  APPID=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:application-identifier' "$WORK/profile.plist")
  IOS_PROVISIONING_PROFILE_NAME="${IOS_PROVISIONING_PROFILE_NAME:-$NAME}"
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
if [ "$SIGNING" = "manual" ]; then
  codesign -dv --verbose=2 "$APP" 2>&1 | tee "$ART/codesign.txt"
  grep -q "Authority=Apple Distribution" "$ART/codesign.txt"
elif [ "$SIGNING" = "automatic" ]; then
  # Automatic signing may archive with a development identity; xcodebuild
  # -exportArchive re-signs with the App Store distribution identity below.
  codesign -dv --verbose=2 "$APP" 2>&1 | tee "$ART/codesign.txt" || true
  grep -q "Authority=Apple" "$ART/codesign.txt"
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
  # No -allowProvisioningUpdates on purpose: with it, Xcode wrote a brand-new
  # Apple Development certificate for the team during the export, which already
  # filled the 10 development slots once. The profile and identity are local.
  xcodebuild -exportArchive \
    -archivePath "$WORK/TILTOTIL.xcarchive" \
    -exportOptionsPlist "$WORK/ExportOptions.plist" \
    -exportPath "$WORK/ipa"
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

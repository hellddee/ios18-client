#!/bin/bash
# Use a signing identity already installed in the build keychain.
set -euo pipefail
: "${SIGN_IDENTITY:?Specify the Apple signing identity}"
: "${APP_PROFILE:?Specify the app provisioning profile}"
: "${TUNNEL_PROFILE:?Specify the extension provisioning profile}"
scratch=$(mktemp -d)
trap 'rm -f "$scratch"/*.plist; rmdir "$scratch"' EXIT
sign_bundle() {
  local bundle=$1 profile=$2
  local id
  id=$(plutil -extract CFBundleIdentifier raw "$bundle/Info.plist")
  security cms -D -i "$profile" > "$scratch/profile.plist"
  plutil -extract Entitlements xml1 -o "$scratch/rights.plist" "$scratch/profile.plist"
  python3 - "$scratch/profile.plist" "$id" <<'PY'
import datetime, plistlib, sys
with open(sys.argv[1], "rb") as source:
    profile = plistlib.load(source)
rights = profile["Entitlements"]
if rights["application-identifier"] != profile["ApplicationIdentifierPrefix"][0] + "." + sys.argv[2]:
    sys.exit("Profile does not match bundle ID")
if profile["ExpirationDate"] <= datetime.datetime.utcnow():
    sys.exit("Profile has expired")
if "packet-tunnel-provider" not in rights.get("com.apple.developer.networking.networkextension", []):
    sys.exit("Profile lacks packet tunnel permission")
if not profile.get("ProvisionedDevices"):
    sys.exit("Expected a development or ad hoc profile")
PY
  cp "$profile" "$bundle/embedded.mobileprovision"
  codesign --force --sign "$SIGN_IDENTITY" --entitlements "$scratch/rights.plist" "$bundle"
}
sign_bundle Payload/Drift.app/PlugIns/Tunnel.appex "$TUNNEL_PROFILE"
sign_bundle Payload/Drift.app "$APP_PROFILE"
codesign --verify --deep --strict Payload/Drift.app
ditto -c -k --keepParent Payload Drift-signed.ipa
shasum -a 256 Drift-signed.ipa

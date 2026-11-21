#!/bin/bash
# Builds, signs with Developer ID, notarizes, and staples build/release/Quipu-<version>.dmg.
#
# Usage: scripts/release-dmg.sh <version> [build-number]
#
# Signing is manual: the "Developer ID Application" certificate and its private key must
# be in a keychain on the search list, and the Developer ID provisioning profile for
# com.morph.Quipu (required by the iCloud entitlement) must be installed.
#
# Required environment:
#   QUIPU_PROFILE   Name or UUID of the installed Developer ID provisioning profile.
#
# Notarization credentials (one of):
#   ASC_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID   App Store Connect API key (used in CI)
#   NOTARY_PROFILE                            notarytool keychain profile (default: notary)
set -euo pipefail

cd "$(dirname "$0")/.."

version="${1:-}"
build_number="${2:-1}"
if [[ ! "$version" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]]; then
  echo "Usage: scripts/release-dmg.sh <version, e.g. 1.2.0> [build-number]" >&2
  exit 2
fi
if [[ ! "$build_number" =~ ^[0-9]+$ ]]; then
  echo "Build number must be an integer." >&2
  exit 2
fi
: "${QUIPU_PROFILE:?Set QUIPU_PROFILE to the Developer ID provisioning profile name or UUID}"

team_id="KLX4R56FY4"
out_dir="build/release"
work_dir=$(mktemp -d "${TMPDIR:-/tmp}/quipu-release.XXXXXX")
trap 'rm -rf "$work_dir"' EXIT

if [[ -n "${ASC_KEY_PATH:-}" ]]; then
  : "${ASC_KEY_ID:?ASC_KEY_ID is required with ASC_KEY_PATH}"
  : "${ASC_ISSUER_ID:?ASC_ISSUER_ID is required with ASC_KEY_PATH}"
  notary_auth=(--key "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer "$ASC_ISSUER_ID")
else
  notary_auth=(--keychain-profile "${NOTARY_PROFILE:-notary}")
fi

echo "==> Archiving Quipu $version ($build_number)"
xcodebuild archive -project Quipu.xcodeproj -scheme Quipu -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$work_dir/Quipu.xcarchive" -derivedDataPath "$work_dir/DerivedData" \
  DEVELOPMENT_TEAM="$team_id" CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="Developer ID Application" \
  PROVISIONING_PROFILE_SPECIFIER="$QUIPU_PROFILE" \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build_number"

cat > "$work_dir/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>developer-id</string>
	<key>teamID</key>
	<string>$team_id</string>
	<key>signingStyle</key>
	<string>manual</string>
	<key>signingCertificate</key>
	<string>Developer ID Application</string>
	<key>provisioningProfiles</key>
	<dict>
		<key>com.morph.Quipu</key>
		<string>$QUIPU_PROFILE</string>
	</dict>
</dict>
</plist>
EOF

echo "==> Exporting with Developer ID"
xcodebuild -exportArchive -archivePath "$work_dir/Quipu.xcarchive" \
  -exportPath "$work_dir/export" -exportOptionsPlist "$work_dir/ExportOptions.plist"

app="$work_dir/export/Quipu.app"
codesign --verify --deep --strict "$app"
signature=$(codesign -dvv "$app" 2>&1)
[[ "$signature" == *"Authority=Developer ID Application"* ]] || {
  echo "The exported app is not signed with Developer ID." >&2
  exit 1
}

echo "==> Building disk image"
mkdir -p "$work_dir/dmg" "$out_dir"
ditto "$app" "$work_dir/dmg/Quipu.app"
ln -s /Applications "$work_dir/dmg/Applications"
dmg="$out_dir/Quipu-$version.dmg"
rm -f "$dmg"
hdiutil create -volname Quipu -srcfolder "$work_dir/dmg" -ov -format UDZO "$dmg"

echo "==> Notarizing"
xcrun notarytool submit "$dmg" "${notary_auth[@]}" --wait --output-format json > "$work_dir/notary.json"
cat "$work_dir/notary.json"
if ! grep -q '"status" *: *"Accepted"' "$work_dir/notary.json"; then
  submission_id=$(plutil -extract id raw -o - "$work_dir/notary.json" 2>/dev/null || true)
  if [[ -n "$submission_id" ]]; then
    xcrun notarytool log "$submission_id" "${notary_auth[@]}" || true
  fi
  echo "Notarization was not accepted." >&2
  exit 1
fi
xcrun stapler staple "$dmg"

echo "==> Verifying with Gatekeeper"
mount_dir="$work_dir/mount"
mkdir -p "$mount_dir"
hdiutil attach -nobrowse -readonly -mountpoint "$mount_dir" "$dmg" > /dev/null
spctl -a -vvv -t exec "$mount_dir/Quipu.app"
hdiutil detach "$mount_dir" -quiet

echo "==> Done: $dmg"

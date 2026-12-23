#!/bin/bash
# Optional, local release step. Never expose signing credentials to fork builds.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${SIGN_IDENTITY:?Set a Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set a notarytool keychain profile name}"
[[ "$SIGN_IDENTITY" == "Developer ID Application: "* ]] || { echo "Developer ID Application required" >&2; exit 2; }
xcrun --find notarytool >/dev/null
xcrun --find stapler >/dev/null
make build
stage=$(mktemp -d .build/release.XXXXXXXX)
app="$stage/DeskKitty.app"
ditto --norsrc --noextattr .build/DeskKitty.app "$app"
codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$stage/submit.zip"
xcrun notarytool submit "$stage/submit.zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"
ditto -c -k --keepParent "$app" "$stage/DeskKitty.zip"
(cd "$stage" && shasum -a 256 DeskKitty.zip > SHA256SUMS)
echo "Verified release in $stage/DeskKitty.zip"

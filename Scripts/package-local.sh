#!/bin/bash
# Make a locally signed archive and verify the exact ZIP that will be installed.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-Handoff/LocalBeta}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
archive="$out/ShotFinish.xcarchive"
zip="$out/ShotFinish-local.zip"
if [[ -e "$archive" || -e "$zip" || -e "$out/SHA256SUMS" ]]; then
    echo "Choose a fresh output directory to preserve the existing package." >&2
    exit 1
fi
xcodebuild -project ShotFinish.xcodeproj -scheme ShotFinish -configuration Release \
    -destination 'generic/platform=macOS' -archivePath "$archive" \
    CODE_SIGN_IDENTITY=- ENABLE_HARDENED_RUNTIME=YES archive
app="$archive/Products/Applications/ShotFinish.app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$zip"
check="$(mktemp -d)"
trap 'rm -rf "$check"' EXIT
ditto -x -k "$zip" "$check"
codesign --verify --deep --strict "$check/ShotFinish.app"
diff -qr "$app" "$check/ShotFinish.app"
(cd "$out" && LC_ALL=C shasum -a 256 ShotFinish-local.zip > SHA256SUMS)
echo "Local development build only. No Developer ID signing or notarization."
echo "$zip"

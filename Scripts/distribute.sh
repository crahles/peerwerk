#!/bin/bash
# Keep the signed archive for as long as Apple's notary service needs it.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
mkdir -p .build dist

case "${1:-}" in
    submit)
        [[ -s Config/Local.xcconfig ]] || { echo "Configure signing in Config/Local.xcconfig first." >&2; exit 1; }
        Scripts/prepare.sh
        stage=$(mktemp -d "$PWD/.build/Notarization.XXXXXXXX")
        echo "Working directory: $stage"
        xcodebuild -project Peerwerk.xcodeproj -scheme PeerwerkDirect -configuration Release \
            -destination 'generic/platform=macOS' -derivedDataPath .build/Direct \
            -archivePath "$stage/Peerwerk.xcarchive" -allowProvisioningUpdates archive
        cp Config/DeveloperID.plist "$stage/Upload.plist"
        plutil -replace destination -string upload "$stage/Upload.plist"
        xcodebuild -exportArchive -archivePath "$stage/Peerwerk.xcarchive" \
            -exportPath "$stage/Submission" -exportOptionsPlist "$stage/Upload.plist" \
            -allowProvisioningUpdates
        echo "After Apple processes the build, run:"
        printf 'Scripts/distribute.sh finish %q\n' "$stage"
        exit 0
        ;;
    finish)
        stage=${2:?Pass the working directory printed by submit}
        [[ -d "$stage/Peerwerk.xcarchive" ]] || { echo "Missing Peerwerk archive." >&2; exit 1; }
        ;;
    *)
        echo "Usage: Scripts/distribute.sh submit | finish <working-directory>" >&2
        exit 2
        ;;
esac

# Export the original approved bits. Retry finish later if Apple is still processing.
out=$(mktemp -d "$stage/Export.XXXXXXXX")
xcodebuild -exportNotarizedApp -archivePath "$stage/Peerwerk.xcarchive" \
    -exportPath "$out" -allowProvisioningUpdates
app="$out/Peerwerk.app"
plist="$app/Contents/Info.plist"
id=$(plutil -extract CFBundleIdentifier raw "$plist")
extension="$app/Contents/Library/SystemExtensions/$id.SystemTunnel.systemextension"
[[ -d "$extension" ]] || { echo "Missing system extension." >&2; exit 1; }
for bundle in "$app" "$extension"; do
    codesign --verify --strict --verbose=2 "$bundle"
    details=$(codesign -dvvv "$bundle" 2>&1)
    grep -q '^Authority=Developer ID Application:' <<< "$details"
    grep -q '^Timestamp=' <<< "$details"
    grep -q 'flags=.*runtime' <<< "$details"
    codesign -d --entitlements :- "$bundle" 2>/dev/null > "$out/entitlements.plist"
    network=$(/usr/libexec/PlistBuddy -c 'Print :com.apple.developer.networking.networkextension:0' "$out/entitlements.plist")
    [[ "$network" == packet-tunnel-provider-systemextension ]] || { echo "Invalid packet tunnel entitlement." >&2; exit 1; }
    binary=$(plutil -extract CFBundleExecutable raw "$bundle/Contents/Info.plist")
    for arch in arm64 x86_64; do
        xcrun lipo "$bundle/Contents/MacOS/$binary" -verify_arch "$arch"
    done
done
if ! xcrun stapler validate -q "$app"; then
    xcrun stapler staple "$app"
fi
xcrun stapler validate "$app"
codesign --verify --deep --strict "$app"
spctl --assess --type execute --verbose=2 "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
build=$(plutil -extract CFBundleVersion raw "$plist")
name="Peerwerk-$version-$build-macOS.zip"
if [[ -e "dist/$name" ]]; then
    echo "dist/$name already exists. Move it aside or increment the build number." >&2
    exit 1
fi
ditto -c -k --keepParent --sequesterRsrc "$app" "$out/$name"
ditto -x -k "$out/$name" "$out/check"
codesign --verify --deep --strict "$out/check/Peerwerk.app"
xcrun stapler validate -q "$out/check/Peerwerk.app"
mv "$out/$name" dist/
(cd dist && shasum -a 256 "$name" > "$name.sha256" && shasum -a 256 -c "$name.sha256")
echo "$PWD/dist/$name"

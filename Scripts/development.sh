#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
archive=.deps/libwg-go.a
for input in Backend/{api-apple.go,go.mod,go.sum} Scripts/{prepare.sh,WireGuardKit.patch,PeerRecovery.patch}; do
    if [[ ! -f "$archive" || ! -d .deps/wireguard-apple/.git || "$input" -nt "$archive" ]]; then
        Scripts/prepare.sh
        break
    fi
done

# Use existing development profiles. Register a new Mac explicitly in Xcode first.
xcodebuild -project Peerwerk.xcodeproj -scheme Peerwerk -configuration Release \
    -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath .build/Signed \
    ONLY_ACTIVE_ARCH=YES CODE_SIGN_IDENTITY="Apple Development" build

product=.build/Signed/Build/Products/Release/Peerwerk.app
codesign --verify --deep --strict "$product"
mkdir -p dist
# Replace the complete bundle so an old extension or resource never survives an update.
staging=$(mktemp -d "$PWD/.build/Peerwerk.XXXXXX")
ditto "$product" "$staging/Peerwerk.app"
if [[ -e dist/Peerwerk.app ]]; then
    # Launch Services can follow a renamed app by file ID. Keep the backup
    # reversible, but break the Contents/Info.plist layout it recognizes.
    mv dist/Peerwerk.app "$staging/Previous.bundle-backup"
    mv "$staging/Previous.bundle-backup/Contents" "$staging/Previous.bundle-backup/Saved-Contents"
fi
mv "$staging/Peerwerk.app" dist/
codesign --verify --deep --strict dist/Peerwerk.app
Scripts/register-build.sh Peerwerk.app
echo "$PWD/dist/Peerwerk.app"

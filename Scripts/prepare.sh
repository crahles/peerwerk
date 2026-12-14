#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export GOTOOLCHAIN=local
required=$(awk '$1 == "golang" {print $2}' .tool-versions)
if [[ "$(go env GOVERSION)" != "go$required" ]]; then
    echo "Peerwerk builds require Go $required. Install it or run mise install in the project root." >&2
    exit 1
fi
Scripts/wireguard-kit.sh

export GOMODCACHE="$PWD/.deps/mod" GOCACHE="$PWD/.deps/gocache"
export MACOSX_DEPLOYMENT_TARGET=14.0 CGO_ENABLED=1 GOOS=darwin
SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
export SDKROOT
cd Backend
go mod verify
archives=()
for arch in arm64 x86_64; do
    if [[ "$arch" == arm64 ]]; then export GOARCH=arm64; else export GOARCH=amd64; fi
    export CGO_CFLAGS="-arch $arch -isysroot $SDKROOT" CGO_LDFLAGS="-arch $arch -isysroot $SDKROOT"
    archive="../.deps/libwg-go-$arch.a"
    go build -mod=readonly -buildvcs=false -trimpath -buildmode=c-archive -o "$archive" .
    archives+=("$archive")
done
xcrun lipo -create "${archives[@]}" -output ../.deps/libwg-go.a

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .deps
revision=2fec12a6e1f6e3460b6ee483aa00ad29cddadab1
kit=.deps/wireguard-apple
if [[ ! -d "$kit/.git" ]]; then
    git clone --no-checkout https://github.com/WireGuard/wireguard-apple.git "$kit"
    git -C "$kit" checkout --detach "$revision"
fi
[[ "$(git -C "$kit" rev-parse HEAD)" == "$revision" ]] || { echo "Check WireGuardKit revision in $kit" >&2; exit 1; }

for patch in "$PWD"/Scripts/{WireGuardKit,PeerRecovery}.patch; do
    if ! git -C "$kit" apply --reverse --check "$patch" 2>/dev/null; then
        git -C "$kit" apply "$patch"
    fi
done

export GOMODCACHE="$PWD/.deps/mod" GOCACHE="$PWD/.deps/gocache"
export MACOSX_DEPLOYMENT_TARGET=14.0 CGO_ENABLED=1 GOOS=darwin
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
cd Backend
archives=()
for arch in arm64 x86_64; do
    if [[ "$arch" == arm64 ]]; then export GOARCH=arm64; else export GOARCH=amd64; fi
    export CGO_CFLAGS="-arch $arch -isysroot $SDKROOT" CGO_LDFLAGS="-arch $arch -isysroot $SDKROOT"
    archive="../.deps/libwg-go-$arch.a"
    go build -mod=readonly -buildvcs=false -trimpath -buildmode=c-archive -o "$archive" .
    archives+=("$archive")
done
xcrun lipo -create "${archives[@]}" -output ../.deps/libwg-go.a

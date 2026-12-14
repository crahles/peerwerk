#!/bin/bash
# Compare the entire checkout with the pinned tree and our ordered patches.
# A separate temporary Git index leaves the developer's index untouched.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .deps
revision=$(cat Scripts/WireGuardKit.revision)
[[ "$revision" =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid WireGuardKit revision." >&2; exit 1; }
kit=.deps/wireguard-apple
if [[ ! -d "$kit/.git" ]]; then
    git clone --no-checkout https://github.com/WireGuard/wireguard-apple.git "$kit"
    git -C "$kit" checkout --detach "$revision"
fi
[[ "$(git -C "$kit" rev-parse HEAD)" == "$revision" ]] || { echo "Check WireGuardKit revision in $kit" >&2; exit 1; }

index=$(mktemp -d "$PWD/.deps/kit-index.XXXXXXXX")
trap 'rm -f "$index/index" "$index/index.lock"; rmdir "$index"' EXIT
export GIT_INDEX_FILE="$index/index"
git -C "$kit" read-tree "$revision"
for patch in "$PWD"/Scripts/{WireGuardKit,PeerRecovery,AdapterCompatibility}.patch; do
    git -C "$kit" apply --cached "$patch"
    if ! git -C "$kit" apply --reverse --check "$patch" 2>/dev/null; then
        git -C "$kit" apply "$patch"
    fi
done
# Include ignored files in compiled source folders. SwiftPM picks up extra sources.
if ! git -C "$kit" diff --quiet -- || [[ -n "$(git -C "$kit" ls-files --others -- Sources 'Package*.swift')" ]]; then
    echo "Unexpected changes in $kit. Move it aside and rerun preparation to use a clean checkout." >&2
    exit 1
fi

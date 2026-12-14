#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Xcode registers intermediate apps under the same bundle ID. System Settings
# can then read the language list from a stale build instead of the packaged app.
case "${1:-}" in
    Peerwerk.app|'Peerwerk Editor.app') name=$1 ;;
    *) echo "Expected Peerwerk.app or Peerwerk Editor.app" >&2; exit 1 ;;
esac
app="$PWD/dist/$name"
registry=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
if [[ ! -x "$registry" ]]; then
    echo "Launch Services registration unavailable. Open $app to register it." >&2
    exit 0
fi

bundle_id() { plutil -extract CFBundleIdentifier raw "$1/Contents/Info.plist"; }
id=$(bundle_id "$app")
for copy in "$PWD/.build/$name" "$PWD"/.build/{Signed,Xcode}/Build/Products/{Debug,Release}/"$name"; do
    [[ -d "$copy" && ! -L "$copy" ]] || continue
    if [[ "$(bundle_id "$copy")" == "$id" ]]; then
        # An unregistered build also returns an error.
        "$registry" -u "$copy" >/dev/null 2>&1 || true
    fi
done
"$registry" -f "$app"

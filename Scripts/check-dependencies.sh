#!/bin/bash
# Keep version notifications independent of the security and build checks on PRs.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export GOCACHE="$PWD/.deps/gocache" GOMODCACHE="$PWD/.deps/mod" GOTOOLCHAIN=local
scanner=v1.11.0
case "${1:-}" in
    scan)
        export GOBIN="$PWD/.build/audit-tools"
        go install "golang.org/x/vuln/cmd/govulncheck@$scanner"
        cd Backend
        go mod verify
        for arch in arm64 amd64; do
            echo "Checking darwin/$arch"
            GOOS=darwin GOARCH=$arch CGO_ENABLED=1 "$GOBIN/govulncheck" ./...
        done
        ;;
    versions)
        status=0
        compare() {
            local label=$1 current=$2 latest=$3
            if [[ -z "$current" || -z "$latest" ]]; then
                echo "Could not determine both versions for $label" >&2
                status=1
            elif [[ "$current" != "$latest" ]]; then
                echo "::warning::$label changed from $current to $latest. Review before updating."
                status=1
            else
                echo "$label $current is current."
            fi
        }
        pin=$(cat Scripts/WireGuardKit.revision)
        head=$(git ls-remote --exit-code https://github.com/WireGuard/wireguard-apple.git refs/heads/master | cut -f1)
        compare WireGuardKit "$pin" "$head"
        required=$(awk '$1 == "golang" {print $2}' .tool-versions)
        cd Backend
        latest=$(go list -mod=readonly -m -f '{{.Version}}' go@latest)
        compare Go "$required" "$latest"
        latest=$(go list -mod=readonly -m -f '{{.Version}}' golang.org/x/vuln@latest)
        compare govulncheck "$scanner" "$latest"
        # Only check modules in the macOS binary, excluding Windows and userspace network stacks.
        modules=$(go list -mod=readonly -deps -f '{{with .Module}}{{if not .Main}}{{.Path}}{{end}}{{end}}' . | sort -u)
        [[ -n "$modules" ]] || { echo "No macOS dependencies found." >&2; exit 1; }
        while IFS= read -r module; do
            current=$(go list -mod=readonly -m -f '{{.Version}}' "$module")
            ref=latest
            if [[ "$module" == golang.zx2c4.com/wireguard ]]; then ref=master; fi
            latest=$(go list -mod=readonly -m -f '{{.Version}}' "$module@$ref")
            compare "$module" "$current" "$latest"
        done <<< "$modules"
        exit "$status"
        ;;
    *) echo "Usage: Scripts/check-dependencies.sh scan | versions" >&2; exit 2 ;;
esac

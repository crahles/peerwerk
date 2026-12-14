#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
app="$PWD/dist/Peerwerk Editor.app"
bundle="$app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources"
cp .build/release/Peerwerk "$bundle/MacOS/"
cp Resources/{Peerwerk.icns,PrivacyInfo.xcprivacy} "$bundle/Resources/"
xcrun xcstringstool compile Sources/Shared/Localization/Localizable.xcstrings --output-directory "$bundle/Resources"
cp Config/Peerwerk.plist "$bundle/Info.plist"
set_info() { plutil -replace "$1" -string "$2" "$bundle/Info.plist"; }
set_info CFBundleExecutable Peerwerk
set_info CFBundleDisplayName 'Peerwerk Editor'
set_info CFBundleName 'Peerwerk Editor'
set_info CFBundleIdentifier com.crahles.Peerwerk.Editor
set_info CFBundleVersion 1
set_info CFBundleShortVersionString 0.1.0
set_info LSMinimumSystemVersion 14.0
codesign --force --sign - --entitlements Config/Editor.entitlements "$app"
codesign --verify --strict "$app"
Scripts/register-build.sh 'Peerwerk Editor.app'
echo "$app"

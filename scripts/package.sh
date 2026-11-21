#!/bin/bash
# Create a local development disk image from a freshly signed universal Release build.
set -euo pipefail
cd "$(dirname "$0")/.."
MORPH_CONFIGURATION=Release ./scripts/build.sh
stage=$(mktemp -d "${TMPDIR:-/tmp}/Morph-package.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/contents"
ditto -x -k build/Morph-dev.zip "$stage/contents"
app="$stage/contents/Morph.app"
codesign --verify --strict "$app"
lipo "$app/Contents/MacOS/Morph" -verify_arch arm64 x86_64
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
ln -s /Applications "$stage/contents/Applications"
cp Resources/Install.txt "$stage/contents/Install.txt"
name="Morph-$version-macOS-dev.dmg"
hdiutil create -quiet -format UDZO -volname "Morph $version" -srcfolder "$stage/contents" "$stage/$name"
hdiutil verify -quiet "$stage/$name"
ditto "$stage/$name" "build/$name"
shasum -a 256 "build/$name"

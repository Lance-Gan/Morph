#!/bin/bash
# Verify a local Morph development package and leave the ejected test copy ready to launch.
set -euo pipefail
if [[ $# != 2 || ! -f "$1" || ! -f "$2" ]]; then
    echo "Usage: bash scripts/verify-install.sh path/to/Morph.dmg path/to/Morph-dev.zip" >&2
    exit 2
fi

image=$1
archive=$2
session=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Install-QA.XXXXXXXX")
volume="$session/volume"
installed="$session/Applications/Morph.app"
mkdir "$volume" "$session/Applications" "$session/archive"
hdiutil verify -quiet "$image"
hdiutil attach -readonly -nobrowse -mountpoint "$volume" "$image"
trap 'hdiutil detach "$volume"' EXIT
ditto --norsrc "$volume/Morph.app" "$installed"
ditto -x -k "$archive" "$session/archive"

for app in "$volume/Morph.app" "$installed" "$session/archive/Morph.app"; do
    codesign --verify --deep --strict "$app"
    lipo "$app/Contents/MacOS/Morph" -verify_arch arm64 x86_64
    [[ $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist") == app.morph.local ]]
done
diff -qr "$installed" "$volume/Morph.app"
diff -qr "$installed" "$session/archive/Morph.app"
hdiutil detach "$volume"
trap - EXIT
codesign --verify --deep --strict "$installed"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$installed/Contents/Info.plist")
build=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$installed/Contents/Info.plist")
printf 'Verified Morph %s build %s\nTest installation: %s\n' "$version" "$build" "$installed"
shasum -a 256 "$image" "$archive" "$installed/Contents/MacOS/Morph"

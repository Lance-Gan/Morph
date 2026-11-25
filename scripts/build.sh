#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
configuration=${MORPH_CONFIGURATION:-Debug}
case "$configuration" in Debug|Release) ;; *) echo "Choose Debug or Release." >&2; exit 2 ;; esac
# Sign outside Desktop file providers, which can attach FinderInfo during signing.
key=$(pwd -P | shasum | cut -c1-12)
derived="${TMPDIR:-/tmp}/morph-$(id -u)-$key/DerivedData"
xcodebuild -project Morph.xcodeproj -scheme Morph -configuration "$configuration" -destination 'platform=macOS' -derivedDataPath "$derived" ONLY_ACTIVE_ARCH=NO build "$@"
app="$derived/Build/Products/$configuration/Morph.app"
codesign --verify --deep --strict "$app"
mkdir -p build
ditto --norsrc "$app" build/Morph.app
if xattr -p com.apple.FinderInfo build/Morph.app >/dev/null 2>&1; then
    xattr -d com.apple.FinderInfo build/Morph.app
fi
codesign --verify --deep --strict build/Morph.app
case "$configuration" in
    Debug) archive=build/Morph-debug.zip ;;
    Release) archive=build/Morph-dev.zip ;;
esac
ditto -c -k --norsrc --keepParent "$app" "$archive"

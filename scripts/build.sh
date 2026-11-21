#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
# Desktop file providers can add FinderInfo during signing. Keep intermediates on local storage.
key=$(pwd -P | shasum | cut -c1-12)
derived="${TMPDIR:-/tmp}/morph-$(id -u)-$key/DerivedData"
xcodebuild -project Morph.xcodeproj -scheme Morph -configuration Debug -destination 'platform=macOS' -derivedDataPath "$derived" build "$@"
app="$derived/Build/Products/Debug/Morph.app"
codesign --verify --strict "$app"
mkdir -p build
ditto --norsrc "$app" build/Morph.app
# Some Desktop providers tag the newly created bundle itself.
if xattr -p com.apple.FinderInfo build/Morph.app >/dev/null 2>&1; then
    xattr -d com.apple.FinderInfo build/Morph.app
fi
codesign --verify --strict build/Morph.app

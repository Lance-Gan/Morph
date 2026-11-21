#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
# Desktop file providers can add FinderInfo during signing. Keep intermediates on local storage.
key=$(pwd -P | shasum | cut -c1-12)
derived="${TMPDIR:-/tmp}/morph-$(id -u)-$key/DerivedData"
xcodebuild -project Morph.xcodeproj -scheme Morph -configuration Debug -destination 'platform=macOS' -derivedDataPath "$derived" ONLY_ACTIVE_ARCH=NO build "$@"
app="$derived/Build/Products/Debug/Morph.app"
codesign --verify --strict "$app"
mkdir -p build
ditto --norsrc "$app" build/Morph.app
# Some Desktop providers tag the newly created bundle itself.
if xattr -p com.apple.FinderInfo build/Morph.app >/dev/null 2>&1; then
    xattr -d com.apple.FinderInfo build/Morph.app
fi
# A provider may immediately re-add its metadata. Verify the workspace copy's code
# and also keep a portable copy made directly from the strictly verified bundle.
codesign --verify build/Morph.app
ditto -c -k --norsrc --keepParent "$app" build/Morph-debug.zip

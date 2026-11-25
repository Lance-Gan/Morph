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
# Desktop-backed folders can reattach FinderInfo *after* xattr removal. Keep the
# signed bundle on a local volume, with an immutable path for running QA copies.
products="${derived%/DerivedData}/LocalProducts"
fingerprint=$(shasum -a 256 "$app/Contents/MacOS/Morph" | cut -d' ' -f1)
signed="$products/$fingerprint/Morph.app"
mkdir -p -m 700 "$products" "$products/$fingerprint" build
if [[ ! -d "$signed" ]]; then
    staging=$(mktemp -d "$products/incoming.XXXXXXXX")
    ditto --norsrc "$app" "$staging/Morph.app"
    codesign --verify --deep --strict "$staging/Morph.app"
    # Concurrent builds of the same fingerprint produce the same bundle.
    if ! mv -n "$staging/Morph.app" "$products/$fingerprint/"; then test -d "$signed"; fi
    if [[ ! -e "$staging/Morph.app" ]]; then rmdir "$staging"; fi
fi
codesign --verify --deep --strict "$signed"
if [[ -e build/Morph.app && ! -L build/Morph.app ]]; then
    # Keep the previous real build intact on the one-time migration to a link.
    previous=$(mktemp -d build/previous-local-build.XXXXXXXX)
    mv build/Morph.app "$previous/Morph.app"
fi
linkdir=$(mktemp -d build/.local-product.XXXXXXXX)
ln -s "$signed" "$linkdir/Morph.app"
# Use rename(2) so a link to a directory is replaced as a link.
/usr/bin/python3 -c 'import os,sys; os.replace(sys.argv[1], sys.argv[2])' "$linkdir/Morph.app" build/Morph.app
rmdir "$linkdir"
codesign --verify --deep --strict "$signed"
case "$configuration" in
    Debug) archive=build/Morph-debug.zip ;;
    Release) archive=build/Morph-dev.zip ;;
esac
ditto -c -k --norsrc --keepParent "$signed" "$archive"

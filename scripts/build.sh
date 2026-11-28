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
# Keep the launchable app outside both the Desktop file provider and purgeable temporary build data.
products="${MORPH_BUILD_PRODUCTS_DIR:-$HOME/Library/Developer/Morph/LocalProducts}"
mkdir -p -m 700 "$products" build
products=$(cd "$products" && pwd -P)
fingerprint=$(shasum -a 256 "$app/Contents/MacOS/Morph" | cut -d' ' -f1)
bucket="$products/$fingerprint"
signed="$bucket/Morph.app"
matches_product() {
    [[ -d "$1" ]] && codesign --verify --deep --strict "$1" 2>/dev/null && diff -qr "$app" "$1" >/dev/null
}
if [[ -e "$signed" || -L "$signed" ]] && ! matches_product "$signed"; then
    # Keep an incomplete or different existing copy available for inspection.
    bucket=""
    for restored in "$products/$fingerprint-restored."*; do
        if matches_product "$restored/Morph.app"; then bucket="$restored"; break; fi
    done
    if [[ -z "$bucket" ]]; then bucket=$(mktemp -d "$products/$fingerprint-restored.XXXXXXXX"); fi
    signed="$bucket/Morph.app"
fi
mkdir -p -m 700 "$bucket"
if [[ ! -d "$signed" ]]; then
    staging=$(mktemp -d "$products/incoming.XXXXXXXX")
    trap 'rm -rf "$staging"' EXIT
    ditto --norsrc "$app" "$staging/Morph.app"
    codesign --verify --deep --strict "$staging/Morph.app"
    # Concurrent builds of the same fingerprint produce the same bundle.
    if ! mv -n "$staging/Morph.app" "$bucket/"; then test -d "$signed"; fi
fi
codesign --verify --deep --strict "$signed"
diff -qr "$app" "$signed"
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

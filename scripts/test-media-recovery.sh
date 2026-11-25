#!/bin/bash
# Terminate a synthetic export after publishing its first page, then resume using the persisted queue.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
session=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Recovery-QA.XXXXXXXX")
scratch="$session/build"
xcrun swift build --target ConversionCore --scratch-path "$scratch" -c release -Xswiftc -warnings-as-errors
objects=$(xcrun swift build --show-bin-path --scratch-path "$scratch" -c release)
sources=()
for source in Sources/MorphApp/*.swift; do
    if [[ "${source##*/}" != MorphApp.swift ]]; then sources+=("$source"); fi
done
xcrun swiftc -swift-version 6 -warnings-as-errors -O -I "$objects/Modules" \
    "${sources[@]}" scripts/check-media-recovery.swift "$objects"/ConversionCore.build/*.swift.o -o "$session/recovery"
mkdir "$session/files"
code=0
"$session/recovery" interrupt "$session/files" || code=$?
echo "Interrupted fixture exit $code"
test "$code" = 73
"$session/recovery" recover "$session/files"
echo "Synthetic recovery artifacts: $session/files"

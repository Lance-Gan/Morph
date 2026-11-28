#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
key=$(pwd -P | shasum | cut -c1-12)
qa="${TMPDIR:-/tmp}/morph-otherapp-ui-$(id -u)-$key"
lab="$qa/Morph Drag Lab.app"
driver="$qa/driver"
case "${1:-build}" in
  build)
    mkdir -p "$driver" "$lab/Contents/MacOS"
    cp tests/OtherAppDragUI/Source-Info.plist "$lab/Contents/Info.plist"
    xcrun swiftc -swift-version 6 tests/OtherAppDragUI/Source.swift -o "$lab/Contents/MacOS/MorphDragLab"
    /usr/bin/xattr -cr "$lab"
    codesign --force --sign - --identifier app.morph.qa.dragsource "$lab"
    # Reuse the established standalone XCTest runner configuration, with a dedicated source and build path.
    ditto tests/FinderDragUI/FinderDragUI.xcodeproj "$driver/FinderDragUI.xcodeproj"
    cp tests/OtherAppDragUI/OtherAppDragTests.swift "$driver/FinderDragTests.swift"
    xcodebuild -project "$driver/FinderDragUI.xcodeproj" -scheme FinderDragUI -destination 'platform=macOS' -derivedDataPath "$qa/Derived" build-for-testing
    ;;
  run|repeat|batch|staged-batch)
    scripts/test-finder-drag.sh check-session
    if [[ "$1" == repeat ]]; then export TEST_RUNNER_MORPH_OTHER_REPEAT_ONLY=1; fi
    if [[ "$1" == batch ]]; then export TEST_RUNNER_MORPH_OTHER_BATCH_ONLY=1; fi
    root=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Other-App.XXXXXXXX")
    touch "$root/run.active"
    trap 'unlink "$root/run.active"' EXIT
    cp tests/fixtures/red-white-64x32.heic "$root/Sample.heic"
    if [[ "$1" == batch || "$1" == staged-batch ]]; then
      for ((i=1; i<=161; i++)); do cp "$root/Sample.heic" "$root/Batch-$i.heic"; done
    fi
    if [[ "$1" == staged-batch ]]; then
      xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors scripts/NativeDragTarget.swift scripts/test-staged-batch.swift -o "$root/check-batch"
      "$root/check-batch" "${MORPH_EXPECTED_APP:?Select the installed QA app}" "$lab" "$root"
      exit
    fi
    export TEST_RUNNER_MORPH_OTHER_ROOT="$root"
    export TEST_RUNNER_MORPH_OTHER_LAB="$lab"
    export TEST_RUNNER_MORPH_TESTED_BUNDLE="${MORPH_EXPECTED_APP:-$PWD/build/Morph.app}"
    echo "Synthetic test output directory $root"
    xcodebuild -project "$driver/FinderDragUI.xcodeproj" -scheme FinderDragUI -destination 'platform=macOS' -derivedDataPath "$qa/Derived" -parallel-testing-enabled NO test-without-building
    ;;
  *) echo "Usage: scripts/test-other-app-drag.sh build|run|repeat|batch|staged-batch" >&2; exit 2 ;;
esac

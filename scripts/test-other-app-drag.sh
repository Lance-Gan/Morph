#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
key=$(pwd -P | shasum | cut -c1-12)
qa="${TMPDIR:-/tmp}/morph-otherapp-ui-$(id -u)-$key"
lab="$qa/Morph Drag Lab.app"
driver="$qa/driver"
build_source_app() {
  local bundle="$1"
  mkdir -p "$bundle/Contents/MacOS"
  /usr/bin/install -m 644 tests/OtherAppDragUI/Source-Info.plist "$bundle/Contents/Info.plist"
  xcrun swiftc -swift-version 6 -warnings-as-errors tests/OtherAppDragUI/Source.swift -o "$bundle/Contents/MacOS/MorphDragLab"
  /usr/bin/xattr -cr "$bundle"
  codesign --force --sign - --identifier app.morph.qa.dragsource "$bundle"
  codesign --verify --strict "$bundle"
}

case "${1:-build}" in
  build)
    mkdir -p "$driver"
    build_source_app "$lab"
    # Reuse the established standalone XCTest runner configuration, with a dedicated source and build path.
    ditto tests/FinderDragUI/FinderDragUI.xcodeproj "$driver/FinderDragUI.xcodeproj"
    cp tests/OtherAppDragUI/OtherAppDragTests.swift "$driver/FinderDragTests.swift"
    # Do not re-sign a partially assembled XCTest framework from an older run.
    derived=$(mktemp -d "$qa/Derived.XXXXXXXX")
    xcodebuild -project "$driver/FinderDragUI.xcodeproj" -scheme FinderDragUI -destination 'platform=macOS' -derivedDataPath "$derived" build-for-testing
    printf '%s\n' "${derived##*/}" > "$derived/selection"
    mv -f "$derived/selection" "$qa/test-build"
    ;;
  run|repeat|batch|staged-batch|partial-batch)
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
    if [[ "$1" == partial-batch ]]; then
      mkdir -m 700 "$root/Read only"
      cp "$root/Sample.heic" "$root/Morning.heic"
      cp "$root/Sample.heic" "$root/Read only/Harbor.heic"
    fi
    if [[ "$1" == staged-batch || "$1" == partial-batch ]]; then
      echo "Generated batch directory: $root"
      lab="$root/Morph Drag Lab.app"
      build_source_app "$lab"
      xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors scripts/NativeDragTarget.swift scripts/PartialBatchCheck.swift scripts/test-staged-batch.swift -o "$root/check-batch"
      "$root/check-batch" "${MORPH_EXPECTED_APP:?Select the installed QA app}" "$lab" "$root" "$1"
      exit
    fi
    export TEST_RUNNER_MORPH_OTHER_ROOT="$root"
    export TEST_RUNNER_MORPH_OTHER_LAB="$lab"
    export TEST_RUNNER_MORPH_TESTED_BUNDLE="${MORPH_EXPECTED_APP:-$PWD/build/Morph.app}"
    echo "Synthetic test output directory $root"
    derived="$qa/Derived"
    if [[ -f "$qa/test-build" ]]; then
      name=$(cat "$qa/test-build")
      [[ "$name" =~ ^Derived\.[[:alnum:]]{8}$ ]] || exit 2
      derived="$qa/$name"
    fi
    xcodebuild -project "$driver/FinderDragUI.xcodeproj" -scheme FinderDragUI -destination 'platform=macOS' -derivedDataPath "$derived" -parallel-testing-enabled NO test-without-building
    ;;
  *) echo "Usage: scripts/test-other-app-drag.sh build|run|repeat|batch|staged-batch|partial-batch" >&2; exit 2 ;;
esac

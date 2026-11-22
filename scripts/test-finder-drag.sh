#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
key=$(pwd -P | shasum | cut -c1-12)
qa="${TMPDIR:-/tmp}/morph-finder-ui-$(id -u)-$key"
args=(-project tests/FinderDragUI/FinderDragUI.xcodeproj -scheme FinderDragUI -destination 'platform=macOS' -derivedDataPath "$qa" -parallel-testing-enabled NO)
case "${1:-build}" in
  build) xcodebuild "${args[@]}" build-for-testing ;;
  run|desktop|context)
    mode=$1
    export TEST_RUNNER_MORPH_EXPECTED_APP="${MORPH_EXPECTED_APP:-$PWD/build/Morph.app}"
    evidence="$PWD/build/evidence/v03"
    mkdir -p "$evidence"
    staged=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Finder-QA.XXXXXXXX")
    cp tests/fixtures/red-white-64x32.heic "$staged/"
    id=$(uuidgen | cut -c1-8)
    source_dir="$staged/Morph Ring QA $id"
    mkdir "$source_dir"
    cp "$staged/red-white-64x32.heic" "$source_dir/Morph test $id.heic"
    export TEST_RUNNER_MORPH_DRAG_HANDOFF="$staged"
    export TEST_RUNNER_MORPH_DRAG_FIXTURE_ID="$id"
    export TEST_RUNNER_MORPH_EXPECTED_APP="${MORPH_EXPECTED_APP:-$PWD/build/Morph.app}"
    test_name=testShiftDragFinderFileOntoPNG
    if [[ "$mode" == desktop ]]; then
      # The UI runner only queries the generated filename. These named preferences are read-only.
      for pref in 'com.apple.finder CreateDesktop' 'com.apple.WindowManager StandardHideDesktopIcons'; do
        value=$(defaults read $pref 2>/dev/null || true)
        echo "Desktop preference $pref: ${value:-system default}"
        if [[ "$pref" == *CreateDesktop && "$value" == 0 || "$pref" == *StandardHideDesktopIcons && "$value" == 1 ]]; then
          echo "SKIPPED: Finder is configured to hide desktop icons."; exit 77
        fi
      done
      test_name=testShiftDragDesktopFileOntoPNG
      export TEST_RUNNER_MORPH_DRAG_DESKTOP="$HOME/Desktop"
      desktop_input="$HOME/Desktop/Morph test $id.heic"
      desktop_output="$HOME/Desktop/Morph test $id.png"
      if [[ -e "$desktop_input" || -L "$desktop_input" || -e "$desktop_output" || -L "$desktop_output" ]]; then exit 2; fi
      (set -C; cat "$staged/red-white-64x32.heic" > "$desktop_input")
      input_inode=$(stat -f '%i' "$desktop_input")
      source_hash=$(shasum -a 256 "$staged/red-white-64x32.heic" | cut -d' ' -f1)
      cleanup_fixture() {
        # Unlink only the unique fixture created by this run, and only when its verified bytes still match.
        if [[ -f "$desktop_input" && ! -L "$desktop_input" && "$(stat -f '%i' "$desktop_input")" == "$input_inode" &&
              "$(shasum -a 256 "$desktop_input" | cut -d' ' -f1)" == "$source_hash" ]]; then /bin/unlink "$desktop_input"; fi
        expected=$(cat "$staged/desktop-verified" 2>/dev/null || true)
        if [[ -n "$expected" && -f "$desktop_output" && ! -L "$desktop_output" &&
              "$(shasum -a 256 "$desktop_output" | cut -d' ' -f1)" == "$expected" ]]; then /bin/unlink "$desktop_output"; fi
      }
      trap cleanup_fixture EXIT
    elif [[ "$mode" == context ]]; then
      test_name=testFinderPreservesContextMenu
    fi
    if [[ "$mode" == run && -x "$evidence/record" && -f "$evidence/record-drag.enabled" ]]; then
      ditto "$evidence/record" "$staged/record"
      touch "$staged/record.enabled"
    fi
    # The UI runner only reads the fixtures. The operator process owns evidence and recording.
    log="$staged/xcodebuild.log"
    xcodebuild "${args[@]}" -collect-test-diagnostics never "-only-testing:FinderDragUI/FinderDragTests/$test_name" test-without-building > "$log" 2>&1 &
    test_pid=$!
    recorder_pid=''
    if [[ -f "$staged/record.enabled" ]]; then
      while kill -0 "$test_pid" 2>/dev/null && ! grep -Fq "MORPH_QA_READY $id" "$log"; do sleep 0.2; done
      if grep -Fq "MORPH_QA_READY $id" "$log"; then
        movie="$staged/finder-drag-$id.mp4"
        "$staged/record" "Morph Ring QA $id" "$movie" 30 &
        recorder_pid=$!
        while kill -0 "$test_pid" 2>/dev/null && ! grep -Fq "MORPH_QA_STOP $id" "$log"; do sleep 0.2; done
        touch "$movie.stop"
      fi
    fi
    if [[ "$mode" == desktop ]]; then
      while kill -0 "$test_pid" 2>/dev/null && ! grep -Fq "MORPH_DESKTOP_DROPPED $id" "$log"; do sleep 0.2; done
      for ((i=0; i<40; i++)); do
        if [[ -f "$desktop_output" && ! -L "$desktop_output" ]]; then
          info=$(sips -g format -g pixelWidth -g pixelHeight "$desktop_output" 2>/dev/null || true)
          if [[ "$info" == *"format: png"* && "$info" == *"pixelWidth: 64"* && "$info" == *"pixelHeight: 32"* ]] &&
               cmp -s "$desktop_input" "$staged/red-white-64x32.heic" &&
               sips -s format tiff "$desktop_output" --out "$staged/decoded.tiff" >/dev/null; then
            shasum -a 256 "$desktop_output" | cut -d' ' -f1 > "$staged/desktop-verified"
            echo "Verified Desktop PNG, 64 × 32, decoded to TIFF; HEIC unchanged."
          fi
          break
        fi
        if ! kill -0 "$test_pid" 2>/dev/null; then break; fi
        sleep 0.2
      done
    fi
    status=0
    wait "$test_pid" || status=$?
    if [[ -n "$recorder_pid" ]]; then wait "$recorder_pid" || status=1; fi
    cat "$log"
    grep -F "MORPH_QA_READY $id" "$log" > "$staged/finder-drag-$id.txt" || true
    for file in "$staged"/finder-drag-*.txt "$staged"/finder-drag-*.mp4; do
      if [[ -f "$file" ]]; then cp -n "$file" "$evidence/"; fi
    done
    echo "Synthetic fixture and original capture: $staged"
    exit "$status"
    ;;
  *) echo "Usage: scripts/test-finder-drag.sh build|run|desktop|context" >&2; exit 2 ;;
esac

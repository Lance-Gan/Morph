#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
key=$(pwd -P | shasum | cut -c1-12)
qa="${TMPDIR:-/tmp}/morph-finder-ui-$(id -u)-$key"
if [[ "${1:-build}" == build-film-tools && -z "${MORPH_FINDER_FILM_BUILD:-}" ]]; then
  MORPH_FINDER_FILM_BUILD=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Finder-Film-Tools.XXXXXXXX")
fi
qa="${MORPH_FINDER_FILM_BUILD:-$qa}"
args=(-project tests/FinderDragUI/FinderDragUI.xcodeproj -scheme FinderDragUI -destination 'platform=macOS' -derivedDataPath "$qa" -parallel-testing-enabled NO)
case "${1:-build}" in
  build) xcodebuild "${args[@]}" build-for-testing ;;
  build-film-tools)
    mkdir -p "$qa"
    xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors scripts/record-finder-overlay.swift -o "$qa/finder-recorder"
    xcodebuild "${args[@]}" build-for-testing
    echo "Built Finder film verifier: $qa/finder-recorder"
    ;;
  native-film)
    case "${2:-}" in run|dwell|cancel|source-access) ;; *) echo "Usage: $0 native-film run|dwell|cancel|source-access" >&2; exit 2 ;; esac
    : "${MORPH_EXPECTED_APP:?Set MORPH_EXPECTED_APP to the running, isolated Morph.app under test}"
    scripts/test-finder-drag.sh check-session
    native_tools=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Native-Finder-Tools.XXXXXXXX")
    export MORPH_FINDER_RECORDER="$native_tools/record"
    xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors \
      scripts/record-finder-overlay.swift -o "$MORPH_FINDER_RECORDER"
    xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors \
      scripts/FinderFixtureWindows.swift scripts/NativeDragTarget.swift scripts/test-finder-native-drag.swift \
      -o "$native_tools/drag"
    exec "$native_tools/drag" "$2"
    ;;
  film)
    case "${2:-}" in run|dwell|cancel) ;; *) echo "Usage: $0 film run|dwell|cancel" >&2; exit 2 ;; esac
    scripts/test-finder-drag.sh check-session
    : "${MORPH_EXPECTED_APP:?Set MORPH_EXPECTED_APP to the installed Morph.app under test}"
    MORPH_FINDER_FILM_BUILD=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Finder-Film-Tools.XXXXXXXX")
    export MORPH_FINDER_FILM_BUILD
    scripts/test-finder-drag.sh build-film-tools
    export MORPH_REQUIRE_FINDER_FILM=1
    exec scripts/test-finder-drag.sh "$2"
    ;;
  desktop-context|desktop-select-ax)
    : "${MORPH_EXPECTED_APP:?Set MORPH_EXPECTED_APP to the running Morph.app under test}"
    scripts/test-finder-drag.sh check-session
    export MORPH_DESKTOP_SELECTION_TEST="$1"
    context_tools=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Desktop-Context.XXXXXXXX")
    xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors scripts/test-desktop-context.swift -o "$context_tools/context"
    xcrun swiftc -parse-as-library scripts/test-visible-desktop.swift -o "$context_tools/uncover"
    exec "$context_tools/uncover" --context "$context_tools/context"
    ;;
  desktop-film)
    evidence="${MORPH_FINDER_EVIDENCE:-$PWD/build/evidence/v04/finder}"
    mkdir -p "$evidence"
    xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors scripts/record-desktop-overlay.swift -o "$evidence/record-desktop"
    xcrun swiftc -parse-as-library scripts/test-visible-desktop.swift -o "$evidence/visible-desktop"
    xcodebuild "${args[@]}" build-for-testing
    export MORPH_DESKTOP_RECORD=1
    export MORPH_DESKTOP_REQUIRE_FILM=1
    exec "$evidence/visible-desktop"
    ;;
  keyboard|advanced|advanced-export)
    scripts/test-finder-drag.sh check-session
    service_build=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Service-Tools.XXXXXXXX")
    if [[ "$1" == advanced-export && "${MORPH_RECORD_INPLACE_EXPORT:-0}" == 1 ]]; then
      export MORPH_SERVICE_RECORDER="$service_build/record-inspector"
      export MORPH_EXPECTED_APP="${MORPH_EXPECTED_APP:-$PWD/build/Morph.app}"
      xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors scripts/record-finder-overlay.swift -o "$MORPH_SERVICE_RECORDER"
    fi
    xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors scripts/FinderFixtureWindows.swift scripts/FinderInspectorExport.swift scripts/test-finder-service.swift -o "$service_build/check-service"
    exec "$service_build/check-service" "${MORPH_EXPECTED_APP:-$PWD/build/Morph.app}" "$1"
    ;;
  check-session|run|desktop|context|dwell|cancel|multiwindow|edge)
    mode=$1
    # Stop before creating a Desktop file, launching XCTest or recording a locked session.
    xcrun swift -e 'import CoreGraphics
      import Darwin
      let state = CGSessionCopyCurrentDictionary() as? [String: Any]
      guard state?[kCGSessionOnConsoleKey as String] as? Bool == true,
            state?["CGSSessionScreenIsLocked"] as? Bool != true else {
          print("MORPH_FINDER_SKIP console unavailable or locked; no fixture or test actions issued")
          exit(77)
      }'
    if [[ "$mode" == check-session ]]; then echo "MORPH_FINDER_READY unlocked console"; exit 0; fi
    evidence="${MORPH_FINDER_EVIDENCE:-$PWD/build/evidence/v04/finder}"
    mkdir -p "$evidence"
    staged=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Finder-QA.XXXXXXXX")
    if [[ "$mode" == desktop && -d "${MORPH_DESKTOP_HARNESS_DIR:-}" ]]; then
      echo "$staged" > "$MORPH_DESKTOP_HARNESS_DIR/staging"
    fi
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
    elif [[ "$mode" == edge ]]; then
      test_name=testFinderDragAtScreenEdge
    elif [[ "$mode" == multiwindow ]]; then
      mkdir "$staged/Morph Peer QA $id"
      cp "$staged/red-white-64x32.heic" "$staged/Morph Peer QA $id/Morph test $id.heic"
      test_name=testShiftDragWithTwoFinderWindows
    elif [[ "$mode" == cancel ]]; then
      test_name=testCancelFinderDragAtCenter
    elif [[ "$mode" == dwell ]]; then
      test_name=testMouseOnlyDwellDragToPNG
    elif [[ "$mode" == context ]]; then
      test_name=testFinderPreservesContextMenu
    fi
    if [[ "${MORPH_REQUIRE_FINDER_FILM:-0}" == 1 ]]; then
      touch "$staged/record.enabled"
    elif [[ "$mode" != desktop && "$mode" != context && -x "$evidence/record" && -f "$evidence/record-drag.enabled" ]]; then
      ditto "$evidence/record" "$staged/record"
      touch "$staged/record.enabled"
    fi
    if [[ "$mode" == desktop && -x "$evidence/record-desktop" && "${MORPH_DESKTOP_RECORD:-1}" == 1 ]]; then
      touch "$staged/desktop-record.enabled"
    fi
    # The UI runner only reads the fixtures. The operator process owns evidence and recording.
    log="$staged/xcodebuild.log"
    driver=(/usr/bin/xcodebuild)
    if [[ "$mode" != desktop ]]; then
      xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors -D MORPH_FINDER_DRAG_OPERATOR \
        scripts/FinderFixtureWindows.swift -o "$staged/finder-fixture-operator"
      driver=("$staged/finder-fixture-operator" "$source_dir/Morph test $id.heic")
      if [[ "$mode" == multiwindow ]]; then driver+=("$staged/Morph Peer QA $id/Morph test $id.heic"); fi
      driver+=(--)
    fi
    "${driver[@]}" "${args[@]}" -collect-test-diagnostics never "-only-testing:FinderDragUI/FinderDragTests/$test_name" test-without-building > "$log" 2>&1 &
    test_pid=$!
    recorder_pid=''
    film_delivered=0
    if [[ -f "$staged/record.enabled" ]]; then
      while kill -0 "$test_pid" 2>/dev/null && ! grep -Fq "MORPH_QA_READY $id" "$log"; do sleep 0.2; done
      if grep -Fq "MORPH_QA_READY $id" "$log"; then
        movie="$staged/finder-drag-$id.mp4"
        if [[ "${MORPH_REQUIRE_FINDER_FILM:-0}" == 1 ]]; then
          "$qa/finder-recorder" "Morph Ring QA $id" "$movie" 85 --require-film > "$staged/finder-film.log" 2>&1 &
          recorder_pid=$!
        else
          "$staged/record" "Morph Ring QA $id" "$movie" 85 &
          recorder_pid=$!
        fi
        while kill -0 "$recorder_pid" 2>/dev/null && kill -0 "$test_pid" 2>/dev/null && ! grep -Fq "MORPH_QA_STOP $id" "$log"; do sleep 0.2; done
        touch "$movie.stop"
      fi
    fi
    if [[ "$mode" == desktop ]]; then
      if [[ -f "$staged/desktop-record.enabled" ]]; then
        while kill -0 "$test_pid" 2>/dev/null && ! grep -Fq "MORPH_QA_READY $id" "$log"; do sleep 0.2; done
        # XCTest can report physical coordinates, but its sandbox cannot write outside its container.
        # Relay only this run's validated numbers. The operator owns all recorder handoff files.
        source_record=$(awk -v id="$id" '$1=="MORPH_DESKTOP_SOURCE" && $2==id && NF==5 && $3~/^[1-9][0-9]*$/ && $4~/^-?[0-9]+([.][0-9]+)?$/ && $5~/^-?[0-9]+([.][0-9]+)?$/ {print $3, $4, $5; exit}' "$log")
        if [[ -n "$source_record" ]]; then
          read -r morph_pid icon_x icon_y <<< "$source_record"
          printf '%s %s\n' "$icon_x" "$icon_y" > "$staged/desktop-source.point"
          movie="$staged/finder-drag-$id.mp4"
          ( "$evidence/record-desktop" "$movie" "$staged" "$morph_pid" > "$staged/desktop-film.log" 2>&1 ||
            { touch "$movie.unavailable"; exit 1; } ) &
          recorder_pid=$!
        fi
      fi
      while kill -0 "$test_pid" 2>/dev/null && ! grep -Fq "MORPH_DESKTOP_DROPPED $id" "$log"; do sleep 0.2; done
      if grep -Fqx "MORPH_DESKTOP_DROPPED $id" "$log"; then touch "$staged/desktop-released"; fi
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
      if [[ -n "$recorder_pid" && -s "$staged/desktop-verified" ]]; then
        while kill -0 "$test_pid" 2>/dev/null; do
          output_point=$(awk -v id="$id" '$1=="MORPH_DESKTOP_OUTPUT" && $2==id && NF==4 && $3~/^-?[0-9]+([.][0-9]+)?$/ && $4~/^-?[0-9]+([.][0-9]+)?$/ {print $3, $4; exit}' "$log")
          if [[ -n "$output_point" ]]; then
            echo "$output_point" > "$staged/desktop-output.tmp"
            mv "$staged/desktop-output.tmp" "$staged/desktop-output.point"
            break
          fi
          sleep 0.1
        done
      fi
    fi
    status=0
    wait "$test_pid" || status=$?
    if [[ "$status" == 0 ]] && grep -Fq 'Test skipped' "$log"; then
      # XCTest reports a skipped case as successful at the process level.
      status=77
    elif [[ "$mode" == desktop && "$status" == 0 && ! -s "$staged/desktop-verified" ]]; then
      status=1
    fi
    if [[ -n "$recorder_pid" && "$mode" == desktop ]]; then
      touch "$movie.stop"
      if wait "$recorder_pid" && [[ -s "$movie" && -s "$staged/desktop-verified" && "$status" == 0 ]] &&
          grep -Eq '^MORPH_DESKTOP_FILM sourceSamples=[1-9][0-9]* nativeGhostSamples=[0-9]+ verifiedOutputSamples=[1-9][0-9]* ringSamples=[1-9][0-9]*$' "$staged/desktop-film.log"; then
        cp -n "$movie" "$evidence/"
        cmp -s "$movie" "$evidence/${movie##*/}"
        if [[ -f "$movie.output-icon.png" ]]; then cp -n "$movie.output-icon.png" "$evidence/"; fi
        film_delivered=1
      else
        echo "Desktop movie unavailable. See $staged/desktop-film.log for capture diagnostics."
      fi
      grep -F MORPH_DESKTOP_FILM "$staged/desktop-film.log" || true
    elif [[ "${MORPH_REQUIRE_FINDER_FILM:-0}" == 1 ]]; then
      if [[ -n "$recorder_pid" ]] && wait "$recorder_pid" && [[ "$status" == 0 && -s "$movie" ]] &&
          grep -Fq "MORPH_QA_STOP $id" "$log" && grep -q '^MORPH_FINDER_FILM ' "$staged/finder-film.log"; then
        echo "Review local Finder film: $movie"
        grep '^MORPH_FINDER_FILM ' "$staged/finder-film.log"
      elif [[ "$status" == 0 ]]; then
        echo "Required Finder film missing or unverifiable. See $staged." >&2
        status=1
      fi
    elif [[ -n "$recorder_pid" ]]; then wait "$recorder_pid" || status=1; fi
    if [[ "$mode" == desktop && "${MORPH_DESKTOP_REQUIRE_FILM:-0}" == 1 && "$status" == 0 && "$film_delivered" != 1 ]]; then
      echo "MORPH_DESKTOP_FILM_REQUIRED missing verified recording; the PNG conversion was independently verified."
      status=1
    fi
    cat "$log"
    grep -F "MORPH_QA_READY $id" "$log" > "$staged/finder-drag-$id.txt" || true
    for file in "$staged"/finder-drag-*.txt "$staged"/finder-drag-*.mp4; do
      if [[ "$file" == *.mp4 && ( "$mode" == desktop || "${MORPH_REQUIRE_FINDER_FILM:-0}" == 1 ) ]]; then continue; fi
      if [[ -f "$file" ]]; then cp -n "$file" "$evidence/"; fi
    done
    echo "Synthetic fixture and original capture: $staged"
    exit "$status"
    ;;
  *) echo "Usage: scripts/test-finder-drag.sh build|build-film-tools|film {run|dwell|cancel}|native-film {run|dwell|cancel|source-access}|check-session|run|desktop|desktop-film|desktop-context|desktop-select-ax|context|dwell|keyboard|cancel|multiwindow|edge|advanced|advanced-export" >&2; exit 2 ;;
esac

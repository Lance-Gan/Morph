#!/bin/bash
# Drive a separately launched ephemeral Release with generated test documents only.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
qa="${TMPDIR:-/tmp}/morph-advanced-ui-$(id -u)"
driver="$qa/driver"
args=(-project "$driver/FinderDragUI.xcodeproj" -scheme FinderDragUI -destination 'platform=macOS' -derivedDataPath "$qa/Derived" -parallel-testing-enabled NO)
case "${1:-build}" in
native-media|native-slides|native-settings)
    : "${MORPH_EXPECTED_APP:?Set the path to the installed Morph.app running with --morph-ephemeral-workflow}"
    test -x "$MORPH_EXPECTED_APP/Contents/MacOS/Morph"
    if [[ -n "${MORPH_EXPECTED_EXECUTABLE_SHA256:-}" ]]; then
        actual=$(shasum -a 256 "$MORPH_EXPECTED_APP/Contents/MacOS/Morph" | cut -d' ' -f1)
        [[ "$actual" == "$MORPH_EXPECTED_EXECUTABLE_SHA256" ]] || { echo "Installed executable digest differs."; exit 2; }
    fi
    base=${TMPDIR:-/tmp}
    root=$(mktemp -d "${base%/}/Morph-Advanced-QA.XXXXXXXX")
    scenario=${1#native-}
    fixture="Coastal contours.png"
    if [[ "$scenario" == slides ]]; then fixture="Coastal measurements.docx"; fi
    cp "tests/fixtures/advanced/$fixture" "$root/$fixture"
    xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors tests/AdvancedUI/Record.swift -o "$root/record"
    xcrun swiftc -parse-as-library -swift-version 6 -warnings-as-errors tests/AdvancedUI/NativeWorkbench.swift -o "$root/operate"
    echo "Synthetic fixture and capture directory: $root"
    "$root/operate" "$root" "$MORPH_EXPECTED_APP" "$scenario"
    if [[ "$scenario" == slides ]]; then
        /usr/bin/python3 - "$root/Coastal measurements.pptx" <<'PYTHON'
import re, sys, zipfile
from xml.etree import ElementTree
with zipfile.ZipFile(sys.argv[1]) as deck:
    assert deck.testzip() is None
    assert sum(bool(re.fullmatch(r"ppt/slides/slide[0-9]+\.xml", n)) for n in deck.namelist()) == 5
    first = ElementTree.fromstring(deck.read("ppt/slides/slide1.xml"))
    ns = "{http://schemas.openxmlformats.org/drawingml/2006/main}"
    assert any(node.text == "Coastal field briefing" for node in first.iter(ns + "t"))
    assert any(node.get("val") == "F9F7EF" for node in first.iter(ns + "srgbClr"))
    print("Verified five slides, native first-title text and the selected Paper fill.")
PYTHON
    fi
    ;;
build)
    mkdir -p "$driver"
    ditto tests/FinderDragUI/FinderDragUI.xcodeproj "$driver/FinderDragUI.xcodeproj"
    cp tests/AdvancedUI/AdvancedTests.swift "$driver/FinderDragTests.swift"
    xcrun swiftc -parse-as-library tests/AdvancedUI/Record.swift -o "$qa/record"
    xcodebuild "${args[@]}" build-for-testing
    ;;
run)
    scripts/test-finder-drag.sh check-session
    [[ -x "$qa/record" ]] || { echo "Build the advanced UI test tools first." >&2; exit 2; }
    test -d "${MORPH_EXPECTED_APP:?Launch a Release with --morph-ephemeral-workflow and set MORPH_EXPECTED_APP}"
    app_pid=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); const a=$.NSRunningApplication.runningApplicationsWithBundleIdentifier("app.morph.local"); if (Number(a.count) !== 1) throw Error("Expected one isolated Morph session"); a.firstObject.processIdentifier')
    args_text=$(/bin/ps -ww -p "$app_pid" -o command=)
    [[ " $args_text " == *" --morph-ephemeral-workflow "* ]] || { echo "Start the tested Morph Release with --morph-ephemeral-workflow."; exit 2; }
    base=${TMPDIR:-/tmp}
    root=$(mktemp -d "${base%/}/Morph-Advanced-QA.XXXXXXXX")
    echo "$app_pid" > "$root/tested-pid"
    cp "${MORPH_QA_IMAGE:-tests/fixtures/advanced/Coastal contours.png}" "$root/Coastal contours.png"
    cp "${MORPH_QA_DOC:-tests/fixtures/advanced/Coastal measurements.docx}" "$root/Coastal measurements.docx"
    echo "Synthetic fixture and capture directory: $root"
    export TEST_RUNNER_MORPH_ADVANCED_SCENARIO="${MORPH_ADVANCED_SCENARIO:-all}"
    case "$TEST_RUNNER_MORPH_ADVANCED_SCENARIO" in
        all) clips=(encoded-preview editable-slides ring-settings);;
        media|preset) clips=(encoded-preview);;
        slides) clips=(editable-slides);;
        settings) clips=(ring-settings);;
        *) exit 2;;
    esac
    export TEST_RUNNER_MORPH_ADVANCED_FIXTURE="$root" TEST_RUNNER_MORPH_ADVANCED_APP="$MORPH_EXPECTED_APP"
    xcodebuild "${args[@]}" -collect-test-diagnostics never test-without-building > "$root/xcode.log" 2>&1 &
    job=$!
    recorder=""
    stop_children() {
        for clip in "${clips[@]}"; do touch "$root/$clip.stop"; done
        if [[ -n "$job" ]] && kill -0 "$job" 2>/dev/null; then
            kill -TERM "$job" 2>/dev/null || true
            wait "$job" 2>/dev/null || true
        fi
        if [[ -n "$recorder" ]]; then wait "$recorder" 2>/dev/null || true; fi
    }
    trap stop_children EXIT
    trap 'exit 130' INT TERM
    for clip in "${clips[@]}"; do
        while kill -0 "$job" 2>/dev/null && ! grep -Fq "MORPH_ADVANCED_SIGNAL $clip.begin" "$root/xcode.log"; do sleep 0.2; done
        if grep -Fq "MORPH_ADVANCED_SIGNAL $clip.begin" "$root/xcode.log"; then
            "$qa/record" "$root" "$MORPH_EXPECTED_APP" "$clip" > "$root/$clip.log" 2>&1 &
            recorder=$!
            while kill -0 "$job" 2>/dev/null && ! grep -Fq "MORPH_ADVANCED_SIGNAL $clip.stop" "$root/xcode.log"; do
                if [[ "$clip" == editable-slides && ! -f "$root/title-edit.done" ]] && grep -Fq "MORPH_ADVANCED_SIGNAL title-edit.requested" "$root/xcode.log"; then
                    "$qa/record" "$root" "$MORPH_EXPECTED_APP" --edit-title
                    touch "$root/title-edit.done"
                fi
                if [[ "$clip" == encoded-preview && ! -f "$root/preset-expansion.done" ]] && grep -Fq "MORPH_ADVANCED_SIGNAL preset-expansion.requested" "$root/xcode.log"; then
                    "$qa/record" "$root" "$MORPH_EXPECTED_APP" --expand-preset
                    touch "$root/preset-expansion.done"
                fi
                for photo in advanced-options actual-preview slide-outline invalid-image-size ring-preferences ring-pinned-preset; do
                    if [[ ! -f "$root/$photo.requested" ]] && grep -Fq "MORPH_ADVANCED_SIGNAL $photo.requested" "$root/xcode.log"; then
                        touch "$root/$photo.requested"
                    fi
                done
                sleep 0.1
            done
            touch "$root/$clip.stop"
            wait "$recorder"
            recorder=""
        fi
    done
    status=0
    wait "$job" || status=$?
    job=""
    if [[ "$status" == 0 ]]; then
        for clip in "${clips[@]}"; do
            if [[ ! -s "$root/$clip.mp4" ]] || ! grep -Fq "MORPH_ADVANCED_SIGNAL $clip.stop" "$root/xcode.log"; then status=77; fi
        done
    fi
    tail -30 "$root/xcode.log"
    if [[ "$status" == 0 && ( "$TEST_RUNNER_MORPH_ADVANCED_SCENARIO" == slides || "$TEST_RUNNER_MORPH_ADVANCED_SCENARIO" == all ) ]]; then
        /usr/bin/python3 - "$root/Coastal measurements.pptx" <<'PYTHON'
import sys, zipfile, xml.etree.ElementTree as ET
with zipfile.ZipFile(sys.argv[1]) as deck:
    assert deck.testzip() is None
    slide = ET.fromstring(deck.read("ppt/slides/slide1.xml"))
    words = [t.text for t in slide.iter("{http://schemas.openxmlformats.org/drawingml/2006/main}t")]
    assert "Coastal field briefing" in words, words
    print("Independent PPTX readback: edited slide title is editable DrawingML text.")
PYTHON
    fi
    exit "$status"
    ;;
*) echo "Usage: scripts/test-advanced-ui.sh build|run|native-media|native-slides|native-settings" >&2; exit 2;;
esac

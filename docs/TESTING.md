# Morph verification

## Build 10 on the M4 Mac

**Physical Desktop selection.** With the standard Build 10 resident, `scripts/test-finder-drag.sh desktop-select-ax` exited 0. Finder's actual desktop group and icon independently identified fixture `183CF45B` as the only selected item. The HEIC retained its bytes and inode, and the selection returned to empty on removal. The original foreground application and window geometry were restored. A separate mouse test on the settled icon stopped before clicking because the system-wide hit was a different item. Film B still requires a decoded neighboring output. [Field logs and reproduction](GESTURE_RESEARCH.md)

**Current checkout after Build 10.** The native arm64 Release inventory at `9430756` includes one additional regression for a readable source in a read-only folder exported to a separate destination. A fresh inventory listed 88 cases. The 78 nonwindow cases passed in 101.815 seconds and the ten native-window cases passed in 18.069 seconds. Comparing every passed case name against the inventory found no omissions, duplicates, skips or failures. The two runs used the same strict Release build, with benchmarks enabled. The logs are `head-inventory.log`, `head-nonwindow.log` and `head-windows.log` under `build/evidence/v04/build10-reviewed/field-window.3aXcKQFk/`. The packaged product retains its own 87-case results below.

The current checkout's x86_64-only test bundle compiled with warnings as errors in 38.69 seconds. On the same M4, Rosetta passed all 16 workflow cases in 2.315 seconds, including the newly added separate-destination check. Run `xcrun swift build --scratch-path build/checkout-intel-qa -c release --arch x86_64 --build-tests -Xswiftc -enable-testing -Xswiftc -warnings-as-errors`, then use Xcode's `usr/bin/xctest` under `arch -x86_64` with `-XCTest PanelTests.WorkflowTests` and the built `MorphWorkspacePackageTests.xctest`. See `head-intel-build.log` and `head-intel-workflow.log` in the same field directory.

**Standard installation field results on November 29.** In the same running app, Finder’s ⇧⌘M → 2 exported a 64 × 32 PNG from a generated HEIC. The file’s SHA-256 matched the Shift-drag output. On a new selection, ⇧⌘M → comma → **Preview result** → **Export** saved a 64 × 32 JPEG with the displayed 701-byte size. Both independent decodes succeeded, both source files retained their bytes and Finder stayed in front. The advanced run closed its fixture window. The ordinary keyboard run’s generated window was subsequently closed after verifying its ID, source file and bytes, single tab and empty navigation history. A separate inventory found zero remaining matches and confirmed the prior foreground application had been restored. The original 277-frame keyboard recording and 142-frame Dark-appearance drag recording were reviewed across all frames. Both shared video streams retain their original picture data and timestamps. Run `scripts/test-finder-drag.sh keyboard` and `MORPH_RECORD_INPLACE_EXPORT=1 scripts/test-finder-drag.sh advanced-export` with `MORPH_EXPECTED_APP` pointed at the standard installation running in the isolated workflow mode. Logs are in `build/evidence/v04/build10-reviewed/standard-shortcut.ds4KxrZi/` and `field-window.3aXcKQFk/` beside it. [Keyboard recording and output](V04_ADVANCED_QA.md) · [Dark recording](V04_VISUAL_QA.md)

**Full translated Release suite.** All ten native-window cases also ran under Rosetta in 22.103 seconds. This completed the 87-case inventory on x86_64, with all 77 nonwindow and ten window cases matched by name to those run natively on arm64. Both architectures ran on this M4. The Intel window process recorded a 17.9 ms median warm action and a first activation of 544.2 ms. Over 399 display intervals the median was 8.33 ms, p95 was 11.44 ms and the maximum was 62.93 ms. The compiled bundle contained only x86_64. Reproduce with the selector list in `strict-gui-selectors.txt`, the x86_64 bundle and `arch -x86_64` using the capture directories shown in `strict-gui.sh`. The run and the cross-architecture reconciliation are `intel-windows.log` and `dual-arch-coverage.log` in the field directory above.

Product commit `8c6f841cab4518d6d38d7dd8892000b69723db78` has an 87-case Release inventory. Separate packaging and test archives matched across Sources, Resources, tests and Package.swift. Swift 6.2.3 compiled the test archive with warnings as errors in 38.82 s. All **87 of 87** compiled cases passed once with zero skips or failures. The 77 nonwindow cases took 99.337 s. After unlocking, the ten native-window cases passed in 18.685 s. The median warm selection-to-action interval was 11.7 ms over 12 activations. In a controlled real glass window, the two Reduce Motion receipts sampled at 41.2 and 38.8 ms showed a completed check and filename. A second Release build ran under the installed Rosetta runtime and passed all 31 ConversionCore and 15 Workflow cases. Those 46 are repeat checks on the Intel slice of the same source. [Installer](INSTALL_QA.md)

**Intel test coverage.** All 77 nonwindow cases from the frozen build 10 inventory also passed on the M4 under Rosetta in one 102.686-second run. The test bundle contained only x86_64 code. The translated process flag was 1. Each selected case appeared exactly once in the output with zero skips or failures. These 77 include the 46 conversion and workflow cases above. To repeat, build with `xcrun swift build -c release --arch x86_64 --build-tests -Xswiftc -enable-testing -Xswiftc -warnings-as-errors`, then run Xcode’s `usr/bin/xctest` using `arch -x86_64`, `MORPH_RUN_BENCHMARKS=1` and the selected names. The frozen selection and result are `intel-headless-selectors.txt`, `rosetta-all-nonwindow.log` and `rosetta-all-coverage.log` under `build/evidence/v04/build10-reviewed/`. [Performance measurements](V04_PERFORMANCE.md)

**Partially saved batch.** On build 9, a real two-image conversion published the first PNG and failed on a read-only directory for the second. The first failed-job notification carried an empty reason even though the final job record named `Harbor.heic`. That regression failed with exit 1. In build 10 the actual ring observer receives the published count and reason together. OCR of the shipping SwiftUI view on two controlled solid backgrounds recovered the whole message, including “The destination folder denied write access. Check its permissions, then retry.” The first output was already on disk. After reopening the persisted workflow and retrying the same job, ImageIO decoded both 64 × 32 PNGs, the original HEICs matched byte for byte and the first PNG kept its inode and bytes. Each destination held exactly one PNG and no staging directory. The test wrote only to a new temporary fixture. [Light warning](evidence/v04/build10/receipt/partial-save-light.png) · [Dark warning](evidence/v04/build10/receipt/partial-save-dark.png)

Run the focused test with `xcrun swift test -c release -Xswiftc -enable-testing -Xswiftc -warnings-as-errors --filter testPartiallyPublishedRingBatchRetriesOnlyRemainingFileAfterRelaunch`. Set `MORPH_PARTIAL_CAPTURE_DIR` to a test directory to retain the two offscreen images. The strict logs and case inventory are under `build/evidence/v04/build10-reviewed/`. The failing baseline is `build/evidence/v04/build9-reviewed/partial/baseline-first-notice.log`. The independent two-process regression `bash scripts/test-media-recovery.sh` also exited 0. Its first process exited at the publication boundary with code 73. The second retained that page and saved the other two. All three decoded in order 3, 1, 2.

**Ejected installation.** A native drag from a separate AppKit application saved 161 of 161 independently decoded PNGs with the source app in front. In the two-file failure trial, ScreenCaptureKit isolated the installed ring and Vision read the actual one-of-two warning naming `Harbor.heic`. The workbench stayed closed. After the generated directory became writable, the operator deliberately opened Activity. It read “Failed · 1 of 2 saved”, pressed **Retry remaining**, and read “Completed · 2 of 2 saved”. Both PNGs decoded, both HEICs matched and the first publication retained its inode and bytes. Earlier attempts stopped before a verified target was available. Run `scripts/test-other-app-drag.sh partial-batch` with `MORPH_EXPECTED_APP` pointing to the running installed `--morph-ephemeral-workflow` copy. The XCTest runner and independent native sender use fresh build directories. [Installed warning](evidence/v04/build10/receipt/installed-partial-save.png)

**Finder and inspector.** Six build 10 field recordings passed their operators. Real Finder Shift-drag and mouse-only dwell saved neighboring PNGs, and center release kept only the original. Finder’s Services menu and the ring's number 2 saved a 24 MP PNG. The workbench exported a resized JPEG and a native five-slide PowerPoint. The six streams contain 1,187 frames in total. The two output-path rows in the advanced recordings were masked before sharing. Click through to the films and output files in the [visual results](V04_VISUAL_QA.md).

The recorder for a separate physical **⇧⌘M** advanced-export attempt did not observe the ring. Its generated Finder window was still open at cleanup. The keyboard rerun exited at the locked-console guard before creating a file. An additional Dark-appearance drag stopped on an obscured target and restored the original Light setting. Build 9’s successful direct-shortcut, in-place inspector and Dark-appearance recordings remain version-specific. The physical Desktop test still depends on a separate macOS folder-access decision. Local build 10 records are `field-results.tsv`, `strict-coverage.log`, `Finder-inspector.log`, `keyboard-round.log` and `dark-field.log` under `build/evidence/v04/build10-reviewed/`.

A separate read of the current Launch Services application map returned one existing Morph URL. Its preferred app for `app.morph.local` was build 4. The build 10 copy used for the trials had a different URL and correctly declared uppercase M for **Show Morph Ring**. This query cannot establish which process handled the earlier key event. The keyboard operator now checks that the generated file is still selected immediately before issuing the chord. If the tested ring does not appear, it reports the registered build and whether the registered path matches. The operator compiled with Swift 6 warnings as errors. A locked-console retry and the scoped close of the one remaining generated Finder window both stopped before UI input. Local diagnostic: `build/evidence/v04/build10-reviewed/service-choice.log`.

**Standard installation and direct keyboard input.** Reading the actual Services registry identified the provider of **Show Morph Ring** as a temporary build 4 copy. After installation in the account’s Applications folder, the same registry reported the reviewed build 10, the Finder context, file URL input and uppercase M. A second service declaring uppercase M accepts text. The first physical keyboard retest on the new installation stopped before sending the shortcut because the test file’s selection could not be confirmed. The operator can now raise the exact newly created fixture window and checks the selection again. Its cleanup requires matching file identity and contents, a single tab and empty navigation history. The previous generated window was verified closed. At 12:47 local time the console guard returned 77 before creating another fixture or issuing input. At that point one generated selection window was still open. The afternoon field run restored it before testing. Logs are `active-service.log`, `service-after-install.log` and the `standard-shortcut.*` directories under `build/evidence/v04/build10-reviewed/`. [Installation and hashes](INSTALL_QA.md)

**Export from a read-only source folder.** An additional Release regression used the same build 10 product sources. A normal JPEG action on a generated, readable HEIC failed with the stated destination write error. The Advanced conversion workflow then selected a different, writable destination for that export. Image I/O fully decoded the result as a 64 × 32 JPEG. Its byte count matched the encoded preview. The existing `Harbor.jpg` kept its bytes, the new file was `Harbor (2).jpg` and the original directory retained mode 0500 and contained only the original HEIC. The global destination remained at its default. This exercised the production queue, preview, ring observer and filesystem. The folder chooser and macOS Desktop consent are separate field checks. Run `xcrun swift test -c release -Xswiftc -enable-testing -Xswiftc -warnings-as-errors --filter testAdvancedExportToAnotherFolderWhileSourceFolderRemainsReadOnly`. The focused case passed in 0.155 seconds. All 16 cases in the updated WorkflowTests suite then passed together. Logs are `alternate-destination.log` and `standard-workflow-suite.log` in the same build 10 evidence directory. [Usage example](WORKFLOW.md)

## Build 9 on the M4 Mac

On November 29, the Release test archive at `89398a0` compiled in 39.87 seconds using Swift 6.2.3, Xcode 26.2 and warnings as errors. The 76 nonwindow tests passed in 101.804 seconds. The ten native-window cases passed in 18.475 seconds on the unlocked console. Comparison with the compiled inventory found **86 of 86 distinct cases**, with zero skips, duplicate passes or failures. The real glass-window receipt test sampled completed checkmarks and filenames 44.9 ms and 37.1 ms after presentation with Reduce Motion supplied to the native view. The full logs are under `build/evidence/v04/build9-reviewed/strict-*`. [Installer](INSTALL_QA.md) · [Independent review](V04_INDEPENDENT_REVIEW.md)

The build 8 Finder observer read the format descriptions of JPEG, PNG and PDF without their keyboard instructions even though the semantic unit test passed. Build 9 supplies one mode-specific help string to the native button and keeps accessibility help available with the visual hints preference turned off. With visual hints disabled in the separately installed build, the Finder Services menu opened the ring. An external accessibility observer read “Save a lossless PNG. Shortcut 2.” from the actual PNG control and the corresponding format and shortcut from JPEG and PDF. Pressing 2 produced a decoded 64 × 32 PNG and left the original intact. Two earlier direct-chord trials failed to display the ring. A subsequent standalone trial selected a fresh generated HEIC, invoked the real ⇧⌘M chord, opened Advanced with a full-width comma and exported its independently decoded 701-byte JPEG with Finder in front. [Implementation](../Sources/MorphApp/InPlaceRingView.swift) · [Advanced field checks](V04_ADVANCED_QA.md)

The actual build 9 x86_64-only Release test bundle also ran under the preinstalled Rosetta runtime. All 31 methods from ConversionCoreTests matched the discovered inventory once, including OCR, PDF page handling and editable PowerPoint. The four per-suite logs and translated-runtime check are under `build/evidence/v04/build9-reviewed/rosetta-*`. The same universal app was then launched through `open -g --arch x86_64`. NSRunningApplication reported x86_64 for the SHA-matched installed executable both before and after the field test. Physical ⇧⌘M and 2 in Finder saved an independently decoded 64 × 32 PNG beside its unchanged generated HEIC. Only after the operator chose **Open** from the receipt did Preview take focus. Preview's focused document URL matched the actual new PNG. The operator closed that new document, its generated Finder window and the isolated Morph process. The record is `build/evidence/v04/build9-reviewed/rosetta-finder.log`. The host was Apple Silicon.

With the final native Finder driver, a real Shift-drag on the ejected install saved a decoded 64 × 32 PNG and the three actual format buttons exposed their drag-specific instructions. A separate native AppKit source then dragged 161 HEIC files in one session. The output filenames matched the inputs, all 161 PNGs decoded completely, every original stayed byte-identical and the source app retained foreground. To repeat with the isolated QA copy running, set `MORPH_EXPECTED_APP` to its bundle, then run `scripts/test-other-app-drag.sh build` and `scripts/test-other-app-drag.sh staged-batch`. [Finder and external-drag checks](V04_VISUAL_QA.md)

**Window cleanup.** The Finder operator records its generated fixture ID before revealing it. The cleanup guard snapshots Finder's existing accessibility handles and WindowServer IDs. If another window has focus, it can report the exact numbered test window without closing it. A controlled test confirmed this with fixture `DC5AC9B9`. When focus returned, the operator closed the correct window. One initial oracle also counted a closed, offscreen WindowServer surface. A separate check of Finder’s live accessibility windows confirmed the result. Six remaining generated-folder windows were verified individually against their recorded IDs, exact synthetic URLs, original bytes, single tabs and empty navigation histories. All six closed, prior foreground returned, and the independent live-window inventory found zero residual matches. The redacted counters are under `build/evidence/v04/build9-reviewed/{remaining-restored,window-surfaces-final}.log`.

## Build 8 on the M4 Mac

Two clean source archives of `acb4c36` were used for independent packaging and Release testing. With Swift 6.2.3 and Xcode 26.2, the strict test executable built in 37.08 s. The nonwindow selection passed 76 cases in 100.529 s. An unlocked console ran 10 native-window cases in 17.435 s. All **86 distinct cases in the compiled inventory** passed exactly once, with zero failures or skips. The commands and selectors follow the release procedure below. Logs, tested source SHA and individual method names are under `build/evidence/v04/build8-reviewed/strict-*`. [Installer identity](INSTALL_QA.md)

The native overlay test copied the two newly published JPEGs onto a unique AppKit test pasteboard, read them back as file URLs and decoded both. When a file from the next batch moved before Copy, Morph reported the missing path and preserved the previous pasteboard generation. The system's general clipboard remained outside this test. Another case checks the mode-specific hint and visible help strings for ordinary JPEG and pinned presets. Both new tests ran in the final archive.

The shipping receipt renderer produced complete checks with the correct filename in two immediate solid-material layouts with Reduce Motion supplied as a local render input. Two independent native glass-window samples also showed the complete saved state. ScreenCaptureKit returned those samples 38.0 ms and 37.9 ms after the window was presented. The solid check measures first-layout output. The glass check measures the sampled live window. The operator supplied the input without changing the Mac’s global accessibility settings.

## Reviewed build 7 on the M4 Mac

Two independent source archives of `d8df0de` matched across every file under Sources, Resources and tests, plus Package.swift. The Release suite built with Swift 6.2.3, Xcode 26.2 and warnings as errors in 48.61 s. Its 75 nonwindow cases took 101.456 s and nine native-window cases took 16.173 s. Every pass was matched to the compiled inventory: **84 of 84 distinct cases**, with zero skips, failures or duplicates. The filter and build flags match the build 6 commands below. The complete logs are under `build/evidence/v04/build7-reviewed/strict-*`.

The separately installed, ejected build again passed Finder **Shift–Command–M → 2** on two different generated HEICs in the same process. Both 64 × 32 PNGs decoded, their source bytes matched and Finder retained foreground. Full-width comma opened the in-place inspector and Escape returned to the same Finder window. The successful operator logs are `service-{first,repeat,advanced-repeat}.log` under `build/evidence/v04/build7-reviewed/`. An earlier operator preflight detected a previous receipt and stopped before creating a fixture or sending input. [How the panel keeps Finder in front](GESTURE_RESEARCH.md)

### Intel conversion core running under Rosetta

On the M4 Mac with the already installed Apple Rosetta runtime, a fresh archive of product commit `d8df0de` built an x86_64-only Release XCTest bundle in 30.78 s. The translated process reported `sysctl.proc_translated = 1`. Running the four conversion suites with the Intel XCTest runner passed 31 individually matched cases (10 document, 12 conversion, 2 encoded preview and 7 media), with zero failures or skips. Tests exercised actual local encoders, PDF and presentation export, OCR, image decode and output naming. The executable architecture and system version belong to this translated run on Apple Silicon. Physical Intel and macOS 14 runtime acceptance remain open.

From a clean product checkout, set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` and run:

```sh
xcrun swift build -c release --arch x86_64 --build-tests -Xswiftc -enable-testing -Xswiftc -warnings-as-errors
bundle=.build/x86_64-apple-macosx/release/MorphWorkspacePackageTests.xctest
lipo -archs "$bundle/Contents/MacOS/MorphWorkspacePackageTests"
for suite in ContentTests ConversionTests MediaPreviewPixelTests MediaTests; do
    arch -x86_64 "$DEVELOPER_DIR/usr/bin/xctest" -XCTest "ConversionCoreTests.$suite" "$bundle" || exit 1
done
```

The build and four XCTest logs are in `build/evidence/v04/build7-reviewed/rosetta-*.log`.

### Installed Finder and inspector workflow

The reviewed installation completed Finder Shift-drag, unmodified drag-and-dwell and center cancellation in separate generated folders. The two conversions preserved the source and produced independently decoded 64 × 32 PNGs. A separate 6000 × 4000 conversion produced a verified PNG and showed the initial dot, descending and rising strokes, complete check and expansion into the saved receipt. The installed inspector exported a 640 × 382 JPEG and a five-slide PowerPoint with an edited title. The physical Desktop run reached the ring on build 5 and encountered the system Desktop Folder access decision. Its output remains unverified. [Finder recordings](V04_VISUAL_QA.md) · [Inspector recordings](V04_ADVANCED_QA.md) · [Desktop limitation](BLOCKERS.md)

### 161 inputs from another native app

Use a fresh temporary directory for both steps. Set `TMPDIR` to that directory and `MORPH_EXPECTED_APP` to the installed ephemeral QA bundle. Run `scripts/test-other-app-drag.sh build`, then `scripts/test-other-app-drag.sh staged-batch`. The AppKit source offers 161 generated local file URLs. The driver reads the PNG label from the installed ring, re-enters its window and releases at the label.

The successful drop in fixture `RxqrFoGY` returned the native copy operation (1). An independent ImageIO pass eagerly decoded each of the 161 exactly named PNGs to 64 × 32 and matched all 161 HEIC originals byte for byte. The original combined test assertion also checked foreground, exited 1 and did not report which part of the assertion failed. That run therefore establishes delivery and integrity only. On fixture `IwYDP3c4`, the revised test recorded the sender still frontmost, but the native drag ended with operation 0 and published no files. All three field logs are in `build/evidence/v04/build7-reviewed/staged-batch-r{2,2-imageio,3}.log`. Production eligibility for a quick target above the advanced recipe limit has separate regression coverage. Two consecutive follow-ups kept the pointer moving within four points of the identified target before release. Fixtures `eU2gUXCn` and `w1l3e1qr` each reported a native copy, all 161 expected filenames, 161 intact originals, 161 decoded PNGs and the original sender in front (exit 0). Separate post-run, eager ImageIO reads checked both sets again. The logs are `staged-batch-r{4,5}.log` and `staged-batch-r{4,5}-imageio.log`. These results cover two successful repeats of that specific pointer path. The release miss with the earlier path remains recorded.

### Restoring Finder after interactive tests

The external Finder drag and Service runners now track new Finder windows for the duration of each invocation. Cleanup requires a window created during that run, a verified generated source, and a single-tab window. It also checks that the same window disappears after closing. The physical Desktop operator retains its reversible visibility controls. The earlier path that closed windows from historical titles was removed. The Finder XCTest driver rebuilt successfully with `scripts/test-finder-drag.sh build`. Both operator executables compiled with Swift 6 warnings as errors. File identity checks exercised generated inputs, changed bytes, replaced inodes and symlinks. On fixture `938094B8`, the new runner observed the Finder window being created, closed exactly one of one, and a separate read confirmed that the handle disappeared and the original 510-byte HEIC was unchanged. The real-window test exited 0. Its local receipt is `build/evidence/v04/restore-fixtures/final-durable-proof.log`.

The historical cleanup identified 53 generated fixture windows from prior recording and retry sessions. For each closed window the operator matched the actual file URL and device/inode and verified Finder's native tab commands. It closed them in two confirmed passes (37 and 16). The original foreground returned, the previous Light appearance was restored and the exact ephemeral QA process exited normally. Source and output evidence remains available under the test directories.

## Reviewed build 6 on the M4 Mac

The source archive of `99d6600` was compiled with Xcode 26.2 using `xcrun swift build -c release --build-tests -Xswiftc -enable-testing -Xswiftc -warnings-as-errors`. The same Release bundle ran two disjoint selections using `xcrun swift test -c release --skip-build`. The window filter was `InPlaceOverlayTests|PanelRenderTests|testCaptureInPlaceMaterialAndClearWindow|testSelectionToActionablePetals`. The complementary run used `--skip` with the same expression. Both runs set the three capture directories and `MORPH_RUN_BENCHMARKS=1`. The nine window cases passed in 17.173 s, the remaining 75 passed in 100.890 s. Comparing every passing method against `xcrun swift test -c release list --skip-build` established **84 of 84 unique cases, zero skips or duplicates**. The additional cases cover two saved-preset regressions and Word template content controls. Logs are `strict-{build,gui,rest}.log` and `test-inventory.txt` under `build/evidence/v04/build6-reviewed/`.

With the DMG ejected, two different generated HEICs were selected in Finder successively. Each real **Shift–Command–M → 2** produced a separate 64 × 32 PNG with the original bytes intact. The third invocation sent the keyboard layout's full-width comma and opened the inspector in place. Escape closed it. All three ran on installed process 17459 with Finder in front, exiting 0. Logs are `service-{first,repeat,advanced}.log` in the same directory. These external installed-app cases are additional to the 84 tests.

The native test-window sequence measured a median 11.2 ms from warm selection to action across 12 activations. The 408 display-link intervals had a median of 8.33 ms, p95 of 9.74 ms and maximum of 22.99 ms. These measurements describe one physical display and a test-owned window. Only PNG metadata was removed from the published controlled-surface stills. The recorded pixel stream and original Display P3 profile were preserved. [Patterned background](evidence/v04/build6/ring/ring-terrain.png) · [Opaque fallback](evidence/v04/build6/ring/ring-solid.png) · [Injected partial failure](evidence/v04/build6/ring/ring-partial-failure.png)

## Finder focus and batch regression investigation · November 26

The installed build 5 Service initially converted a generated HEIC with the displayed number 2. Invoking it on a second generated file in the same process showed PNG and its keyboard badge again, but the second keypress produced no output. A fresh provisional build passed all 81 Release test methods, including directly dispatched keyboard events, yet reproduced this failure when Finder delivered the Service. The actual input source also produced U+FF0C for the comma key. Local evidence is in `build/evidence/v04/build5/live/operator-scoped-*.log` and `build/evidence/v04/build6/service-*.log`.

A diagnostic app traced only its own panel state and the three relevant test keys. The key panel became active while Morph still owned the foreground session and resigned key as Finder reclaimed it. Waiting for Finder to own the session before ordering the panel restored two sequential PNG exports with unchanged originals and an in-place inspector that closed on Escape. The test used an ordinary Finder Service and user-session keystrokes for both files. The temporary diagnostic app and the archived installer have separate identities. The separately installed final package repeated these steps in the acceptance above. See `handoff-diag-{first,repeat,advanced,events}.log` under `build/evidence/v04/build6/`.

An independent quick-action check created 161 input images. This exceeded the advanced image recipe limit while still allowing ordinary per-file JPEG export. The old drop handler required an advanced action for every drag destination, even a visible JPEG petal. The corrected hit test uses advanced eligibility only for the Advanced button. The Release selection and preset-search regressions passed three cases in 0.141 seconds. The native drag reproduction is `scripts/test-other-app-drag.sh batch`, using the same isolated `TMPDIR` for the build and run and setting `MORPH_EXPECTED_APP` to the tested bundle.

## Build 5 candidate on the M4 Mac

**All 81 Release XCTest cases passed on the M4 Mac.** Three runs of the same clean `git archive c3e4a1b` test executable covered every name in its test inventory exactly once. The build command was `xcrun swift build -c release --build-tests -Xswiftc -enable-testing -Xswiftc -warnings-as-errors`. Set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` and `MORPH_RUN_BENCHMARKS=1`. Set `MORPH_CONTENT_CAPTURE_DIR`, `MORPH_INPLACE_CAPTURE_DIR` and `MORPH_PANEL_CAPTURE_DIR` to separate writable directories for the resulting artifacts.

```sh
xcrun swift test -c release --skip-build --skip 'InPlaceOverlayTests|PanelRenderTests|testCaptureInPlaceMaterialAndClearWindow|testIndependentMonitorInstallationAndTeardown|testSelectionToActionablePetals'
xcrun swift test -c release --skip-build --filter InPlaceGestureTests.testIndependentMonitorInstallationAndTeardown
caffeinate -du xcrun swift test -c release --skip-build --filter 'InPlaceOverlayTests|PanelRenderTests|testCaptureInPlaceMaterialAndClearWindow|testSelectionToActionablePetals'
```

The first run passed 71 cases in 99.680 s. The second installed, reconfigured and removed the AppKit mouse monitor handles in 0.026 s. On November 26 the unlocked console ran the four overlay cases, three panel rendering cases, material capture and actionable-petals benchmark. All nine passed with exit 0 in 16.155 s. Twelve warm JPEG activations had a median selection-to-action time of 8.3 ms. The display-link sample contained 405 intervals with median 8.34 ms, p95 8.90 ms and maximum 46.34 ms. These measurements cover the test-host window on one display. Logs are `strict-nonwindow.log`, `monitor-lifecycle.log` and `gui9.fAgVfFi7/strict-gui.log` under `build/evidence/v04/build5/`.

The six stills below came from the shipping SwiftUI ring renderer in a test-owned AppKit panel. Each 1,020 × 740 PNG retains its captured pixels, alpha and Display P3 profile. The test supplied the backgrounds, accessibility appearance and partial-failure message. The 680 × 493 stills retained from the earlier run were compared at the common 510 × 370 pt layout. The five English target labels fit in both captures. The white-background edges remain subtle. The opaque fallback visibly separates the targets from the patterned background. The new partial-failure capture shows the count and reason over two lines. This comparison supports keeping the selected capsule geometry. The final installed Finder and physical Desktop recordings have their own acceptance checks. [Default on clear](evidence/v04/build5/ring/ring-transparent.png) · [White](evidence/v04/build5/ring/ring-white.png) · [Dark, highlighted JPEG](evidence/v04/build5/ring/ring-dark.png) · [Patterned](evidence/v04/build5/ring/ring-terrain.png) · [Opaque, increased contrast](evidence/v04/build5/ring/ring-solid.png) · [Partial failure](evidence/v04/build5/ring/ring-partial-failure.png)

On the locked console, the other-application `run` and `repeat` checks and the four advanced scenarios (`all`, `media`, `slides`, `settings`) each exited 77. Across the six checks, the isolated test directory contained zero new fixture or lab directories. The test tool directories were initially empty. These six preflights are separate from the 81 passing Release tests.

The Finder film tools compiled with Swift 6 warnings as errors and a fresh Xcode UI test build. The verifier decoded the three format labels in their radial positions in existing build 4 films A (2.375 s), C (7.200 s) and E (2.378 s). It rejected the inspector movie F and a still HEIC, both with exit 1. A locked `film run` exited 77 and an unsupported subcommand exited 2. The three logs are `finder-film-{tools,controls,guard}.log` under `build/evidence/v04/build5/`. The installed-app scenarios are tracked separately. [Reproduce a Finder capture](FINDER_SHORTCUT.md) · [Installed evidence](V04_VISUAL_QA.md)

The new coverage includes independent PNG/JPEG pixel comparison, specific PDF page identity, transparency, OCR publishing to an isolated AppKit pasteboard, short/long PDF and batch limits, and changing the slide theme while keeping edited titles. The advanced UI driver also compiled with Xcode `build-for-testing`. Logs, the inventory, package verification and artifact hashes are local under `build/evidence/v04/build5/`. An earlier incremental run in a reused temporary build directory failed with Foundation lookup errors. Its fresh rebuild and the later independent archive both passed. [Inspector evidence](V04_ADVANCED_QA.md) · [Installed package](INSTALL_QA.md)

### Installed build 5 interaction runs

The separately installed build supplied the user-visible windows. Logs for the following cases live under `build/evidence/v04/build5/live/`. Each Finder scenario used its own generated folder. None of the external cases count toward the 81 Release unit and integration tests.

| Scenario | Observed result |
|---|---|
| Shift-drag and mouse-only dwell | `run.NM9vFu8P` and `dwell.wofeElCq` checked actual 64 × 32 PNG files and byte-identical sources. |
| Edge and two windows | `sequence-edge.EblEdP70` measured a clamped center at (209,193) and a decoded PNG. `sequence-multiwindow.XXe3rIJs` verified only the chosen window’s fixture received output. |
| Finder right-click | `sequence-context.2qCRpX4A` found a hittable native context-menu item and a Finder-owned popup at the test file. |
| External drag source | `other-b5-run.geHOFE5E` passed in 35.226 s for real file URLs from a regular window and fullscreen Space, and rejected text and promised data. `other-b5-repeat.wMk6YUXd` passed in 16.164 s for cancel and immediate retry. For a fresh driver build, point `TMPDIR` at the same new temporary directory for build, run and repeat. |
| Dark Finder | `dark-finder-session2.log` records temporary Dark appearance and restoration. The 18.198 s case produced the same decoded PNG. |
| Installed inspector | Independent media, preset, settings and slide cases, with their actual files, times and reproduction, are documented in [Advanced QA](V04_ADVANCED_QA.md). |
| Physical Desktop | A real Shift-drag reached the ring, and all four temporarily minimized windows returned to their original frames. macOS requested Desktop folder access. No verified output or accepted B film. [System result](BLOCKERS.md) |

## 0.4 reviewed Release on macOS 26.6.1

On the M4 Mac, a fresh `git archive` of product commit `fcbf508eb95aedbdce434601047201e7a907cfbf` compiled with `xcrun swift build -c release --build-tests -Xswiftc -enable-testing -Xswiftc -warnings-as-errors`. The first compilation without `-enable-testing` exposed the Release configuration's disabled `@testable` imports. The corrected build exited 0. The same archived test binary ran both complementary selections below. All **75 distinct XCTest cases passed** with zero skipped. The Release suite and external application UI drivers run in separate processes.

| Release tests | Exact selection | Result and local log |
|---|---|---|
| Engines, document, queue and non-window cases | `xcrun swift test -c release --skip-build --skip 'InPlaceLensTests\|InPlaceGestureTests\|InPlaceOverlayTests\|PanelRenderTests\|testSelectionToActionablePetals'` | 54 passed in 101.502 s. `build/evidence/v04/clean-release-core.log` |
| Native panels, gestures, in-place overlay and presentation timing | Same command with `--filter` in place of `--skip` | 21 passed in 16.196 s. `build/evidence/v04/clean-release-ui.log` |

To reproduce, run in a logged-in Mac session. Set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` and `MORPH_RUN_BENCHMARKS=1`. Point `MORPH_PANEL_CAPTURE_DIR`, `MORPH_INPLACE_CAPTURE_DIR` and `MORPH_CONTENT_CAPTURE_DIR` at separate writable directories in the archive. Set all three when running the complete suite. Use `caffeinate -du` in front of the window test command to keep the display awake for the run. [Installed Finder gestures and recordings](V04_VISUAL_QA.md) · [Advanced inspector evidence](V04_ADVANCED_QA.md) · [Package identity](INSTALL_QA.md)

## Morph 0.2 verification

The current Release app and disk image are local development builds for macOS. The results below cover one Apple Silicon Mac in a logged-in graphical session. Each capture contains only generated project material.

| Check | Result and evidence |
| --- | --- |
| T04 baseline | Archived commit `5ee7eab` built natively. All 19 original tests passed again. Local logs `build/evidence/v3-baseline-build.log` and `v3-baseline-tests.log`. |
| Finder service and real outputs | Selected two synthetic HEIC files in Finder and chose **Convert with Morph**. The menu showed two files, JPEG, PNG, PDF and Preview. Quick Look opened Coast Study.heic and offered its next item. Selecting JPEG saved two files. **Show in Finder**, then **Open With → Morph** on Coast Study.jpg, then PDF produced a one-page PDF. Independent checks reopened both 64 × 32 JPEGs and the 64 × 32 pt PDF. Both HEIC files matched the fixture byte for byte. Local log `build/evidence/v3-finder-verification.log`, exit 0. |
| Word from Finder to Keynote | On a synthetic .docx, Finder Services offered Slides, Markdown and Outline. The slides sheet showed Studio, Standard, and the headings Quarterly findings, Measurements and Résultats. **Export slides** saved a numbered PPTX. Keynote opened that four-slide fixture and exposed the title and body as separate, editable text boxes. Independent editing and rendering of the final five-slide chart specimen is recorded in [Document conversion](CONTENT_CONVERSION.md). |
| Published academic paper | A seven-page, openly licensed JOSS paper produced Markdown, a structured outline and 31 editable slides. The independent render preserved the title and sampled body text. Its compressed diagram was omitted and a reference line became a heading. See the measured results and provenance in [Document conversion](CONTENT_CONVERSION.md). |
| Queue and recovery | Nine workflow tests include crash recovery at atomic publication, permission loss, duplicate filenames, pause, retry and isolated settings. [Workflow report](WORKFLOW.md) |
| Input and appearance | Native keyboard, Escape, directional drag, drag cancellation, menu-bar reopen, Quick Look and light/dark captures. Geometry tests include clamped negative and positive display coordinates. A separate disposable test exercised local Reduce Motion, Reduce Transparency and Increase Contrast environments, separately and together, with keyboard and drag input. [Interaction research and evidence](UX_RESEARCH.md) |
| Runtime and regression | Full SwiftPM suite with native-window captures, OCR, a persistent journal, repeated batches, CPU, descriptors, RSS and latency measurements. [Mac QA report](QA_WORKFLOW_V3.md) |
| Install and launch | Verified a freshly built universal Release image, copied the app into a fresh Applications folder, unmounted the image and opened the installed copy. [Install QA and checksum](INSTALL_QA.md) |

## Rebuild from the private branch

Expanded `git archive a75c3bc` into a new temporary directory. Built Release with `MORPH_CONFIGURATION=Release ./scripts/build.sh`, checked both slices with lipo, and verified the new app with strict codesign. From that same clean tree, ran `caffeinate -du xcrun swift test -Xswiftc -warnings-as-errors` with the three capture and benchmark variables in the QA report. All 41 tests passed again with zero skips in 105.960 seconds. The command exited 0. Local evidence is in `build/evidence/v3-clean-release-build.log` and `build/evidence/v3-clean-tests.log`.

## Repeat the Finder check

From the project root, run `./scripts/build.sh` and launch `build/Morph.app` once. Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift scripts/finder-check.swift prepare` and open the printed directory in Finder. Select both HEIC files, follow the Finder steps above and run `xcrun swift scripts/finder-check.swift verify "<printed directory>"`. Each run creates a separate folder. Window images for the English interface appear in [the design report](UX_RESEARCH.md).

The machine had one Retina display. Physical multi-display transitions, Intel execution, macOS 14 runtime, spoken VoiceOver and multi-hour continuous use remain open coverage items. The Finder service and Open With routes were exercised end to end. The native menu-bar drop handler shares the pasteboard parser. A physical drag from Finder to the status item and a user-assigned Services shortcut were not exercised in this run. Morph’s desktop controls read real Finder file URLs without a global mouse hook.

## Earlier T01–T04 acceptance record

# Morph 本机验收
2026-11-22 · macOS 26.6.1 (25G76) · Apple Silicon · Xcode 26.2 (17C52) / Swift 6.2.3。所有测试输入均为合成文件。原始日志和窗口截图留在忽略的 build/ 下。
## T01
- `scripts/build.sh` 调用 xcodebuild。第一次桌面路径签名因 FinderInfo 退出 65；迁到系统临时目录后 BUILD SUCCEEDED，清除开发包上单一 FinderInfo 后 codesign --verify --strict 退出 0。
- `open -n build/Morph.app` 返回 0。原生窗口可访问性树显示 Morph；点击关闭、⌘0 后再次出现 Morph 窗口。
- `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test` 退出 0，屏幕四角与负坐标测试 1/1。日志 build/evidence/t01-test.log、t01-local-build.log。
## T02
- 本机启动集成版后，在 FinderQA 文件夹中实际选中「样张一.heic」。右键菜单直接出现「用 Morph 转换」，「打开方式」同时列出 Morph.app。
- 选择服务后，Morph 原生窗口显示「已收到 1 个文件 样张一.heic」。回到 Finder 全选两张，右键菜单含「Compress 2 Items」，再次点击服务后窗口显示「已收到 2 个文件 样张一.heic、样张二.heic」。没有改变默认打开方式。
- 实操使用原生应用控制接口读取窗口可访问性树，仅记录合成文件名。T02 构建日志 build/evidence/t02-build.log；桌面副本会被文件提供器重写 FinderInfo，签名在复制前作严格校验，复制后作代码完整性校验；可移植 ZIP 取自复制前的 bundle。
## T03
- 工作区运行 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test --filter ConversionCoreTests` 返回 0，9 个 XCTest 全通过。日志 build/evidence/t03-integrated.log。
- 尺寸、像素颜色、方向、可打开性、页数、原件逐字节相同和八个并发同名提交均有断言。另覆盖不可写目录、链接、超过上限、加密和多页 PDF、损坏输入、取消等，见 tests/ConversionCoreTests 与 CONVERSION_MATRIX。HEIC 使用系统编解码服务，完整测试在正常登录会话运行。

## T04 最终验收

两次在登录桌面的真实 Finder 上完成以下流程。第二次使用含损坏图片检查和 PDF 批注修复的最终开发包，与第一次使用不同的空白夹具目录。

1. `scripts/build.sh` 返回 0，启动 `build/Morph.app`。完整 Xcode 构建记录在 `build/evidence/t04-final-build.log`。开发包二进制包含 arm64、x86_64；实机运行架构为 arm64。
2. 在项目根目录运行下列准备命令。Finder 中全选新目录里的两张 HEIC，右键 **用 Morph 转换**。面板显示「已选 2 个文件」和 JPEG、PNG、PDF，按 **1**。窗口报告「已保存 2 个文件」。
3. 点「在 Finder 中显示 样张一.jpg」，观察 Finder 确实选中生成的 JPEG。右键 **打开方式 → Morph**，面板只列 PNG、PDF。点击 PDF，窗口显示「已保存 1 个文件 样张一.pdf」。
4. 运行校验命令。两张 JPEG 均能完全解码为 64 × 32，PDF 能重开且恰有一页、64 × 32 点，两张 HEIC 与固定夹具逐字节相同。脚本遇到缺少输出或断言失败会非零退出。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
case_dir=$(xcrun swift scripts/finder-check.swift prepare)
open -R "$case_dir/样张一.heic"
# 在 Finder / Morph 完成上述操作，然后执行
xcrun swift scripts/finder-check.swift verify "$case_dir"
```

最终实测目录为 `build/FinderQA-1E50ED76-3273-4025-A784-77E608D48B9C/`，校验退出 0，日志 `build/evidence/final-finder-outputs.txt`。原件 SHA-256 均为 `73a8ebabe8f518cc29e78801928cc215941b54e988297c90a84e1e1b6e802681`。另一轮原件哈希复核见 `build/evidence/finder-outputs.txt`。

| 回归项目 | 实际结果 |
|---|---|
| 完整测试 | README 中带 MORPH_PANEL_CAPTURE_DIR 的 swift test 命令退出 0。19 项通过，0 失败、0 跳过。含 12 项 ConversionCore、4 项面板状态、2 项原生图形会话验收、1 项屏幕定位。日志 build/evidence/t04-regression.log |
| 状态栏、数字键、Esc | 真实 NSStatusBarButton 的 performClick 打开窗口；窗口分派 Esc 后 isVisible 变为 false，再次点击按钮后恢复。Finder 场景的数字键 1 实际生成两份 JPEG。测试运行另覆盖取消期间原件不变 |
| 浅色、深色 | 在本机分别以 Aqua 和 Dark Aqua 渲染 510 × 430 pt 的 NSHostingView。四种窗口采集见 build/UIQA/captures；已保存[浅色](evidence/targets-light.png)与[深色](evidence/targets-dark.png)样例面板 |
| 辅助功能 | 实际前台窗口的访问性树包含每个格式按钮的名称、说明、数字快捷键；代码随 Reduce Motion 环境移除状态动画。系统 VoiceOver 语音、系统 Reduce Motion 开关下的真人体验：NOT_TESTED_ON_MAC |
| 显示器 | 此次只有一块物理屏幕。实际窗口加四角、负坐标副屏几何回归通过；真实双屏拖动与切换：NOT_TESTED_ON_MAC |
| 打包 | 从严格验证的 bundle 打包，解压后 codesign --verify --strict 成功；桌面开发副本通过 codesign --verify。build/Morph-debug.zip 本次 SHA-256 为 f04b2b97a158f76736ea7c78ea8845c67f737bb083a8c296d3a21147d2f1f0d9 |

部署目标 macOS 14；此次没有在 Intel 硬件或旧版 macOS 实机运行。正式 Developer ID 签名和公证属于后续发布工作。

## 从里程碑提交复现

将 `git archive 0a1ed2f` 展开到全新的本地临时目录，运行 `./scripts/build.sh`、带 MORPH_PANEL_CAPTURE_DIR 的 `xcrun swift test` 和 `codesign --verify --strict build/Morph.app`，整套命令退出 0。新目录内 19 项测试再次全部通过。日志位于原工作区的 `build/evidence/t04-clean-build.log` 与 `build/evidence/t04-clean-tests.log`。

## Morph 0.3 in-place overlay

The separate nonactivating panel, native Finder drop and selection shortcuts have their own evidence. The original 0.2 reference build passed 41 tests. The 0.3 keyboard route produced a real JPEG while Finder stayed frontmost. A second native route dropped the file on the PNG petal and independently decoded a PNG. [In-place acceptance and movies](IN_PLACE_OVERLAY_QA.md) · [Window and visual tests](V03_VISUAL_QA.md) · [Reference review](LIQUID_GLASS_VISUAL_AUDIT.md)

The full opt-in 0.3 regression at this milestone ran 55 tests with zero failures, including the three batch/performance tests and both sets of native visual checks. The local log is `build/evidence/v03/full-regression.log`. This is separate from the multi-process Finder and external-app UI tests.

The archived product commit `869de45` was rebuilt from `git archive` in an independent source directory. Xcode built the universal Release. All 56 strict Swift tests passed in 114.919 s with the capture and performance suites enabled, including a mixed PNG/JPEG selection that advertised only PDF, produced two readable PDFs and preserved both originals. Logs are `build/evidence/v03/clean-build.log` and `build/evidence/v03/clean-tests.log`. The six overlay setup-through-target measurements in this build were 25.5–38.8 ms. The workbench median was 10.3 ms measured from a URL arriving at an already-hosted workbench to accepting its action shortcut. These timers start from different UI states.

## 0.4 baseline · 2026-11-25

Expanded `git archive 20775ef` to an isolated temporary directory. Ran `caffeinate -du xcrun swift test -Xswiftc -warnings-as-errors` with the benchmark, content and workbench capture flags. Of 56 tests, 55 passed and the in-place material capture skipped because its separate directory flag was unset. Zero failures in 106.537 seconds. The local proof directory is named in `build/evidence/v04/baseline-path.txt` and contains `regression.log` and the native captures. The old Finder videos are preserved with the recovery commit.

The separate in-place capture then ran on the same archive with `MORPH_INPLACE_CAPTURE_DIR="$PWD/ring" caffeinate -du xcrun swift test -Xswiftc -warnings-as-errors --filter InPlaceLensTests.testCaptureInPlaceMaterialAndClearWindow`. Exit 0, one test passed in 7.804 seconds. Together the two runs exercised all 56 baseline cases.

### Integrated scope and file checks

`xcrun swift test --scratch-path /tmp/morph-v04-root-build -Xswiftc -warnings-as-errors --filter 'ConversionCoreTests|WorkflowTests|FinderShortcutTests|PetalLayoutTests'` passed all 43 selected cases in 1.614 seconds. Full output is in `build/evidence/v04/verified-types.log`. A synthetic PNG named Source.pdf and a PDF named Brief.png produced image, PDF and mixed capabilities respectively. A pinned JPEG recipe produced an actual 100-pixel image while preserving the original bytes. A queue reopened after a pause completed a three-image merge, then produced selected pages 003 and 001 in the requested order.

The installer build command is `./scripts/package.sh`. A temporary read-only mount of the first integrated build contained 0.4.0, both arm64 and x86_64. The installed copy matched the zipped bundle and passed `codesign --verify --deep --strict`. Package hashes are recorded per build in `build/evidence/v04/package*.log`.

With the four capture/benchmark flags enabled, the integrated strict suite completed 72 tests, zero failures or skips, in 116.008 seconds on macOS 26.6.1. Six overlay presentations reached actionable formats in 16.8–25.4 ms. This measures presentation and file inspection after invocation. The complete log is `build/evidence/v04/strict/integrated.log`. Later changes to the advanced inspector require another final-build verification.

The next integration added real PPTX drafts, coverage of overlapping sleep/display/user-session notifications and two page-image regressions. A focused strict run of `ContentTests|DeckDraftTests|testOverlappingScreenSleepAndSessionEventsResumeOnce` passed all 11 in 2.986 seconds. The sleep test supplies overlapping notifications to the state machine. Physical sleep of the user's Mac remains unverified.

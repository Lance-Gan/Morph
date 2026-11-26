# Advanced file actions and presentation preview

## Installed build 5 evidence

All three build 5 scenarios below ran in the separately installed universal Release from the ejected DMG. The tests opened generated files through the application's Open Documents path and used its English controls. Each run used an isolated, in-memory workflow. ScreenCaptureKit included only the tested process's workbench and sheet. The final videos contain H.264 video at 580 × 480 with no audio. A gray strip conceals the temporary path area at the end of the exported clips.

| Installed scenario | Output and independent verification | Evidence |
|---|---|---|
| F · Encoded image preview and export | A zero longest edge disabled Preview and Export and showed the valid range. Entering 640 enabled export. The before/after preview reported 1440 × 860 and 640 × 382. The saved JPEG decoded to 640 × 382; the source PNG remained byte-identical. The isolated media test passed in 14.031 s. | [9.94-second film](evidence/v04/build5/advanced/F-encoded-preview.mp4) · [Actual preview](evidence/v04/build5/advanced/actual-preview.png) · [Invalid size](evidence/v04/build5/advanced/invalid-image-size.png) |
| G · Editable PowerPoint | In Presentation mode the tester edited the focused first title using the standard macOS accessibility text-editing operation, changed Studio to Paper, previewed and exported. Independent OOXML inspection found five slides, the edited “Coastal field briefing” DrawingML title and Paper background F9F7EF. The source DOCX matched the fixture. One UI case passed in 23.520 s. | [17.23-second film](evidence/v04/build5/advanced/G-editable-slides.mp4) · [Slide outline](evidence/v04/build5/advanced/slide-outline.png) · [Actual exported PowerPoint](evidence/v04/build5/advanced/coastal-field-briefing.pptx) |
| Ring customization | The installed Options sheet exposed Favorites, Conversion presets and the Images customization selector. The test passed in 8.503 s. | [Settings capture](evidence/v04/build5/advanced/ring-preferences.png) |

From the repository root, launch the isolated installed app as shown below and run `scripts/test-advanced-ui.sh build`. Run `MORPH_ADVANCED_SCENARIO=media scripts/test-advanced-ui.sh run`, then repeat with `slides` or `settings`. Use `preset` to exercise the preset disclosure and pin as a distinct acceptance check. In the isolated preset check, the physical click left the disclosure collapsed. The standard accessibility Press action expanded the same control. The tester typed Client JPEG, selected Save and pin, and the sheet displayed “Pinned to the image ring.” A subsequent independent settings run could not locate the Activity button. The saved-preset confirmation and the earlier screenshot of the settings layout have separate evidence. [Installed pin confirmation](evidence/v04/build5/advanced/image-preset-pinned.png) · [Settings capture](evidence/v04/build5/advanced/ring-preferences.png) The three passing logs are `build/evidence/v04/build5/media-live3.log`, `slides-live5.log` and `settings-live.log`. Earlier attempts encountered an unexpected dialog during synthesized editing. Scoped accessibility editing kept the subsequent installed test on the generated title until its changed value was verified.

## Build 5 regression checks

On the same Mac, two actual PowerPoint drafts were independently unzipped after editing a title and changing its visual style. The title remained editable DrawingML text in both. The Studio background was `153A40` and the Paper background was `F9F7EF`. The source DOCX was byte-identical. The editor now rebuilds the outline when a setting changes its content and refreshes the encoded draft when the style changes. The installed GUI driver explicitly changes Studio to Paper after editing the first slide. The final-package film and independent readback are linked above.

For media, a three-page PDF with different page markers was exported in order 3, 1 as both PNG and JPEG. A transparent image was also exported to PNG and JPEG. All six encoded files were independently decoded to sRGB RGBA. The complete pixel buffers matched their respective `preview.after` images, the byte counts matched the files, and the expected page markers, transparent PNG background and white JPEG background were verified. The original bytes remained intact. These are file-level comparisons. The earlier build 4 movie below records the inspector on screen.

The inspector's OCR action was exercised through AppKit with a unique named pasteboard. Two generated PDF pages appeared in the expected order as two text paragraphs. On an unreadable second input or a dismissed copy request, the previous pasteboard generation and contents remained intact. The test never accessed the user's general pasteboard. Build 5 also checks known page limits before offering an operation. Its media driver checks that a longest edge of zero immediately disables Preview and Export and that correcting it re-enables them. The latter interaction awaits the installed GUI run.

The inspector encodes a preview on request. An image preview pairs its decoded input with the actual re-decoded output, its dimensions, encoded byte count, color space and alpha information. An explicit refresh reopens the input so an external edit can be seen. An invalid size or page range stays in the inspector. Changing an option or closing the inspector cancels the previous request. The standalone panel is nonactivating and closes when the source application or Space changes.

For slides, **Preview deck** uses the same local PowerPoint writer, verification and edited titles as **Export PowerPoint**. On this Mac Quick Look rendered an actual 680 × 383 slide from the generated `Edited.pptx`, including its edited title and content. The inspector asks Quick Look for a source thumbnail and a first-slide thumbnail and displays the actual encoded package size. **Open preview** opens the generated file with the system preview controller. Available rendering depends on the system's Quick Look provider. [Apple Quick Look](https://developer.apple.com/documentation/swiftui/view/quicklookpreview(_:))

## Reproduction and evidence

* `xcrun swift test -Xswiftc -warnings-as-errors --filter DeckDraftTests` passed one test, zero failures in 0.085 seconds on an Apple Silicon Mac running macOS 26.6.1. It created a synthetic text PDF, revised its slide title, generated the real temporary PowerPoint, opened the ZIP slide part independently with the system unzip, found the revised title in editable DrawingML text and verified that the files were removed after the draft was released. The source PDF remained byte-identical. Local log: `build/evidence/v04/advanced/draft.log`.
* The same Mac compiled the stock production views with warnings as errors. The standalone XCTest driver and ScreenCaptureKit recorder passed Xcode build-for-testing. Raw build logs are in `build/evidence/v04/advanced/`.
* For a GUI run, launch a tested Release with `--morph-ephemeral-workflow`, point `MORPH_EXPECTED_APP` at that bundle. The two generated inputs are included under `tests/fixtures/advanced`. Run `scripts/test-advanced-ui.sh build` followed by `scripts/test-advanced-ui.sh run`. The script copies the two fixtures into a new temporary directory and prints that path. The recorder restricts capture to the tested bundle's PID and its workbench and sheet windows. A system permission prompt ends the test. The fixture does not need private user documents.

## Installed Release captures

The ejected, isolated installation of the disk image with SHA-256 `abb39cb1a35a6b581cefd83e3dcc54cb24f2a1e4a09de2d63b8aa7b0c9718a10` opened the generated 1440 × 860 “Coastal contours.png” through its normal Open Documents path. In File actions, a longest edge of 0 produced the inline English error. Replacing it with 640 produced a real 640 × 382 JPEG preview. The screen showed 519 KB original and 24 KB encoded at 90% quality, with opaque sRGB output. [Encoded JPEG and source](evidence/v04/advanced/encoded-image.png) · [Invalid dimensions](evidence/v04/advanced/invalid-image-size.png)

The workbench sheet was captured with ScreenCaptureKit filtered to the isolated app's PID. XCTest used the released AppKit controls. The first harness expected write access in the UI runner and its first preset selector resolved to a system Touch Bar element. The updated driver prints handoff markers, uses a separate recorder and resolves the named preset control inside Morph. Set `MORPH_ADVANCED_SCENARIO=media`, `slides` or `settings` to run one path independently.

The published F movie contains the real Release controls from the original dimensions through validation, correction to 640 px and the decoded before/after result. Its final frame precedes the export button action. It demonstrates the actual preview operation. H.264, 580 × 480, 10.61 seconds, no audio. The still at its start shows the initial controls. [F · Encode and preview a JPEG](evidence/v04/advanced/encoded-preview.mp4) · [File actions](evidence/v04/advanced/file-actions.png)

The standalone slides UI attempt ended before the editor became visible. A read-only WindowServer query subsequently reported `CGSSessionScreenIsLocked = true`, `kCGSSessionOnConsoleKey = true`. GUI input stopped. XCTest independently validated the written editable title through DeckDraftTests, but an end-to-end G movie from this installed Release and a screenshot of ring customization were still outstanding at that point. The driver now checks an unlocked console at startup and before each input, and independently opens the normal DOCX File actions sheet. A short click in the middle of the image preset disclosure label left the control collapsed during the recorded trial. Direct triangle and keyboard operation require an unlocked rerun.

At 00:00 local time on November 26 the compiled QA recorder's read-only `--can-drive` preflight returned 77. It started no UI test. The shell runner also requires the verified ephemeral argument on the target process, stops the recording and test children it launched on exit, and treats a missing requested film or stop marker as incomplete.

After the build 4 driver compiled, invoking `scripts/test-advanced-ui.sh run` with the slides scenario on the locked console exited 77 before XCTest started. The log is `build/evidence/v04/advanced/locked-guard.log`. For the current build 5 driver, use the app from the separate build 5 installation. Start it in an unlocked session with any earlier test copy already quit. The launch flags apply to this QA process. The runner requires exactly one Morph instance and checks its bundle path.

```sh
export MORPH_EXPECTED_APP="$(cat build/evidence/v04/build5/installed-path.txt)"
open -g "$MORPH_EXPECTED_APP" --args --morph-ephemeral-workflow -dragDwellEnabled YES -observeRightHold YES
scripts/test-advanced-ui.sh build
scripts/test-finder-drag.sh build
MORPH_ADVANCED_SCENARIO=slides scripts/test-advanced-ui.sh run
MORPH_ADVANCED_SCENARIO=media scripts/test-advanced-ui.sh run
MORPH_ADVANCED_SCENARIO=settings scripts/test-advanced-ui.sh run
```

The build 5 slide, preview/export and settings trials subsequently passed on the unlocked console. The independent preset disclosure trial has its own status above.

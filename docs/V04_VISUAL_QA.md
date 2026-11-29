# Morph 0.4 visual and interaction checks

## Build 11 in Finder

[**Watch the Shift-drag**](evidence/v04/build11/finder/A-shift-drag.mp4). In 5.1 seconds Finder shows the original HEIC, the three format petals, the highlighted PNG target, the saved receipt and the new sibling file. Image I/O and a separate TIFF decode verified the 64 × 32 output. Finder remained frontmost.

[**Watch read-access recovery**](evidence/v04/build11/finder/source-access-recovery.mp4). In this 13.4-second recording the generated HEIC loses read access after the PNG target is visible. The first release shows the reason, the complete filename and the Get Info instruction. After access is restored the second drag exports a PNG from the same file. The two trials produced identical PNG bytes. The isolated warning shows how the text fits on the installed glass panel. [Actual warning](evidence/v04/build11/receipt/input-read-warning.png)

Both silent clips retain every encoded video packet and presentation timestamp from the window-filtered recordings. The sharing copies contain the generated Finder file area, pointer and Morph panel. Review included all 145 and 386 frames, Vision on each distinct frame and visual inspection of both sequences. These trials took place in temporary Finder folders. The earlier six-scenario Build 10 set and open physical Desktop scenario are listed below. [Test commands and logs](TESTING.md)

## One Finder drag across two releases

Both 720 × 348 frames show the same stage of a Shift-drag on a generated HEIC with the pointer over PNG.

| Morph 0.3 build 3 | Morph 0.4 build 10 |
| --- | --- |
| ![The earlier Finder ring repeats the thumbnail and filename at its center and outlines the PNG petal.](evidence/v03/finder/finder-drop.png) | ![The current Finder ring highlights PNG in blue, leaves the dragged Finder thumbnail visible and puts Cancel in its center.](evidence/v04/build10/finder/png-hover.png) |

In 0.3 the center repeats the filename over Finder's own selection. In 0.4 the × identifies the cancel target, the input thumbnail stays visible and **Advanced** is available below the formats. Shortcuts appear for keyboard invocation. Each recorded drag produced a decoded PNG beside its unchanged original. [0.3 recording](evidence/v03/finder/shift-drag-to-png.mp4) · [0.4 recording](evidence/v04/build10/finder/A-shift-drag.mp4)

## Build 10 partial-save warning

The two stills below came from an actual failed export of `Harbor.heic` after `Morning.png` was saved. The test attached the production ring observer to that job, then rendered its SwiftUI state synchronously on light and dark solid accessibility surfaces. Both 720 × 640 images show a warning triangle, the count, the filename and the permission explanation. Vision read through the final word “retry” in both. Only the EXIF chunk was removed from the shared PNGs. These images measure text fit and contrast. A separate run captured the installed glass panel after the same failure and pressed **Retry remaining** in the Activity sheet. That action completed both files while preserving the first publication. [Installed glass warning](evidence/v04/build10/receipt/installed-partial-save.png) [Light](evidence/v04/build10/receipt/partial-save-light.png) · [Dark](evidence/v04/build10/receipt/partial-save-dark.png) · [File and queue checks](TESTING.md)

## Installed build 10

A separate Finder Shift-drag on the standard per-user installation used the system’s Dark appearance. The source was a generated 64 × 32 HEIC. The format petals displayed JPEG, PDF and PNG, and their accessibility help described how to release. Releasing on PNG produced the same bytes as the Light-appearance test. The operator restored the original Light setting and foreground application and closed its own Finder and Settings windows. The 142-frame recording retains the original 4.958 seconds. [Dark Finder recording](evidence/v04/build10/finder/dark-shift-drag.mp4) · [Dark PNG hover](evidence/v04/build10/finder/dark-png-hover.png) · [Light PNG hover](evidence/v04/build10/finder/png-hover.png) · [Keyboard-to-export recording](evidence/v04/build10/advanced/finder-inspector-export.mp4)

| Recorded action | Observed output |
| --- | --- |
| [A · Finder Shift-drag](evidence/v04/build10/finder/A-shift-drag.mp4) | Release on PNG saved a neighboring 64 × 32 file. Finder stayed in front. |
| [C · Mouse-only dwell](evidence/v04/build10/finder/C-mouse-only.mp4) | The formats appeared during an unmodified drag. The resulting PNG matched A byte for byte. |
| [D · Save and drawn check](evidence/v04/build10/finder/D-receipt-detail.mp4) | Finder Services followed by 2 saved a decoded 6000 × 4000 PNG. Ink appears at 2.292 s and extends into the longer rising stroke before the filename expands. |
| [E · Cancel at center](evidence/v04/build10/finder/E-center-cancel.mp4) | The ring closed. The generated folder contained only the original HEIC. |
| [F · Encoded JPEG preview](evidence/v04/build10/advanced/F-encoded-preview.mp4) | The workbench saved a 23,841-byte JPEG at 640 × 382. [Compare the original and encoded result](evidence/v04/build10/advanced/encoded-preview.png) |
| [G · Editable presentation](evidence/v04/build10/advanced/G-editable-slides.mp4) | The edited title and Paper style were present in the five-slide file. [Generated PowerPoint](evidence/v04/build10/advanced/coastal-field-briefing.pptx) |

A, C, D and E each closed their own generated Finder window. All six films use the ejected build 10 installation. The original streams have one video track each. The published advanced films mask the folder path when the workbench shows a saved output. The 1,187 published frames retain their source timing within 2 ms. Physical Desktop B still requires a converted file and a corresponding recording. [Field tests](TESTING.md) · [Folder consent](BLOCKERS.md)

## Installed build 9

These Finder captures ran on November 29 against the app installed from the ejected developer DMG. Its executable SHA-256 begins `c97e1cbe` and its product source is `89398a0e`. Each trial used the actual Finder, a new generated HEIC and the installed Morph panel. The recorder included only the generated Finder content area and Morph, without audio. [Installation checks](INSTALL_QA.md)

| Action | Actual result |
| --- | --- |
| Shift-drag onto PNG | The ring offered JPEG, PDF and PNG at the file. Release saved a neighboring 64 × 32 PNG while Finder retained focus. Fixture `7961C5A0`. [A · Shift-drag, 5.008 s](evidence/v04/build9/finder/A-shift-drag.mp4) |
| Drag, pause, then release on PNG | An unmodified pointer drag held within the dwell tolerance and produced the same decoded output. Fixture `35819EA9`. [C · Mouse-only conversion, 6.625 s](evidence/v04/build9/finder/C-mouse-only.mp4) |
| Release at the center | The ring disappeared. Finder remained in front and the directory contained only its original HEIC. Fixture `591BD170`. [E · Cancel, 4.300 s](evidence/v04/build9/finder/E-center-cancel.mp4) |
| Shift-drag in macOS Dark appearance | The real Finder canvas, target highlight and receipt responded to the system appearance. The decoded PNG matched the light trials. The operator restored the original Light setting and prior foreground application. Fixture `24EBE5EA`. [Dark conversion, 5.228 s](evidence/v04/build9/finder/dark-finder.mp4) |

All three PNGs reopened as 64 × 32 images, decoded to TIFF and matched SHA-256 `9ba6b9c485a34dc9a19a1606a2f0a110da6f38ccfcb800c5b18b638568044922`. Every original matched the project fixture byte for byte. The ring and saved stills come from A. The selected-target still comes from C. [Ring](evidence/v04/build9/finder/finder-ring.png) · [PNG target](evidence/v04/build9/finder/finder-hover.png) · [Saved output](evidence/v04/build9/finder/finder-saved.png) · [Dark Finder](evidence/v04/build9/finder/finder-dark.png)

**Completion receipt.** In Finder, **Services → Show Morph Ring** followed by **2** on the PNG petal exported a generated 6000 × 4000 HEIC. The PNG decoded at 6000 × 4000 and matched SHA-256 `a72a9ff68a7378b8f6ace5c0a7ab8ea25c0a520023d84110ef4a54de7c07960c`. ScreenCaptureKit recorded the exact Morph process before the keypress. The source recording shows the first dot at 2.195 s, a descending segment at 2.245 s, the turn at 2.278 s and the rising arm at 2.312 s. The caption expands after the check completes. Fixture `EEB89B8E`. [D · Receipt in real time](evidence/v04/build9/finder/D-receipt-detail.mp4) · [Twelve source frames in reading order](evidence/v04/build9/finder/receipt-frames.jpg)

**Accessibility.** The native accessibility interface reported the three named format buttons. For PNG, the installed drag panel exposed “Save a lossless PNG. Release here to convert.” The Finder Service panel exposed “Save a lossless PNG. Shortcut 2.” The JPEG and PDF buttons exposed their own explanations and shortcut numbers 1 and 3. The correct keyboard text was available with visual tooltips both enabled and disabled. Build 8 had exposed only each format description. The field checks read native accessibility attributes. Spoken VoiceOver output remains unverified.

**Repeat the native drag.** With the installed ephemeral test app running, set `MORPH_EXPECTED_APP` to its bundle path and `MORPH_EXPECTED_EXE_SHA` to its executable hash. Run `scripts/test-finder-drag.sh native-film run` on the unlocked Mac. Use `dwell` for mouse-only activation or `cancel` for a center release. A repeat of the Shift-drag check on build 9 produced a 64 × 32 PNG from fixture `D0B9EDC7`. The three format labels were visible at 1.167 s, the three action hints matched, Finder retained focus and the HEIC bytes were unchanged. The test also guards the synthetic Finder icon and the destination's actual window number before release. The immediate cleanup did not close its Finder window. The final restoration matched this window to its recorded WindowServer ID, generated input URL and bytes, and verified one tab and empty navigation history before closing it. [Restoration check](TESTING.md)

**Cross-app batch.** With the same installed Morph running, `scripts/test-other-app-drag.sh build` followed by `scripts/test-other-app-drag.sh staged-batch` performed one native drag from the generated AppKit fixture. Morph saved 161 neighboring PNGs and the source application stayed in front. All 161 originals matched the fixture. ImageIO decoded every PNG at 64 × 32. An independent reader checked all PNG chunk checksums and decompressed each raster stream.

**Physical Desktop.** The normal **Privacy & Security → Files & Folders** view showed a Morph-labeled row. It did not expose an identifiable Desktop Folder switch bound to this installed app. The operator restored Settings and did not perform a Desktop drag in this session. Film B remains outstanding. [Desktop acceptance history](GESTURE_RESEARCH.md)

## Installed build 7

The ejected DMG installation ran on the M4 Mac with macOS 26.6.1. Each operator checked the installed executable’s SHA-256, beginning `69d071d7`, before the gesture. Finder displayed a new folder containing one generated red-and-white HEIC. ScreenCaptureKit recorded that folder’s content area and the tested Morph panel with audio disabled. The shared movies keep the recorder’s timing, including the final frame. [Installer and source identities](INSTALL_QA.md)

| Finder action | What happened on the Mac |
| --- | --- |
| Shift-drag onto PNG | The real drag followed three successful keyboard invocations on the same running copy. JPEG, PDF and PNG appeared beside the file. Releasing on PNG created `Morph test FCDFD56B.png` beside the original and left Finder frontmost. The UI case took 48.279 s. The video lasts 14.520 s and the first independently recognized frame with all three formats is at 9.587 s. [Watch the drag](evidence/v04/build7/finder/A-shift-drag.mp4) |
| Drag and dwell without a modifier | The fixture `3A85EFE5` produced the same PNG through the mouse-only route. The test moves at four points per second to keep the pointer inside the dwell tolerance. The case took 81.491 s, and the film lasts 46.000 s. [Watch the mouse-only drag](evidence/v04/build7/finder/C-mouse-only.mp4) |
| Release at the center | The observed ring dismissed, Finder retained focus and the fixture `D685D177` contained only the original HEIC. The UI case took 51.002 s. The video lasts 13.700 s with three readable formats at 11.278 s. [Watch the cancellation](evidence/v04/build7/finder/E-center-cancel.mp4) |

Both converted PNGs reopened at 64 × 32 pixels, decoded to TIFF, and matched SHA-256 `9ba6b9c485a34dc9a19a1606a2f0a110da6f38ccfcb800c5b18b638568044922`. All three originals matched the repository fixture byte for byte. The first cancellation assertion expired while XCTest was still resolving the icon. Its independent video showed the panel appearing at 10.400 s and disappearing. The corrected observer now watches through the drag’s return and the rerun passed. [Ring](evidence/v04/build7/finder/finder-ring.png) · [Selected target](evidence/v04/build7/finder/finder-hover.png) · [Expanded receipt](evidence/v04/build7/finder/finder-saved.png)

**Completion stroke.** For a slower, observable conversion the operator used a fresh build 7 process and a generated 6000 × 4000 HEIC. In Finder it invoked **Show Morph Ring**, read the displayed PNG shortcut and pressed **2**. ScreenCaptureKit recorded only this Morph process, with the filter active before the keypress. Its green dot first appears at 2.145 s in the source movie. The descending segment is visible at 2.187 s, the bend at 2.220 s, the ascending arm at 2.262 s and the finished check at 2.353 s. The caption begins expanding at 2.428 s. The downloadable detail preserves the timing of 104 captured frames. The sheet contains 12 selected source frames in reading order. For the small fixtures, A and C expose the completed check and expanding capsule, while their captures miss the earliest stroke. [Watch the stroke](evidence/v04/build7/finder/D-receipt-detail.mp4) · [Inspect the native frames](evidence/v04/build7/finder/receipt-frames.jpg)

The generated `D5159C66` output decoded at 6000 × 4000, with PNG SHA-256 `a72a9ff68a7378b8f6ace5c0a7ab8ea25c0a520023d84110ef4a54de7c07960c`. The source bytes matched, and Finder retained focus. To reproduce this conversion, run the following from the repository, then use **Show Morph Ring** on the selected file and press the key shown on the PNG petal.

```sh
sample_dir=$(mktemp -d "${TMPDIR:-/tmp}/Morph-Receipt.XXXXXXXX")
sips -z 4000 6000 tests/fixtures/red-white-64x32.heic --out "$sample_dir/Morph sample.heic"
open -R "$sample_dir/Morph sample.heic"
```

**Dark Finder.** A first trial confirmed that macOS had switched to Dark, but the ring did not appear and that trial produced no PNG. After a fresh start of the same installed app, Shift-dragging the generated fixture `FD96822C` opened all three petals on the real dark Finder canvas. PNG decoded at 64 × 32 with the same hash as A and C, and the original matched. The UI case took 54.232 s and the film lasts 15.400 s. The operator restored the previously selected **Light** setting, closed the Settings window opened for the test and restored the prior foreground app after both trials. [Dark ring](evidence/v04/build7/finder/finder-dark.png) · [Watch the dark Finder conversion](evidence/v04/build7/finder/dark-finder.mp4)

**Quick Look from the saved-file receipt.** In Finder, select the generated HEIC, invoke **Show Morph Ring** and press the number displayed beside **PNG**. On the success capsule, open **Saved file actions** and choose **Preview**. In build 7 a new window with the system accessibility subrole `Quick Look` displayed the exact saved filename, `Morph keys 6CEAD609 (2).png`. Both PNGs decoded at 64 × 32 and matched the same hash as the earlier Finder conversions. The numbered sibling resulted from repeating the conversion on the same source. The original HEIC and the first PNG kept their original bytes.

The first attempt confirmed the generated filename but could not verify dismissal through the accessibility window list. On the repeat, the operator identified the single newly visible preview window in the tested process, pressed its native close control, then sent Escape to that process and verified the window disappeared from the screen. The run exited 0, closed its generated Finder window, quit the isolated Morph instance and restored the previous foreground application. The local record is `build/evidence/v04/build7/receipt-actions/live-quicklook-window.log`. **Open** remains unverified in this trial. Apple Preview was already running as the default PNG viewer, and the operator could not establish whether its existing session contained other documents.

## Installed build 5

The M4 Mac ran the app copied from the build 5 DMG after ejection. A real Finder Shift-drag changed a generated HEIC into a 64 × 32 PNG. The output decoded, the original bytes matched, and Finder retained focus. The complete 11.425-second test and the 6.77-second filtered movie have different start and end points. The expanded detail clip uses the timing of the same conversion.

[Finder Shift-drag](evidence/v04/build5/finder/A-shift-drag.mp4) · [Check and receipt](evidence/v04/build5/finder/D-receipt-detail.mp4) · [Hover over PNG](evidence/v04/build5/finder/finder-hover.png) · [Saved output](evidence/v04/build5/finder/finder-saved.png)

The **Reveal in Finder** command worked from the installed build’s success receipt. Finder initially selected the generated HEIC. The operator invoked the **Show Morph Ring** Service, read the displayed key for PNG and pressed 2. After the new 64 × 32 PNG decoded, the operator opened **Saved file actions** and chose **Reveal in Finder**. The fixture window then reported the exact PNG as selected and Finder remained frontmost. The original HEIC bytes matched. The local run for fixture `857778DB` exited 0 and is recorded in `build/evidence/v04/build5/live/receipt-reveal.log`.

The installed build also completed an unmodified dwell drag through PNG decoding (43.151 s for the UI case; 38.153 s of captured footage). Center release dismissed the ring in a separate case (9.685 s; 4.537 s captured), preserving Finder focus and leaving only the original. The A, C and E files retain the recorder’s native timing, including the last frame.

[Mouse-only Finder conversion](evidence/v04/build5/finder/C-mouse-only.mp4) · [Cancel at center](evidence/v04/build5/finder/E-center-cancel.mp4) · [Encoded preview and settings](V04_ADVANCED_QA.md)

A second Finder Shift-drag ran with the actual macOS appearance set to Dark. The source folder and all three petals were visible over the dark Finder canvas. The PNG decoded to 64 × 32 and the source bytes were preserved. The operator restored the previously selected Light appearance, closed the Settings window opened for this trial, and restored the prior foreground app. [Dark Finder still](evidence/v04/build5/finder/finder-dark.png) · [Dark Finder conversion](evidence/v04/build5/finder/dark-finder.mp4)

The edge case actually clamped the ring at the display boundary (pointer 209,138; ring center 209,193) and decoded the PNG. The two-window test delivered only in the chosen fixture folder, and a native right-click displayed Finder’s own contextual menu. A clean installed instance received the Finder Service shortcut and the unmodified number 2; Finder stayed in front and the resulting PNG decoded. Further sequences after interacting with the workbench have separate results. A physical Desktop drag reached the installed ring, but macOS requested Desktop folder consent and the expected PNG was absent. [Desktop diagnosis](GESTURE_RESEARCH.md) · [Encoded preview and editable-slide films](V04_ADVANCED_QA.md)

The earlier comparisons and recordings below document their own builds. [Installer identities](INSTALL_QA.md) · [Current status](STATUS.md)

The comparison was run on an Apple Silicon Mac with one 1512 × 982 pt Retina display under macOS 26.6.1. Candidate images below use an actual NSPanel, SwiftUI glass and WindowServer capture. Patterned, white and dark canvases in the material tests are generated backdrops. Finder movies show a real file selection and a native drag. The five user diagrams supplied the action concept and feedback sequence. [Candidate findings](V04_VISUAL_RESEARCH.md)

| Surface or state | Inspect | Observed |
| --- | --- | --- |
| Default material | [Clear window](evidence/v04/ring/ring-transparent.png) · [White](evidence/v04/ring/ring-white.png) | Empty corners are transparent. The center leaves room for the source drag image. On white the silhouette is intentionally subtle. |
| Dark and detailed background | [Dark](evidence/v04/ring/ring-dark.png) · [Generated terrain](evidence/v04/ring/ring-terrain.png) | The label, icon and hover edge distinguish the current target. Color and spatial separation survive the patterned background. |
| Accessibility fallback | [Opaque, increased contrast](evidence/v04/ring/ring-solid.png) | The fallback gives a solid readable surface independent of the content below. Physical VoiceOver speech, older systems and multiple panels on separate displays have distinct hardware gates. |
| Multiple files and search | [Two files](evidence/v04/ring/ring-pair.png) · [Format search](evidence/v04/ring/ring-search.png) | A count replaces multiple source thumbnails. Search preserves full format names. |
| Success and partial failure | [Completed](evidence/v04/ring/ring-saved.png) · [Partial failure](evidence/v04/ring/ring-partial-failure.png) | Success has a progressive check. The partial-failure capture uses an injected error state to exercise copy and contrast; the live queue regression independently exercises actual publication failures. |
| Rendering sequence | [Native material capture](evidence/v04/ring/material-and-receipt.mp4) | The WindowServer recording uses a real conversion in a test-hosted native panel. It shows the stroke and receipt over a color field. |
| Native prototypes | [Round](evidence/v04/ring/candidate-beads.png) · [Orbit](evidence/v04/ring/candidate-orbit.png) · [Capsules](evidence/v04/ring/candidate-capsules.png) | Three separately launched Release candidates each converted the generated Finder HEIC to PNG. The original Finder-specific logs are `build/evidence/v04/ring/finder-{beads,orbit,capsules}.log`. |

The first integrated 0.4 developer image (SHA-256 beginning `44069203`) was mounted read-only, copied into a fresh temporary Applications folder, verified with deep strict codesign, ejected and then launched. A real Shift drag delivered a decoded PNG in 23.316 s for the full UI-test case, including XCTest setup and movement. An unmodified dwell completed the same route in 57.817 s, and the native context menu check passed in 10.101 s. The first shortcut movie showed the panel appearing despite its absence from XCUIApplication.windows. The driver now also checks the tested process’s actual WindowServer geometry. [Gesture findings and physical desktop limits](GESTURE_RESEARCH.md)

## Installed build 4

The final read-only DMG had SHA-256 `abb39cb1a35a6b581cefd83e3dcc54cb24f2a1e4a09de2d63b8aa7b0c9718a10`. The copies below were recorded against its ejected, installed app in memory-only QA mode. ScreenCaptureKit included the generated Finder window and Morph's ring and omitted audio. Raw log names are under `build/evidence/v04/finder/`.

| Case | Evidence and result |
| --- | --- |
| Finder drag | [A · Shift drag](evidence/v04/finder/A-shift-drag.mp4) shows the real HEIC, three formats, a PNG selection and the new Finder file. ImageIO independently decoded a 64 × 32 PNG from the final folder. The HEIC bytes were unchanged and Finder remained frontmost. |
| Pointer only | [C · Dwell](evidence/v04/finder/C-mouse-only.mp4) shows the complete unmodified drag in real time. XCTest's 4 pt/s trajectory intentionally exercises the four-point dwell tolerance. The saved PNG decoded to the same size and SHA-256 as the Shift route. |
| Hand-drawn receipt | [D · Realtime detail](evidence/v04/finder/D-receipt-detail.mp4) is a crop enlarged from A with the original timing. The [chronological frame sheet](evidence/v04/finder/receipt-frames.jpg) samples at 25 fps. Read left to right, top to bottom. The first dot, descending stroke and ascending stroke precede the caption. The completed check then moves with the expanding capsule. |
| Cancel | [E · Center release](evidence/v04/finder/E-center-cancel.mp4) shows the pointer return to the cancel zone. The case observed the actual ring, verified the generated HEIC was the folder's sole visible file, compared its original bytes and checked Finder focus. |
| Still captures | [Default](evidence/v04/finder/finder-ring.png) · [Hover](evidence/v04/finder/finder-hover.png) · [Saved output](evidence/v04/finder/finder-saved.png). These frames come from A. |
| Two Finder windows | Both fixture windows contained a file with the identical name. Only the active window's folder received the PNG. The test checked that both windows still existed and verified the inactive original. See `final-multiwindow.log`. |
| Other app and fullscreen | A separately built AppKit source offered text, a promised file, regular-window URL and fullscreen URL. The first two were rejected. Both actual URLs produced decoded PNG files. The other app retained focus throughout. A center release and immediate repeat produced one output and left no panel after completion. See `final-other-run.log` and `final-other-repeat.log`. |

The physical Desktop attempt stopped at a covered test icon. Its independent restoration check found the original application in front and zero missing or moved windows. Film B remains outstanding. The installed shortcut displayed the ring from Finder. Actual PNG selection through that shortcut on this installation, the Advanced button from that ring, a Finder edge-position conversion and review over the system’s real dark Finder appearance await an unlocked session. The still labeled **Dark** above uses a generated dark backdrop. [Desktop measurements, lock checks and reproduction](GESTURE_RESEARCH.md)

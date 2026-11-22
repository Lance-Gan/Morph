# In-place file ring on macOS

Full workbench checks and in-place checks have separate acceptance records. Test files are synthetic. The local videos use ScreenCaptureKit, without audio, filtered to the fixture’s Finder window and Morph File Actions. No user desktop capture is published.

## Baseline

The archived 0.2 baseline built on macOS 26.6.1 with Xcode 26.2 and passed all 41 tests in 106.392 seconds. The old panel accepted a warm number-key conversion at a median of 14.8 ms over twelve repetitions. The older timer begins when the already hosted workbench receives a URL. It excludes Finder dispatch.

## Native checks

The initial overlay suite checked six presentations at a physical screen corner, deduplication of a duplicate file URL, a nonactivating panel, unchanged workbench selection, single publication despite repeated activation, local image decoding, unchanged input bytes, release cancellation and rejection of mixed remote/local inputs. The timing recorded from show request through decoded targets was 22.4–95.9 ms across six presentations. This includes layout and window ordering and does not measure the entire physical gesture.

The first Finder keyboard trial selected a real 64 × 32 HEIC in Finder, invoked the new Service with Shift–Command–M, inspected its three real destinations, and clicked JPEG. Finder received a 64 × 32 JPEG beside the unchanged original (SHA-256 `73a8ebabe8f518cc29e78801928cc215941b54e988297c90a84e1e1b6e802681`). That trial also caught the Service making its own provider frontmost. Its cropped diagnostic movie is kept locally, outside the publishable evidence.

## Test tools

- `scripts/test-finder-drag.sh build` builds the independent XCTest UI runner. With the project’s app already running, `scripts/test-finder-drag.sh run` operates only on a uniquely named synthetic file. The runner exercises Finder, the shipping app, and the system drag manager as separate processes.
- `scripts/record-finder-overlay.swift` is a local QA tool for macOS 15 or newer. Run it with the exact name of a synthetic Finder window, a new output movie path, and a maximum duration. Create the adjacent `.stop` file for an early finish. Only explicitly selected windows enter the recording filter. Use the optional `--include-pointer` switch when choosing files with a keyboard.

## Finder end-to-end evidence

Both routes used the installed system Finder and the built Universal app. On the corrected keyboard run, sampling the frontmost process and Morph's titled windows every 30 ms yielded `Finder [] → Finder ["Morph File Actions"] → Finder []`. The shortcut entered the real file ring. An actual number-key event delivered to its panel saved the JPEG. The Finder window and the output stayed in place. The shared clip trims 26 seconds of stationary inspection from the middle of the raw recording. [Finder selection to JPEG](evidence/v03/finder/selection-to-jpeg.mp4) · [Actual ring](evidence/v03/finder/selection-ring.png)

A first native Finder Shift-drag repositioned the synthetic icon and produced no export. The observed global event labelled its target as Morph even with Finder frontmost. After correcting gesture detection, case D984E5DB passed the independent XCUI test. The native drag source was Finder. The HEIC was grabbed at screen point (604, 376), held with Shift, dragged southeast to the PNG lens and released. The test decoded the new file as a complete 64 × 32 PNG and compared the original bytes. The source pasteboard changed from generation 1840 to 1843 during this gesture. A further run (CE60AE70) from the installed copy, after ejecting the disk image, retained Finder focus through the entire operation. Its 8.78-second recording below shows the complete ring, the actual release, the saved capsule and the new PNG in the same Finder window. The decoded PNG SHA-256 was `9ba6b9c485a34dc9a19a1606a2f0a110da6f38ccfcb800c5b18b638568044922`. [Finder Shift-drag to PNG](evidence/v03/finder/shift-drag-to-png.mp4)

## Cross-application boundary

An independent AppKit source supplied three real drag payload types. Its ordinary-window and native fullscreen-Space file URL drags each wrote a decodable 64 × 32 PNG from a HEIC, with the source app still frontmost and the original unchanged. A plain string and a file promise supplied no local URL. Neither yielded an output. Four checks passed in 33.650 seconds. This check covers the native AppKit drag contract, including a fullscreen Space on this Mac. Other applications can decide which payload types to vend.

## Coverage and remaining hardware checks

| Scenario | Result on this Mac |
| --- | --- |
| Background startup | A cold launch of the copy installed from the ejected DMG finished in 572.6 ms, with accessory policy and no titled Morph window. The menu-bar workbench is an explicit action. |
| Hover release and repeat | An independent native drag source reported no drop operation and no file on a center release. Its next drag returned copy, delivered exactly one PNG, retained the original and left no panel after the result expired. [External drag tests](OTHER_APP_DRAG_QA.md) |
| Mixed inputs | A real PNG and JPEG offered just PDF in the standalone ring. The test rejected an inapplicable JPEG choice and decoded two distinct one-page PDFs. |
| Right-button hold | A real 800 ms secondary press on a generated Finder HEIC exposed Finder's Open, Get Info and Rename commands and file-specific Copy/Compress. Escape dismissed the menu and retained the selection. The shipping experiment can record a hold time; it does not resolve the file beneath a contextual menu or initiate conversion. [Gesture boundary](IN_PLACE_GESTURES.md) |
| Physical desktop icon | The runner located the generated desktop item at (670, 41, 64, 64). Its center could not be verified as an exposed, hittable desktop target before or after a reversible Show Desktop attempt. The guarded test skipped the drag. The window route and the fullscreen source have their own positive results. |
| Glass and assistive settings | White, dark, patterned and solid alternatives captured. Keyboard, search and VoiceOver labels exercised. See the [visual audit](LIQUID_GLASS_VISUAL_AUDIT.md) for sampling and screenshots. Actual VoiceOver speech, physical dual displays, Intel and macOS 14/15 appearance still need separate hardware or user sessions. |
| Gesture cost | On this machine, the enabled monitor consumed 0.079% and 0.090% of one CPU core in two eight-second idle samples. Disabling it consumed 0.003% and 0.005%. The low-rate fallback is restricted to button state while idle. [Implementation and measurement](IN_PLACE_GESTURES.md) |

The independent GUI runner's default XCTest interruption handler selected **Don't Allow** once during a repeat test. The recorded presenter was UserNotificationCenter. The system did not identify the permission or requesting app in the captured activity text. The test harnesses now stop on unexpected dialogs. No grant was made and no TCC setting was reset. [Incident record](OTHER_APP_DRAG_QA.md)

### Reproduce the Finder movie

On a logged-in Mac with Xcode, open the project's Release app once. The recording helper requires macOS 15 or newer and screen capture access held by the operator. The shipping app does not use screen recording for conversion. Run these commands from the repository root. Tests stop if an unexpected dialog blocks input.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
mkdir -p build/evidence/v03
xcrun swiftc -swift-version 6 -parse-as-library scripts/record-finder-overlay.swift -o build/evidence/v03/record
touch build/evidence/v03/record-drag.enabled
scripts/test-finder-drag.sh build
scripts/test-finder-drag.sh run
```

The test creates a uniquely named HEIC, verifies the PNG with ImageIO and retains a movie named `finder-drag-<fixture ID>.mp4` under `build/evidence/v03/`. To test a separately installed copy, set `MORPH_EXPECTED_APP` to that application's absolute path and start that copy before running the test. The fixture window must be visible throughout the gesture.

In the 8.78-second installed Finder recording, the pointer had left the source by 3.46 s and the first captured frame with all three labeled targets was at 3.96 s (about 0.50 s between those observations). The PNG target shows hover feedback at approximately 4.47 s. This includes the XCTest drag trajectory, Finder's drag threshold and the recorder's 150 ms window-filter refresh. The in-process measurements above isolate setup and format inspection.

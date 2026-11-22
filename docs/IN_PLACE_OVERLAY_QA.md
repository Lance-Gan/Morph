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

A first native Finder Shift-drag repositioned the synthetic icon and produced no export. The observed global event labelled its target as Morph even with Finder frontmost. After correcting gesture detection, case D984E5DB passed the independent XCUI test. The native drag source was Finder. The HEIC was grabbed at screen point (604, 376), held with Shift, dragged southeast to the PNG lens and released. The test decoded the new file as a complete 64 × 32 PNG and compared the original bytes. The source pasteboard changed from generation 1840 to 1843 during this gesture. The disk output assertion and a recording of the native drop are independent evidence. [Finder Shift-drag to PNG](evidence/v03/finder/shift-drag-to-png.mp4)

## Cross-application boundary

An independent AppKit source supplied three real drag payload types. Its ordinary-window and native fullscreen-Space file URL drags each wrote a decodable 64 × 32 PNG from a HEIC, with the source app still frontmost and the original unchanged. A plain string and a file promise supplied no local URL. Neither yielded an output. Four checks passed in 33.650 seconds. This check covers the native AppKit drag contract, including a fullscreen Space on this Mac. Other applications can decide which payload types to vend.

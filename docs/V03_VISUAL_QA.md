# Native in-place visual verification

**PASS on macOS 26.6.1 (25G76), Apple silicon, Xcode 26.2 (17C52), macOS 26.2 SDK.** The app target deploys to macOS 14. The four targeted tests ran on the logged-in Mac using its WindowServer and ScreenCaptureKit. The test window never requests frontmost application activation.

```sh
mkdir -p build/evidence/v03-glass
MORPH_INPLACE_CAPTURE_DIR="$PWD/build/evidence/v03-glass" \
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
caffeinate -du swift test --scratch-path /private/tmp/MorphGlass03-live --filter InPlaceLensTests
```

The capture test creates a new UUID-named folder on each run. It generates a small original PNG, writes a real single-page PDF, obtains the engines' common targets, displays a real thumbnail and converts a copy to JPEG. The recorded native click goes directly to this process's nonactivating NSPanel. Search results are filtered to JPEG, the row receives a mouse-down/up pair, ConversionEngine writes and validates a new JPEG, and the name of the delivered copy appears in the capsule.

| Check | Result |
| --- | --- |
| Transparent window | ScreenCaptureKit captured this process's window by window number. Its corner pixel had alpha below 0.01. The wallpaper inputs for the other shots are generated within the same app-owned scene. |
| Target geometry | Zero to eight mock candidates exercised. Every visible button center and inner offsets hit its own shape. The center and outer corner have no conversion target. For overflow the final slot is reserved for More and cannot emit an unrelated drop. |
| Arrow navigation | One to six items were each reachable by arrows from the center through neighboring targets. |
| Filter and execution | Names, extensions, capitalization, a leading/trailing space, empty matches and preserved order passed. A targeted AppKit mouse click on the actual filtered row triggered a verified JPEG write. |
| Appearance | 1020 × 740 px captures include light, pure white, dark, striped, opaque, transparent, list, multi-file and success states. Source-file-only rendering and local contrast results are in the [visual audit](LIQUID_GLASS_VISUAL_AUDIT.md). |
| Final logged run | 2026-11-22 15:24:05 CST (UTC+8), exit 0. Four tests, zero failures, 8.174 seconds. Full local log at `build/evidence/v03-glass/click-final.log`. |
| Native video | ScreenCaptureKit recorded a 3.50-second H.264 video with no audio. A final-frame check shows the saved JPEG filename. This recording drives view states and clicks the actual result row. The Finder/desktop path has its own test record. [View recording](evidence/v03/in-place/in-place-material.mp4) |
| Display timing | CADisplayLink observed 410 callback intervals during the recorded interaction, median 8.33 ms, P95 9.99 ms and maximum 36.45 ms. A previous equivalent measurement produced 8.34 ms, 12.97 ms and 38.14 ms. The maximum exceeded a 16.67 ms frame interval. Refresh callbacks do not measure GPU presentation or the delay from a real Finder gesture. |

The opaque capture injects the exact production material policy used for Reduce Transparency and Increase Contrast. System settings were left as the user had configured them. Actual toggling of those OS settings, a spoken VoiceOver walkthrough, physical multi-display behavior and macOS 14/15 visual rendering remain **NOT_TESTED_ON_MAC** for this visual run. Reduce Motion is read from SwiftUI and disables spread and magnification. [Separate Finder/desktop integration evidence](IN_PLACE_OVERLAY_QA.md)

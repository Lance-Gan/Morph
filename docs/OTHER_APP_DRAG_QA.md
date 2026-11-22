# File drags from another application and full screen

On 22 November 2026 a small, separate AppKit sender ran in front of the local Morph development app. It began genuine NSDraggingSession drags with NSURL, NSString and NSFilePromiseProvider sources. Xcode's macOS UI test held Shift, dragged toward the southeast PNG target and released. The sender has its own bundle identifier and no dependency on Morph. It displayed only a synthetic 64 × 32 HEIC from the repository. There was no Finder selection or Morph main-window handoff.

| AppKit source | Native space | Advertised file URL | Source drop result | On-disk verification |
| --- | --- | --- | --- | --- |
| NSString | Ordinary window | No | None | No PNG was written. The source kept focus. |
| NSFilePromiseProvider | Ordinary window | No | None | No PNG was written and the promise did not materialize a file. The source kept focus. |
| File NSURL | Ordinary window | Yes | Copy | ImageIO opened Sample.png as a complete 64 × 32 PNG. Original bytes matched the input fixture. The source kept focus. |
| File NSURL | Native full-screen Space | Yes | Copy | The app recorded windowDidEnterFullScreen before the gesture. ImageIO opened the distinct Sample (2).png as a 64 × 32 PNG. Original bytes matched. The source kept focus. |

The four cases passed in one independent XCTest, exit 0, 33.650 seconds on macOS 26.6.1, Apple silicon. A direct transient window-presence probe had no accessibility samples on this machine. The rejection rows establish the advertised types, unchanged file system and native drag results. They cannot measure any sub-frame flash. The full-screen result applies to this AppKit sender on the attached display. It does not establish compatibility with every app or protected content.

From the repository root, leave this checkout's built Morph.app running with Shift drag enabled. Run each command in order. The runner limits drags to the center of its own labelled test window, creates a fresh temporary fixture directory and closes its source app at the end.

```sh
scripts/test-other-app-drag.sh build
scripts/test-other-app-drag.sh run
```

Local build and execution logs for this pass are `build/evidence/v03-other-app/build4.log` and `build/evidence/v03-other-app/run1.log`. The test runner and sender build under the system temporary directory. No installation, screen capture, system preference change, paid component or new permission grant is needed. [Finder integration evidence](IN_PLACE_OVERLAY_QA.md) · [Independent sender and test](../tests/OtherAppDragUI)

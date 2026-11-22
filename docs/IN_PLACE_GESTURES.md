# In-place file gestures

## Using the drag ring

1. Start Morph. In Finder, select one or more images that share an output format, for example two JPEGs.
2. Start dragging the files and press Shift. You can also hold Shift before you start dragging. Once the ring appears you can release Shift and continue dragging.
3. Move onto the desired format and release the mouse there. A drop on PNG creates converted copies. The source selection stays in Finder. Dropping in the center or away from a format performs no Morph conversion.

The workflow settings let you change the drag modifier to Option or turn off the drag ring. An external app can also participate when it starts an actual drag with existing local file URLs. For example, some library apps provide only thumbnails or promised exports. Those payloads cannot open the ring. A mounted volume may be represented by a local file URL, and the conversion engine still checks the actual file and destination.

## Implementation

The menu-bar app installs a passive AppKit primary-button monitor for down, drag and up. With the gesture enabled, a low-frequency timer also checks for a missed primary press in the combined session button state. While idle that timer checks the button alone. A primary press records the source process, pointer location and ownership count of the named drag pasteboard. During a hold Morph samples at 30 Hz and considers the modifier flags attached to recent native mouse events. It inspects file URL items only after movement of at least six points, a new drag pasteboard ownership count, and the chosen modifier. Source process identity must continue to match the frontmost app. Turning the drag gesture off removes its monitor and timers. [Apple event monitors](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/MonitoringEvents/MonitoringEvents.html) · [Pasteboard ownership](https://developer.apple.com/documentation/appkit/nspasteboard/changecount) · [Pasteboard access behavior](https://developer.apple.com/documentation/appkit/nspasteboard/accessbehavior-swift.enum)

An eligible payload must have a local file URL for every item. The callback receives the ordered URLs and an AppKit screen point. It fires at most once per press. The source app keeps control of the drag. The overlay is responsible for checking the actual AppKit dragging session, its copy permission, the final file URLs and the chosen format before enqueuing a conversion. [Apple dragging destinations](https://developer.apple.com/documentation/appkit/nsdraggingdestination)

Mouse release, an additional pressed button, a change of foreground process or a replacement drag pasteboard ends the observation. A genuine destination update can extend the ring while the pointer stays still. An unconfirmed ring expires after 15 seconds without a destination update. A destination that received the drag can also get AppKit's end notification when the source cancels with Escape or the drop finishes elsewhere. An observer which has never received the drag has no authoritative session-end notification. No global keyboard listener is installed. [Current button state](https://developer.apple.com/documentation/appkit/nsevent/pressedmousebuttons) · [Drag end notification](https://developer.apple.com/documentation/appkit/nsdraggingdestination/draggingended(_:))

## Secondary-button experiment

The right-hold observer ships off and has an independent setting. With it enabled, a Finder secondary-button hold of at least 650 ms within five points reports an observation. Morph stores the last observation time for diagnosis. The observer never queries Finder selection, changes the system event, closes the Finder menu or launches a conversion. Ordinary secondary clicks and Control-click continue to use Finder's native menu. The drag gesture and the experiment request no Accessibility, Input Monitoring or Automation grant. [Apple global monitor behavior](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/MonitoringEvents/MonitoringEvents.html)

## Source review

| Reference | Relevant behavior | Morph decision |
| --- | --- | --- |
| Swivel | Arms on external primary mouse-down and polls button, drag pasteboard generation and modifier state. Its drag watcher treats a modifier already down at drag start as selection intent. | Use a fresh pasteboard generation and explicit file URLs. Support the modifier being held before movement for users of alternative input devices. [DragWatcher.swift](https://github.com/jonathanlotan/Swivel/blob/main/Converter/App/ShiftDrag/DragWatcher.swift) · [MIT license](https://github.com/jonathanlotan/Swivel/blob/main/LICENSE) |
| FileToX | Uses event target PID, generation checks, local URL validation and a timer for missed mouse-up delivery. Its configurable shortcuts also consume keyboard state. | Use the source PID and a release check. Observe mouse events and sample the chosen modifier during a hold. [GlobalDragMonitor.swift](https://github.com/mabyko/FileToX/blob/main/Sources/Platform/GlobalDragMonitor.swift) · [DragPasteboardGate.swift](https://github.com/mabyko/FileToX/blob/main/Sources/Platform/DragPasteboardGate.swift) · [MIT license](https://github.com/mabyko/FileToX/blob/main/LICENSE) |

The implementation adds no third-party code, dependencies or cost.

## Validation

On November 22, 2026, the focused suite passed on macOS 26.6.1, arm64, using Xcode 26.2. The final command exited 0 with six tests and zero failures. They exercise the modifier in either order, multiple simultaneous buttons, a change of source, stale and mixed pasteboards, one presentation per gesture, cancellation timeout, the right-hold threshold and independent observer installation/removal. A mixed-payload regression exposed Foundation preserving an encoded null character in a file URL; validation now rejects that representation before interpreting the URL. The test writes a unique AppKit pasteboard and installs real observers. No input is sent to another application.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test \
  --scratch-path build/media03-swift --filter InPlaceGestureTests -Xswiftc -warnings-as-errors
```

The focused test log is at `build/evidence/p0-gesture-tests.log`. A separate physical Finder trial exposed a missed press. The global mouse-down callback arrived with Morph's own PID in its copied event even though Finder was frontmost. The first implementation discarded it before recording the drag pasteboard generation. Video of trial 5071A036 showed the HEIC moving without a ring. The corrected build armed from the primary press, observed a fresh pasteboard generation and presented the selection. Trial D984E5DB used the system drag manager to drag a 64 × 32 HEIC onto PNG, independently decoded the new file and compared the original bytes unchanged. One UI test passed in 8.960 seconds. Local evidence is in `build/evidence/v03/gesture-diagnostic.log`, `drag-live-2.log` and `finder-drag-D984E5DB.mp4`. The source resolver now falls back to the frontmost app when a global mouse callback claims the listener's own PID. See the [overlay test record](IN_PLACE_OVERLAY_QA.md) for subsequent checks and coverage.

For a developer's opt-in Finder reproduction, launch the Morph executable with `MORPH_GESTURE_QA=1` and capture its standard error. Messages prefixed with `[MorphGesture]` report observer installation, coarse source category, button state, whether the selected modifier is present, drag pasteboard generation, file-type presence and presentation. The diagnostic omits filenames, URLs, coordinates, raw key codes and typed content. Normal launches emit no gesture diagnostics.

## Idle cost

A separate windowless arm64 Release-optimized probe measured the gesture observer during four alternating eight-second intervals. The probe hosted the production observation logic and suppressed payload decoding. It used the process's user and system CPU time from `getrusage`, divided by elapsed monotonic time. With drag disabled it consumed 0.003% and 0.005% of one core; with drag enabled, including the 125 ms recovery timer, it consumed 0.079% and 0.090%. This measures the observer in a short local run. It does not estimate whole-app energy use or battery life.

The disabled setting removes both the primary event monitor and recovery timer. Right-hold uses its own optional monitor and samples a hold only after a secondary press. Termination removes all observers and timers. Local harness, build sources and timings are in `build/evidence/v03/gesture-probe/`.

# Pointer-relative motion

Decision for 0.4, based on the recoverable 0.3 commit `20775ef`. Preserve the file inspection and queue boundary. Keep the selected destination at a fixed hit location while its glass approaches. A completed queue item with published outputs starts one continuous two-segment stroke. The receipt expands after the stroke finishes. The converter and its accessibility announcement proceed independently of animation. Each new invocation owns a new visual identity. Reduced Motion uses the final positions, check and text immediately.

| Transition | Timing in the shipping view | Input and feedback |
|---|---|---|
| Idle → invoked | 220 ms spring, bounce 0.05 | The native drop view uses final target coordinates from the first event. The user's Finder drag image remains visible. |
| Hover → selection | 100 ms ease-out for focus, 150 ms for collapse | The capsule highlights under the pointer. Returning to the center and releasing cancels before submission. |
| Processing | Driven by the queue and the count of published outputs | A single active job controls this receipt. Partial success shows the actual count and error. |
| Verified success → check | 240 ms on a continuous Bézier timing curve | Stroke trim draws the short downstroke and then the longer upstroke. The join is continuous. |
| Complete check → filename | 170 ms ease-out, started from animation completion | The receipt reveals the filename and action menu. It remains available while hovered or while the menu is tracking. |
| Dismiss or invoke again | Six-second receipt timeout after interaction ends | A fresh session invalidates old completion callbacks and timers. A new file can be selected immediately. |

These parameters live together in `RingMotion` in `Sources/MorphApp/InPlaceRingView.swift`. Reduced Motion shows the final check and receipt immediately. Three native renderers exercised the same input path. The capsule shipped because longer names remained readable and the clear areas left the file visible. [Candidate comparison](V04_VISUAL_RESEARCH.md) · [Receipt from the installed Finder workflow](evidence/v04/finder/D-receipt-detail.mp4) · [Frame sheet](evidence/v04/finder/receipt-frames.jpg)

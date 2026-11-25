# Morph for macOS

Morph is an English-language Swift 6 application with an AppKit lifecycle and SwiftUI controls. The Xcode app target and Swift package use the same source tree. The deployment target is macOS 14.

| Component | Responsibility |
| --- | --- |
| AppDelegate and FinderFiles | Receive file URLs from Finder Services, Open With, the menu-bar drop target, file picker and panel. Pasteboard parsing accepts local file URLs. The status button reopens the window. |
| ConversionWindow and PanelPlacement | Anchor the floating window near the pointer and clamp it to the current screen’s visible frame. Route Escape within this window and respect native sheets. |
| PanelView and PetalMenu | Present real capabilities, a native thumbnail, directional selection, Quick Look and progressive disclosure. Use system glass on macOS 26 and a native material on earlier systems. |
| PanelModel and WorkflowView | Detect shared capabilities off the main thread, snapshot each job’s settings, serialize conversions and update queue progress. Handle cancellation and explicit recovery. |
| WorkflowStore and WorkflowReceipt | Persist local settings, recent activity and verified output identities. One process owns the journal. An interrupted job checks its receipt before retrying. |
| InPlaceGestureMonitor and FinderOverlayShortcut | Observe eligible external file drags, optional dwell and Finder-only shortcut. AppDelegate suspends observation while the display or login session is inactive. |
| InPlaceOverlay and FileInspectorController | User gestures present a nonactivating AppKit panel in the source Space. SwiftUI receives the decoded scope and available operations. An explicit secondary action opens the independent inspector. |
| MediaEngine and MediaRecipe | Plan each output of an ordered merge, extraction or page export. The queue advances a persisted output cursor only after publication. The preview decodes a temporary file encoded by the same writer. |
| PresentationEditor and DeckDraft | Review and edit titles for a single input, render a real temporary PowerPoint and remove it when the request ends. Visual Copy exports page images and reports its editing limits. |
| ConversionEngine | Inspect and decode still images or a single PDF page. Apply orientation, render and verify the encoded raster or single-page PDF. |
| ContentEngine | Independently extract document structure with PDFKit, Vision or the Word package reader. Generate Markdown, OPML and editable Open XML presentation objects. |
| LocalFileIO | Read local regular files with bounded read-only descriptors. Stage output on the target volume, reopen it through the relevant validator and publish via an exclusive atomic rename. |

A file selection and a queued job have separate lifetimes. The panel can accept a new selection while a conversion runs. Closing the window keeps the worker alive. Quitting requests cancellation and lets the current stage clean up. Jobs can retain paths in the private Application Support journal. No conversion requires a network service. [Queue and recovery](WORKFLOW.md) · [Content model and bounds](CONTENT_CONVERSION.md)

# Changelog

## 0.4.0 · Build 10

* If a batch saves one file and then fails, its first warning includes the saved count, the failing filename and the reason. Activity’s **Retry remaining** resumes with the next unsaved file.
* The local development build now keeps a verified, signed application outside temporary Xcode storage. [Installation](docs/INSTALL_QA.md)

## 0.4.0 · Builds 8 and 9

* The ring describes how to act on each format. A drag offers “Release here to convert.” A Finder keyboard invocation announces the number for that format. Build 9 keeps that information available to accessibility clients when visual hints are turned off.
* With Reduce Motion enabled, a completed export immediately shows its check and filename. The saved-file menu can copy a batch of published file URLs together. [Interaction evidence](docs/V04_VISUAL_QA.md)

## 0.4.0 · Build 7

* During a file drag, the floating ring lets AppKit direct drag events to its panel while Finder keeps foreground focus. After the drop, the progress and saved-file receipt stay passive.

## 0.4.0 · Build 6

* Repeated Finder Services invocations now wait for Finder to regain keyboard focus. The comma shortcut accepts both half-width and full-width punctuation.
* A batch that exceeds the advanced recipe limit can still drop onto any eligible quick format. Ring search accepts preset names and filename extensions.
* A saved JPEG resize recipe works on JPEG inputs. Replacing a pinned recipe keeps it in the same position.
* DOCX conversion retains paragraphs and table data wrapped in Word content controls, including editable table cells in PowerPoint.

## 0.4.0 · Build 5 candidate

* Changing a PowerPoint from Studio to Paper keeps reviewed slide titles and regenerates the preview with the selected style.
* The ring, workbench and inspector share the selection's supported advanced actions. A long PDF retains page export and extraction when it exceeds the OCR limit.
* Invalid image dimensions and page ranges show their correction beside the disabled Preview and Export controls. A corrected recipe makes the actions available again.

## 0.4.0 · Build 4 · Reviewed development image

* Pointer-relative glass controls, a quiet cancel center and a two-stroke success gesture that becomes an actionable receipt.
* An optional drag-and-pause gesture, configurable Finder shortcut, pinned image presets and ordered ring actions.
* An in-place file inspector for ordered PDF merges, selecting and splitting pages, image sizing, JPEG quality, encoded previews and local text recognition.
* Hybrid-page OCR, document reading-order improvements, editable slide planning and page-image export. Release acceptance and remaining hardware coverage are tracked in [Status](docs/STATUS.md).

## 0.3.0 — In-place file conversion

November 22, 2026 · Build 3 · Private development

- Morph starts in the menu bar. Hold Shift while dragging local files to open a ring beside the pointer. Drop on a compatible format to queue a conversion. Options offers an alternative Option modifier and an optional login item.
- Added **Show Morph Ring**, a Finder Service with a suggested **⇧⌘M** shortcut. **⌃⌘M** offers a second Finder entry while Morph is running, using an explicit Automation request for the selected files. The existing **Convert with Morph** Service still opens the full workbench. [Keyboard entries](docs/FINDER_SHORTCUT.md)
- Added a nonactivating ring with labeled targets, directional keyboard navigation, a searchable overflow list for larger format sets, and nearby progress and result messages. The ring shares the existing conversion queue, destination, settings and collision-safe delivery.
- Added an independently switchable Finder right-hold diagnostic. A stationary hold records its time. Finder continues to handle its context menu. [Gesture implementation and tests](docs/IN_PLACE_GESTURES.md)
- Documented the input and window choices, the public APIs used, the interaction references and separate runtime checks. [In-place research](docs/IN_PLACE_OVERLAY_RESEARCH.md) · [Verification ledger](docs/TESTING.md)

## 0.2.0 — Local development build

November 22, 2026 · Build 2

### Finder and format selection

- Added an English petal menu around the selected file’s thumbnail. Click a target, press its number, use the arrow keys and Return, or drag from the center. Releasing over the center cancels the drag.
- Added **Preview** for Quick Look and **More** for the complete compatible list, format descriptions and conversion options. Favorites and recent compatible formats affect the visible order.
- Added file drops onto the menu bar icon, menu commands for Activity and window access, and a service named **Convert with Morph**. The interface uses English labels and native system typography.
- Added native Liquid Glass on macOS 26, a Material fallback, reduced-motion behavior, opaque high-contrast controls, accessibility labels and status announcements. [Interaction design and Mac screenshots](docs/UX_RESEARCH.md)

### Workflow and formats

- Added a serial batch queue, per-job progress, pause, cancel, retry, history, destination folders, JPEG quality, favorites and named presets.
- Added a local workflow journal and file delivery receipts for recovery after interruption. Retries continue from the first unsaved input. Jobs retain the destination and export settings chosen at submission. [Workflow guide](docs/WORKFLOW.md)
- Added PDF and DOCX export to editable PowerPoint, Markdown and OPML. Vision recognizes scanned PDF pages locally. PowerPoint export previews a document outline and supports two presentation styles and densities.
- Preserved editable text, supported tables, local pictures and supported Word bar and line charts with their data. The extraction and rendering guide lists format limits and cases that need manual review. [Document conversion guide](docs/CONTENT_CONVERSION.md)

### Packaging and verification

- Added universal development packaging, installation and removal instructions, window-only screenshots and a reproducible Finder output check.
- Added tests for document extraction, editable deck structure, workflow recovery, native pointer and keyboard input, screen-edge placement and sustained batches. [Verification record](docs/TESTING.md)

## 0.1 — Native conversion baseline

November 22, 2026 · Build 1

- Introduced the native Mac app, menu bar entry, compact format chooser, Finder service, file drops, Open With integration and local sample.
- Added PNG, JPEG, HEIC and single-page PDF conversions. The engine reads originals, reopens staged outputs and publishes verified copies with collision-safe names.
- Verified the first Finder-to-output round trips, including two HEIC files converted to JPEG and a JPEG converted to PDF. The baseline passed 19 tests on the development Mac. [Baseline verification](docs/TESTING.md)

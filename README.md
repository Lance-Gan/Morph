# Morph — Smart File Transformer

Morph converts files **right in Finder**. Drag a HEIC photo, hold **Shift**, and drop it on **PNG** in the glass ring beside your pointer. Finder stays in front. The converted copy appears beside the original.

[![Morph in 12 seconds. A Finder drag opens the format ring and saves a PNG, followed by an encoded JPEG preview and an editable slide outline.](docs/showcase/morph-in-12-seconds.gif)](docs/showcase/morph-in-12-seconds.mp4)

[Download the 12-second film (MP4)](docs/showcase/morph-in-12-seconds.mp4?raw=1) · [View a still](docs/showcase/ring-light.png) · [Build and run](#build-and-run)

## Try it on one file

1. Open Morph once. Its menu bar icon stays available after you close the window.
2. In a writable Finder folder, drag a file such as `Coast.heic`, hold **Shift**, and release over **PNG**. On a batch, the ring offers the formats all selected files can use.
3. A check draws after Morph verifies the output, then the saved filename appears. Look for `Coast.png` beside the HEIC. If that name exists, Morph writes `Coast (2).png` or the next available name.

Prefer the keyboard? Select a file and press **⇧⌘M** or choose **Finder → Services → Show Morph Ring**. A displayed number chooses a format, **,** opens **Advanced**, and **Esc** dismisses the ring. For mouse-only use, enable **Open after a pause during a file drag** in Morph’s **Activity → Options**, then pause during a drag to reveal the petals. Releasing over the center cancels.

| Light appearance | Dark appearance |
| --- | --- |
| [![A dragged HEIC with the PNG petal highlighted in a light Finder window](docs/showcase/ring-light.png)](docs/showcase/ring-light.png) | [![The same PNG target in a dark Finder window](docs/showcase/ring-dark.png)](docs/showcase/ring-dark.png) |

## What you can make

| Start with | What Morph can do |
| --- | --- |
| **Photos and still images** | Convert PNG to JPEG or PDF, JPEG to PNG or PDF, and supported still HEIC, TIFF, GIF and WebP to JPEG, PNG or PDF. Set the longest edge and JPEG quality, compare the actual encoded result, and pin a preset for future files. |
| **PDFs and pages** | Enter `4, 1–2` to export those pages in that order as PNGs, JPEGs or separate PDFs. Extract the ordered pages into one PDF, or combine images and PDFs into a handout. |
| **Scans and screenshots** | Choose **Advanced → Copy text → Copy recognized text**, then paste into another app. Apple Vision recognizes text on your Mac. |
| **Word documents and PDFs** | Export Markdown, an OPML outline or a PowerPoint deck. **Faithful** reflows supported content into editable slide elements. **Presentation** selects passages for a slide outline you can revise. For a PDF, **Visual Copy** places a page image on each slide. |

### See the actual outputs

| JPEG preview | Editable PowerPoint |
| --- | --- |
| [![Morph showing the original landscape and its resized, encoded JPEG side by side](docs/showcase/encoded-preview.png)](docs/showcase/encoded-preview.png) | [![The slide outline with an editable title field in the file actions panel](docs/showcase/slide-outline.png)](docs/showcase/slide-outline.png) |
| The 1,440 × 860 source became a **640 × 382 JPEG, 23,841 bytes**. [Watch the comparison](docs/showcase/encoded-preview.mp4). | The exported deck contains **five slides**. Open the sample and edit the first title, “Coastal field briefing.” [Download the PowerPoint](docs/showcase/coastal-field-briefing.pptx?raw=1). |

### Watch a single action

| Recording | What to look for |
| --- | --- |
| [Shift-drag in Finder](docs/showcase/finder-shift-drag.mp4) · [Dark appearance](docs/showcase/finder-dark.mp4) | The ring opens over the selection. Releasing on PNG creates a neighboring file. |
| [Mouse-only drag](docs/showcase/mouse-only.mp4) · [Cancel at the center](docs/showcase/center-cancel.mp4) | A pause opens the ring. The release position chooses the action. |
| [Successful save](docs/showcase/saved-receipt.mp4) · [Read-access recovery](docs/showcase/read-access-recovery.mp4) | Watch the two-stroke check and filename expand, or follow a real read failure through to a successful retry. |
| [Finder keyboard export](docs/showcase/finder-keyboard-export.mp4) | Open the inspector, preview the JPEG, and save it while Finder stays in front. [Inspect the saved JPEG](docs/showcase/finder-export.jpg). |
| [Editable slide export](docs/showcase/editable-slides.mp4) | Edit a title, change the slide style, preview the deck, and export it. |

The footage uses generated sample documents in the installed v0.4 app. The primary Finder drag and read-access recovery are from Build 11. The other recordings are from Build 10. The gallery’s slide-outline still is from Build 9.

## Build and run

Morph 0.4.0 targets **macOS 14 or later**. It uses native Liquid Glass on macOS 26 and system materials on earlier supported versions. The v0.4 source is on the **codex/v0.4-premium-interaction** branch. With full Xcode and the macOS 26 SDK installed, run these commands in Terminal. The recorded build used Xcode 26.2.

```sh
git clone --branch codex/v0.4-premium-interaction --single-branch https://github.com/Lance-Gan/Morph.git
cd Morph
./scripts/build.sh
open build/Morph.app
```

If you already have the **0.4.0 Build 11 development DMG**, drag **Morph** to **Applications**, eject the disk image, and open the app. The developer build is ad-hoc signed. If macOS blocks a transferred copy, build from source on your Mac. [v0.4 source](https://github.com/Lance-Gan/Morph/tree/codex/v0.4-premium-interaction) · [Build 11 identity and checksum](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/INSTALL_QA.md)

## File safety and field coverage

Morph reads the originals, stages each export on the destination volume, and validates it before publishing a new filename. The Activity window lets you pause a batch or retry remaining files after an interruption. Conversion, text recognition and slide preparation run locally.

The Build 11 acceptance record covers a real Finder export and 90 Release tests on an M4, both natively and under Rosetta. A physical Desktop trial reached the ring but did not produce a verified output after macOS requested folder access. Right-button hold is a diagnostic prototype. For mouse-only conversion, use the drag-and-pause option. Physical Intel Macs, a Mac running macOS 14, two physical displays, and spoken VoiceOver feedback still need field verification. [Acceptance record](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/STATUS.md)

[Full v0.4 user guide and shortcuts](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/README.md) · [Detailed conversion matrix](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/CONVERSION_MATRIX.md) · [Document and slide fidelity](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/CONTENT_CONVERSION.md)

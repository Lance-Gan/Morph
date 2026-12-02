# Morph

**Convert files right where you found them.** Morph is a native macOS menu bar app. Drag a photo in Finder, hold **Shift**, and release over **PNG** in the glass ring at your pointer. A new copy appears beside the original. Your browser and Morph’s main window can stay closed.

**[Watch demo · 36 seconds](docs/showcase/film/WATCH.md)**　·　[Features](#features)　·　[Installation](#installation)　·　[Download for Mac](downloads/Morph-0.4.0-Build-11.zip?raw=1)

[![Morph’s app icon and an actual Finder selection with the PNG petal under the pointer. Change formats. Stay in Finder. Play the product film.](docs/showcase/film/product-film-poster.jpg)](docs/showcase/film/WATCH.md)

**Morph 0.4.0 · Build 11**　 Native SwiftUI and AppKit · macOS 14 or later

## Features

### A format ring in Finder

Select one file or a batch. Morph offers the formats the selection can use. In this five-second recording, a HEIC becomes a PNG in the same Finder folder. If `Coast.png` already exists, the next copy becomes `Coast (2).png`.

[![Build 11 in real time. Dragging the HEIC opens three format petals. Releasing on PNG draws the saved receipt and a new file appears beside the source.](docs/showcase/film/finder-conversion.gif)](docs/showcase/finder-shift-drag.mp4?raw=1)

- **With a mouse alone** — Open Morph once, then choose **Activity → Options → Open after a pause during a file drag**. Hold the primary button, drag the file a short distance (at least 18 points), and pause for about **0.6 seconds**. Keep holding until the ring opens, then release over a format. [Watch the mouse-only gesture](docs/showcase/hold-to-convert.gif) · [See the setting](docs/showcase/finder-options.png).
- **With a modifier** — Shift-drag works with the default settings. You can choose Option instead. Drag the file back to the center and release to cancel. [Watch the center cancel](docs/showcase/center-cancel.mp4?raw=1).
- **With the keyboard** — Select a file and press **⇧⌘M**, or choose **Finder → Services → Show Morph Ring**. A displayed number chooses a target, **,** opens **Advanced**, and **Esc** dismisses the ring. [Watch a keyboard export](docs/showcase/keyboard-to-jpeg.gif).

### The moment a file is saved

The petal highlights as the file moves over it. After Morph verifies and saves the result, a check draws in two strokes. The receipt then expands to show the filename. Its **…** menu lets you preview, reveal or copy the output.

[![Close-up of the recorded success check drawing in two strokes, followed by the expanding filename. Shown at half speed.](docs/showcase/film/success-feedback.gif)](docs/showcase/saved-receipt.mp4?raw=1)

The detail above is at **half speed**. [Watch the original timing](docs/showcase/saved-receipt.mp4?raw=1).

<details>
<summary>See the glass petals in Light and Dark appearance</summary>

Morph uses native Liquid Glass on macOS 26 and system materials on earlier supported versions. These two installed-app captures show the pointer over PNG in Finder.

![Actual light and dark Finder captures with the same PNG petal highlighted](docs/showcase/film/glass-in-finder.jpg)

</details>

### Inspect the file you will actually get

Drop a selection on **Advanced** to open its inspector. In **Convert images**, set the longest edge and JPEG quality, then choose **Preview result**. Morph encodes the file and shows the source and result side by side. Here a **1,440 × 860** image becomes a **640 × 382 JPEG of 23,841 bytes**. [Watch the export preview](docs/showcase/encoded-preview.mp4?raw=1).

[![The actual image inspector comparing the source landscape with the resized JPEG and reporting encoded dimensions and size](docs/showcase/encoded-preview.png)](docs/showcase/encoded-preview.png)

- **Prepare a batch.** Select several photos and apply a common format in one drag. Use **Save and pin** for a recurring size, quality and destination. Your next compatible ring can offer “Client JPEG.” [See the pinned preset](docs/showcase/pinned-image-preset.png).
- **Assemble a handout.** Select photos, PDFs or both, choose **Combine PDF**, and set their page order. For an image-only handout, choose original size, A4 or US Letter.
- **Take only the pages you need.** In **Export pages**, enter `3, 1` and choose PNG to save two page images in that order. **Extract PDF** puts those same pages into one PDF. [See the exported pages](docs/showcase/film/pdf-pages.jpg).
- **Copy words out of a scan.** Choose **Copy text → Copy recognized text**, then paste into your notes. Apple Vision reads eligible images and scanned PDF pages on your Mac.

### From a document to editable slides

Select a DOCX or eligible PDF and open **Advanced → Create slides**. **Faithful** reflows supported text, tables, charts and pictures into slide objects. **Presentation** uses deterministic local rules to select source passages for a shorter deck. You can edit the outline and preview the PowerPoint before export. **Visual Copy** places each PDF page on a slide as one image. Its text and cells are part of that image.

The sample’s second slide contains a native table and its fourth contains a native chart. Download the five-slide deck and try changing a cell or a chart value. [Watch the title edit](docs/showcase/edit-a-slide.gif) · [Download the editable PowerPoint](docs/showcase/coastal-field-briefing.pptx?raw=1).

[![Pages rendered from the exported PowerPoint itself. Slide 2 contains the salinity table and slide 4 shows its editable measurement chart.](docs/showcase/film/powerpoint-objects.jpg)](docs/showcase/coastal-field-briefing.pptx?raw=1)

<details>
<summary>Supported formats at a glance</summary>

| Start with | Available targets |
| --- | --- |
| Still PNG or JPEG | PNG → JPEG or PDF. JPEG → PNG or PDF. |
| Decodable still HEIC, TIFF, GIF or WebP | JPEG, PNG or PDF. |
| Eligible PDF | Page images (PNG/JPEG), separate PDFs, selected-page PDF, combined PDF, Markdown, OPML or PowerPoint. |
| DOCX | Markdown, OPML or PowerPoint. |

[Detailed conversion matrix](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/CONVERSION_MATRIX.md) · [Document fidelity](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/CONTENT_CONVERSION.md)

</details>

## Installation

1. **[Download the complete Build 11 ZIP](downloads/Morph-0.4.0-Build-11.zip?raw=1)** and unzip it. Open the disk image in **Install**, drag **Morph** to **Applications**, eject the disk image, and open Morph once.
2. Copy the included `red-white-64x32.heic` from **Source/tests/fixtures** into a writable Finder folder. Drag it, hold **Shift**, and release on **PNG**.
3. To keep Morph ready after signing in, enable **Activity → Options → Open Morph at login**. The ZIP also includes an offline walkthrough in **Start Here.html**.

This universal developer build is ad-hoc signed. Apple Developer ID signing and notarization are pending. If macOS blocks a transferred copy, build from the included source on your Mac. [ZIP checksum](downloads/Morph-0.4.0-Build-11.zip.sha256) · [Installer identity](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/INSTALL_QA.md)

<details>
<summary>Build from source</summary>

Use full Xcode with the macOS 26 SDK. The recorded build used Xcode 26.2. The v0.4 product source is on the branch shown below.

```sh
git clone --branch codex/v0.4-premium-interaction --single-branch https://github.com/Lance-Gan/Morph.git
cd Morph
./scripts/build.sh
open build/Morph.app
```

</details>

## Privacy, safety and current limits

Image conversion, OCR and slide planning run locally and work offline. There is no per-conversion service fee. Morph reads the originals, stages each output on the destination volume, validates it, and publishes a new filename. Activity can retry unfinished files while keeping completed copies. [Read-access recovery](docs/showcase/read-access-recovery.mp4?raw=1) · [User guide and shortcuts](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/README.md)

Finder conversion is verified. A physical Desktop trial reached the ring and prompted for folder access, with no verified output there. A right-button hold keeps Finder’s native menu. The shipping mouse-only trigger is the drag-and-pause gesture. Rosetta was exercised on Apple Silicon. Physical Intel, macOS 14 runtime, dual displays and spoken VoiceOver feedback remain unverified.

Build 11 is the frozen product baseline. The film identifies its earlier v0.4 close-ups in the production notes. This public repository currently declares no project license. [Acceptance record](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/STATUS.md) · [Film sources and credits](docs/showcase/film/PRODUCTION.md)

# Morph — Smart File Transformer

**Convert files offline, right in Finder.** With the mouse-only gesture enabled, press a photo, drag it a little, and pause with the button held. A glass ring opens beside your pointer. Release on **PNG** and a new copy appears beside the original. Your browser and Morph’s main window can both stay closed.

**[Download Morph for macOS — Build 11 ZIP](downloads/Morph-0.4.0-Build-11.zip?raw=1)** · [Watch the 12-second overview](docs/showcase/morph-in-12-seconds.mp4?raw=1) · [Installation and source](#install-on-your-mac)

[![A real mouse-only gesture in Finder. A small drag and a pause reveal the ring. Dropping the HEIC on PNG saves a copy in the same folder.](docs/showcase/hold-to-convert.gif)](docs/showcase/hold-to-convert.mp4?raw=1)

[Play the captioned gesture (6 seconds)](docs/showcase/hold-to-convert.mp4?raw=1) · [Original recording](docs/showcase/mouse-only.mp4?raw=1) · [Still image](docs/showcase/hold-to-convert-still.png)

## Try it with just the mouse

1. **Set it up once.** Open Morph. From its menu bar icon, choose **Activity → Options**. Keep **Show the ring during file drags** on and enable **Open after a pause during a file drag**. You can close the window. **Open Morph at login** is available in the same panel. [See the setting](docs/showcase/finder-options.png).
2. **Press, drag, pause.** In a writable Finder folder, hold the primary mouse button on a file such as `Coast.heic`. Drag it a short distance (at least 18 points), then hold the pointer still for about **0.6 seconds**, keeping the button down. The ring appears at the pointer. The small drag is part of the gesture. A right-button hold keeps Finder’s context menu.
3. **Choose with the same hand.** Move onto **PNG** and release, or return to the center and release to cancel. After a successful conversion the check draws, then the filename expands. You’ll find `Coast.png` beside the HEIC. If the name is taken, Morph uses `Coast (2).png`. [Watch the save](docs/showcase/saved-receipt.mp4?raw=1) · [Watch the cancel](docs/showcase/center-cancel.mp4?raw=1).

### Two more ways to open the ring

| How you work | In Finder |
| --- | --- |
| **Drag with a key** | Out of the box, start dragging one or more files and hold **Shift**. As soon as the ring appears, move onto a format and release. You can choose **Option** instead in settings. [Watch a Shift-drag](docs/showcase/finder-shift-drag.mp4?raw=1) · [See it in Dark appearance](docs/showcase/finder-dark.mp4?raw=1). |
| **Use the keyboard** | Select the files and press **⇧⌘M** (Shift–Command–M), or choose **Finder → Services → Show Morph Ring**. Press a displayed number to convert, **,** to open **Advanced**, or **Esc** to dismiss. [Watch a keyboard export](docs/showcase/finder-keyboard-export.mp4?raw=1). |

## What you can do with your own files

Choose **Advanced** on the ring when you want settings. You can also drop directly onto **Advanced** to open the inspector beside the selection.

| Task | Try this | What you get |
| --- | --- | --- |
| **Convert a batch of photos** | Select several HEICs in Finder and drop the selection on **PNG**. | One new file per source. The ring offers formats the entire selection can use. |
| **Prepare client images** | Choose **Convert images → JPEG**, set the longest edge to `1600` and quality to 85%, then choose **Preview result**. Use **Save and pin** to keep a preset named “Client JPEG.” | An actual encoded preview with dimensions and byte count. On the next compatible selection you can run the preset from the ring. [See a pinned preset](docs/showcase/pinned-image-preset.png). |
| **Split or assemble a PDF** | On a five-page PDF, enter `4, 1–2` in **Export pages** and select PNG. Use **Extract PDF** for one document, or select several images or PDFs and choose **Combine PDF**. | Three images in the requested order, a selected-page PDF, or one combined handout. |
| **Copy words from a scan** | Select a screenshot or an eligible scanned PDF. Choose **Copy text → Copy recognized text**, then paste into your notes. | Text on your clipboard, recognized on your Mac with Apple Vision. |
| **Make an editable presentation** | Open a DOCX or eligible PDF, choose **Create slides → Presentation**, adjust a title, then select **Preview deck → Export PowerPoint**. | A PPTX with editable content. **Faithful** reflows source material. **Visual Copy** places each PDF page on its own slide as an image. [Download the five-slide example](docs/showcase/coastal-field-briefing.pptx?raw=1). |
| **Keep a document as text or an outline** | Select a DOCX or eligible PDF and choose **Markdown** or **OPML** from the available formats. | A local text file or an outline you can open in another app. |

### Two complete workflows on screen

| Finder selection → saved JPEG | Word document → editable PowerPoint |
| --- | --- |
| [![Finder keyboard shortcut opens the ring, previews JPEG in place, and saves it beside the HEIC](docs/showcase/keyboard-to-jpeg.gif)](docs/showcase/finder-keyboard-export.mp4?raw=1) | [![The title is edited, the style is changed, and the five-slide document is previewed and exported as PowerPoint](docs/showcase/edit-a-slide.gif)](docs/showcase/editable-slides.mp4?raw=1) |
| Finder remains in front through preview and export. [Inspector screenshot](docs/showcase/finder-inspector.png) · [Open the saved JPEG](docs/showcase/finder-export.jpg). | The first slide keeps the edited title “Coastal field briefing.” [Outline screenshot](docs/showcase/slide-outline.png) · [Open the sample deck](docs/showcase/coastal-field-briefing.pptx?raw=1). |

### Inspect, reuse, or recover an export

- **See what JPEG compression actually does.** Compare the original with the encoded result before saving. In the recorded example a 1,440 × 860 image became a 640 × 382 JPEG of 23,841 bytes. [Compare the pixels](docs/showcase/encoded-preview.png) · [Watch the preview](docs/showcase/encoded-preview.mp4?raw=1).
- **Use the output immediately.** Open the **…** menu on the saved-file receipt to preview it, reveal it in Finder, or copy it. A single output also offers **Open**. [See the drawn check and filename](docs/showcase/saved-receipt.mp4?raw=1).
- **Keep working during a batch.** Open **Activity** to pause or resume. If one source loses access, restore access and choose **Retry remaining** for unfinished files. Completed copies stay in place. [Watch a read error and a successful retry](docs/showcase/read-access-recovery.mp4?raw=1).

<details>
<summary>Supported formats and appearance</summary>

| Input | Available conversions |
| --- | --- |
| Still images | PNG → JPEG or PDF. JPEG → PNG or PDF. Decodable still HEIC, TIFF, GIF and WebP → JPEG, PNG or PDF. |
| Eligible PDFs | Single-page PNG or JPEG, ordered page exports, PDF extraction and merging, Markdown, OPML, and PowerPoint. |
| DOCX | Markdown, OPML, or editable PowerPoint. |

| Light Finder | Dark Finder |
| --- | --- |
| [![PNG highlighted in the light Finder ring](docs/showcase/ring-light.png)](docs/showcase/ring-light.png) | [![PNG highlighted in the dark Finder ring](docs/showcase/ring-dark.png)](docs/showcase/ring-dark.png) |

[Full conversion matrix](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/CONVERSION_MATRIX.md) · [Document and slide fidelity](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/CONTENT_CONVERSION.md)

</details>

## Install on your Mac

1. **[Download the complete Build 11 ZIP](downloads/Morph-0.4.0-Build-11.zip?raw=1)** and unzip it. Open **Start Here.html** for the offline walkthrough, recordings and sample files.
2. Open the **DMG** in **Install**, drag **Morph** to **Applications**, then eject the disk image. Open Morph once so its menu bar icon appears.
3. To try it with a disposable file, copy **Source/tests/fixtures/red-white-64x32.heic** from the ZIP into a writable Finder folder. Drag it with **Shift** or enable the mouse-only gesture above. Drop on **PNG**.

**Morph 0.4.0 Build 11** is an ad-hoc-signed universal developer build targeting macOS 14 or later. It uses native Liquid Glass on macOS 26 and system materials on earlier supported versions. If Gatekeeper blocks a transferred copy, the ZIP includes the matching source. [ZIP checksum](downloads/Morph-0.4.0-Build-11.zip.sha256) · [Build 11 installer identity](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/INSTALL_QA.md)

### Build and run

Use full Xcode with the macOS 26 SDK. The recorded build used Xcode 26.2. From the ZIP’s **Source** folder, run the last two commands below, or clone the v0.4 branch first.

```sh
git clone --branch codex/v0.4-premium-interaction --single-branch https://github.com/Lance-Gan/Morph.git
cd Morph
./scripts/build.sh
open build/Morph.app
```

## What has been verified

Morph reads the originals, stages the export, validates it, and publishes a new name. Image conversion, OCR, and slide creation all run locally. The Build 11 Finder recording shows a decoded PNG beside the unchanged HEIC. The same 90 Release tests passed on an M4 natively and under Rosetta. The primary Shift-drag and read-recovery films are from Build 11. The mouse-only, keyboard, receipt and advanced recordings are from Build 10. The settings and slide-outline stills are from Build 9.

A physical Desktop trial reached the ring and prompted for folder access. A saved copy on that surface is still unverified. Physical Intel Macs, a Mac running macOS 14, two physical displays, and spoken VoiceOver feedback also await field verification. [Acceptance record](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/STATUS.md) · [Full v0.4 user guide](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/README.md)

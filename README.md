# Morph — Smart File Transformer

Morph converts local files from a ring beside the pointer. It runs in the menu bar, so Finder can stay in front while you choose an output. A new copy appears beside the source by default. Image conversion, document extraction, text recognition and editable PowerPoint export all run on your Mac.

## Convert a file in Finder

1. Open **Morph** once. Look for its menu bar icon. Its main window can stay closed.
2. In Finder, start dragging a photo such as `Coast.heic` and hold **Shift**. When the format ring appears, move onto **PNG** and release the mouse. You can let go of Shift as soon as the ring appears. Releasing over the center selects no format.
3. Look for `Coast.png` in the source folder, or in your configured destination. If that name exists, Morph uses `Coast (2).png` or the next available number. For a batch, select the files together and drag the selection. The ring offers the formats they have in common.

After Morph has verified and saved the output, the check draws and the receipt expands with the output name. Click its **…** menu to preview, reveal or copy the saved files. A single output also offers **Open**. Moving the pointer over the receipt keeps it visible. [Watch a Finder conversion](docs/evidence/v04/build10/finder/A-shift-drag.mp4)

**Use the keyboard.** Select a file in Finder, leave the pointer near it and press **⇧⌘M** (Shift–Command–M). You can also choose **Finder → Services → Show Morph Ring**. Click a format, press its displayed number, or use the arrow keys and Return. Esc dismisses the ring. In **Formats**, type a preset name such as `Client` or an extension such as `jpg`. If the shortcut is unavailable, check the assignment shown in Finder's Services menu. [Watch a keyboard export in Finder](docs/evidence/v04/build10/advanced/finder-inspector-export.mp4)

**Optional Finder shortcut.** With Morph running and Finder in front, **⌃⌘M** (Control–Command–M) asks Finder for its selection. macOS may ask for **Automation → Morph → Finder** permission. If you prefer to leave that permission off, use Shift-drag or **Show Morph Ring**. Dragging uses the files supplied by the source app, and Services receives the files Finder passes directly. Both routes work independently of the optional permission. [Finder shortcuts and troubleshooting](docs/FINDER_SHORTCUT.md)

You can try the same drag with a file on the Finder desktop or in an external app that supplies local file URLs. The source app must stay in front. A dragged web link, text selection or promised export does not supply local files. **Activity → Options → Finder file ring** lets you choose Shift or Option, turn the gesture off, or enable **Open Morph at login**. [Drag behavior and secondary-click experiment](docs/IN_PLACE_GESTURES.md)

macOS controls access to the physical Desktop folder. In the recorded Desktop trial, the ring appeared over the generated file and macOS requested access. The app did not receive access, and no copy was saved there. You can review your choice under **System Settings → Privacy & Security → Files & Folders**. Finder folders that Morph can read and write have their own verified conversion examples. [Physical Desktop test](docs/BLOCKERS.md)

## Use the ring for more than one-step conversion

Choose **Advanced** on the ring, drop the file directly onto **Advanced**, or press **,** in the keyboard ring. The file inspector opens beside the selection. A real Finder recording shows a selected HEIC, the ring, the JPEG preview and the new file in the same folder. [Watch the in-place inspector](docs/evidence/v04/build9/advanced/finder-inspector-export.mp4)

* **Make a two-page handout.** Select two images, invoke the ring, choose **Advanced → Combine PDF**, and arrange the pages using the handles or arrows. Choose original size, A4 or US Letter, type an output name and select **Export**. Each input contributes a page. Combining existing PDFs preserves their original page sizes.
* **Export selected PDF pages.** Open **Advanced → Export pages** on a five-page PDF. Enter `4, 1–2` and choose PNG. Morph writes three numbered images for pages 4, 1 and 2. **Extract PDF** puts the same ordered selection in one PDF. Leaving the range blank selects all pages.
* **Prepare client photos.** Open **Convert images**, select JPEG, set the longest edge to 1600 pixels and quality to 85%. Select **Preview result** to inspect actual encoded pixels and size. Choose an output folder. Under **Save as a ring preset**, enter **Client JPEG** and select **Save and pin**. The next compatible image ring offers the preset. Options lets you change its order and remove the pin.
* **Copy a scan.** Choose **Advanced → Copy text → Copy recognized text**. Wait for **Text copied**, then paste into a text editor. Recognition uses Vision on your Mac.
* **Create a presentation.** On a PDF or DOCX, choose **Advanced → Create slides**. **Faithful** reflows content into editable elements. **Presentation** selects source passages for a slide limit, audience and purpose. Inspect the outline and adjust a title for a single document. Select **Preview deck** to generate and inspect a temporary PowerPoint using those settings. **Visual Copy** captures each PDF page as one slide image. Choose **Export PowerPoint** to save a new deck.

**Mouse-only use.** Enable **Open after a pause during a file drag** in **Activity → Options**. Start a file drag, move away from its initial position and hold the pointer still briefly. Drop on the desired action. The center cancels. The secondary-button experiment leaves Finder's normal context menu available.

## Use the workbench or try a sample

1. Click the **Morph menu bar icon**, then **Try a sample**. Morph creates a small landscape image named `Alpine Study.png`.
2. Click **JPEG** in the ring. On a fresh setup, you can also press **1**. For a pointer gesture, drag from the file in the center and release over **JPEG**. Return to the center before releasing to cancel the gesture.
3. Click **Show in Finder** beside the saved JPEG. The sample uses a temporary folder. Your own files use their source folders by default.

For your own selection, Control-click one or more files in Finder and choose **Convert with Morph**, either directly or in **Services**, to open the full workbench. **Open With → Morph**, a drop onto the Morph window or menu bar icon, and **Choose files…** also open the workbench. Use it to preview a document outline before exporting slides or to manage a queue.

**Preview** opens Quick Look. **More** shows the full list with format descriptions and **Conversion options…**. **Petals** returns to the ring. Favorite formats appear first, followed by a recently used compatible format. The numbers follow the order shown for the current selection. [Dark appearance](docs/evidence/v3/petals-dark.png) · [Compact list](docs/evidence/v3/compact.png) · [Result screen](docs/evidence/v3/result.png)

## Supported conversions

| Source | Available outputs |
| --- | --- |
| Still PNG | JPEG, PDF |
| JPEG | PNG, PDF |
| Decodable still HEIC, TIFF, GIF or WebP | JPEG, PNG, PDF |
| Single-page PDF with copying allowed | PNG, JPEG. Eligible documents also offer Markdown, editable PowerPoint and OPML. |
| Multi-page PDF with copying allowed | Markdown, editable PowerPoint, OPML. Advanced also offers per-page PNG, JPEG, PDF and selected-page PDF. |
| Word document (.docx) | Markdown, editable PowerPoint, OPML |

The quick formats above are intersected across the selected files. **Advanced** adds resizing, quality control, page selection, per-page export, merging and OCR for eligible sources. JPEG flattens transparency to white. Each export uses a temporary file and verifies its contents before publishing a new name. [Conversion matrix](docs/CONVERSION_MATRIX.md) · [Document fidelity and limitations](docs/CONTENT_CONVERSION.md)

## Destinations, activity and recovery

- In **Activity → Options**, use **Choose…** under **Save copies to** to set an output folder. **Reset** restores saving beside each source. Options also holds JPEG quality, favorites and named presets. Each job keeps the settings in effect when you queued it.
- Open **Activity** to see each batch and its completed outputs. **Pause** lets the current file finish. **Resume** starts the next one. **Cancel** requests cancellation. Closing the window keeps the queue running.
- After a restart, open **Activity** and click **Resume** for queued work. For an interrupted job, check the destination and click **Retry remaining**. Completed copies remain available. If a source moved, restore it at its original path before retrying. For a different destination, select the files again and submit a new job.
- **Clear finished activity** removes completed and other terminal records from the list. Exported files stay in their folders. Morph keeps local file locations, preferences, presets and job state under `~/Library/Application Support/Morph/`. If a damaged record or another running copy prevents saving, **Activity** explains that the current session is temporary. [Workflow and recovery details](docs/WORKFLOW.md)

## Keyboard shortcuts

| Where | Keys | Action |
| --- | --- | --- |
| Finder selection | ⇧⌘M | Invoke the **Show Morph Ring** Service using its suggested shortcut |
| Finder selection with Morph running | ⌃⌘M | Open the ring using Finder Automation permission |
| In-place keyboard ring | Displayed number, or arrow keys and Return | Select a compatible output. Esc dismisses. |
| Welcome | Return | Open the file chooser |
| Format chooser | Displayed number | Choose that format. Slides opens its export settings. |
| Petal ring | Arrow keys, then Return | Move the highlight and activate a petal |
| Petal ring or compact list | P | Preview the selection in Quick Look |
| Petal ring | M | Open **More** |
| Panel | Esc | Request cancellation while reading or converting. Close the window when idle. |
| Options, Activity or slide settings | Esc | Dismiss the sheet |
| Morph | ⌘O / ⌘J / ⌘0 | Choose files / open Activity / show Morph |
| Morph | ⌘W / ⌘H / ⌘Q | Close the window / hide Morph / quit |
| Text fields | ⌘X / ⌘C / ⌘V / ⌘A | Cut / copy / paste / select all |

To change the in-place Services shortcut, open **System Settings → Keyboard → Keyboard Shortcuts → Services** and find **Show Morph Ring** under **Files and Folders**. **Convert with Morph** can have a separate shortcut for the workbench. If a service is missing, open the installed app once and check that it is enabled there. [Apple’s Services guide](https://support.apple.com/guide/mac-help/mchlp1012/mac)

## Install or build

**Morph 0.4.0** targets macOS 14 or later. macOS 26 uses native Liquid Glass. Earlier supported versions use system materials. The packaging script checks both Apple Silicon and Intel executable slices. Find the hardware and operating systems exercised in the [test report](docs/TESTING.md).

The current Build 11 installer is `build/candidates/0.4.0-build11/Morph-0.4.0-build11-macOS-dev.dmg`. All 90 Release tests passed on the M4 and under Rosetta. In Finder the installed Build 11 saved a PNG from a Shift-drag, explained a genuine source read failure, and converted the same file after its permissions were restored. [Build 11 Finder evidence](docs/V04_VISUAL_QA.md) · [Installer hashes](docs/INSTALL_QA.md)

Build 10 also identified the failed file and its write-access error in a partially saved batch. Six installed-build recordings cover Finder drags, save feedback, cancellation, the image preview and editable slides. A separate Build 10 recording follows Finder’s keyboard shortcut through preview and JPEG export. [Finder recordings](docs/V04_VISUAL_QA.md) · [Keyboard export](docs/evidence/v04/build10/advanced/finder-inspector-export.mp4) · [Installer hashes](docs/INSTALL_QA.md) · [Test coverage by build](docs/TESTING.md)

**From a development disk image.** Open the development DMG for your version, drag **Morph** to **Applications**, eject the image, and open your installed copy. Quit an older running copy before replacing it. The package uses local ad-hoc signing. Developer ID signing and Apple notarization are reserved for a future distribution build. If Gatekeeper blocks a transferred build, build the app on the target Mac using the steps below.

**From source.** Use a Mac with full Xcode and the macOS 26 SDK. The project was built with Xcode 26.2. Run these commands from the repository root.

```sh
./scripts/build.sh
open build/Morph.app
```

You can also open `Morph.xcodeproj`, choose the **Morph** scheme and **My Mac**, and click Run. The build script writes `build/Morph.app` and `build/Morph-debug.zip`. Build the development disk image with the packaging script.

```sh
./scripts/package.sh
```

The workspace launch entry `build/Morph.app` points to a signed product retained under `~/Library/Developer/Morph/LocalProducts/`. Xcode uses a separate temporary build directory. For an isolated build, set `MORPH_BUILD_PRODUCTS_DIR` to your chosen product directory. Packaging creates the universal Release app, `build/Morph-dev.zip` and `build/Morph-0.4.0-macOS-dev.dmg`. The script verifies the signature, executable slices and disk image, then prints the image’s SHA-256 checksum. The app uses Apple frameworks and system compression. Local builds and conversions incur no service fees. [Costs and dependencies](docs/COST_AND_DEPENDENCIES.md)

**Uninstall.** If you enabled **Open Morph at login**, switch it off in Options. Choose **Morph → Quit Morph** and move the installed `Morph.app` to the Trash. To also remove presets, queue and history, use Finder’s **Go → Go to Folder…**, enter `~/Library/Application Support/Morph/`, and move that Morph folder to the Trash. To clear the app’s gesture preferences, run `defaults delete app.morph.local` in Terminal while Morph is closed. Converted documents and source files live in their respective folders.

## Reproduce the checks

Run the suite in a logged-in Mac desktop session. The display assertion lasts for the test command. Window captures contain a generated sample and a controlled backdrop.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
MORPH_PANEL_CAPTURE_DIR="$PWD/build/UIQA/captures" \
MORPH_CONTENT_CAPTURE_DIR="$PWD/build/UIQA/content" \
MORPH_INPLACE_CAPTURE_DIR="$PWD/build/UIQA/ring" \
MORPH_RUN_BENCHMARKS=1 \
caffeinate -du xcrun swift test
```

For a Finder round trip, run `xcrun swift scripts/finder-check.swift prepare` and open the printed fixture directory. Select both HEIC files, use **Show Morph Ring** and choose **JPEG**. Then use the ring on the resulting `Coast Study.jpg` and choose **PDF**. Run `xcrun swift scripts/finder-check.swift verify "/path/to/printed/directory"`. The checker reopens each output and compares both originals with the bundled fixture. A separate XCTest UI harness exercises a drag from Finder onto the PNG target. [UI test prerequisites and instructions](docs/FINDER_SHORTCUT.md#reproduce-the-separate-physical-drag-check)

The project records build results, GUI checks and outstanding hardware coverage separately. [Test report](docs/TESTING.md) · [Milestone status](docs/STATUS.md) · [Interaction design and screenshots](docs/UX_RESEARCH.md) · [Changelog](CHANGELOG.md) · [Roadmap](docs/ROADMAP.md)

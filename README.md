# Morph — Smart File Transformer

Convert files where you find them. Select a file in Finder, choose **Convert with Morph**, then click an output format. Morph saves a new copy beside the original. Images, document extraction, text recognition and editable PowerPoint export all run on your Mac.

![Morph’s English format chooser surrounding the selected Alpine Study PNG](docs/evidence/v3/petals-light.png)

## Try a conversion

1. Open **Morph** and click **Try a sample**. Morph creates a small landscape image named `Alpine Study.png`.
2. Click **JPEG** in the ring. On a fresh setup, you can also press **1**. For a pointer gesture, drag from the file in the center and release over **JPEG**. Return to the center before releasing to cancel the gesture.
3. Click **Show in Finder** beside the saved JPEG. The sample uses a temporary folder. Your own files use their source folders by default.

For your own selection, Control-click one or more files in Finder and choose **Convert with Morph**, either directly or in **Services**. You can also use **Open With → Morph**, drag files onto the Morph window or menu bar icon, or click **Choose files…**. The menu bar icon reopens the window.

**Preview** opens Quick Look. **More** shows the full list with format descriptions and **Conversion options…**. **Petals** returns to the ring. Favorite formats appear first, followed by a recently used compatible format. The numbers follow the order shown for the current selection. [Dark appearance](docs/evidence/v3/petals-dark.png) · [Compact list](docs/evidence/v3/compact.png) · [Result screen](docs/evidence/v3/result.png)

## Supported conversions

| Source | Available outputs |
| --- | --- |
| Still PNG | JPEG, PDF |
| JPEG | PNG, PDF |
| Still HEIC | JPEG, PNG, PDF |
| Single-page PDF with copying allowed | PNG, JPEG. Eligible documents also offer Markdown, editable PowerPoint and OPML. |
| Multi-page PDF with copying allowed | Markdown, editable PowerPoint, OPML. Vision reads text on scanned pages. |
| Word document (.docx) | Markdown, editable PowerPoint, OPML |

Morph checks the file contents. For a batch, it offers targets supported by every input and creates an individual output for each. An image becomes a single-page PDF. PDF-to-image renders the page at 144 dpi. Transparent areas become white in JPEG. Each output is verified before it appears at its final name. Name collisions receive a numbered filename.

For a presentation, choose **Slides**, review **Document outline**, select **Studio** or **Paper** and the text density, then click **Export slides**. A batch previews its first document and applies the settings to each presentation. Text and supported tables become editable PowerPoint objects. Supported Word bar and line charts carry their data into the deck. Document structure is recomposed, so review complex page layouts and OCR text before sharing. [Content formats, limits and examples](docs/CONTENT_CONVERSION.md) · [Raster conversion details](docs/CONVERSION_MATRIX.md) · [Example editable chart](docs/evidence/v3/editable-chart.png)

## Destinations, activity and recovery

- In **Activity → Options**, use **Choose…** under **Save copies to** to set an output folder. **Reset** restores saving beside each source. Options also holds JPEG quality, favorites and named presets. Each job keeps the settings in effect when you queued it.
- Open **Activity** to see each batch and its completed outputs. **Pause** lets the current file finish. **Resume** starts the next one. **Cancel** requests cancellation. Closing the window keeps the queue running.
- After a restart, open **Activity** and click **Resume** for queued work. For an interrupted job, check the destination and click **Retry remaining**. Completed copies remain available. If a source moved, restore it at its original path before retrying. For a different destination, select the files again and submit a new job.
- **Clear finished activity** removes completed and other terminal records from the list. Exported files stay in their folders. Morph keeps local file locations, preferences, presets and job state under `~/Library/Application Support/Morph/`. If a damaged record or another running copy prevents saving, **Activity** explains that the current session is temporary. [Workflow and recovery details](docs/WORKFLOW.md)

## Keyboard shortcuts

| Where | Keys | Action |
| --- | --- | --- |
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

To assign your own Finder shortcut, open **System Settings → Keyboard → Keyboard Shortcuts → Services**, find **Convert with Morph** under **Files and Folders**, and assign an unused combination. If the service is missing, open the installed app once and check that the service is enabled there. [Apple’s Services guide](https://support.apple.com/guide/mac-help/mchlp1012/mac)

## Install or build

**Morph 0.2.0** targets macOS 14 or later. macOS 26 uses native Liquid Glass. Earlier supported versions use system materials. The development package includes Apple Silicon and Intel executable slices. The hardware and operating systems exercised are listed in the [test report](docs/TESTING.md).

**From a development disk image.** Open `Morph-0.2.0-macOS-dev.dmg`, drag **Morph** to **Applications**, eject the image, and open your installed copy. Quit an older running copy before replacing it. The package uses local ad-hoc signing. Developer ID signing and Apple notarization are reserved for a future distribution build. If Gatekeeper blocks a transferred build, build the app on the target Mac using the steps below.

**From source.** Use a Mac with full Xcode and the macOS 26 SDK. The project was built with Xcode 26.2. Run these commands from the repository root.

```sh
./scripts/build.sh
open build/Morph.app
```

You can also open `Morph.xcodeproj`, choose the **Morph** scheme and **My Mac**, and click Run. The build script writes `build/Morph.app` and `build/Morph-debug.zip`. Build the development disk image with the packaging script.

```sh
./scripts/package.sh
```

Packaging creates the universal Release app, `build/Morph-dev.zip` and `build/Morph-0.2.0-macOS-dev.dmg`. The script checks the signature, executable slices and disk image, then prints the image’s SHA-256 checksum. Building, testing and installing locally require no Apple Developer Program membership. The app uses Apple frameworks and system compression. Conversion incurs no service fees and requires no cloud account. [Costs and dependencies](docs/COST_AND_DEPENDENCIES.md)

**Uninstall.** Choose **Morph → Quit Morph** and move the installed `Morph.app` to the Trash. To also remove saved preferences, presets, queue and history, use Finder’s **Go → Go to Folder…**, enter `~/Library/Application Support/Morph/`, and move that Morph folder to the Trash. Converted documents and source files live in their respective folders.

## Reproduce the checks

Run the suite in a logged-in Mac desktop session. The display assertion lasts for the test command. Window captures contain a generated sample and a controlled backdrop.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
MORPH_PANEL_CAPTURE_DIR="$PWD/build/UIQA/captures" \
MORPH_RUN_BENCHMARKS=1 \
caffeinate -du xcrun swift test
```

For a Finder round trip, run `xcrun swift scripts/finder-check.swift prepare` and open the printed fixture directory. Select both HEIC files and invoke **Convert with Morph → JPEG**. Then send the resulting `Coast Study.jpg` to Morph and choose **PDF**. Run `xcrun swift scripts/finder-check.swift verify "/path/to/printed/directory"`. The checker reopens each output and compares both originals with the bundled fixture.

The project records build results, GUI checks and outstanding hardware coverage separately. [Test report](docs/TESTING.md) · [Milestone status](docs/STATUS.md) · [Interaction design and screenshots](docs/UX_RESEARCH.md) · [Changelog](CHANGELOG.md) · [Roadmap](docs/ROADMAP.md)

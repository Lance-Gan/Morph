# Making the Morph product film

The film is a 36-second, silent H.264 edit at 1920 × 1080 and 24 fps. The type and framing are authored at delivery resolution. The native Finder and inspector captures retain their source proportions. The poster doubles as the README cover. All UI, slide and PDF pixels come from Morph or its generated outputs.

| Film time | Picture and provenance |
| --- | --- |
| 0:00–0:02.75 | The shipped Morph icon, extracted from `Resources/Morph.icns`, and a real PNG hover frame from the Build 11 Finder recording. |
| 0:02.75–0:09 | [Installed Build 11 Shift-drag](../finder-shift-drag.mp4). The complete 5.075-second action plays at its recorded speed, followed by a hold on the output. Finder retained focus. |
| 0:09–0:13 | [Build 10 save detail](../saved-receipt.mp4). Source time starts at 1.91 s and advances at 0.5×. Both the film and standalone GIF label the slowdown. The strokes and subsequent expanding receipt are the captured application pixels. |
| 0:13–0:18.5 | [Build 10 image inspector](../encoded-preview.mp4). The source landscape is 1,440 × 860. The verified JPEG is 640 × 382 and 23,841 bytes. |
| 0:18.5–0:22.5 | Two actual rendered pages from the retained v0.4 media fixture `Image portfolio.pdf`. The separate [ordered-page example](pdf-pages.jpg) uses the exported `Field excerpts.pdf`. Its first and second pages match source pages 3 and 1. These pictures show output documents. |
| 0:22.5–0:28.25 | [Build 10 slide export](../editable-slides.mp4). A straight cut joins the recorded title edit to the recorded preview, export and saved-file result. |
| 0:28.25–0:33.25 | Slides 2 and 4 rendered locally from the [actual five-slide deck](../coastal-field-briefing.pptx). The package contains a native DrawingML table on slide 2 and a chart relationship on slide 4. Slide 1 contains the edited text “Coastal field briefing.” |
| 0:33.25–0:36 | The shipped icon and closing title. |

The default-branch homepage and the v0.4 source branch share these presentation files. The actual product remains the frozen Build 11. The ring view, image/slide inspector and slide writer used in the Build 10 shots are unchanged through Build 11. The Build 9 settings still linked in the guide uses the same settings view. Build 11’s source-access improvement has its own [original recording](../read-access-recovery.mp4). [Visual acceptance](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/V04_VISUAL_QA.md) · [Advanced acceptance](https://github.com/Lance-Gan/Morph/blob/57b50e4b00a77d403bbeed89ab24685d211ca5e7/docs/V04_ADVANCED_QA.md)

The full-length WebP on the GitHub watch page is sampled from the final MP4 at 10 fps, plays once, and retains the 36-second running time. The Finder GIF runs at recorded speed for 5.07 seconds. The success GIF runs for three seconds at half speed. A static cover is provided for reduced-motion readers.

## Reproduce the edit

Run from the repository root on macOS with Python 3, Pillow, NumPy, FFmpeg with libx264, and the system Helvetica Neue collection. The renderer reads the curated local recordings and [lossless still plates](stills), writes the MP4, cover, comparison stills, GIFs and browser preview, and discards its intermediate frames. To write to a different directory, add `--output path/to/folder`.

```sh
python3 scripts/render-product-film.py
```

The deck used for the table and chart has SHA-256 `dab0d8235173b760e9dd3265b99d7db5730e7140ab2adcb8fe15629d75b8a91e`. The retained sample PDFs have SHA-256 `808386b4d9d632533f66d471fd8a04451290c6081a385173cf36c03067935f54` (merged) and `adb44e426016a69f64b02019139b75f7285fc1ea9386c4dae2f05a67b71ca72f` (extracted). The published page plates contain only rendered document pixels. All customer-looking names and files on screen are generated fixtures. The shipped media has no audio track, third-party footage, music or bundled font files. [English scene descriptions](captions.vtt)

## Editorial references

The opening pairs one gesture with one visible result. We used Apple’s feature close-ups and the action-led examples on CleanShot X and Raycast to decide when to move closer to the pointer. [Apple macOS](https://www.apple.com/os/macos/) · [CleanShot X](https://cleanshot.com/) · [Raycast](https://www.raycast.com/)

The native action stays in its original context. Dropover, Tangerine and PopClip show the triggering action beside the selected item. We kept the Finder selection in view through the save. [Dropover](https://dropoverapp.com/) · [Tangerine press kit](https://www.tangerineformac.com/press) · [PopClip](https://www.popclip.app/)

The repository keeps a short visual introduction above installation, with detailed guidance available below. Loop, Maccy and Ice informed this split between the first visit and a reference read. The film is small enough for an ordinary repository file. [Loop](https://github.com/MrKai77/Loop) · [Maccy](https://github.com/p0deje/Maccy) · [Ice](https://github.com/jordanbaird/Ice) · [GitHub file limits](https://docs.github.com/en/repositories/working-with-files/managing-large-files/about-large-files-on-github)

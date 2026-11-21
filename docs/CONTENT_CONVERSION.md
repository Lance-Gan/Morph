# Local document conversion

Morph turns a PDF or Word document into an editable PowerPoint presentation, Markdown, or an OPML outline. The format chooser previews the source sections. The Studio and Paper presentation styles use 16:9 slides. Concise puts up to six wrapped body lines on a slide and Standard puts up to ten. Both retain the extracted text in its original language.

## What carries over

| Source | Extraction | Output |
|---|---|---|
| Selectable PDF | PDFKit reads each page's text. A short opening line becomes the section name. Otherwise Morph uses the page number. | Editable text and page order. Consecutive tab-delimited rows with matching widths become a table. Direct JPEG figures on text pages become independent pictures. |
| Scanned PDF | On a page with an empty text layer, Vision recognizes text locally from the rotated crop box. | Recognized characters become editable text. Accuracy depends on scan quality, script and reading order. |
| Word body | Paragraph runs, title and heading styles, tables, local JPEG/PNG pictures and supported chart relationships. | Headings start sections. Tables stay editable and wide tables span multiple slides. Pictures move independently. |
| Word bar and line charts | A single supported plot with up to eight series and 32 matching categories, using the source's cached values. | Editable PowerPoint chart with an embedded Excel data workbook. Markdown and OPML carry the categories and values as rows. |
| Knowledge outline | The same source sections, paragraphs, figure labels, and table or chart rows. | OPML 2.0 section nodes with children, directly importable by an OPML reader. Markdown includes tables and embeds pictures using local data URLs. |

PDF text order follows the document's text layer or Vision observations. Multi-column layouts can require manual reordering. PDF vector artwork, pixel-based graphs, nested form images, Word headers, footers, drawings with text boxes and unsupported chart families can be omitted. Merged Word table columns expand into a rectangular grid. Typography and pagination are recomposed. Some Markdown viewers restrict inline images. Review source figures and figures with labels before sharing the result.

## Architecture and bounds

`ContentEngine` validates PDF or DOCX content before offering document targets. PDFKit, Vision and Core Graphics extract PDF content. The Word reader traverses local Open XML parts and relationships. It groups text by source section, and Core Text measures slide lines. The presentation writer emits native PresentationML objects and a separate workbook for each chart. This path uses on-device recognition and deterministic layout. [Apple PDF text extraction](https://developer.apple.com/documentation/pdfkit/pdfpage/string) · [Apple Vision text recognition](https://developer.apple.com/documentation/vision/recognizing-text-in-images) · [Microsoft PresentationML structure](https://learn.microsoft.com/en-us/office/open-xml/presentation/structure-of-a-presentationml-document)

The document path accepts files up to 48 MiB and PDFs up to 160 pages. PDF text is bounded to 2,000,000 UTF-8 bytes, retained JPEG pictures to 16 MiB, and output decks to 512 slides. The Word reader accepts UTF-8 XML in stored or deflated ZIP32 packages, checks part sizes and CRCs, refuses document type declarations, and skips external relationships. PDF extraction respects copying restrictions. Apple's system frameworks and zlib supply the shipping runtime.

`LocalFileIO` reads the input through a read-only descriptor. Each writer stages its output privately on the destination volume. Morph reopens the staged file, checks the expected output structure or exact text, and publishes it without replacing an existing name. A repeated export receives a new filename.

## Reproduce the content tests

Run these commands from the repository root on macOS with Xcode. The optional capture directory keeps the synthetic test documents and resulting files for Finder or Keynote checks. Each independent test gets a fresh directory.

```sh
mkdir -p build/evidence/content
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
MORPH_CONTENT_CAPTURE_DIR="$PWD/build/evidence/content" \
  xcrun swift test --scratch-path build/T06-swift --filter ContentTests
```

On the Apple Silicon test Mac, all five XCTest cases passed. The run log is `build/evidence/t06-suite.log`. The generated fixtures cover a three-page PDF with selectable accented text and a JPEG figure, a scan with zero source characters, a compressed multilingual Word package, a 24-by-7 table, and malformed inputs. Checks include all nine source cells in the small table, all 168 body cells in the wide table exactly once, chart values in both ChartML and workbook cells, independent pictures, outline order, original bytes, and repeated export names. [Test implementation](../tests/ConversionCoreTests/ContentTests.swift)

The independent LibreOffice renderer opened both generated decks and exported PDFs. It exposed a table namespace issue and a Word cell extraction issue, both corrected before acceptance. The final Word fixture rendered five slides including the table, figure, chart and multilingual closing section. The Office package SHA-256 was `d14a9c58c0fe41e339b197f091725c74d413c59002055cacc484adb34dd6105d`. The rendering commands below use the optional `soffice` and Poppler QA tools. The regular Morph conversion requires only the app.

```sh
deck=$(find build/evidence/content -type f -name 'Coastal measurements.pptx' -print -quit)
mkdir -p build/evidence/content/rendered
soffice -env:UserInstallation="file://$PWD/build/evidence/content/render-profile" \
  --headless --convert-to pdf --outdir build/evidence/content/rendered "$deck"
pdftoppm -scale-to 1000 -png "build/evidence/content/rendered/Coastal measurements.pdf" \
  build/evidence/content/rendered/slide
```

The independent render preserved the measured values 18.4 and 19.3 in the table and chart. A process-local Fontconfig configuration pointing to `/System/Library/Fonts` enabled the headless renderer to display the Japanese and French text on slide five. On the validation machine, the full render log and pages are in `build/evidence/content/verified/`, with the multilingual visual check in `build/evidence/content/render-fonts/verify-5.png`. Two rendered slides are retained below.

![Native table with two stations, salinity values, and dates](evidence/v3/editable-table.png)

![Editable bar chart with a series for salinity at both stations](evidence/v3/editable-chart.png)

### Independent editing round trip

Using the final five-slide fixture, an independent Python editor changed the first slide title, a table cell and the editable chart data. Reopening the new copy returned the revised title, cell value 21.7 and chart series 21.7 / 19.3. The source deck’s digest stayed identical. LibreOffice then rendered all five edited slides to PDF. A second parser found the revised title and 21.7 on the expected rendered pages. The check ran locally with exit 0. See `build/evidence/v3-editability.log`. To reproduce with the optional QA dependency python-pptx, run `python3 scripts/check-editability.py "Coastal measurements.pptx" Edited.pptx` with a new output filename. [Independent editing check](../scripts/check-editability.py)

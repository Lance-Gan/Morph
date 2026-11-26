# Local document conversion

## Version 0.4

Build 6 preserves block, row and cell content controls in Word templates. A generated Word document carried a controlled paragraph and a two-column reading. LibreOffice displayed both in the source. In the previous export the controlled paragraph, the Station header and the Estuary row disappeared. Independent inspection of the corrected native PowerPoint table found the rows `Station | Reading` and `Estuary | 18.4`. The text also survived in Markdown and the original DOCX bytes matched. All ten strict document regression cases passed. Local evidence is in `build/evidence/v04/document/word-controls-{test-red.log,test-green.log,source-visible.txt,readback.log}`.

| PowerPoint mode | Content and editing | Controls |
|---|---|---|
| Faithful | Reflows the extracted source into native text, tables, supported charts and individual pictures. Dense pages can span several slides. | Studio/Paper styling, text density and editable slide titles. |
| Presentation | Selects passages and evidence from the source using deterministic local rules. Consecutive spans compete for the slide budget. The engine favors charts and figures in evidence reviews. | Up to 1–60 slides, general/technical audience, briefing/evidence review purpose, style, density and editable titles. The limit never pads a short deck with empty slides. |
| Visual Copy | Renders each PDF page into one slide picture. The first page sets the deck aspect ratio. Subsequent pages fit inside that canvas. Users can move the picture. Page text, tables and diagrams remain pixels. | PDF input, one slide per page. |

On a hybrid page, PDFKit supplies native text, position and image placement. A page containing only margin text triggers Vision even if the scanned text occupies a small region. A large image with few native lines also triggers OCR. When a page has a large illustration plus a selectable folio, the reader preserves the figure unless it actually recovered multiple lines of body text from the scan. Overlapping observations are deduplicated before ordering. A central gutter with parallel lines lets the extractor read down each column between spanning headings. The reader handles nested form transforms when a resource dictionary is present. For images, Core Graphics renders the visible region from the original page. This recovered the two Flate-compressed figures missed on the 0.3 paper fixture. Repeated small margin graphics and citation-like headings receive separate handling. Native PDF tables require a detectable row structure. Handwriting, inline images, unusual gutters, complex clipping and vector diagrams can still need manual review.

## Independent paper and editing checks

On 2026-11-25 the release-optimized core converted the seven-page, CC BY 4.0 *anywidget* paper, after its SHA-256 matched the publisher sample recorded below. Three fresh PPTX files reopened in python-pptx and each rendered in a separate headless LibreOffice export. Independently parsed PDF page counts matched the PPTX slide counts. An earlier Presentation render exposed journal navigation on slide one. Rerunning the current planner produced an opening explanation of the source project, followed by content from the paper. Use the outline to review the final selection.

| Mode | Slides | Pictures | What was confirmed |
|---|---:|---:|---|
| Faithful | 39 | 3 | Both substantive published figures and one margin graphic survived. The prior export retained neither substantive figure. Text remained editable. The bibliography pages were labeled “References (continued)”. |
| Presentation, technical evidence review, six-slide budget | 6 | 2 | Both figures remained. The edited first title persisted. The opening body describes the project and the output stays within the selected budget. |
| Visual Copy | 7 | 7 | One page picture per slide, zero text runs. |

The independent synthetic DOCX check changed a title, table cell and chart series, then saved and reopened the deck. The rendered five-page PDF contained the revised title and value 21.7. The input deck digest was unchanged. Automated native tests also cover a scanned body with a selectable folio, two-column order, citation labels, legacy settings, stale outline counts and multi-page image slides. Human review of presentation content, unaudited languages and atypical layouts remains necessary.

To reproduce, link [the paper checker](../scripts/check-document-corpus.swift) against the current ConversionCore module, point it at the digest-matched paper and a fresh output folder, then render the three outputs with `soffice --headless --convert-to pdf`. For editable native objects, run [the editor round trip](../scripts/check-editability.py) on the synthetic five-slide Coastal measurements fixture. Local run records are in `build/evidence/v04/document/corpus-independent.log` and `corpus-independent-dir.txt`. After the folio/illustration fix the Release core and all three independent renders were rerun. The strict nine-case doc suite passed in 1.732 seconds. Final corpus proof is in `build/evidence/v04/document/corpus-final.log` and `corpus-final-dir.txt`. The author attribution, publisher URLs and original limitation report follow below.

## Historical 0.2 implementation and checks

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

## Published paper check

The real-world input was *anywidget: reusable widgets for interactive analysis and visualization in computational notebooks*, by Trevor Manz, Nezar Abdennur and Nils Gehlenborg (JOSS, 2024). The authors license the paper under CC BY 4.0. The publisher’s seven-page PDF was 1,260,268 bytes, SHA-256 `c8ddcca5b044bc5e3a4c48cb23fc3059f305b5799749d4c355de35609f854982`. The downloaded paper and its local adaptations stayed under the ignored `build/evidence/joss-anywidget/` directory. [Publisher record and attribution](https://joss.theoj.org/papers/10.21105/joss.06939) · [Publisher PDF](https://joss.theoj.org/papers/10.21105/joss.06939.pdf) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

The verifier linked the same optimized `ConversionCore.o` used by the tested Release app. On Apple Silicon, the second run took **29.5 ms for Markdown**, **28.8 ms for OPML** and **64.7 ms for PowerPoint**, including delivery and reopening. Both runs produced identical bytes for each export. Markdown and OPML retained seven sections. The deck contained 31 editable slide bodies, and LibreOffice rendered 31 nonempty PDF pages. Nine text checks passed independently in the input, Markdown, OPML, slide objects and rendered PDF, including the complete title, passages about notebooks and module replacement, and both figure captions.

The slide rendering showed the second line of the paper title in the body, followed by author and sidebar metadata. One reference fragment became the sixth section title. The source figures on pages one and three use Flate-compressed image resources. Their captions survived, but the deck contained zero picture objects. This paper needs editorial review and figure restoration for presentation use.

To repeat, download the publisher PDF as `anywidget.pdf` into a new local evidence directory, confirm its digest, then select it in Finder and run **Convert with Morph** once per format. For PowerPoint, use **Studio** and **Standard**. Render the exported deck into a separate directory with `soffice --headless --convert-to pdf --outdir rendered anywidget.pptx`. Count source and rendered pages with `pypdf.PdfReader`, inspect slide objects with `pptx.Presentation`, and compare the title and body text across the outputs after normalizing Unicode and whitespace. The recorded timings and independent assertions are in `build/evidence/joss-anywidget/verified/conversion.log` and `verified/structure.log`.

### Independent editing round trip

Using the final five-slide fixture, an independent Python editor changed the first slide title, a table cell and the editable chart data. Reopening the new copy returned the revised title, cell value 21.7 and chart series 21.7 / 19.3. The source deck’s digest stayed identical. LibreOffice then rendered all five edited slides to PDF. A second parser found the revised title and 21.7 on the expected rendered pages. The check ran locally with exit 0. See `build/evidence/v3-editability.log`. To reproduce with the optional QA dependency python-pptx, run `python3 scripts/check-editability.py "Coastal measurements.pptx" Edited.pptx` with a new output filename. [Independent editing check](../scripts/check-editability.py)

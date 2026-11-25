# Morph conversion matrix

## Version 0.4

The quick ring offers an intersection of the formats available for the selected bytes. **Advanced** opens the file inspector for page ranges, ordering, size, compression, text extraction and slide planning. The output directory defaults to the source folder. Exclusive publication assigns numbered names when a file already exists.

| Selection | Quick conversion | Additional actions in the inspector |
|---|---|---|
| One still PNG or JPEG | PNG → JPEG/PDF, JPEG → PNG/PDF | Export PNG or JPEG with an optional maximum edge. Adjust JPEG quality, preview the encoding, save a named image preset, or copy recognized text. |
| One still HEIC, TIFF, GIF or WebP | JPEG, PNG, PDF when the local decoder accepts the still | Same image actions. Multi-frame inputs are rejected. |
| Multiple still images | Shared quick formats, one result per input | Reorder the files, then combine them into one PDF. Choose original page size, A4 or US Letter. |
| One unprotected PDF | On one page, PNG or JPEG at 144 dpi. Eligible documents also offer Markdown, OPML and PPTX. | Export PNG, JPEG or separate PDFs in the given page order. Extract one PDF containing selected pages. Copy recognized text. |
| Multiple eligible PDFs, or a mixture of PDFs and still images | Shared quick formats when available | Combine into one PDF in input order. Original page sizes are used when a PDF is present. |
| Local DOCX | PPTX, Markdown, OPML | Review and edit the slide outline. Choose Faithful or Presentation. Visual Copy takes PDF pages as input. |

For example, entering `3, 1–2` exports pages three, one and two in that order. Split outputs include the three-digit **source** page number. Duplicate or out-of-range pages report an error. Page extraction and PDF merge preserve native page content, including searchable text in the tested fixtures. Rasterizing a PDF to an image turns its selected page into pixels.

JPEG uses lossy compression and a white matte. Resizing preserves the aspect ratio and never enlarges a smaller input. New images use re-encoded pixels with orientation applied. Original EXIF/IPTC metadata, device-specific color/HDR details and auxiliary images have no guaranteed round trip. The inspector's **Encoded** byte count measures the temporary file created by the selected codec. For multi-page PDF output, that count covers the entire file. The two displayed images are downsized for viewing.

On the audited Mac the internal ImageIO engine could write single-frame GIF/TIFF and read WebP. The inspector exposes PNG/JPEG for image export. It offers no WebP encoder on this machine. SVG rasterization, SVG-preserving export, DOCX → PDF, PDF → DOCX, audio/video, spreadsheet conversion and batch rename remain outside the available actions. Media operations cap a selection at 160 inputs. Merged documents cap input bytes at 256 MiB, raster accumulation at 100 million pixels and output pages at 1,000. Each input still meets its own decoding limits. Quick OCR caps the combined page count at 160. [Media engine tests](../tests/ConversionCoreTests/MediaTests.swift) · [Document fidelity](CONTENT_CONVERSION.md) · [Resource and recovery checks](V04_PERFORMANCE.md)

## Historical 0.2 matrix

Select several files to see their shared targets. Each source produces its own output. The source remains byte-for-byte intact. Existing names cause numbered copies in the chosen folder.

| Input | Available output | How Morph handles the source |
| --- | --- | --- |
| Still PNG | JPEG, PDF | Flatten transparency onto white for JPEG. Turn pixels into page points for PDF. |
| JPEG | PNG, PDF | Apply stored orientation to pixels. |
| Still HEIC | JPEG, PNG, PDF | Use the macOS ImageIO decoder. Depth data, HDR rendition and original metadata may change. |
| Single-page, unrestricted PDF | PNG, JPEG, Markdown, PPTX, OPML | Raster formats render the crop box at 144 dpi, including rotation and visible annotations. Document formats use the separate extraction path. |
| Multi-page, unrestricted PDF | Markdown, PPTX, OPML | Process pages in order. Use the text layer when present and on-device Vision recognition on pages without text. |
| DOCX | Markdown, PPTX, OPML | Extract body text, headings, tables, supported embedded figures and chart data. PPTX contains independent editable objects. |

Image targets depend on the installed codecs. Still-image and page rasterization limits are 128 MiB, 50 megapixels and 32,000 pixels per side. The document path has a separate 48 MiB input and 160-page PDF limit. A single-page PDF above the document size limit can still offer raster targets. Passwords, PDF copy restrictions, malformed structures and resource limits produce actionable errors. Paper and Studio slide styles and two text densities are available. [Document extraction and fidelity](CONTENT_CONVERSION.md)

The output folder defaults to the source folder. Files are staged in a private folder on the destination volume, validated and published with Darwin exclusive rename. PNG and JPEG are decoded again and checked for format and dimensions. PDF is reopened and rendered. Markdown is read back as UTF-8, OPML is parsed, and PPTX package relationships, slide objects and chart data parts are inspected. Normal exit and cancellation clean up temporary files. Abrupt process termination can leave a private staging directory. [Workflow and recovery](WORKFLOW.md)

Verification includes the nine original raster routes, damaged input, rotated and annotated pages, transparency, output conflicts, denied write permission, multitarget capability intersections, OCR, multilingual text, tables and chart editing. [Mac test record](TESTING.md) · [Editable export fixtures](CONTENT_CONVERSION.md)

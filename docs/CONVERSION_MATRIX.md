# Conversion formats in Morph 0.2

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

# Morph roadmap

## Current release

The [0.4 milestone roadmap](V04_DEVELOPMENT.md) covers native in-place visual and motion prototypes, file gestures, editable workflows, encoded previews, document fidelity and release acceptance.

## 0.3 delivery

The current priority is a resident, in-place file action ring. Finder Shift-drag and Finder selection shortcuts use the same validated local conversion queue as the workbench. Separate acceptance covers desktop icons, third-party file URL drags, fullscreen Spaces, secondary-button behavior and output verification. Only a real file URL and a supported conversion can enqueue work. [P0 evidence](IN_PLACE_OVERLAY_QA.md)

After this milestone, the broader 0.3 backlog includes output previews, mixed-page OCR, faithful and presentation-oriented slide planning, and advanced media export. The P0 installer retains the previously shipped conversion routes. New media encoders and slide planning work have independent acceptance criteria.


## Current development line

Morph 0.2.0 builds on the native Finder service and conversion engine established in 0.1. It adds a persistent batch workflow, editable document export, an English petal chooser and a local development disk image. The status ledger records each stage’s acceptance and remaining verification work. [Current stage status](STATUS.md) · [Version history](../CHANGELOG.md)

| Stage | Scope in the current implementation | Evidence |
| --- | --- | --- |
| T00–T04 | Native app and menu bar, Finder selection, validated image and PDF conversions, original-file protection | [Test report](TESTING.md) |
| T05 | Queue, settings, output folders, favorites, presets, history and interrupted-job recovery | [Workflow and recovery](WORKFLOW.md) |
| T06 | Local PDF/DOCX extraction, Vision OCR, editable PowerPoint, Markdown and OPML | [Coverage and source limits](CONTENT_CONVERSION.md) |
| T07 | Petal selection and compact list, gestures, keyboard input, accessibility behavior, appearance and batch performance | [Design comparison](UX_RESEARCH.md) · [Test report](TESTING.md) |
| T08 | Local app, universal development package, disk image and English installation instructions | [Build and install guide](../README.md) · [Acceptance record](STATUS.md) |

## Next verification work

1. Repeat installation and Finder service checks on an Intel Mac and on macOS 14. Check system Material, Quick Look, keyboard navigation and file delivery on the oldest supported OS.
2. Exercise two physical displays with different scales, pointer invocation near each display edge, full-screen apps and display changes while the panel is open. Compare the observed window bounds with the existing placement tests.
3. Complete a spoken VoiceOver pass and exercise system-wide Reduce Motion, Reduce Transparency and Increase Contrast on a dedicated test account. Include slide settings, the running queue, cancellation and recovery.
4. Expand the document corpus with explicitly shareable scans, multi-column PDFs, varied Word styles, charts and wider tables. Record editing checks in presentation editors and correct the highest-impact extraction or layout defects first.

## Candidate improvements

| Opportunity | Evidence to collect before implementation |
| --- | --- |
| Review and edit a document outline before exporting slides | Identify recurring heading and reading-order errors across the expanded corpus. Measure the time users spend fixing them in the presentation editor. |
| Extend editable chart and figure support | Gather representative documents with additional chart families and complex figures. Validate source data and editability in the exported deck. |
| Split or merge multi-page raster outputs | Confirm how users want to name, group and recover a partially completed multi-page export. Keep each published file collision-safe. |
| Explore richer local document analysis | Compare Vision and the current deterministic layout with candidates such as Docling or MLX on the same shareable fixtures. Record accuracy, latency, memory, model licenses and download size. |
| Wider distribution | Evaluate Developer ID signing and notarization if distribution requirements change and an authorized signing identity is available. Keep local development builds reproducible. |

The project defaults to on-device processing and zero additional cost. Any paid membership, service, model or infrastructure requires separate approval. [Costs and dependencies](COST_AND_DEPENDENCIES.md) · [Licenses](DEPENDENCIES_LICENSES.md)

# Morph 0.3 development

The November 22 brief authorizes R01–R08 on the separate private development branch `codex/v0.3-product-overhaul`. The product, interface, documentation for users and layouts use English. The baseline is Morph 0.2.0 build 2 at `042c62e`. Research and delivery use local resources with zero additional fees.

| Scope | Implementation and validation target |
| --- | --- |
| R01, R02, R07 | Compare four native visual designs. Prototype the file-centered petal interface with spatial selection and a continuous transition. Capture actual Mac windows over neutral and patterned backgrounds. Check pointer, keyboard, motion and material fallbacks. |
| R02, R06 | Keep Finder Services and Open With. Add explicit, local pasteboard intake for copied Finder items. Verify a new fast path with real selected files. |
| R03, R05 | Offer output previews from the same media encoder as export. Verify resizing, compression, combined image PDFs, PDF page extraction and capability-gated still image codecs. |
| R03, R04 | Repair mixed-page OCR, missing PDF figures and false headings. Build a real slide plan for faithful conversion and deterministic presentation mode. Expose scope, warnings and page previews before writing editable PPTX. Re-render and edit the results. |
| R06, R08 | Preserve private queue recovery, validated exclusive output, accessibility and deployment compatibility. Build and install the universal Release package. Record repeatable commands, measurements, evidence and physical hardware limitations. |

First restore the prior revision in an independent directory, build, run its 41 tests, and verify the private baseline ref. Compare the new revision with those results using an independent Release build, real fixtures and an installed desktop app. Keep source documents and raw logs in ignored local evidence directories.

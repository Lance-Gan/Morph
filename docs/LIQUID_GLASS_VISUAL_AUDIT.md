# In-place overlay visual audit

## Reference review

Public assets and example source were reviewed on 22 November 2026. Images in this table are vendor-hosted. The repository evidence directory contains Morph's own captures.

| Source reviewed | Observed behavior or image detail | Morph decision |
| --- | --- | --- |
| [Tangerine press kit](https://www.tangerineformac.com/press), [conversion](https://www.tangerineformac.com/press/screenshots/conversion-wheel.png) and [advanced tools](https://www.tangerineformac.com/press/screenshots/advanced-tools.png) | The first image places the file at the exact center with large flat sectors. The advanced-tools shot keeps Finder visible and shows actions around a thumbnail at the edge of its window. | Keep the source visible and leave open air between independent targets. Clamp the hosting panel to the visible display. |
| [Swivel wheel and animated demo](https://github.com/jonathanlotan/Swivel#one-gesture-three-rings) | The three supplied stills distinguish conversion, crop and sharing. A saturated blue active wedge is visible even behind a dragged thumbnail. The animation also shows the drop destination and pointer moving together. | Provide selection feedback with an outline and color. Limit the first level to six items and use a searchable list for overflow. |
| [FileToX screenshot, preview and video](https://github.com/mabyko/FileToX#see-it-in-action) | The standalone screenshot uses a dark disc and central cancel command. Frames from its 20-second movie at 2, 10 and 16 seconds show the Finder selection, highlighted JPG wedge and adjacent output. | Preserve a center cancel zone, pointer-relative placement and an English completion message that names the file. |
| [DockFix developer’s current Radial showcase](https://www.appverge.net/Apps/Radial/Showcase.webp) | The supplied DockFix image returned 404. Its developer now lists Radial separately. The current official image shows directional items and a central dismissal hint over mountain scenery. | Give the center a visible Cancel label, preserve the desktop and make directional targets reachable with arrow keys. |
| [CleanShot X Quick Access Overlay](https://cleanshot.com/features#quick-access-overlay) and [current quick-actions image](https://cleanshot.com/img/features/quick_actions.png) | The old hashed image returned 404. The current image shows a small action surface with additional commands in a native menu. | A routine save ends in a short capsule. Expanded options occupy their own small surface. |
| [PopClip official image](https://www.popclip.app/hero-1.png) | The original reference and official image show the selected text and a narrow adjacent toolbar with a single highlighted command. | Display only targets that accept every selected file. Use one action to commit a conversion. |
| [Dropover shelf](https://dropoverapp.com/assets/images/articles/4-6-0_color_labels.jpg) | Three detached cards show different files and their visual identities against a vivid background. | Show a bounded real thumbnail for a single source or a clear count for a batch. |
| [Raycast List](https://developers.raycast.com/api-reference/user-interface/list) and [extension review](https://developers.raycast.com/basics/prepare-an-extension-for-store) | The official API describes filtering by display text and keywords, loading feedback and query-driven actions. | Search display names and extensions, preserve the original ordering and keep selected results keyboard-accessible. |

The interactive Swivel web demo could not be opened in the web reader. Its original GIF and all three official stills were retrieved and inspected directly. FileToX's published video was decoded locally for review. The references did not grant redistribution rights for commercial product art. No competitor artwork is included in Morph.

## Source comparison

Swivel's MIT-licensed drag watcher arms around mouse activity and inspects drag state while active. Its radial panel uses a borderless nonactivating window, a native drop view above SwiftUI, and separates central cancellation from an external drop. Its geometry explicitly distinguishes inner and outer rings. Morph follows the principle of separating file provenance and spatial selection. Its Bezier lenses and overflow policy are independent. [DragWatcher](https://github.com/jonathanlotan/Swivel/blob/main/Converter/App/ShiftDrag/DragWatcher.swift) · [RadialPanel](https://github.com/jonathanlotan/Swivel/blob/main/Converter/App/ShiftDrag/RadialPanel.swift) · [RadialGeometry](https://github.com/jonathanlotan/Swivel/blob/main/Converter/App/ShiftDrag/RadialGeometry.swift) · [License](https://github.com/jonathanlotan/Swivel/blob/main/LICENSE)

FileToX's MIT-licensed GlobalDragMonitor prepares a pasteboard generation at mouse-down, gates file URLs and clears its release timer and pending work at the end of the gesture. Its documented activation path considers Accessibility access. Morph's input and window layers maintain their own permission model. [GlobalDragMonitor](https://github.com/mabyko/FileToX/blob/main/Sources/Platform/GlobalDragMonitor.swift) · [Activation documentation](https://github.com/mabyko/FileToX#see-it-in-action) · [License](https://github.com/mabyko/FileToX/blob/main/LICENSE)

## Morph screenshots

| Surface | Capture and observation |
| --- | --- |
| White Finder-style canvas | The file thumbnail retains colored detail. The full sample filename fits the hub. Each action has a visible lower edge. [Pure white](evidence/v03/in-place/ring-white.png) · [pale gray](evidence/v03/in-place/ring-light.png) |
| Dark desktop | The selected first target has a second bright outline. Other controls have a thin silver rim and independent contact shadows. [Dark](evidence/v03/in-place/ring-dark.png) |
| Busy wallpaper | The original hard-edged stripes remain sharply visible between petals. Inside them the strips soften and tint the material while the action names stay crisp. [Striped background](evidence/v03/in-place/ring-terrain.png) |
| Solid accessibility renderer | The identical backdrop shows no stripes inside the opaque controls. The selected target has a heavier outline. Both setting inputs were supplied directly to the production renderer. [Solid](evidence/v03/in-place/ring-solid.png) |
| Transparent host | The corner alpha is below 0.01. There is no full-surface backing rectangle. [Window-only alpha capture](evidence/v03/in-place/ring-transparent.png) |
| Multiple files, search and completion | [Two-file selection](evidence/v03/in-place/ring-pair.png) · [filtered results](evidence/v03/in-place/ring-search.png) · [saved output](evidence/v03/in-place/ring-saved.png) |

The source is an original generated landscape, exported locally to a one-page PDF. The chooser asks the conversion engines for available outputs. The five visible options for the PDF in this run were JPEG, PNG, Markdown, Slides and Outline. Screenshot size is 1020 × 740 pixels at 2×. The transparent overlay is 360 × 320 points centered in this 510 × 370 point test scene.

## Iteration and white-background readout

Round one showed weak pale-surface edges, a generic center glyph, and accidental contact between the lowest target and list switch. The revised material has a light upper lip, a darker lower edge, a small external shadow and wider separation from the list switch. The file now uses a size-limited off-main thumbnail, and a short filename can tighten by 12% before truncating in the middle. Long originals remain available to accessibility through the complete label.

| Sampled rendered region | Pure white | Pale gray | Dark | Stripes | Solid on stripes |
| --- | ---: | ---: | ---: | ---: | ---: |
| JPEG label | 17.46 | 16.67 | 11.36 | 11.99 | 14.94 |
| Sample filename | 17.46 | 16.67 | 13.62 | 14.58 | 14.94 |
| Cancel label | 12.25 | 12.47 | 8.49 | 12.61 | 6.79 |

Numbers are sampled luminance ratios in these specific raster captures. ColorSync converted the original Display P3 PNGs to sRGB. Within each label box, the comparison used the 90th and 5th percentiles of linearized relative luminance with a 0.05 offset. Top-left logical rectangles at 1× were (233,92)–(277,107), (207,185)–(303,198) and (237,203)–(273,215). This measures rendered local separation for the provided backgrounds. It does not certify all desktop images, text sizes, assistive technologies or display settings.

See the [reproduction commands, test and timing limits](V03_VISUAL_QA.md), [recording of the native control](evidence/v03/in-place/in-place-material.mp4) and [separate Finder and desktop integration evidence](IN_PLACE_OVERLAY_QA.md).

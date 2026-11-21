# Native workflow and performance verification

## Results on November 22, 2026

The native SwiftPM XCTest run built all targets with Swift warnings treated as errors in 10.95 seconds. Tests started at 03:29:45 and finished at 03:31:31 UTC+08. **All 41 tests passed with zero skips** in 105.589 seconds, exit 0. The machine had an Apple M4, 10 logical CPU cores and 16 GiB memory. The toolchain was Xcode 26.2 (17C52), Swift 6.2.3, targeting arm64 macOS 26.6.1 (25G76). These are Debug test-process measurements on one active display.

| Measurement | Observation |
| --- | --- |
| Burst conversion | 384 verified JPEG deliveries in 1.078 s, using 1.003 process CPU seconds |
| Memory during the burst | Current RSS went from 39.4 to 37.4 MiB. The process peak stayed at 84.9 MiB. |
| Intake for 32 URLs | Median 6.3 ms, maximum 6.9 ms over 12 batches |
| Selection to actionable petals | First 75.8 ms, median 12.7 ms, maximum 75.8 ms over 12 actual JPEG activations |
| Paced stability | 45 batches and 180 JPEGs in 97.214 s including idle time. All four outputs were present for each batch. |
| Resources between batches | RSS was 82.8 MiB after the first idle period, peaked at 82.8 MiB across idle samples and ended at 37.9 MiB. The descriptor count was five in every sample. |
| CPU after the last delivery | The XCTest process consumed 0.0039 CPU seconds during a 3.097-second idle interval. |

The 41 tests comprise three performance, five document, twelve raster/PDF, nine workflow, four panel-model, three native-window, two petal-layout, two window-placement and one Finder-pasteboard test. The final log is `build/evidence/v3-strict-xctest.log`. An earlier complete paced run also passed all 41 tests in 105.510 seconds (`build/evidence/v3-final-xctest.log`). The final run’s six 1160 × 960 PNG captures are in `build/evidence/v3-final-ui/panel-A2A02AD9-0843-4971-B0B4-050D3CE6FE26/`. Content fixtures are in `build/evidence/v3-final-content/`.

## Reproduction

Run from the Morph repository on a logged-in Mac with Xcode installed. The capture test asks WindowServer for windows belonging to the test process. The performance tests use generated files and a separate temporary workflow journal for each run.

```sh
mkdir -p build/evidence/v3-final-ui build/evidence/v3-final-content
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
export MORPH_RUN_BENCHMARKS=1
export MORPH_PANEL_CAPTURE_DIR="$PWD/build/evidence/v3-final-ui"
export MORPH_CONTENT_CAPTURE_DIR="$PWD/build/evidence/v3-final-content"
/usr/bin/caffeinate -du /usr/bin/xcrun swift test -Xswiftc -warnings-as-errors > build/evidence/v3-strict-xctest.log 2>&1
```

## Coverage

| Area | Checks |
| --- | --- |
| Image and PDF conversion | Real codec input and output, transparency, orientation, crop and rotation, visible annotations, invalid data, memory bounds, symlinks, permission errors, cancellation and racing publications |
| Document conversion | Multipage PDF, local OCR, multilingual Markdown, editable slide content, outline export, DOCX media and tables, wide-table pagination and malformed archives |
| Queue and recovery | Inputs received during export, pause, cancel and retry, missing files, revoked directory access, frozen preferences, interrupted delivery reconciliation, history limits and unreadable journals |
| Native interaction | Status item opens and reopens the window, numeric shortcuts convert a file, arrows and drag select petals, Escape dismisses, each target can be reached, placement at screen edges and secondary-display coordinates |
| Finder input parsing | Ordered file URLs on a native pasteboard and rejection of web URLs |

Window captures show the empty panel, a ready selection in light, dark and increased contrast appearances, the compact list and a completed conversion. Generated content fixtures include actual PDF, DOCX, PPTX, Markdown and OPML files. The full log and captures stay under the ignored local `build/evidence/` directory.

## Measurement boundaries

The burst test delivers twelve batches of 32 copies of the app’s 320 × 192 PNG. Each batch inspects the same filenames, detects supported formats, writes verified JPEG copies under collision-free names and journals every delivery. The assertions compare all 32 inputs to their original bytes, require exactly 384 JPEG files and check all twelve completed journal records. The timer also includes the final audit and graceful shutdown.

The panel benchmark hosts the shipping SwiftUI view in a native 580 × 480 window. Its clock starts when the model receives the URL. It stops when the window accepts the number key and a conversion enters the running state. Each of the twelve JPEGs must subsequently complete and support a reverse conversion. Launch Services, Finder dispatch, display refresh and animation duration are outside this interval.

The paced test schedules 45 four-file batches with two idle seconds between batches and three final idle seconds. It samples the live XCTest process after each quiet period and checks all 180 output filenames, the 40 retained completed records, an empty queue, and cleanup of temporary outputs and the delivery receipt. Resident memory comes from Mach task information, peak memory from `getrusage`, CPU time from `clock` and open descriptors from `/dev/fd`. This short run exercises repeated use and history eviction. Multi-hour endurance, very large documents, and system-level latency under memory pressure need separate measurements.

## Separate application launch measurement

The installation smoke test measured the interval from the Launch Services request until a visible Morph window of at least 300 × 300 points appeared. The installed development copy took **998.2 ms** with a fresh process and **106.3 ms** when reopened in that process. After a three-second pause, `ps` sampled **72,352 KiB RSS** and **0.0% CPU**. A separate launch of the build-directory copy took **398.6 ms**. Disk caches and other applications were left in their ordinary state. These individual observations are recorded in `build/evidence/t08-launch.log` and reproducible with `scripts/measure-launch.swift`.

# Morph 0.4 performance, output safety and recovery

## Build 10 on the M4 Mac

One native Release process handled 450 four-file batches over **947.034 seconds**. All 1,800 JPEGs independently reopened and fully decoded at 320 × 192 after the resource sampling ended. The four PNG inputs retained their original bytes. The workflow kept the latest 40 completed records, left no delivery receipt or staging directory and preserved all earlier collision-numbered exports. Between batches the process had five open descriptors. RSS was 41.8 MiB after the first batch, peaked at 42.3 MiB and finished at 22.3 MiB. The final quiet interval consumed 0.0051 CPU seconds over 3.021 seconds. The test mixed actual conversion work with a two-second pause between batches. It exercised a single persistent queue and its file journal on the same product source as build 10. Reproduce with `MORPH_RUN_BENCHMARKS=1 MORPH_EXTENDED_WORKLOAD=1 xcrun swift test -c release -Xswiftc -enable-testing -Xswiftc -warnings-as-errors --filter testPacedWorkloadAndIdleResources`. The log is `build/evidence/v04/build10-reviewed/paced-450.log`.

Under Rosetta, the Intel test executable delivered 180 JPEGs in 45 paced batches over 95.988 seconds. Between batches it held five open descriptors. Resident memory went from 34.0 MiB to 27.1 MiB and peaked at 34.5 MiB. After the last batch it consumed 0.0120 CPU seconds over 3.060 idle seconds. In the separate fast workload the same process delivered 384 JPEGs in 1.401 seconds. These timings came from the translated x86_64 Release process on an M4. [Verified suite and reproduction](TESTING.md)

The Release test window took a median of 11.7 ms to activate a warm JPEG target across 12 selections. The first activation took 71.3 ms. Across 407 display-link intervals the median was 8.33 ms, p95 was 9.12 ms and the longest was 39.61 ms. These figures describe the test window on one display. [Field recordings](V04_VISUAL_QA.md)

The queue completed 45 paced batches and 180 deliveries in 95.101 s. The open-descriptor count stayed at five between batches. Idle RSS was 43.7 MiB after the first batch, peaked at 45.4 MiB and ended at 30.6 MiB. The process used 0.0051 CPU seconds in its final 3.046-second idle interval. The separate installed test with a 161-file native drag verified every PNG. The longer sleep and wake observation below used build 8. [Release and installed-batch checks](TESTING.md)

## Build 9 native window timing and build 8 residency

On November 29 the build 9 Release test window activated twelve JPEG targets with a warm median of 10.1 ms. The first activation took 95.8 ms. Its 407 display-link intervals had a median of 8.33 ms, p95 of 9.27 ms and maximum of 46.96 ms. These timings cover the test window on the M4's single display. [Release checks](TESTING.md)

The verified build 8 installation was still responding to a real Finder Service more than 60 hours after its launch on November 26. The November 29 trial generated a 64 × 32 PNG and retained Finder focus. Unified log entries for the same PID, executable and path corroborated the later operator observation. A full wake was logged about six minutes before the conversion. This measures residency across normal sleep and a successful subsequent invocation. [Independent process and field evidence](V04_INDEPENDENT_REVIEW.md)

## Build 7 native window timing

On the M4, twelve JPEG activations in the Release test window took a median of 9.2 ms from a warm selection to an actionable ring. The first and slowest took 53.7 ms. A separate display-link measurement recorded 409 intervals, with a median of 8.33 ms, p95 of 12.50 ms and maximum of 30.32 ms. These numbers cover the native test window on one display. The real Finder recordings have different starting points and include the physical drag and the test driver's motion. [Release tests](TESTING.md) · [Installed Finder footage](V04_VISUAL_QA.md)

## Build 6 repeat check

The frozen build 6 archive repeated the real two-process recovery fixture. The first child intentionally exited 73 immediately after publishing a PNG. After reopening the saved queue, the second child retained that verified output and finished the two remaining pages. Independently decoding all three files confirmed page order 3, 1, 2, with the original PDF SHA-256 and the first output unchanged. The runner exited 0. Local log `build/evidence/v04/build6-reviewed/interrupted-media-recovery.log`. Run `scripts/test-media-recovery.sh` to reproduce with generated data.

In the same archive's Release suite, 45 paced batches completed 180 deliveries in 97.200 seconds. Descriptor counts stayed at five between batches and the process consumed 0.0044 CPU seconds in the final 3.021-second quiet interval. These measurements describe the queue test process. [Release suite and window timings](TESTING.md)

Test host on 2026-11-25: Apple M4, macOS 26.6.1, Xcode 26.2. The comparison used the archived 0.3 commit `20775ef` and the v0.4 working tree on the same machine. These figures describe this run under ordinary concurrent desktop load.

## Conversion and persisted queue

| Workload | 0.3 | 0.4 | Test boundary |
|---|---:|---:|---|
| 24 MP PNG → JPEG, Release median wall time over 12 conversions | 0.604 s | 0.673 s | The same generated 6,000 × 4,000, 32,419,855-byte input. Four processes per version, three runs each, interleaved. |
| Process CPU per large conversion, median | 0.523 s | 0.520 s | Includes decode, encode, verification and exclusive publication. |
| Largest sampled process peak RSS during those conversions | 444.8 MiB | 368.8 MiB | High-water marks include runtime caches and the fixture verifier. Every JPEG held 14,939,765 bytes. Independent reads checked format and dimensions. Source SHA-256 remained unchanged. |
| 384 sequential, independently published JPEGs through the queue | 1.012 s | 1.355 s | Debug XCTest with real source files, private journal and destination. |
| 32-file target inspection, median / maximum | 3.2 / 10.3 ms | 6.4 / 10.1 ms | Sampling and suite order differed. |
| Warm selection to action, median of 12 invocations | 10.6 ms | 11.0 ms | Initial invocation took 86.8 ms and 64.4 ms respectively. This excludes human input and display refresh. |
| 45 paced batches, 180 files | 97.520 s | 97.186 s | Includes a two-second pause between batches. Maximum descriptor count between batches stayed at five in both runs. |
| Quiet interval after final batch | 0.0047 CPU seconds / 3.022 s | 0.0045 CPU seconds / 3.002 s | XCTest process. The 0.4 RSS after its first, highest and final idle samples was 42.0, 42.8 and 39.4 MiB. |

The separate 0.4 Release rebuild repeated the large conversion in 0.604, 0.511 and 0.478 seconds, peaking at 364.5 MiB. The measured wall-time difference between versions exceeded the CPU difference. Individual trials varied substantially, so these observations cannot establish a version-wide speedup. The full workbench and Finder renderer require separate measurements.

To reproduce the large-file workload, build the ConversionCore target for Release and compile [the driver](../scripts/profile-media.swift) against its module and object files. Run `prepare` once in an empty temporary directory, then `run` against the same fixture for both versions. The original comparison log is `build/evidence/v04/performance/large-input-final.log`; the independent repetition is `independent-large.log` beside it. The 0.3 strict log directory is recorded in `build/evidence/v04/baseline-path.txt`.

For the queue measurements, run `MORPH_RUN_BENCHMARKS=1 xcrun swift test -Xswiftc -warnings-as-errors --filter 'ConversionCoreTests|BatchPerformanceTests'`. In an isolated source snapshot all 30 cases ran, with zero failures in 100.485 seconds. The later document-fidelity fix received its own nine-case strict run. Detailed results are in `build/evidence/v04/performance/strict-core-batch.log` and `build/evidence/v04/document/folio-regression.log`.

## Verified publication and interruption

The media core reopens finished encodings, checks page counts or pixel dimensions, and publishes exclusively from private staging on the destination volume. A same-name destination forces a new numbered path. Tests exercised an existing file and symlink, multiple simultaneous publishers, an unwritable destination, invalid selections, a cancelled task, ordered page selection and rejection of animated input. Each proof uses synthetic files. Source protection and cancellation cleanup have automated coverage. An abrupt process exit before cleanup can leave a private scratch directory. [Native conversion cases](../tests/ConversionCoreTests/ConversionTests.swift) · [Media recipe cases](../tests/ConversionCoreTests/MediaTests.swift)

Run `scripts/test-media-recovery.sh` on a Mac with Xcode. It builds the current sources and opens a dedicated temporary session. The first child exported page 3 of a generated three-page PDF, then called `_exit(73)` after the verified rename and before the ordinary journal cursor update. The second child reopened the production journal, matched the receipt to the published inode, recovered one file and finished pages 1 and 2. Exactly three files existed with original page numbers 003, 001 and 002. Each decoded to 160 × 100. The original PDF digest and first PNG contents matched. The receipt was cleared. The operator observed child statuses 73 and 0. [Recovery fixture](../scripts/check-media-recovery.swift) · [Recovery runner](../scripts/test-media-recovery.sh)

## Recorded motion cadence

Read video-frame presentation timestamps with `ffprobe -select_streams v:0 -show_frames -show_entries frame=best_effort_timestamp_time`. In the 0.4 native receipt film, the 2.67–3.40 s interval covers the check and expanding message. The 28 adjacent recorded-frame intervals ranged from 15.0 to 40.0 ms, with a 16.7 ms median. An opening 0.75 s sample of the 0.3 native material film had 41 intervals between 16.7 and 25.0 ms, also with a 16.7 ms median. The clips exercise different actions, and a variable-rate screen recording can omit unchanged frames. Screen-presentation timestamps, display refresh deadlines and app frame callbacks are separate measurements. These samples support inspection of the recorded motion sequence on this Mac. [0.4 native material recording](evidence/v04/ring/material-and-receipt.mp4) · [0.3 recording](evidence/v03/in-place/in-place-material.mp4)

## Installed app at rest

Both GUI operators reserved a quiet handoff with the development app installed from the disk image (tested executable SHA-256 prefix `0c271adb28fecfc8`). The sampler checked the executable path against the exact temporary Applications/Morph.app copy. Over 20 seconds, eleven samples of that PID ranged from 50,048 to 53,536 KiB RSS (48.9–52.3 MiB). It started at 51,968 and ended at 51,920 KiB. Cumulative process CPU advanced from 0.31 to 0.36 seconds, about 0.25% of one core over the interval. The cumulative display has 0.01-second resolution. Raw UTC timestamps and `ps` counters are local at `build/evidence/v04/performance/installed-idle.txt`. This is a single short observation of the installed Release on this Mac.

## Coverage limits

The reviewed executable (`1faacc40823e050ddfeedf182b0215d3700df1e59b4504abfc8a6250344db417`) also remained resident across a naturally occurring system sleep event. The dedicated test instance started at 23:32:53 local on November 25. The power log reported Sleep at 23:41:23, Wake at 23:41:24 and DarkWake at 23:56:23. At 00:03:07–00:03:27 on November 26 it had the same PID and start time. In five locked-session samples its RSS ranged from 27,904 to 28,704 KiB and the cumulative CPU counter stayed at 9.80 s at displayed precision. These measurements reflect a locked session with the earlier GUI trial already stopped. An actual gesture after the account holder next unlocks the console is still outstanding. The redacted evidence is local at `build/evidence/v04/performance/reviewed-sleep-observation.txt`.

After ordinary console unlock on November 26, the morning handoff found the same build 4 test process. At approximately 11:25 local time, `ps -ww -o pid=,lstart=,command=` still reported PID 62641, start time November 25 at 23:32:53, the reviewed installation path and its isolated queue flag. NSWorkspace returned the same bundle and PID before normal termination. This establishes over eleven hours of background residency spanning sleep and unlock. CPU and memory were sampled only during the shorter intervals above. The subsequent interactive run used the separately installed build 5.

The original 97-second comparison and the later 947-second build 10 run cover paced active use. The build 8 residency observation also includes a successful gesture after a natural wake. Multi-hour continuous active use, physical Intel or macOS 14 devices, memory pressure under other foreground workloads and frame pacing across multiple displays still require separate evidence. [Earlier desktop baseline](QA_WORKFLOW_V3.md)

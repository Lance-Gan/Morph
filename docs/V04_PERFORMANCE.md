# Morph 0.4 performance, output safety and recovery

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

## Coverage limits

The 97-second queue exercise covers frequent requests and a short quiet period. Multi-hour desktop residency, system sleep/wake, physical Intel or macOS 14 devices, hardware pressure under other foreground workloads, and frame pacing in every display/Space combination require separate evidence. No system sleep was initiated during these checks. [Earlier desktop baseline](QA_WORKFLOW_V3.md)

# Converting with Morph

In Finder, drag one or more files and hold **Shift** to open the ring beside the pointer. Release on the desired format. For a keyboard selection, **Show Morph Ring** is in Finder’s Services menu. Its default shortcut is **⇧⌘M**. Morph offers formats supported by the whole selection and saves each verified copy beside its source by default. You can start another batch while the first runs. Click the Morph menu bar icon, then **Activity**, to review jobs and reveal saved files. [Watch the build 10 Finder gesture](evidence/v04/build10/finder/A-shift-drag.mp4) · [Keyboard setup](FINDER_SHORTCUT.md)

## Queue controls

- **Pause** lets the file currently being written finish. **Resume** starts the next remaining file. One worker processes one input at a time. The counter reports verified files saved.
- **Cancel** stops queued work immediately and requests cancellation of work in progress. A synchronous system encoder can take time to return. A copy already published remains available.
- **Retry remaining** resumes at the first input without a recorded output. Restoring access to a missing input or an unwritable folder can allow the same job to succeed.
- Closing the panel keeps the queue running. Quitting Morph requests cancellation and waits for the active worker to clean up. At the next launch, resume queued jobs or retry interrupted work in Activity.
- **Clear finished activity** removes records belonging to finished, failed, cancelled and interrupted jobs. Queued jobs, running jobs and exported files are preserved.

For example, drag `Morning.heic` and `Harbor.heic` together and choose **PNG**. If the first folder accepts new files and the second is read-only, `Morning.png` is already saved. The failure identifies `Harbor.heic`. Once its destination is writable, open **Activity**, find the batch and choose **Retry remaining**. Morph creates `Harbor.png` and keeps the first copy in place. The job can also be resumed this way after reopening Morph.

If `Harbor.heic` is readable and its folder must stay read-only, select just that file in Finder. Open the ring, choose **Advanced**, select JPEG and use **Choose…** beside the output folder. Select a writable folder, then choose **Preview result** and **Export**. This creates a new export with its own destination. If that folder already contains `Harbor.jpg`, Morph creates `Harbor (2).jpg`. Your usual destination and the earlier copy stay intact. [Tested recovery example](TESTING.md)

## Output settings and presets

In **Options**, choose a destination folder or select **Reset** to save beside each source. Mark favorite formats to put them first among the available actions. JPEG quality applies to JPEG exports. A named preset stores the format, destination, quality and presentation settings together. Its **Run** button is available when the entire selection supports that format. Each queued job keeps the settings it had when it was submitted.

A destination that becomes inaccessible produces a per-job error. Restore folder access to retry the job, or choose the source again and queue it with a different destination. Existing output names get numbered copies. The app stages and validates each copy on the destination volume before publishing it with an exclusive rename.

## Local records and recovery

Morph stores file locations, job status, preferences and presets under `~/Library/Application Support/Morph/`. File contents stay out of this journal. The journal and delivery receipts have owner-only permissions. Activity retains the 40 most recent terminal jobs plus pending and interrupted work. A second concurrently running copy of Morph uses a temporary session, preventing competing writes to the same journal.

A receipt records the current file's intended output and filesystem identity before publication. After an interruption, Morph checks that identity at the intended path. A matching delivered output advances the recovered job exactly once. A different file at the same name is preserved. Retry processes the unfinished suffix of the job. For files moved, modified or removed outside Morph during this recovery window, inspect the destination before retrying. A corrupt journal is preserved and the app displays a temporary-session notice. Abrupt process termination during encoding can leave a hidden staging directory in the destination. Normal cancellation and quit clean up staging.

## Verification

On November 22, 2026, the integrated Swift package ran nine workflow tests on macOS 26.6.1 with Xcode 26.2. All passed. The tests used synthetic files and a temporary journal. Run `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test --filter WorkflowTests`. The local run is recorded in `build/evidence/v3-workflow-recovery.log`.

| Scenario | Result checked |
|---|---|
| Queued work across relaunch | Two jobs restore paused with independent destinations. A recalled preset produces a numbered, decodable copy at the original settings. |
| Pause, cancel and retry | Only the current file finishes on pause. Retry saves the remaining file and preserves the first output. |
| Another Finder selection during a batch | Each batch keeps its own inputs, outputs and visible result. |
| Missing source and normal quit | Restoring the missing input allows retry. Quitting mid-batch waits for cleanup and leaves the inputs byte-identical. |
| Interruption at publication | A real output published by the engine is recovered after recreating the rename-to-journal gap. An unrelated replacement at the same path is rejected. |
| Directory write permission removed | Setting the synthetic destination to mode 0500 causes a clean failure with zero outputs. Restoring mode 0700 and retrying produces one copy. The test does not change macOS privacy grants. |
| History retention and concurrent sessions | Forty terminal records remain alongside queued and interrupted work. A second instance cannot overwrite the owner's journal. |
| Damaged journal | The original journal bytes are preserved during a temporary session. |
| PDF capability limits | A valid single-page PDF larger than the document-processing limit still offers PNG and JPEG. |

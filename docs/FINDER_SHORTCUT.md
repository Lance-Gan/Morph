# Open the ring from Finder

Select one or more files in Finder. Leave the pointer beside the selection and press **Shift–Command–M**. Finder sends the selected file URLs to **Show Morph Ring**, which can launch Morph on demand. You can invoke the same command from **Finder → Services → Show Morph Ring**. Choose a format in the ring to convert beside the source, subject to the current output-folder preference.

**Control–Command–M** is a second entry while Morph is running. It registers the M key position with the system only while Finder is frontmost. This shortcut can ask for Automation permission so Morph can read the selection. The system controls the prompt. If switching focus dismissed the request, return to Finder and press the shortcut again. You can review the permission under **System Settings → Privacy & Security → Automation → Morph → Finder**. The Services entry works independently.

## Change the Services shortcut

Open **System Settings → Keyboard → Keyboard Shortcuts → Services**, find **Show Morph Ring**, and set your preferred combination. If the command is missing, launch the local Morph.app once and check the Services list. Finder or a previously installed service may already use a shortcut. The menu displays the effective assignment. Apple's recommended service declaration accepts a single character, with uppercase M requesting Shift and Command. [Apple Services Properties](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/SysServices/Articles/properties.html) · [Apple's keyboard shortcuts](https://support.apple.com/en-us/102650)

## Selection, permission and cancellation

The file Service is restricted to Finder by bundle identifier. It reads the pasteboard supplied with that specific request. The existing **Convert with Morph** service still opens the workbench. Services and the hotkey leave the general clipboard untouched.

The running-app shortcut uses the macOS SDK's Carbon Event Manager to reserve one exclusive chord. On leaving Finder it releases the chord, cancels any in-flight selection read and invalidates that request. An exclusive registration conflict reports the Services route. On invocation Morph captures the pointer position and the frontmost Finder process identifier. On a background task it requests permission only for the read command and sends Finder a read of its selection. For returned object specifiers it reads the item URL. File order and original paths are preserved. An empty, unresolved or nonlocal selection produces a message. Before showing the ring, Morph rechecks the foreground process and focus generation. [Apple workspace activation notification](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification) · [Apple Events usage description](https://developer.apple.com/documentation/bundleresources/information-property-list/nsappleeventsusagedescription) · [Apple Events entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.automation.apple-events)

Technical references on the test Mac were Xcode's HIToolbox `CarbonEvents.h` for `RegisterEventHotKey`, `UnregisterEventHotKey` and `kEventHotKeyExclusive`, and the system Finder scripting dictionary at `/System/Library/CoreServices/Finder.app/Contents/Resources/Finder.sdef` for `sele` and `pURL`. The application does not install an event tap for either keyboard entry.

## Verification

On macOS 26.6.1, Swift 6 typechecking with warnings as errors succeeded. `xcrun swift test --scratch-path build/v03-shortcut-tests --filter FinderShortcutTests -Xswiftc -warnings-as-errors` passed both tests. They check real Apple event descriptor encoding, ordered mixed URL/object selection, Unicode/escaped filenames, empty selection and refusal to return partial or remote results. They use synthetic selections. Both application property lists passed `plutil -lint`. The built Morph.app contained both declared Services and the Finder usage string. `codesign -d --entitlements - build/Morph.app` confirmed that its signature carries the Automation entitlement.

A separate Carbon probe in the logged-in window session registered the actual Control–Command–M chord, attempted a conflicting registration, released the first reservation and registered again. Status codes were 0, −9878, 0 and 0. Local probe source and output are under `build/evidence/v03-finder-shortcut/`. These checks do not grant Automation. For the signed application's live Finder and ring results, see [Testing](TESTING.md).

### Reproduce the separate physical drag check

Build the local Morph.app, open it, enable its Shift-drag preference, and choose the source folder as the output destination. The isolated FinderDragUI scheme uses the shipping binary and Apple's public XCTest mouse APIs. Run `scripts/test-finder-drag.sh build` for a compile-only check. In an interactive Mac login already authorized for XCTest UI automation, run `scripts/test-finder-drag.sh run` while the pointer and keyboard are free.

The test opens a newly created temporary **Morph Ring QA** folder with a synthetic 64 × 32 HEIC. It locates that exact file in the named Finder window, computes the southeast PNG petal from the file's on-screen position and the display's visible frame, then Shift-drags with a slow pointer movement and a brief hold. The drop must stay inside the fixture window. A passing run independently decodes the output and compares the original with the fixture. Evidence includes an XCResult bundle in the test runner's temporary derived-data directory and the window and pointer geometry under `build/evidence/v03/`.

The optional QA recorder is used only when both the approved `build/evidence/v03/record` executable and the `record-drag.enabled` marker are present in that directory. The runner waits for the fixture-only recorder's ready marker and signals stop after the test. XCTest setup and recording depend on the permissions of the local login. Inspect the run result before treating a build or skipped test as a completed drag.

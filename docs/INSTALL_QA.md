# Morph installation checks

## Morph 0.4.0 build 11

Product commit `f0ad314480f03f2718f14e07c1ea1a1c973ff292` supplied two independent clean archives. All 64 versioned source, resource, project and test files compared byte for byte. The signed Release app contains arm64 and x86_64. The operator mounted the DMG read-only, copied the application into a fresh installation directory, expanded the ZIP, compared the bundles, verified their strict signatures and ejected the image. The installed executable passed a second deep strict verification after ejection. The standard per-user installation used for the preceding Build 10 field evidence still reports build 10.

| Local artifact | SHA-256 |
|---|---|
| `build/candidates/0.4.0-build11/Morph-0.4.0-build11-macOS-dev.dmg` | `1e72a46672df638f0c064a6101a8b6633e8410d53411125af3c49f728393c79a` |
| `build/candidates/0.4.0-build11/Morph-dev.zip` | `bc045e3bd1da6628fcc1fe3f53761d1d6e3ab83444b96ed7ce428e1fd81dfd73` |
| Installed executable | `bfeea2ce550d22918f65222e56e633785373a0dd30c2b9faff0ac120a26141c1` |

The packaging and installation commands were `bash scripts/package.sh` and `bash scripts/verify-install.sh build/Morph-0.4.0-macOS-dev.dmg build/Morph-dev.zip` in the frozen archive. Both exited 0. Inspect `build/evidence/v04/build11-reviewed/package.log`, `install.log`, `hashes.txt` and `source-comparison.log`. [Tests on the same source](TESTING.md)

## Morph 0.4.0 build 10

Two clean archives of product commit `8c6f841cab4518d6d38d7dd8892000b69723db78` supplied packaging and Release tests. On November 29 the frozen DMG mounted read-only, its app was copied to a separate test Applications directory, the ZIP was extracted and the image was ejected. The copied, archived and built bundles matched. The ejected installation passed deep strict ad-hoc signature verification and contains arm64 and x86_64 code. On the M4, all 87 Release cases passed after the console unlocked. [Verification](TESTING.md)

| Frozen archive artifact | SHA-256 |
| --- | --- |
| `build/candidates/0.4.0-build10/Morph-0.4.0-build10-macOS-dev.dmg` | `cd6db1c38e5f35ec2ce76c214146cfde0af70a54ab54842597833fa42d5af855` |
| `build/candidates/0.4.0-build10/Morph-dev.zip` | `e99005244eb39cc45b5451301096569a8043effc8b7665640d05334a19df65cd` |
| Installed executable after ejection | `939a2b30d40a68375df590848862891cf499cf23f970184f61fea611c2dda2c6` |

The installed Info.plist declares macOS 14.0. Both slices of the installed executable have a macOS 14.0 minimum in their Mach-O build commands and were linked with the 26.2 SDK. All eleven imported SwiftUI glass symbols in each slice are weak references. These checks cover the loader metadata. Running on macOS 14 hardware remains open. The readback is `standard-minimum-os.log` in the build 10 evidence directory. [Test coverage](TESTING.md)

**Standard user installation.** The system and account Applications folders initially had no Morph.app. The ejected app was staged in the account Applications folder, checked against the entire reviewed bundle, and published with `renamex_np(RENAME_EXCL)` to `~/Applications/Morph.app`. The installed copy again passed deep strict signature verification and both CPU-slice checks. Its executable matched the hash in the table. The system's Services cache had previously named a temporary build 4 copy as the provider of **Show Morph Ring**. A subsequent read of the same registry identified the new per-user build 10, the file URL input type and the expected shortcut. The installation needed neither a change of keyboard assignments nor a cache reset. Local records: `user-install.log`, `active-service.log`, and `service-after-install.log` in `build/evidence/v04/build10-reviewed/`. [Finder field results](TESTING.md) · [Apple’s Services testing guide](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/SysServices/Articles/providing.html)

**Workspace launch entry.** The previous link resolved to a temporary application directory that lacked both its manifest and its executable. The cause of those missing files was undetermined. A separate workspace Release build restored `build/Morph.app` using a signed product retained under `~/Library/Developer/Morph/LocalProducts/`. The old ZIP and DMG were copied to a local rollback directory. The new workspace app passed deep strict verification, includes both architectures and matches its own ZIP and ejected DMG copy. Its executable SHA-256 is `20e9e09e43205b03130c71524447cb4a696edc6e688098db39600dc33c792773`. The workspace DMG checksum is `29c3b9c5990607d988f6fddd4772a4cb3ceecdd2199416dc6a25551e42a1e6c6`. Use the table above for the separately archived candidate. [Build and installation commands](../README.md)

A separate storage regression performed three builds in a generated checkout. It kept an intentionally incomplete prior copy, selected a matching signed replacement on the next build, then reused that replacement. Moving the entire synthetic Xcode temporary directory away left `build/Morph.app` byte-identical to the reference application, with a valid signature. The three build logs and the check result are under `build/evidence/v04/build10-reviewed/storage-*`.

## Morph 0.4.0 build 9

The universal Release from `89398a0e25f598c527d4f2cdbb55ae01bc387490` was packaged, mounted read-only and copied to a separate Applications directory on November 29. After ejection, the copied app passed deep strict signature verification. The ZIP and Xcode product matched the installed bundle. Both arm64 and x86_64 slices target macOS 14. [Independent review](V04_INDEPENDENT_REVIEW.md)

| Artifact | SHA-256 |
|---|---|
| `build/candidates/0.4.0-build9-reviewed/Morph-0.4.0-build9-reviewed-macOS-dev.dmg` | `0cd4a5dde85d9f5e3a4b54b5ecbc6355454045ca6974d9795f7350ede3f6a45f` |
| `build/candidates/0.4.0-build9-reviewed/Morph-dev.zip` | `74ea19f1684fb31251845f4736f3689ffc553126e2ff152f7782d286ae42ecd8` |
| Installed `Morph.app/Contents/MacOS/Morph` | `c97e1cbe91faafa83ad645a19216969e6a89cff7555dce267fe716788bd1c681` |

Run `bash scripts/verify-install.sh` with the build 9 DMG and ZIP above to repeat the installer check. In a second launch on the M4 with the Intel slice selected, Finder ⇧⌘M → 2 saved a decoded PNG. **Open** on that receipt opened the exact output URL in Apple Preview. The process architecture was checked before and after the test. [Rosetta and Finder evidence](TESTING.md)

## Morph 0.4.0 build 8

A clean archive of product commit `acb4c3657b4138e8e4ef639b8e458c28e1be25b1` produced the local ad-hoc signed universal Release on the M4 Mac. The packager mounted the DMG read-only, copied the enclosed app, ejected the image and verified its deep strict signature. The installed bundle matched the ZIP and the independently built Xcode product. The app targets macOS 14 and includes both arm64 and x86_64 code.

| Artifact | SHA-256 |
|---|---|
| `build/candidates/0.4.0-build8-reviewed/Morph-0.4.0-build8-reviewed-macOS-dev.dmg` | `cd1c1ce1d6e1bb6f4d9f60112bc950ebec4743d263789730a738778a77e29e18` |
| `build/candidates/0.4.0-build8-reviewed/Morph-dev.zip` | `41dadba780cf3d3147fdae7a60027ec61d89cd2c48cf6a1199518694f0727aaa` |
| Installed `Morph.app/Contents/MacOS/Morph` | `3a064be2e0d87ee414789d9f2b03d65d9084e2f3e30e45f20832a3bad2f595f2` |

Run `bash scripts/verify-install.sh` with the DMG and ZIP paths above. The mounted and installed QA paths and command results are in `build/evidence/v04/build8-reviewed/{install,package}.log`. [Release and interaction checks](TESTING.md)

## Morph 0.4.0 build 7 · November 26

The clean product archive came from `d8df0de0d1777880299051922be192b34c138d41`. The local packager produced a two-architecture Release. After mounting the disk image read-only, the copied application matched the mounted app, the extracted ZIP and the separate clean Xcode product. Both architectures and the deep, strict ad-hoc signature were verified, including after ejection. The acceptance operators launched the ejected application from its separate temporary Applications folder. [Interactive and Release tests](TESTING.md)

| Artifact | SHA-256 |
|---|---|
| `build/candidates/0.4.0-build7-reviewed/Morph-0.4.0-build7-reviewed-macOS-dev.dmg` | `99e44882d0da4035124cdb1c8a7ad0292a9d6432c47df7fc938c375710a286f8` |
| `build/candidates/0.4.0-build7-reviewed/Morph-dev.zip` | `81e678170eab30a1eef0f587ca3567fce3603222ae640c25fed7eb2ee8156d2d` |
| Installed `Morph.app/Contents/MacOS/Morph` | `69d071d79599310ccbc57581991f0e31e068deac0da7f3f3aa88522efdbda030` |

```sh
candidate=build/candidates/0.4.0-build7-reviewed
bash scripts/verify-install.sh "$candidate/Morph-0.4.0-build7-reviewed-macOS-dev.dmg" "$candidate/Morph-dev.zip"
```

Earlier build 6 restored repeated keyboard operation but allowed Morph to become frontmost during an active drag. Build 7 restores native drag key eligibility and keeps the resulting receipt passive. Use the build 7 DMG above for the corrected implementation.

## Reviewed Morph 0.4.0 build 6 · November 26

The source archive of `99d66004b52bf44397eb77b6092f619e9de23b8a` produced a universal, locally ad-hoc signed developer app. The read-only DMG was mounted, its app copied to a fresh temporary Applications directory, and the image ejected. The clean build, the installed copy, the ZIP and the mounted bundle matched file for file. Deep strict code signing and both arm64 and x86_64 slices passed. The ejected installed copy ran the repeated Finder Service tests. [Test results](TESTING.md)

| Artifact | SHA-256 |
|---|---|
| `build/candidates/0.4.0-build6-reviewed/Morph-0.4.0-build6-reviewed-macOS-dev.dmg` | `8a479c7b6e1d18a3c13954b07d627e588d8d9dbfbaae5363932409b9af3c3a0b` |
| `build/candidates/0.4.0-build6-reviewed/Morph-dev.zip` | `aaa8eda2d5ee45071522675a715db479816f76b47f236763b9a684a29fc3d218` |
| Installed `Morph.app/Contents/MacOS/Morph` | `044e71e0031effc1ad7666cca0caf396bbc7e43995922184f3640be644ea226d` |

The preliminary installer under `0.4.0-build6/` reproduced a Finder keyboard failure and is retained locally for comparison. For reproducing the later build 6 results use the `0.4.0-build6-reviewed` directory in that table. Packages remain local, and no Developer ID notarization or paid service was used.

To reproduce the read-only mount, signature, architecture, bundle comparison and ejection checks for local Morph artifacts, run the following in the repository root. The script prints the verified test installation path and all three hashes.

```sh
candidate=build/candidates/0.4.0-build6-reviewed
bash scripts/verify-install.sh "$candidate/Morph-0.4.0-build6-reviewed-macOS-dev.dmg" "$candidate/Morph-dev.zip"
```

## Morph 0.2.0 installation check

The development disk image installed and launched on an Apple Silicon Mac running macOS 26.6.1 (25G76) on November 22, 2026. The test copied the app into a fresh, private temporary Applications directory on the login desktop, ejected the disk image, then opened that exact copy. The test finished by quitting and removing the temporary installation and reopening the project’s Release app.

## Artifacts

| Local artifact | Size in bytes | SHA-256 |
|---|---:|---|
| `build/Morph-0.2.0-macOS-dev.dmg` | 2,833,660 | `2df82e7095f3d78163bd8fa12c2c9bb8d09df408937e3143c3b4ab73520ccde5` |
| `build/Morph-dev.zip` | 2,309,608 | `b6bfa09d8fd4ed3e73a6eb3ed76abd9760254af38036a804ab2e0dcb146bc0e2` |
| `build/Morph.app/Contents/MacOS/Morph` | 4,513,872 | `4106587a6ff9d16457bd12513310fbe3e155f9ef0e9a55c7cb1d33eed8271b14` |

The final Release compilation included the Quick Look preview fix. The disk image contains `Morph.app`, a link to `/Applications`, and the English `Install.txt`. The mounted instructions matched the repository copy byte for byte. Each fresh disk image may have its own filesystem metadata and checksum.

## Independent checks

| Check | Observed result | Local log |
|---|---|---|
| Release build and packaging | Xcode 26.2 produced a universal executable. The build, package and image verification commands exited 0. | `build/evidence/t08-release.log` |
| Install and eject | Mounted read-only with Finder browsing suppressed. Copied into a new private Applications directory, ejected the image, then extracted the ZIP independently. All app bundle files matched byte for byte across the DMG, ZIP and project Release build. | `build/evidence/t08-install.log` |
| Signing and metadata | Strict and deep code signature verification passed. The copied app has an ad hoc signature, hardened runtime flags, identifier `app.morph.local`, English development region, minimum macOS 14.0, version 0.2.0 and both x86_64 and arm64 slices. | `build/evidence/t08-install.log` |
| Bundle contents | Enumerated every regular file. The five files were the executable, Info.plist, PkgInfo, Morph.icns and CodeResources. Scanning those files found zero home-directory or temporary build-directory paths and zero matches for the checked private-key or GitHub credential prefixes. | `build/evidence/t08-install.log` |
| Launch after ejection | Launch Services returned the requested installed bundle URL. A visible panel measuring at least 300 × 300 points appeared in 998.2 milliseconds. The project Release copy also reopened after the temporary installation quit. | `build/evidence/t08-launch.log` |

Packaging QA identified two build issues. The final script passes the executable before `lipo -verify_arch` so Apple's tool correctly verifies both slices. The Release target strips debugging symbols before signing, removing checkout and DerivedData paths that the first candidate retained in its symbol table.

## Desktop measurements

Elapsed time starts immediately before the Launch Services request and ends at the first observed on-screen Morph panel. The helper matches panel ownership by process ID. CPU and resident memory are `ps` snapshots on this machine. Startup results include OS scheduling and cache effects.

| Observation | Elapsed | Resident memory | CPU |
|---|---:|---:|---:|
| Fresh process from the installed copy | 998.2 ms | 74,320 KiB | 32.4% |
| Reopen the same installed process | 106.3 ms | 71,840 KiB | 6.1% |
| Installed process idle after three seconds | — | 72,352 KiB | 0.0% |
| Fresh process from the restored project Release copy | 398.6 ms | 75,040 KiB | 29.9% |

The executable ran on arm64. The Intel slice and macOS 14 minimum were checked in the artifact. Physical Intel and macOS 14 execution remain untested. This local build uses ad hoc signing. Developer ID distribution, Apple notarization, and opening a quarantined internet download are outside this installation check.

## Reproduce

Run from the repository root with a logged-in macOS desktop, Xcode and Apple's command-line tools. Quit older Morph copies before measuring the new process. All installation writes below go inside the new temporary directory.

```sh
./scripts/package.sh
image=build/Morph-0.2.0-macOS-dev.dmg
qa_dir=$(mktemp -d "${TMPDIR:-/tmp}/Morph-install-check.XXXXXXXX")
mkdir "$qa_dir/mount" "$qa_dir/Applications"
hdiutil verify "$image"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$qa_dir/mount" "$image"
cmp Resources/Install.txt "$qa_dir/mount/Install.txt"
ditto --norsrc "$qa_dir/mount/Morph.app" "$qa_dir/Applications/Morph.app"
hdiutil detach "$qa_dir/mount"
app="$qa_dir/Applications/Morph.app"
codesign --verify --deep --strict --verbose=2 "$app"
lipo "$app/Contents/MacOS/Morph" -verify_arch arm64 x86_64
mkdir "$qa_dir/from-zip"
ditto -x -k build/Morph-dev.zip "$qa_dir/from-zip"
diff -qr "$app" "$qa_dir/from-zip/Morph.app"
diff -qr "$app" build/Morph.app
shasum -a 256 "$image" build/Morph-dev.zip "$app/Contents/MacOS/Morph"
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcrun swift scripts/measure-launch.swift "$app"
```

Quit the installed copy before removing the temporary directory. Open `build/Morph.app` to return to the project build. The normal installation and removal steps are in the [installation guide](../Resources/Install.txt).

## Morph 0.3 P0 local installer

The local universal disk image contains 0.3.0, build 3. QA verified the disk image, mounted it read-only, copied its application into a new isolated Applications directory and ejected the image. The copied application passed strict ad-hoc signature verification. Its files matched the signed ZIP; the Mach-O contains arm64 and x86_64. A fresh launch from the ejected image's installed copy reached finished launching in 572.6 ms, in accessory mode, with zero titled Morph windows on screen. Products and logs are local: `build/Morph.app`, `build/Morph-0.3.0-macOS-dev.dmg`, `build/evidence/v03/package-verification.log` and `install-launch.log`. The user’s Applications folder was not modified. Intel execution, older macOS hardware, Developer ID signing and notarization were outside this local package check.

## 0.4 baseline signing investigation

On macOS 26.6.1 the 0.3 ZIP extracted under a new temporary directory passed deep strict verification. A recursive file-content comparison matched the expanded workspace app. The workspace bundle root had FinderInfo and failed strict verification. Adding its exact FinderInfo attribute to the otherwise valid temporary copy reproduced the failure. Removing just that attribute restored strict verification without re-signing or editing executable bytes. This isolates the offending metadata. The process which attached it later was not observed. The existing read-only 0.3 DMG still hashes to `d7a6788df67a46c479d52f86f7264828d8385ee5c989e6b2edf76e57c1760fb1`. [Apple QA1940](https://developer.apple.com/library/archive/qa/qa1940/_index.html)

### 0.4 signed local products

A subsequent packaging run reproduced the Desktop problem even after a successful Xcode build and targeted attribute removal. The build now keeps the actual signed app in a local, content-addressed product directory outside Desktop. `build/Morph.app` is its launchable symlink. On migration the prior workspace bundle is moved intact into an ignored `build/previous-local-build.*` directory. Rebuilding recreates the local product if macOS clears temporary storage. The ZIP and DMG contain a real self-contained app directory. For installation use the copy inside the disk image.

The 3,881,392-byte candidate disk image (`2d14be7d4e9c92b3ac37676533a539ae7dbb6ac9d2222df9f04fe7a41cc2deb7`) was mounted read-only. The mounted, separately installed and local launchable bundles all passed deep strict verification. File comparisons against the extracted ZIP and local product found no differences. Both arm64 and x86_64 slices were present. Identifier `app.morph.local`, local ad-hoc signature, arm64 CDHash `bf76ce57960bb2dbcf2c28c2c75c4e91cbcf23b9`. The image was ejected. This verification is specific to this candidate hash.

### Reviewed build 4

The reviewed disk image is `build/Morph-0.4.0-macOS-dev.dmg`, SHA-256 `abb39cb1a35a6b581cefd83e3dcc54cb24f2a1e4a09de2d63b8aa7b0c9718a10`. The read-only mounted app, extracted ZIP, temporary Applications install and local build had identical files. The mounted, installed and locally linked bundles passed deep strict signing. Both executable architectures were present. `build/evidence/v04/reviewed-installed-path.txt` identifies the temporary installation for runtime testing. Earlier recordings should be attributed to their respective installer receipts. Local building and installation used ad-hoc signing.

### Build 5 candidate

On November 26 the archive of `c3e4a1b3d056e19242396125c2f78d2242267f95` produced a separate 0.4.0 build 5 developer image. The package script exited 0. The image verified and mounted read-only. Its app was copied to a new temporary Applications directory. That copy, the mounted bundle, the extracted ZIP and the local build had identical files, passed deep strict codesign and contained arm64 and x86_64. After ejecting the volume, the installed copy passed the signature check again.

| Artifact | SHA-256 |
|---|---|
| `build/candidates/0.4.0-build5/Morph-0.4.0-build5-macOS-dev.dmg` | `38035df7b8ffeb8b72faf5de90c8b76384190471dd7744b575f706f044be8849` |
| `build/candidates/0.4.0-build5/Morph-dev.zip` | `2c036d1d2d38423e05c12e4e46887c5bbd36f23006a39c9667c0b6d0d60f07aa` |
| Independently installed executable | `ce31cf020dcceee87a8a6a0d3348a29e4826c04424ea162bf3b480a9581b2711` |

The sibling `Morph.app` in the candidate directory links to the installed copy. Its path and install log are under `build/evidence/v04/build5/`. The build 4 artifact remains available at its earlier path so that its five existing films can still be reproduced against the same bits. After the console unlocked, the ejected installation launched in isolated QA mode. Finder Shift-drag produced a new decoded PNG beside the generated original. [Installed Finder films](V04_VISUAL_QA.md)

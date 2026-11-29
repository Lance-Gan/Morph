# 外部阻塞与验收边界

当前可复现的外部阻塞是 macOS 对 Morph 访问桌面文件夹的授权。Finder 快捷键、拖放、安装包及系统兼容性的实测结果按版本记录在 [验收记录](TESTING.md)。本机为单显示器 M4，Intel、macOS 14、双屏及 VoiceOver 实际朗读仍待专项验收。

On November 29 the accessible Files & Folders pane contained one Morph-labeled entry. The read-only inspection followed its two related accessibility rows, including the disclosure relationship. Neither exposed an identifiable **Desktop Folder** label or switch for the tested installation. The operator restored the Settings window and disclosure state. No new physical Desktop conversion was issued. Build 9 verified two Finder drag routes, the native keyboard Service and the Intel app under Rosetta on the M4. Hardware Intel remains a separate field check.

A second read-only check on the afternoon of November 29 followed the Morph entry after the reviewed build had been installed in the standard per-user Applications folder. There was still no identifiable Desktop Folder switch in the two related rows. The standard installation completed two direct Finder keyboard conversions and a Dark-appearance drag in generated Finder folders. Physical Desktop conversion and its film remain open. [Installed field evidence](TESTING.md)

The installed Build 10 includes an English Desktop folder usage description explaining that Morph reads the selected files and saves copies alongside them. Finder confirmed the generated HEIC as the sole selected item on its physical desktop through its own accessibility interface. A separate pointer check, repeated after the console unlocked and the icon position settled, hit a different element and stopped before clicking. Both probes cleaned up their fixtures and restored the previous window layout. Desktop output is still pending. [Physical selection and menu check](GESTURE_RESEARCH.md)

**VoiceOver speech.** A read-only check found the screen reader off. A field test selected a generated HEIC and tried the documented Command–F5 command. It could not confirm that VoiceOver was active with the generated Finder selection, so no spoken receipt was verified. An independent check after cleanup again found VoiceOver off, its process absent and the generated Finder window closed. A future spoken check can compare the saved filename with VoiceOver’s own caption panel. [Apple’s VoiceOver command](https://support.apple.com/guide/voiceover/turn-voiceover-on-or-off-vo2682/mac) · [Apple’s caption panel guide](https://support.apple.com/guide/voiceover/use-the-braille-and-caption-panel-unac078/mac)

## Build 5 physical Desktop consent on November 26

On the unlocked M4 Mac a real Shift-drag from a generated Finder desktop HEIC invoked the installed build 5 ring. During that gesture macOS requested Desktop folder access for `app.morph.local` (PID 4881). The unified TCC log identifies request `89807.53`, service `kTCCServiceSystemPolicyDesktopFolder`, a non-preflight request and a system prompt at 11:47:55 local. At 11:48:52 the result was `authValue=0, authReason=13`. No allow decision was recorded. The log does not establish who responded. The installed bundle lacked a custom `NSDesktopFolderUsageDescription`; macOS supplied its standard notice.

No decoded PNG was observed beside the generated source. Physical Desktop film B remains open. Its diagnostic movie shows only filtered fixture pixels and remains local. Repeating the installed Desktop conversion depends on the Mac user's own consent decision. Morph's process, the XCTest runner and the recording process have distinct permissions. The original installation remains available for a repeat under its own identity. [Physical test and restoration](GESTURE_RESEARCH.md)

## November 29 private Git transport

GitHub's API confirmed the account and owner `Lance-Gan`, repository `Lance-Gan/Morph`, visibility `PRIVATE`, and the v0.4 branch at `77dc571b68e02aae3f59bc5a5b028d8b2b70fadc`. This includes the frozen build 9 product commit. Three bounded normal pushes of the subsequent test and installation evidence timed out on the HTTPS Git endpoint, using IPv4, default address selection and IPv6. A later unauthenticated reachability check completed DNS resolution but could not establish TCP in nine seconds. GitHub's official SSH endpoint on port 443 answered, but the session's existing agent did not authenticate. When the main GitHub HTTPS host responded again, a normal push fast-forwarded the same branch to `d227167b5c2ad447a566f22cb4444cfe113c5b88`. The API returned the identical commit. This recovered the installer evidence, six field films and the 161-file result. See STATUS for later milestones. [GitHub's alternate Git transport](https://docs.github.com/en/authentication/troubleshooting-ssh/using-ssh-over-the-https-port)

## 2026-11-22 GitHub 传输（首次推送已恢复）

身份与所有者均为 Lance-Gan，GitHub REST API 返回仓库 Morph 为 private，首次推送前分支列表为空。默认 HTTPS 推送等待过久，12 秒低速阈值的尝试超时。匿名探测在官方 Git 服务地址收到 401，说明地址可达且需要认证。一次性使用 HTTP/1.1、20 秒低速超时、gh 凭据助手后普通 push 退出 0；只读 REST ref 回查开发分支为 `9e920fce86615539ee5d6f91e869ca704137a481`。未调整全局 Git 配置，无需用户处理。后续远程里程碑见 STATUS。

T02 时 Git HTTPS 出现一次 75 秒连接超时和一次低速中断，远程仍指向 T01。对同一 Git 服务端点做匿名地址族比较，IPv4 在 5 秒内未连接，IPv6 在 0.41 秒收到预期的 HTTP 401。通过临时 `git -c http.version=HTTP/1.1 push -6` 与 gh 凭据助手，T02、T03 分别快进成功，逐次 API 回读一致。全程使用同一官方 HTTPS remote。

T04（0a1ed2f）提交后再次遇到 Git 传输间歇性中断。三次普通 push 分别在 25 秒低速阈值、75 秒建立 TCP 连接、60 秒总超时后退出。最后一次对刚返回 HTTPS 401 的 github.com 端点使用临时 8 MiB POST 缓冲且保留 TLS 校验。此时 REST 实查远端仍为 T03 的 2ba573a60ecd0c7968784339b920b919ade7df2f。最新同步结果以 STATUS 或交付说明的远端 SHA 为准。恢复时确认同一远端仍为 PRIVATE、分支可快进，再执行普通推送。

同日恢复：最终普通 push 退出 0，远程从 2ba573a 快进到 ea2391a，包含 T04 全部源码与验收记录。已通过 GitHub REST 核对完整 SHA，见 STATUS。当前没有 GitHub 人工阻塞。

## v3 transport record
The first push of the English v3 baseline documentation timed out on Git HTTPS. The verified T04 baseline was already present at the same SHA on both sides. Local development continued; see STATUS for the latest independently checked remote tip.

The first T05 and petal checkpoints were subsequently confirmed at the private remote. The first T06 transport attempt timed out. Independent anonymous probes of the same official endpoint returned HTTP 401 over the reachable address family and timed out over the other. Retried the normal Git operation with a command-scoped address-family choice. See STATUS for the verified tip.

The system did not grant accessibility API access to the isolated XCTest process. The existing native desktop controller could inspect Morph and Keynote controls. Global VoiceOver speech, physical dual displays, older macOS and Intel hardware were not available in this session. [Coverage and next steps](ROADMAP.md)

## 0.3 P0 physical desktop coverage

The Apple Silicon Mac passed genuine drags from a Finder window and from a separate fullscreen application. A unique physical desktop icon was found, but the window server reported another foreground surface above it before and after Show Desktop. The runner restored the previous state, withheld the drag and removed only the generated fixture. Real desktop-icon drag remains **NOT_VERIFIED** pending a visible test target. Physical multi-display, Intel, legacy appearance and spoken VoiceOver are also outside this run. [Evidence and reproduction](IN_PLACE_OVERLAY_QA.md)

### Private Git transport during 0.3 acceptance

GitHub acknowledged the checkpoint `0c0983b6cff28290b3225334d328744fbbb44412`. During later normal pushes, several authenticated HTTPS connections to the same private repository timed out. The local commits retain the complete tested source and recordings. Each eventual success is checked against the GitHub ref and logged in `build/evidence/v03/remote.tsv`. An HTTP response to a connectivity probe alone does not establish that a push succeeded.

## 0.4 desktop and compatibility

The real Desktop case found the project fixture at (670, 265), behind a normal window. The ordinary and Fn-modified Show Desktop trials were reversed and neither exposed the icon. Across the 1512 × 982 pt display, the sampled window geometry offered no unobstructed 72 × 72 pt area for a safe drop. This is a test-environment blocker for the physical desktop recording. Finder-window, other-app and synthetic material tests have their own records. Subsequent permission explicitly allows temporarily hiding or moving covers, restoring layout, and restoring any appearance changes. The Desktop case is being retried under these conditions. See [the gesture record](GESTURE_RESEARCH.md).

On November 25 the retry measured the current generated Desktop icon at (670, 377), 64 × 64 pt. It reported `directHit=false`, skipped before dragging, and returned `previousFront=true`, no missing original windows and zero changed geometries. No app had actually been hidden in that attempt. Subsequently the console session reported `CGSSessionScreenIsLocked=1`, independently corroborated by loginwindow layers 2001 and 2000. GUI input stopped. An unlocked interactive session is required to retry Desktop, final-install keyboard selection, actual dark Finder and to finish the outstanding inspector recordings. Generated-material captures and file/engine tests have distinct coverage. Only the account holder unlocks the Mac. The window and session receipts are local at `build/evidence/v04/finder/final-physical.log` and `login-state.txt`.

### 0.4 private transport checkpoint

The build 5 candidate subsequently compiled and passed its offscreen checks. After ejection and verification, a fresh console observation still reported on-console 1 and locked 1. The build 5 GUI drivers were compiled. No input was sent to the lock screen. The original v0.4 films are tied to build 4.

Two bounded IPv4 pushes of Finder evidence commit `990c601` and a subsequent IPv6 push reached their time limits. After those attempts GitHub's authenticated API returned `Lance-Gan`, `Lance-Gan/Morph`, `PRIVATE` and remote tip `b5200809b399f1ef80142bd78bd066103f1ebc50`. The local product source and the earlier design milestone are already reachable from that remote tip. The newest movies and acceptance changes were still local at this check. See STATUS for subsequent receipts.

Transport recovered on November 26. The official HTTPS Git service responded to both address families. The confirmed owner and private branch accepted a normal IPv6 HTTP/1.1 fast-forward, with a command-scoped 8 MiB POST buffer for the 2.17 MB pack. The push exited 0 and the independent API readback matched `d390054cb09222ffb3a0df64c1b428b019dd5391`. The earlier timeouts have no confirmed single cause.

**Build 5 follow-up.** Authenticated GitHub GraphQL and REST subsequently confirmed the entire build 5 product commit `c3e4a1b3d056e19242396125c2f78d2242267f95` on the v0.4 private branch. The later documentation commit `5f57ec3d3bcff7aa75683fe1569c9f596f89df5e` was still local at the last readback. Three bounded ordinary pushes (IPv6, IPv4 and system address selection) reached the 60-second limit. A separate HTTP/2 Git read also timed out. The repository API remained reachable. On transport recovery, verify the authenticated owner, PRIVATE flag and current remote ancestor, then fast-forward the branch and read it back. The local evidence and installer are available while Git transport is interrupted.

One further normal push of the two documentation commits through `d36659e` timed out with exit 142 at 60 seconds. A subsequent independent GitHub API read returned `c3e4a1b`. An anonymous Git HTTPS probe on the same host completed TLS on one attempt but received no response bytes before its timeout. This identifies a transport symptom only.

Physical Intel, macOS 14 and a second display remain unavailable. The installed build 4 process retained its identity through an observed system sleep/wake. Interactive behavior after unlocking has a separate outstanding check. [Measured residency and power log](V04_PERFORMANCE.md). Universal linking, deployment-target compilation, simulated overlapping notifications and layout tests provide separate evidence. The 0.4 branch fast-forward through `fce5bb5` succeeded and was read back following an earlier transient HTTPS timeout.

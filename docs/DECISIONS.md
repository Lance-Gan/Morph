# Morph 技术决策
## 2026-11-22 · Finder 文件入口
系统服务适合已经选中的一个或多个文件；“打开方式”则保留标准的应用选择路径。两者共用同一文件接收逻辑。Finder Sync 更适合监视特定目录，轮盘式全局输入监听还会增加权限和误触。采用 AppKit 的 servicesProvider 与 open URLs，不设置默认文件处理程序。界面采用 SwiftUI 目标列表，按源文件实际能力收缩，三条交互路线的比较见 UX_RESEARCH。
## 2026-11-22 · 本机构建
选择原生 Xcode app target，部署目标 macOS 14；SwiftPM 用于单元测试与独立转换库。源目录在文件提供器管理的桌面上，直接在此签名会因 FinderInfo 失败。脚本在本机临时目录构建，通过 ad-hoc 签名验证后复制至 build/Morph.app，仅移除开发产物的 FinderInfo。无需更改 xcode-select、系统安全设置或购买证书。

## 开发包副本
文件提供器有时在清除 FinderInfo 后立刻写回。保留原生构建目录的严格签名验证，对桌面副本验证可执行代码，并从严格验证的原始 bundle 生成 ZIP 以便复制到普通本地目录。


## 同卷原子交付

系统临时目录可能与选中文件不在同一卷，跨卷移动不能提供此处所需的原子交付。由 ConversionCore 在原目录内创建权限为 0700 的独立临时目录；验证后使用 RENAME_EXCL 交付，碰撞时递增文件名。输出设为 0600。测试已覆盖并行同名任务、目标符号链接、无法写入与取消。清理语义和异常终止限制见 CONVERSION_MATRIX。

## 2026-11-22 · v3 Finder activation and radial selection

T04 commit `5ee7eab` is the recovery point. The v3 brief authorizes the next four stages. Finder Sync exposes menus for monitored folders, while a global AppKit observer has events but no selected file URLs. Timing mouse-down events would also collide with dragging and renaming. Keep the Finder service as primary entry and allow macOS Services keyboard shortcut customization. Accept drops on the Morph menu-bar icon using the sender's pasteboard. Entering and leaving a drop target only change its highlight; releasing files supplies the selection. No global modifier or input monitor is needed. Open With remains an independent path. Center the palette on the invocation point, then clamp it to that display's visible frame. Standalone glass petals offer short pointer travel; a compact list retains discoverable descriptions and direct numeric keys for unfamiliar actions. System glass on supported macOS versions, semantic materials or solid controls on older systems and for accessibility. [Finder Sync](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Finder.html) · [Event monitors](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/MonitoringEvents/MonitoringEvents.html) · [Dragging destinations](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/DragandDrop/Concepts/dragdestination.html) · [Liquid Glass](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)

## v3 queue and output recovery

A conversion can finish its exclusive rename just before the process exits. Retrying from the older queue journal could otherwise produce a duplicate. The worker writes a private receipt with the candidate file identity before publication. Recovery verifies the identity before advancing. Tests recreate the gap and an unrelated replacement at the same filename. Keeping this information locally adds small synchronous writes per output. [Queue tests and semantics](WORKFLOW.md)

## v3 document representation

Use PDFKit and Vision for text, and read local Open XML parts for Word structures. A section-based writer creates real PowerPoint text, tables, images and supported charts with embedded data. This fits a universal offline binary with no model download. Multi-column reading order and complex PDF figures need human review. A second implementation that opened and rendered the decks found an invalid table namespace, which was fixed and covered by a regression check. [Content validation](CONTENT_CONVERSION.md)

## Morph 0.3 starting point

The 0.2 file queue, publication receipts and Finder integration already protect user work. Keep these components and validate new operations against them. Concentrate the visual change in the native presentation layer. Simple exports should remain one action. Larger media jobs and document exports open a review surface backed by the same encoder or slide plan used for delivery.

Finder's Services entry supplies selected URLs; global AppKit mouse events do not. A user-triggered read of file URLs copied from Finder adds a fast route with no global listeners, accessibility grant or system shortcut changes. Keep ordinary clipboard text outside this intake.

## ADR 009 — Make the file ring a separate background action

The November 22 correction makes the system-wide in-place overlay the P0 delivery. The earlier copy-and-open proposal is superseded. A borderless nonactivating NSPanel owns transient selection, placement and drag acceptance. A single persisted queue serves both the ring and the workbench. The ring independently inspects the selected bytes, freezes the resulting options for this interaction and matches the delivered pasteboard again before enqueueing a drop. An activity message is mouse-transparent. Status-item clicks, Open With and the original conversion Service still open the workbench explicitly.

A Finder Service shortcut supplies selected URLs without Automation. An optional Finder-only Carbon hotkey can ask for selected URLs using Apple events. The drag path samples mouse/modifier state only during a candidate press, reads the drag pasteboard only after a fresh declaration and receives the final native drop. A secondary-button observation experiment has no conversion target and cannot swallow Finder's click. The app starts as an accessory and registers at login only if enabled by the user.

# T00 调研与实施依据

核查日为 2026-11-22。开始时工作区有规划文档、夹具说明和预检脚本。未发现 Swift 源码、工程文件或 Git 历史。

## 本机记录

| 命令 | 实际观察 |
|---|---|
| `sw_vers` / `uname -m` | macOS 26.6.1 (25G76)，arm64 |
| `xcode-select -p` / `swift --version` | 默认 CommandLineTools，Apple Swift 6.3.3。默认 `xcodebuild -version` 报需要完整 Xcode |
| `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -version` | Xcode 26.2 (17C52)，成功。将变量限定于构建命令即可 |
| 同一 DEVELOPER_DIR 下的 `xcrun --show-sdk-version` / `xcrun swift --version` | macOS SDK 26.2，Apple Swift 6.2.3 |
| `git --version` / `gh --version` | Apple Git 2.50.1，GitHub CLI 2.103.3。账号和远程核验见 STATUS |
| 工具与权限 | 当前会话提供本地 shell、互联网公开资料检索和原生应用控制接口。GUI 权限取决于实际会话，验收结果见 TESTING |

## 支撑实现的 Apple 接口

| 决策问题 | 可复查的依据与结论 |
|---|---|
| 哪条 Finder 路径能给 Morph 单个或多个文件？ | 系统服务通过 Info.plist 的 NSServices 描述消息和输入类型，由应用注册 servicesProvider，再从调用方交付的 NSPasteboard 读取文件 URL。先完成控制器初始化再注册，服务回调迅速返回。打开方式可由 CFBundleDocumentTypes 和不绑定 NSDocument 的 AppKit 委托承接。SDK 验证位置为 AppKit/NSApplication.h，符号 servicesProvider 与 application:openURLs:。[Services 指南](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/SysServices/Articles/providing.html) · [Open URLs](https://developer.apple.com/documentation/appkit/nsapplicationdelegate/application(_:open:)) |
| 需要 Finder Sync、监听器或同步目录吗？ | Finder Sync 的典型用途是对注册目录添加状态徽章和上下文操作。通用转换服务只需用户所选文件。选择显式调用能省去持续监控、监听修饰键及选区推断。[Finder Sync](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Finder.html) |
| 类型、编码能力、产物有效性如何区分？ | ImageIO 的 Source 类型标识来自解析器；DestinationCopyTypeIdentifiers 枚举可写标识。Finalize 返回成功后重开文件并解码像素。SDK 实查 CGImageSource.h / CGImageDestination.h 四个对应符号。PDF 用系统 Core Graphics 的文档、页对象及绘制上下文；具体支持路线和限制以实际测试矩阵为准。[Image I/O](https://developer.apple.com/documentation/imageio) · [Core Graphics](https://developer.apple.com/documentation/coregraphics) |
| 菜单栏与格式面板如何布局？ | NSStatusItem 提供系统菜单栏入口；AppKit 窗口定位读取目标 NSScreen.visibleFrame。布局使用系统前景色、文本和有名称的按钮；键盘与指针应抵达同样的操作。窗口位置和可访问性需分别实测。[NSStatusItem](https://developer.apple.com/documentation/appkit/nsstatusitem) · [可见屏幕区域](https://developer.apple.com/documentation/appkit/nsscreen/visibleframe) · [Apple HIG](https://developer.apple.com/design/human-interface-guidelines/menus) |
| 若未来使用拖放或持久收藏？ | NSDraggingDestination 由实际视图在拖入、更新、放下时响应；跨启动持久访问要复核 sandbox / security-scoped bookmark。本轮显式选择和即时交付足够。[拖放目的地](https://developer.apple.com/documentation/appkit/nsdraggingdestination) · [安全作用域 URL](https://developer.apple.com/documentation/foundation/url/startaccessingsecurityscopedresource()) |

## 公开仓库抽查

以下 Star 和最后推送日期（UTC）来自匿名 GitHub REST repos 接口在核查日的快照，四库 archived 均为 false。最后推送可以发生在任意分支。本轮仅阅读实现。开发选型以系统适配和实测结果为准。

| 项目 | Star / 最后推送 / 顶层许可 | 源码观察与本轮取舍 |
|---|---|---|
| OpenShelf | 226 / 11-19 / MIT | Mac 原生。WheelGeometry 按内外半径筛选命中，再以角度计算槽位；标题宽度随槽数受到弦长约束。少量熟悉的动作适合轮盘，目标附带质量或页范围说明时需要充足文字空间。[WheelGeometry.swift](https://github.com/Manan-Santoki/OpenShelf/blob/main/Sources/OpenShelf/Wheel/WheelGeometry.swift) |
| Swivel | 35 / 10-20 / MIT | Mac 原生。ServicesProvider 读取当前服务调用的文件 URL，空输入回传错误，随后切回主线程展示 UI。这个入口与其拖动轮盘可分开工作。Morph 采用同一系统契约，独立实现。[ServicesProvider.swift](https://github.com/jonathanlotan/Swivel/blob/main/Converter/App/ServicesProvider.swift) |
| Filee | 29633 / 11-21 / MIT | macOS、Windows、Linux，Avalonia/C#。RadialController 分别处理已知文件点选与拖入后才有 URL 的场景，后者要跟踪离开、超时、窗口焦点和完成反馈。对 Morph 的优先级是先拿到选区再显示有效动作。[RadialController.cs](https://github.com/KnifeLemon/Filee/blob/main/src/Filee.App/Services/RadialController.cs) |
| FileConverter | 15752 / 10-22 / GPL-3.0 | Windows Explorer 右键入口。ConversionService 先准备 job，再分配转换线程。可借鉴短入口与独立引擎；Windows Shell 扩展和线程调度不进入 Mac 包。[ConversionService.cs](https://github.com/Tichau/FileConverter/blob/integration/Application/FileConverter/Services/ConversionService.cs) |

另筛查 GitLab 上的 Inkscape。它针对 SVG 矢量图形编辑，引入完整图形编辑器对本轮栅格与 PDF 路线收益有限；若扩充 SVG 后端再单独做体积、字体、渲染兼容和许可证验证。[上游仓库](https://gitlab.com/inkscape/inkscape)

Raycast Action Panel 把可用操作与当前项关联，可用键盘直接执行。Dropzone 的 Drop Bar 可暂存和预览多个拖入项目；这需要额外解释暂存与交付的差异。T04 可以直接让用户从当前文件选择目标格式。三路线比较详见 UX_RESEARCH。[Raycast](https://manual.raycast.com/action-panel) · [Dropzone](https://aptonic.com/releasenotes)

## T06 候选，仅作规划

先用 PDFKit 提取文本层，扫描页评估 Apple Vision OCR。复杂版面可比较 Docling 的阅读顺序、表格和结构化输出。经用户预览的大纲可送入 PptxGenJS 生成原生文本框、形状或表格，或比较 Pandoc 从结构化 Markdown 生成 PPTX 的结果。MLX 仅为本地推理框架候选，权重和内存需求要按模型单独核查。验收应实际修改标题和表格、重开文件并检查排版；扫描件的整页位图只验收为页面图像。此阶段未安装模型或引擎。[Apple Vision](https://developer.apple.com/documentation/vision/recognizing-text-in-images) · [Docling](https://github.com/docling-project/docling) · [Pandoc](https://pandoc.org/MANUAL.html) · [PptxGenJS](https://github.com/gitbrent/PptxGenJS) · [MLX](https://github.com/ml-explore/mlx)

## v3 implementation sources

The Apple Finder Sync and event-monitoring guides delimit Finder's own context menu and the events an observer can see. A global mouse observer cannot identify the selected file URLs from the event. Morph therefore uses the actual Services selection and AppKit's drop pasteboard. The service can be assigned a shortcut in System Settings. No accessibility or input-monitoring grant is prerequisite for conversion. [Finder Sync](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/Finder.html) · [Monitoring events](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/MonitoringEvents/MonitoringEvents.html) · [Dragging destinations](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/DragandDrop/Concepts/dragdestination.html)

Inspected the published OpenShelf geometry source again during v3. Chord length limits the space for text within a wedge; short English action names fit better on separated petals, while explanations and custom presets can use a list. Swivel's service provider obtains NSURL items from the caller's pasteboard. Inkscape's GitLab PDF input source uses Poppler document/page objects as part of a full vector editor. Morph uses the installed PDFKit/Vision stack for the narrower document-to-outline task. No upstream implementation or artwork was copied. [OpenShelf geometry](https://github.com/Manan-Santoki/OpenShelf/blob/main/Sources/OpenShelf/Wheel/WheelGeometry.swift) · [Swivel Services](https://github.com/jonathanlotan/Swivel/blob/main/Converter/App/ServicesProvider.swift) · [Inkscape PDF input](https://gitlab.com/inkscape/inkscape/-/blob/master/src/extension/internal/pdfinput/pdf-input.cpp)

Apple's Liquid Glass guidance reserves native glass for actionable controls and groups related effects in one container. The product uses native SwiftUI rendering on macOS 26 and a semantic fallback on its deployment floor. The installed Xcode, system frameworks, GitHub CLI and existing desktop-control interface cover implementation, testing and private sync. No additional plug-in, subscription, network model or metered API is required. [Apple design guidance](https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass)

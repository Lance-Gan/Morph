# 费用与依赖记录

2026-11-22。当前 T00–T08 方案新增付费项目为零。费用口径为现有 Mac 和工具之外的新增软件、服务或计算费用。

| 项目 | 本轮采用 | 可能产生费用或额外条件的后续选择 |
|---|---|---|
| 构建、安装、验证 | 已装的 Xcode、Swift、系统框架、本地测试与开发版签名 | 对外 Developer ID 分发和公证涉及 Apple Developer Program 资格。T08 使用本地 ad hoc 签名和实机挂载启动验证。[Apple 会员比较](https://developer.apple.com/support/compare-memberships/) |
| 文件转换 | 本机 ImageIO、Core Graphics、PDFKit 及系统 zlib，按实际编解码器筛选动作 | 云端转换、外部付费 API 或商业引擎可能按量计费；本轮无需接入 |
| 私有代码同步 | Git 本地保存，身份、历史和私有性满足后向授权分支普通 push | GitHub Free 支持私有仓库。Actions、LFS、Packages 等可能有配额及超额费用，本轮用本地构建并排除二进制、日志包及用户数据。[GitHub 方案](https://docs.github.com/en/get-started/learning-about-github/githubs-plans) |
| 开发辅助 | 已有命令行、公开文档、已有交互测试接口 | 额外 MCP、GUI 工具带来权限与维护面，云视觉扩展还可能需要按量计费的模型；选择与理由见 MCP_SKILLS_POLICY |
| 后续本地 AI | T06 候选为 Vision、本地 Docling/MLX 与免费、许可适合的权重，PptxGenJS 或 Pandoc 负责输出 | 要在目标硬件衡量 RAM、磁盘、首轮模型下载与等待时间；代码许可证不能替代模型和数据许可。若需付费硬件、托管、商业模型或云端调用，回到用户决策。[许可核查](DEPENDENCIES_LICENSES.md) |

## Morph 0.2 实际成本

新增付费为零。发布构建使用 macOS 提供的 Vision、PDFKit、Core Text、Quick Look、ImageIO 和 zlib。可编辑 PPTX 由项目内 Swift 写入器生成，使用 Open XML 原生文本、表格、图片、图表和嵌入的工作簿。用户文件留在本机。

仅开发验收使用环境已有的 LibreOffice、python-pptx、PDF 读取工具与本机 Keynote。测试用独立配置处理项目合成文件。以上工具不随 DMG 分发，应用运行不依赖它们。没有添加模型权重、账号授权、付费 CI、托管服务或外部转换 API。Docling、Pandoc、PptxGenJS、MLX 留作复杂文档质量评测候选，相关许可见 [依赖档案](DEPENDENCIES_LICENSES.md)。

## Morph 0.3 file ring

The shipping overlay adds AppKit, SwiftUI, Carbon hotkeys and ServiceManagement from Apple's SDK. ScreenCaptureKit, XCTest and an optional local FFmpeg executable are used to make QA evidence. No new purchase, paid API, hosted service, developer subscription, model download or runtime third-party dependency was introduced. Third-party screenshots and demo media remain on their publishers' sites. The private repository contains original Morph source and synthetic evidence. [Source and license review](IN_PLACE_OVERLAY_RESEARCH.md)

## Morph 0.4 implementation and alternatives

The shipped parser uses PDFKit and Vision for page text, OCR and figures. NaturalLanguage sentence tokenization and deterministic selection drive Presentation mode. ImageIO enumerates the installed encoders, and the app writes its own editable Open XML parts. A fresh Release build and three published-paper decks were generated on the test Mac without installing a language model. All document content and generated outputs remained local. [Paper results and editability](CONTENT_CONVERSION.md)

| Candidate | Implementation reviewed | 0.4 decision |
|---|---|---|
| Docling | The MIT pipeline defines local model configurations for layout, OCR, tables, charts and vision-language extraction. Each model artifact has its own distribution and memory implications. | Candidate for a separately installed document backend. The app carries no Python runtime, model downloads or service URL. A future evaluation needs pinned weights plus a corpus comparison against the measured Vision path. [Pipeline source](https://github.com/docling-project/docling/blob/main/docling/datamodel/pipeline_options.py) |
| Pandoc | The GPL writer maps a structured document to PowerPoint. | Appropriate if a separate backend already supplies clean structure. A writer alone cannot read the layout, figures or scanned body of a PDF. [PowerPoint writer](https://github.com/jgm/pandoc/blob/main/src/Text/Pandoc/Writers/Powerpoint.hs) |
| PptxGenJS | The MIT project creates native OOXML text, tables, images and charts from object definitions. | Independent writer candidate. The tested Swift writer already supplies these object types. The app avoids bundling a JavaScript runtime. [Writer implementation](https://github.com/gitbrent/PptxGenJS/blob/master/src/gen-objects.ts) |
| MLX | MIT array and model-execution framework for Apple silicon with shared memory. The library itself contains no model tuned for slide narrative or document layout. | Optional Apple silicon experimentation. No weights selected or benchmarked. Weight licensing, download size, latency, working set and Intel fallback would be release gates before adopting a model. [MLX architecture](https://ml-explore.github.io/mlx/build/html/usage/unified_memory.html) · [Project license](https://github.com/ml-explore/mlx) |

Additional format decisions: still WebP/GIF/TIFF can use native decoders when installed. Animated inputs require a frame-aware export policy and remain ineligible. SVG needs a vector/raster choice and a separate renderer review. Native DOCX → PDF fidelity and PDF → DOCX editing need a separate layout engine and corpus. A rename workflow changes the input identity, so it requires different recovery and collision behavior from conversion. AVFoundation is a possible media backend for a subsequent audio/video extension. Workbook style, formula and date preservation or CSV dialect selection would need separate format-specific controls and tests. These features introduce no runtime dependencies in 0.4.

Xcode/`xcrun`, XCTest, ScreenCaptureKit, the bundled headless LibreOffice and an independent Python editor were sufficient for the local engineering checks. The development toolchain and inspector incur no new application runtime dependency. No added plugin, paid service, hosted computation, signing subscription, GitHub Actions minutes, storage upgrade or production cloud API was used. Component licenses and constraints are recorded in the [dependency register](DEPENDENCIES_LICENSES.md).

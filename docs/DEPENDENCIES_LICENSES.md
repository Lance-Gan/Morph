# 系统框架与候选依赖

核查日期 2026-11-22。T01–T08 选择 Swift / Apple SDK 本地处理，框架由 macOS 提供，构建工具留在开发机。没有引入竞品源文件、图标、字体文件、外部编解码器或模型权重。具体可运行平台以 TESTING 的实机记录为准。

| 组件 | 分发、许可证或接入条件 | 当前决定 |
|---|---|---|
| Swift、AppKit、SwiftUI、Foundation、ImageIO、Core Graphics、PDFKit、UniformTypeIdentifiers | Xcode 26.2 / macOS SDK 26.2，系统框架按 Apple SDK 条款链接。支持的编解码器由实际 OS 决定。[Apple 协议](https://developer.apple.com/support/terms/) | 使用现有工具链和动态系统框架 |
| zlib（macOS 自带） | 通过 Apple SDK 的 zlib module 链接系统动态库，调用 CRC32 校验和 ZIP 的 DEFLATE 解压，不打包额外二进制。[上游许可](https://zlib.net/zlib_license.html) | 本地使用，零额外费用 |
| OpenShelf、Swivel、Filee | 顶层 MIT；未来如复制实质内容须保留原版权和许可，并分别审查其附带引擎。观察的实现和来源见 RESEARCH | 仅研究 |
| FileConverter | Windows，GPL-3.0。分发衍生软件涉及对应源代码等义务。[上游](https://github.com/Tichau/FileConverter) | 仅研究 |
| Docling、PptxGenJS、MLX | 三者项目代码均标注 MIT。Docling 模型、其依赖和未来选定的 MLX 权重有各自许可；PptxGenJS 带来 JS 运行时及依赖打包成本。[Docling](https://github.com/docling-project/docling#license) · [PptxGenJS](https://github.com/gitbrent/PptxGenJS) · [MLX](https://github.com/ml-explore/mlx) | 未来候选；引入前固定版本并分别审查 |
| Pandoc、LibreOffice | Pandoc 按 GPL 分发；LibreOffice 以 MPL-2.0 为主，发行包另含多个许可证。独立 CLI 的安装、分发和修改需按具体发行物核对。[Pandoc](https://github.com/jgm/pandoc) · [LibreOffice](https://www.libreoffice.org/licenses/) | 未来结构化导出或渲染验证候选 |
| ImageMagick、FFmpeg、Stirling-PDF | ImageMagick 需连同 delegate 审查；FFmpeg 有 LGPL、可选 GPL 与不可再分发配置，取决于编译选项；Stirling-PDF 为 open-core，要逐项核对版本和所需功能许可。[ImageMagick](https://imagemagick.org/license/) · [FFmpeg](https://ffmpeg.org/legal.html) · [Stirling-PDF](https://github.com/Stirling-Tools/Stirling-PDF#license) | 当前均无运行时需要，未装入 App |

若未来打包外部后端，记录二进制来源、版本/提交、各架构、链接方式和构建选项、随附许可证文件、需要提供的源码及模型下载行为，再决定是否能满足离线与分发目标。

Morph 0.2 also links the system Vision, Core Text and Quick Look frameworks. Its own Office writer builds the presentation and embedded workbook packages. LibreOffice, python-pptx and PDF inspection tools were used only to independently edit or read synthetic QA documents. Their runtimes are absent from the packaged application. [Independent edit and render](CONTENT_CONVERSION.md) · [Package inspection](INSTALL_QA.md)

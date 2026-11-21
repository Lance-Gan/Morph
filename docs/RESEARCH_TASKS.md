# T00 实用研究清单（独立核实，不盲从过往推荐）

## 原生规范
Apple macOS Human Interface Guidelines、Finder Quick Actions / Services / Finder Sync 限制、`NSPanel`、`NSPasteboard`/拖放、SwiftUI、AppKit、UTType、ImageIO、PDFKit、QuickLook、Vision、沙箱/书签/安全作用域、App 签名与 Notarization。以本机 SDK 和官方文档为准。

## 高相关竞品与开源
- GitHub: `Manan-Santoki/OpenShelf`、`jonathanlotan/Swivel`、`KnifeLemon/Filee`、`Tichau/FileConverter`；只研究真实有效仓库的交互实现、Mac 支持、许可证和可靠性。
- 交互参考：Raycast、Dropzone、Tangerine、Finder 自身；研究用户旅程、信息密度、快捷键、拖拽取消。尊重商用 UI/IP，不照抄视觉资产。
- GitLab：按功能与维护状态筛选 macOS Finder automation、SwiftUI 面板、文件转换、PDF/SVG 等相关仓库。对高 Star 仅作为信号，需核对版本和许可证，实际不相关就排除。
- 后续引擎候选：Pandoc、FFmpeg、ImageMagick、LibreOffice、Docling、PptxGenJS、Stirling-PDF。区分本轮需要与 T05–T08 可选，不为了未来功能提前引入大型依赖。

## 研究交付
`docs/RESEARCH.md`：来源 URL/时间、参考源代码位置、选用/不用原因；`docs/UX_RESEARCH.md`：至少三种交互方案可比评估；`docs/DEPENDENCIES_LICENSES.md`：许可与分发风险。需要的核心研究完成后立刻开发，不无界查资料。

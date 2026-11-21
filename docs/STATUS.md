# Morph 阶段状态
2026-11-22 · 开发分支 `codex/t01-t04-autonomous`。初始工作区只有规格和脚本，已保存初始提交 9e920fc。已核实 origin 为 Lance-Gan/Morph、PRIVATE。

| 阶段 | 状态 | 验收证据 |
|---|---|---|
| T00 | VERIFIED | macOS 26.6.1 arm64，Xcode 26.2，见 RESEARCH、DEPENDENCIES_LICENSES、COST_AND_DEPENDENCIES 与 DECISIONS |
| T01 | IN_PROGRESS | Xcode 构建成功；启动 Morph.app，关闭窗口后 ⌘0 重新显示；边界 XCTest 1/1 通过。状态栏点击待验 |
| T02 | VERIFIED | FinderQA 中实选单份、两份 HEIC，右键服务后窗口分别显示 1、2 及正确文件名 |
| T03 | VERIFIED | 工作区 swift test --filter ConversionCoreTests：9 项通过。九条路线、文件级验证及边界见 CONVERSION_MATRIX |
| T04 | IN_PROGRESS | 见 TESTING |
| T05–T08 | OUT_OF_SCOPE | 见 ROADMAP |

GitHub 已回读初始 9e920fce86615539ee5d6f91e869ca704137a481、T01 235c4d70cc74b43435a9a4be96a7daa1a49e90a1。

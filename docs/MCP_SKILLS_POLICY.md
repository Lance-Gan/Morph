# Codex 的 MCP / Skills 使用决策（精简优先）

**目的**：给 Codex 补足真实能力，而不是为了热门仓库或高 Star 而安装大量提示词。先列出现有可用 CLI、Codex 自带工具及 Xcode 功能，再考虑额外扩展。

| 候选 | 何时值得使用 | 可能重复/风险 |
|---|---|---|
| MobileBuildMCP / Xcode 原生能力 | 现有工具无法高效构建、诊断、运行 Xcode UI 测试 | 与 `xcodebuild` / Xcode MCP 重复，择优 |
| Peekaboo 等 Mac UI 自动化 | 需要截图、窗口/交互实测且有被授权的 Mac GUI | Accessibility / Screen Recording 权限敏感 |
| Apple Docs MCP | 需要可靠核对 SwiftUI、AppKit、Finder API 的版本行为 | 与官方网页/已有检索重复，通常选一个 |
| SwiftUI Expert 专项 Skill | 真正能增补 macOS 原生 UI 的特定规范 | 避免装多个近似 SwiftUI skill |
| GitHub CLI `gh` / Git 原生命令 | 远程 private 仓库创建、核实、push | 通常不需额外 GitHub MCP |
| GitLab / GitHub 开源搜索 | 有具体源码问题、许可证审查 | 优先常规搜索/CLI，避免额外高权限 connector |

**安装要求**：验证当前仓库/项目真实存在、维护状态、许可证、安装方式、权限、是否需密钥，以及与现有功能的重叠。对需要更高系统权限、账号授权、收费服务的安装先记录阻塞；不在无人值守模式自行扩大权限。结论记录到 `docs/RESEARCH.md` 与 `docs/DEPENDENCIES_LICENSES.md`。

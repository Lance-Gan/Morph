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

## 2026-11-22 实施选择

本机已有完整 Xcode 26.2。为单条命令指定 DEVELOPER_DIR 可切换到对应 SDK。已有 Codex shell、网页检索和原生应用控制入口。本轮引入的额外 MCP / Skill 数量为 0。

| 候选与来源 | 许可 / 权限 | 取舍 |
|---|---|---|
| [MobileBuildMCP](https://github.com/getsentry/MobileBuildMCP) | MIT，Homebrew/npm 安装，能构建、调试、运行本地目标 | 直接使用系统 xcodebuild / xcrun；两套驱动会重复配置 scheme 和产物路径 |
| [Peekaboo](https://github.com/openclaw/Peekaboo/blob/main/docs/permissions.md) | MIT，截图与界面操控需 Screen Recording、Accessibility；特定输入可能需额外授权 | 首先使用会话已有 GUI 工具在合成夹具上实测。若权限缺失记录可复现手动步骤 |
| [Apple Docs MCP](https://github.com/kimsungwhee/apple-docs-mcp) | 第三方文档检索服务，会请求 Apple 文档；引入前需锁版本复核发行包及网络访问 | 本机 SDK headers 验证当前编译签名，公开 Apple 文档验证语义，已满足本轮 |
| [SwiftUI Agent Skill](https://github.com/AvdLee/SwiftUI-Agent-Skill/blob/main/LICENSE) | MIT，额外注入代码指导；文档自身无法实测窗口焦点和辅助功能 | 使用 Apple HIG、本机编译与原生控件实测 |
| GitHub / GitLab connector | 接入账号可能额外授权；公开源码和许可证均可匿名阅读 | 核查公开项目走只读 API 和官网；项目仓库同步使用已有 gh / git，并遵循 GITHUB_SYNC_POLICY |

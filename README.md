# Morph — 完整 Codex 自主开发基础包 v2.0

**这是一套正式工程规格和执行文件，不是已开发好的 macOS 软件。** 包内尚无已构建 `.app`。目标软件是原生 macOS 文件智能转换 App，带可靠 Finder 入口、快捷键/圆环交互与本地真实转换；后续扩展 PDF/DOCX → 可编辑 PPTX 等 AI 内容重构。

## 文件用途
- `AGENTS.md`：Codex 自动发现的短规则，避免上下文遗忘。
- `MORPH_MASTER_PLAN.md`：产品唯一基础规格（包含旧版长 Prompt 的主要目标）。
- `docs/PRODUCT_AUTONOMY_T01_T04.md`：Codex 可独立研究、决策、创新、甚至保存 checkpoint 后有依据地重构/重写。
- `docs/GITHUB_SYNC_POLICY.md`：**仅**同步用户私有 GitHub 仓库、本轮开发分支的授权和安全约束。
- `tasks/T00.md`～`T08.md`：阶段任务；**本轮执行 T01–T04，T00 必要前置，T05–T08 只规划。**
- `docs/STATUS.md`：真实状态账本；`docs/TESTING.md`：测试事实；`docs/BLOCKERS.md`：人工阻塞。
- `docs/UX_RESEARCH.md` 与 `docs/PRODUCT_REVIEW.md`：交互方案比较、复盘与迭代，不机械照抄方案。
- `docs/DEPENDENCIES_LICENSES.md` 与 `docs/MCP_SKILLS_POLICY.md`：开源审查和工具精简。
- `prompts/START_CODEX.md`：**唯一当前启动 Prompt**，已整合原 Master Prompt、自主研发与 GitHub 同步，无须再发三个旧版 Prompt。
- `prompts/RESUME_CODEX.md`：会话终止后的恢复指令。

## 首次启动
阅读 `CHECKLIST_BEFORE_LEAVING.md`；把本包内 `Morph/` 作为 Codex 工作区；将 `prompts/START_CODEX.md` 的正文发送给 Codex。先在 Mac 端完成 `gh auth login`，之后允许 Codex 在私有仓库安全推送。

## 不要误解
- ZIP 不能自行启动 Codex；必须在用户可用的 Codex 会话中发送 Prompt。
- 即使用户离开十几小时，也不能保证 Codex 会跨额度、会话终止、系统权限自动续跑。只保证**可恢复、可审计**的项目内状态。
- 原生 `Morph.app` 的编译和 Finder 测试需要实际 macOS 环境；非 Mac 环境只能实现可移植代码与明确未验证项。
- GitHub 私有推送必须验证当前 `gh` 认证和远程身份，不允许自动公开仓库或 force push。

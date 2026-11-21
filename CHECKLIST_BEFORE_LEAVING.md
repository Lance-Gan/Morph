# 离开电脑之前（用户只需处理一次）

1. **先备份已有 Morph 项目**。本包适合新建工作区；若已有代码，只选择性合并文档，不覆盖 Swift 文件、Git 历史或用户修改。
2. 将 ZIP 解压得到 `Morph/`，用 Mac 本地 Codex **打开包含 `AGENTS.md` 的根目录**。优先使用能访问本机 Xcode/GUI 的 Codex 环境。
3. 若还没有：安装并首次启动 Xcode，接受开发工具首次安装要求；可在终端运行 `xcodebuild -version`。屏幕录制/辅助功能权限只按需要授权。
4. 在自己的 Mac 上登录 GitHub CLI：`gh auth login`，确认 `gh auth status`；不要把令牌粘给 Codex。GitHub 远程必须是**你的 private 仓库**。
5. 打开 `prompts/START_CODEX.md`，将正文发送给 Codex（同目录还有可单独下载的相同 Prompt）。不需要重复粘贴旧版长 Master Prompt。
6. 确认 Codex 真的开始创建 Swift 工程或运行工具，并且不是只说“理解需求”。工作环境保持接电、网络与必要运行状态；实际执行权限按 Codex 的安全审批机制控制。
7. Codex 可能因会话/使用额度/权限而暂停，文件本身**不能确保 10 多小时不断运行**。回来先看 `docs/STATUS.md`、实际 `.app` 和 GitHub 分支；必要时使用 `prompts/RESUME_CODEX.md` 继续。

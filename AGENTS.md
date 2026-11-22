# Morph — Codex 常驻工作约束（请保持简短）

1. **唯一工作区**：本仓库为 Morph 原生 macOS App。每次开始先检查现有代码、`git status -sb`、`docs/STATUS.md`，不得覆盖用户现有修改或重建已完成工作。主产品目标见 `MORPH_MASTER_PLAN.md`，当前 v0.3 范围见 `docs/V03_DEVELOPMENT.md`，旧版验收见 `docs/V3_ACCEPTANCE.md`。
2. **本轮范围**：**实施并验收 v0.3 的 R01–R08**，保持 v0.2 的原生能力和恢复兼容性。产品语言、排版、用户手册用英语。任务目录 `tasks/` 是验收依据，不是禁止修改的技术方案。
3. **自主研发**：主动研究官方 API 与有价值的源码和设计；比较方案、做小验证、自主选择实现。允许重构乃至重写本轮自建实现，但重大变更前先 Git checkpoint、写简短 ADR；保护用户数据，不无限推倒重来。
4. **质量原则**：原生 macOS `.app`，可靠 Finder 入口，可用的文件格式选择 UI，至少若干条可验证的真实本地转换；源文件不可覆盖。缺乏真实 Mac GUI 验证时如实标记，绝不假装完成。
5. **工作循环**：研究（有界）→ 实现 → 实际构建/测试 → 修复 → 记录证据 → 更新 `docs/STATUS.md` → Git checkpoint → 尝试私有 GitHub 同步 → 下一任务。阶段结论参照 `docs/QUALITY_GATES.md`。
6. **GitHub 限定授权**：按 `docs/GITHUB_SYNC_POLICY.md`，用户授权仅将 Morph 非敏感内容同步至**其本人/明确授权的私有 GitHub 仓库**，v0.3 只推送至独立开发分支 `codex/v0.3-product-overhaul`，保留旧分支。先核实身份与 PRIVATE，可无风险创建新 private 仓库；**禁止公开推送、force push、覆盖其他分支或上传凭据**。登录/网络不通就继续本地开发。
7. **权限与隐私**：不关闭 SIP/Gatekeeper，不自行授予高权限、不读取或上传个人文件、不执行付费操作、不使用/泄露秘密、不进行正式公开发布。需要人操作时记入 `docs/BLOCKERS.md`，先继续无依赖任务。
8. **工具克制**：优先 Codex 原生工具及系统 Xcode/Swift；MCP/Skills 只在能补足实际能力时安装、核查来源/许可证/权限，避免重复。详见 `docs/MCP_SKILLS_POLICY.md`。
9. **断点恢复**：`docs/STATUS.md` 为唯一阶段状态账本；读当前任务与相关文档，不必每轮全文加载整个仓库。项目文件不能保证 Codex 跨会话/额度限制自动续跑。恢复使用 `prompts/RESUME_CODEX.md`。

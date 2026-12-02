# Morph GitHub 同步授权

## 2026-12-02 · v0.4 公开展示与下载

仓库所有者已将 `Lance-Gan/Morph` 设为 PUBLIC，并明确授权对当前默认分支 `codex/t01-t04-autonomous` 和产品分支 `codex/v0.4-premium-interaction` 快进同步英文 README、脱敏的实录及截图、完整开发版 ZIP 和校验值。此次安装包授权仅限 `downloads/Morph-0.4.0-Build-11.zip` 内的已验收安装盘，其 SHA-256 为 `1e72a46672df638f0c064a6101a8b6633e8410d53411125af3c49f728393c79a`。通过仓库文件提供下载，保留原有分支和历史，不创建 GitHub Release。

## 早期私有仓库同步授权

用户已明确授权在 T01–T04 和后续 v3 T05–T08 研发时将本项目**源代码、非敏感规划文件、脱敏的测试证据**提交并推送到其本人/明确授权的 **PRIVATE** GitHub 仓库，建议仓库名 `Morph`、开发分支 `codex/t01-t04-autonomous`。这是旧版禁止未经授权远程推送规则的**明确且有限的例外**。

## 必须先确认
1. `git status -sb`、`git remote -v`、`git log --oneline -5`；尊重现有工作树，不能覆盖用户代码和提交。
2. `gh auth status` 检查真实账户；认证未完成则记录阻塞、做本地 commit，不提示用户把令牌粘在聊天里。
3. 若项目没有 Git 仓库，安全初始化；若没有 remote，在**已登录且仓库所有者明确**时允许创建新的 PRIVATE `Morph` 仓库。若同名已存在，先核对 owner/visibility/history，只有身份明确且不会覆盖历史才连接，否则不推送。
4. 首次 push 和每次更换 remote 前核对 GitHub 仓库 `PRIVATE` 状态、remote URL、目标分支；若有任何疑问不推送。

## 分支与同步
- v0.4 的最新明确授权允许补推旧 v0.3 分支，并在同一 PRIVATE 仓库独立的 `codex/v0.4-premium-interaction` 分支快进推送。先核对 owner、visibility、分支历史，保留全部旧分支。
- v0.3 的最新明确授权为在同一私有仓库的独立开发分支 `codex/v0.3-product-overhaul` 工作，v0.2 旧分支保留；仅当前版本目标分支可推送；若远程已存在同名分支，先 fetch、检查历史，不能覆盖别人更新。
- 每个实质里程碑分阶段 commit 和常规 push。长阶段可增加小 checkpoint；WIP 必须标注，不将其标为 VERIFIED。
- 完成 push 后验证远程 commit SHA、记录到 `docs/STATUS.md`；失败时保留本地提交，有限重试并记录失败，不建立无限后台重试。
- `git add` 前检查 `.gitignore` 和 staging diff，排除 `.env*`、token、`.p8`/`.p12`/`.pem`、证书、签名资源、真实个人文件、可能含敏感内容的日志和截图、DerivedData、安装包。

## 永远禁止
- `git push --force`/`--force-with-lease`、`git reset --hard` 清除用户代码、改仓库 public、自动合并主分支、创建公开 Release、修改无关远程仓库、泄露密钥；不得因为仓库私有就上传用户个人资料。
- 若网络/沙箱/首次登录需要人工操作，把准确需求写进 `docs/BLOCKERS.md`，然后继续本地开发、测试、commit。

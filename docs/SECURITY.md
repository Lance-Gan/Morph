# 安全与隐私硬边界

- 任何用户原始文件只读；在所选输出位置的私有临时目录隔离输出（同卷），验证后以独占重命名原子交付。不得静默覆盖源文件/同名文件。
- 开发验收不读用户私人目录做测试，仅使用合成或明确授权的项目测试数据。默认纯本地转换；任何云端/模型上传须用户显式确认。
- 不在日志、代码、Git、GitHub 中提交账号令牌、`.env`、签名证书、个人文件、含敏感信息截图。推送前扫描 staging。
- 不关闭 macOS SIP、Gatekeeper、不自授 Full Disk Access/Accessibility/Screen Recording；需权限由用户在系统对话框按需授权。
- 不使用未经验证的二进制/脚本高权限执行；从开源借鉴前确认许可证和供应链风险。
- 禁止执行不可逆的仓库清理与公开发布；私有 GitHub 同步仅按限定授权策略。
- 正式公证/分发需要用户合法的 Apple 开发者身份与证书，没有时不虚构已正式签名。
- Codex 会话能否持续取决于真实环境和限制，不创建未经请求的常驻高权限守护进程或无限续跑脚本。

Morph 0.2 stores paths, settings and job status in its private local journal. History can be cleared from Activity. The Word reader checks archive bounds, ignores external relationships and rejects XML DTDs. No external URL is fetched for document conversion. [Recovery and local storage](WORKFLOW.md) · [Document bounds](CONTENT_CONVERSION.md)

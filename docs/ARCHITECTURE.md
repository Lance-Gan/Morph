# 架构草案（允许 Codex 研究后更新）

- App 宿主：SwiftUI 主界面与 MenuBarExtra；AppKit 用于需要更精细控制的轻量 `NSPanel` 与窗口行为。
- Finder 入口：优先对实际目标 macOS 验证官方 Quick Actions / Services / Finder Extension 路线；先做可工作的文件传递 PoC，避免把不存在的通用 Finder 左键长按扩展能力作为前置条件。
- ConversionCore：`ConversionRequest`、`CapabilityRegistry`、`Converter`、`ConversionResult`、`OutputValidator`，与 SwiftUI 视图无直接耦合。
- JobQueue：限制并发、任务取消/重试、进度、错误和状态持久化。
- Preview/History：QuickLookThumbnailing、PDFKit、文件浏览；历史应最小化敏感路径存储，用户可清除。
- External Engines：依赖探测、版本检查、权限和沙箱边界；必须防止 shell 注入，谨慎处理打包/签名与许可。
- AIContent：独立于本地 ConversionCore，可无网络运行基础功能；云端上传仅在明确开启并显示范围后发生。
- Tests：核心纯 Swift 单元测试、文件夹具集成测试、Mac 上 Finder & GUI 实测。

### 待 Codex 研究裁决
1. 最低 macOS 版本、Intel/Apple Silicon 策略
2. Xcode 项目管理方式与 Swift 包组织
3. Finder 入口的具体扩展类型、安装/启用与信任流程
4. 本地输出路径和安全作用域访问策略
5. 后台任务窗口生命周期与取消安全

在 `docs/DECISIONS.md` 留下有证据的 ADR；不要以规划代替验证。

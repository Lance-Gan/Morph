# Morph 技术决策
## 2026-11-22 · Finder 文件入口
系统服务适合已经选中的一个或多个文件；“打开方式”则保留标准的应用选择路径。两者共用同一文件接收逻辑。Finder Sync 更适合监视特定目录，轮盘式全局输入监听还会增加权限和误触。采用 AppKit 的 servicesProvider 与 open URLs，不设置默认文件处理程序。界面采用 SwiftUI 目标列表，按源文件实际能力收缩，三条交互路线的比较见 UX_RESEARCH。
## 2026-11-22 · 本机构建
选择原生 Xcode app target，部署目标 macOS 14；SwiftPM 用于单元测试与独立转换库。源目录在文件提供器管理的桌面上，直接在此签名会因 FinderInfo 失败。脚本在本机临时目录构建，通过 ad-hoc 签名验证后复制至 build/Morph.app，仅移除开发产物的 FinderInfo。无需更改 xcode-select、系统安全设置或购买证书。

## 开发包副本
文件提供器有时在清除 FinderInfo 后立刻写回。保留原生构建目录的严格签名验证，对桌面副本验证可执行代码，并从严格验证的原始 bundle 生成 ZIP 以便复制到普通本地目录。

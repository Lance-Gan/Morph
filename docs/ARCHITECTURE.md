# Morph 原生结构

| 入口或模块 | 职责 |
|---|---|
| Morph.xcodeproj | AppKit 应用宿主、Info.plist 文件格式与系统服务声明、本地 SwiftPM 库和图标资源 |
| Sources/MorphApp/MorphApp.swift | 在主线程管理窗口和状态栏；从系统服务读取文件 URL，或通过 AppKit open URLs 接收 Finder 打开请求，两者共用 receive |
| PanelPlacement / ConversionWindow | 基于鼠标所在屏幕的 visibleFrame 定位，保留面板尺寸并约束边缘。Esc 在本窗口派发 |
| PanelModel / PanelView | 主线程发布界面状态；在后台检测与转换，每次仅接收一组文件，按共同目标逐份提交。窗口关闭时请求取消 |
| Sources/ConversionCore | 无 UI 的同步文件接口；按真实内容解析，限制资源，检测写入能力，编码、回读并独占重命名交付 |
| Package.swift | 声明 ConversionCore 库和复用同一份 App 源码的测试目标 |
| tests | 合成夹具、文件与像素断言、面板状态、窗口和定位测试 |

普通本地开发应用使用用户现有文件权限，操作由显式传入的文件 URL 驱动。无持续监控 Finder 选区、持久化选区路径、网络服务或第三方运行时。安全作用域 URL 在实际 I/O 期间成对获取、释放。T05–T08 的规划见 ROADMAP。

# Morph 本机验收
2026-11-22 · macOS 26.6.1 (25G76) · Apple Silicon · Xcode 26.2 (17C52) / Swift 6.2.3。所有测试输入均为合成文件。原始日志和窗口截图留在忽略的 build/ 下。
## T01
- `scripts/build.sh` 调用 xcodebuild。第一次桌面路径签名因 FinderInfo 退出 65；迁到系统临时目录后 BUILD SUCCEEDED，清除开发包上单一 FinderInfo 后 codesign --verify --strict 退出 0。
- `open -n build/Morph.app` 返回 0。原生窗口可访问性树显示 Morph；点击关闭、⌘0 后再次出现 Morph 窗口。
- `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test` 退出 0，屏幕四角与负坐标测试 1/1。日志 build/evidence/t01-test.log、t01-local-build.log。
## T02
- 本机启动集成版后，在 FinderQA 文件夹中实际选中「样张一.heic」。右键菜单直接出现「用 Morph 转换」，「打开方式」同时列出 Morph.app。
- 选择服务后，Morph 原生窗口显示「已收到 1 个文件 样张一.heic」。回到 Finder 全选两张，右键菜单含「Compress 2 Items」，再次点击服务后窗口显示「已收到 2 个文件 样张一.heic、样张二.heic」。没有改变默认打开方式。
- 实操使用原生应用控制接口读取窗口可访问性树，仅记录合成文件名。T02 构建日志 build/evidence/t02-build.log；桌面副本会被文件提供器重写 FinderInfo，签名在复制前作严格校验，复制后作代码完整性校验；可移植 ZIP 取自复制前的 bundle。
## T03
- 工作区运行 `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test --filter ConversionCoreTests` 返回 0，9 个 XCTest 全通过。日志 build/evidence/t03-integrated.log。
- 尺寸、像素颜色、方向、可打开性、页数、原件逐字节相同和八个并发同名提交均有断言。另覆盖不可写目录、链接、超过上限、加密和多页 PDF、损坏输入、取消等，见 tests/ConversionCoreTests 与 CONVERSION_MATRIX。HEIC 使用系统编解码服务，完整测试在正常登录会话运行。

# Morph 本机验收
2026-11-22 · macOS 26.6.1 (25G76) · Apple Silicon · Xcode 26.2 (17C52) / Swift 6.2.3。所有测试输入均为合成文件。原始日志和窗口截图留在忽略的 build/ 下。
## T01
- `scripts/build.sh` 调用 xcodebuild。第一次桌面路径签名因 FinderInfo 退出 65；迁到系统临时目录后 BUILD SUCCEEDED，清除开发包上单一 FinderInfo 后 codesign --verify --strict 退出 0。
- `open -n build/Morph.app` 返回 0。原生窗口可访问性树显示 Morph；点击关闭、⌘0 后再次出现 Morph 窗口。
- `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test` 退出 0，屏幕四角与负坐标测试 1/1。日志 build/evidence/t01-test.log、t01-local-build.log。

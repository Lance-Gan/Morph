# Morph — Smart File Transformer

Morph 是在 Mac 本机运行的图片和单页 PDF 格式转换器。选中 Finder 中的文件，右键点 **用 Morph 转换**，再点一个目标格式或按对应数字。副本出现在原件旁；同名文件自动编号。

## 立即试用

本次开发构建位于 `build/Morph.app`。双击后点 **试用图片样例**，按 **1** 生成 JPEG，再点 **在 Finder 中显示**。样例与其副本放在临时文件夹。自己的文件可从 Finder 的服务、**打开方式 → Morph**、面板拖放或 ⌘O 传入。Esc 在处理中请求取消，在空闲时关闭窗口。系统菜单栏的层叠图标可重新打开窗口。

## 从源码构建

在安装完整 Xcode 的 Mac 上从项目根目录运行。实测工具链是 Xcode 26.2，应用部署目标为 macOS 14。

```sh
./scripts/build.sh
open build/Morph.app
```

也可在 Xcode 打开 `Morph.xcodeproj`，选择 Morph scheme 与 My Mac 然后 Run。脚本还生成一份本地 ad-hoc 签名的 `build/Morph-debug.zip`。安装时解压并把 Morph.app 拖入「应用程序」后启动一次。服务在本机的 Finder 右键菜单中直接出现，在其他配置下可位于「服务」子菜单；也可用「打开方式」。本地开发构建无需开发者会员。

## 已验收的格式

| 选中的文件 | 可选目标 |
|---|---|
| 静态 PNG | JPEG、PDF |
| JPEG | PNG、PDF |
| 静态 HEIC | JPEG、PNG、PDF |
| 单页、未加密 PDF | PNG、JPEG |

多选时列出共同可用的格式，每份输入生成各自的副本。PDF 页面按 144 dpi 渲染。详见[转换能力与资源限制](docs/CONVERSION_MATRIX.md)。

## 复测

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
MORPH_PANEL_CAPTURE_DIR="$PWD/build/UIQA/captures" xcrun swift test
```

登录图形会话中运行上述命令会覆盖状态栏按钮、Esc、数字键、深浅色渲染和实际转换。两项窗口测试需要设置截图目录。真实 Finder 复验步骤与文件级结果见[验收记录](docs/TESTING.md)。本轮阶段结论见[状态账本](docs/STATUS.md)，方案取舍见[交互设计](docs/UX_RESEARCH.md)。

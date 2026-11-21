# 本地转换能力

实测环境为 Apple Silicon、macOS 26.6.1、Xcode 26.2。每个输入独立生成一个相邻文件。文件内容和本机 ImageIO 可用的写入格式决定候选目标。

| 输入 | 已验证输出 | 尺寸、内容与限制 |
|---|---|---|
| 静态 PNG | JPEG、PDF | 保持方向校正后的像素尺寸；JPEG 对透明区填白，质量参数 0.90。PDF 每个像素对应一个页面点。 |
| JPEG | PNG、PDF | 将 EXIF 方向应用到像素；样例 64×32、方向 6 的 JPEG 导出 32×64 PNG。 |
| 静态 HEIC | JPEG、PNG、PDF | 合成红白双色 HEIC 已验证尺寸、色块和页数。HDR 动态范围、深度图和原始元数据保留均不作保证。 |
| 单页 PDF | PNG、JPEG | 以每点两个像素渲染裁剪框，PDFKit 处理裁剪原点、页面旋转和可见批注，再以白底合成。32×16 点样例导出 64×32 像素。 |

多帧、多页和加密 PDF 会返回错误。多张图片分别导出 PDF。多页拆分、合并与参数配置留待后续阶段。选择源格式作为目标、非本地文件、目录、符号链接和无法识别的内容均会被拒绝。读取文件上限 128 MiB，图像或待渲染页面上限 5000 万像素，单边上限 32000 像素。颜色结果按常规显示用途验证，尚未做印刷色彩管理验收。

## 写入与检查

以只读描述符捕获内容，按上限分块读取。PNG 检查块长度、CRC 与结束块，JPEG 检查主要图像的扫描与结束标记。转换在原目录新建的私有临时子目录内执行。PNG / JPEG 交付前重新解码并核对格式与尺寸；PDF 重新打开、核对页数与页面框并渲染缩略图。最后用 Darwin `renamex_np(RENAME_EXCL)` 原子交付，遇到重名递增文件名。系统不支持该原子操作时返回保存错误。输出权限为 0600。正常返回、取消和可恢复错误会清理临时目录；进程被强杀时，可能留有隐藏临时目录。

取消在读取、解码、编码和验证阶段的边界生效。进入系统同步编解码调用后需等待该次调用返回。已交付的结果会保留。

## 验证

`tests/ConversionCoreTests/ConversionTests.swift` 覆盖上述九条路线、原件字节比对、透明底色、方向、PDF 渲染像素、同名冲突、八个并发写入、预取消、错误输入、目录权限、权限位和尺寸限制。额外回归覆盖截断 JPEG / PNG、输出名已是符号链接，以及带可见蓝色批注、旋转 90° 且裁剪原点偏移的 PDF。HEIC 使用项目合成的 510 字节固定夹具。测试方法与实际运行日志见 [TESTING.md](TESTING.md)。

图像方向和编码调用参照 [Creating and Using Image Sources](https://developer.apple.com/library/archive/documentation/GraphicsImaging/Conceptual/ImageIOGuide/imageio_source/ikpg_source.html) 和 [Working with Image Destinations](https://developer.apple.com/library/archive/documentation/GraphicsImaging/Conceptual/ImageIOGuide/ikpg_dest/ikpg_dest.html)。PDF 绘制参照 [PDFPage.draw(with:to:)](https://developer.apple.com/documentation/pdfkit/pdfpage/draw(with:to:))。

文档、音视频及可编辑 PPTX 的候选路线见 [ROADMAP.md](ROADMAP.md)。

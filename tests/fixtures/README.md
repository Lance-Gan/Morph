# 测试文件规范

Codex 在本目录**生成合成的无隐私文件**（如 PNG/JPEG、由代码绘制的测试 HEIC、不同页数 PDF、损坏数据样例）。优先使用能通过代码重复生成的 fixtures script；不要复制用户个人文件。断言覆盖实际格式、内容、文件哈希不变、同名冲突及损坏文件。大体积构建产物不要提交 GitHub。

`red-white-64x32.heic` 是本项目生成的 510 字节静态 HEIC。原图为 64×32 RGB，左 32 列纯红、右 32 列纯白，无个人图像或拍摄信息。用 macOS 26.6.1 的 `sips -s format heic pattern.png --out red-white-64x32.heic` 编码。SHA-256 为 `73a8ebabe8f518cc29e78801928cc215941b54e988297c90a84e1e1b6e802681`。固定此输入可以单独验证 HEIC 解码路径。其余内核夹具由 XCTest 在临时目录生成并清理。

# 转换能力矩阵（规划值，不代表已实现）

状态定义：PLANNED / IMPLEMENTED / VERIFIED / UNSUPPORTED。需要真实输出验证才可将路线标为 VERIFIED。

| 输入 | 输出 | 路线 | 优先级 | 初始状态 | 验证要求 |
|---|---|---|---|---|---|
| PNG | JPEG | ImageIO | MVP | PLANNED | 输出可解码、尺寸正确、透明度处理明确 |
| JPEG | PNG | ImageIO | MVP | PLANNED | 输出可解码、尺寸正确 |
| HEIC | JPEG | ImageIO | MVP | PLANNED | 系统真实支持，色彩方向合理 |
| 单张/多张图片 | PDF | PDFKit/Core Graphics | MVP | PLANNED | PDF 页数与页面内容匹配 |
| PDF | PNG/JPEG（每页） | PDFKit/Core Graphics | MVP | PLANNED | 正确页数、分辨率、命名与取消处理 |
| DOCX | PDF | LibreOffice 或可验证方案 | Later | PLANNED | 内容与排版人工抽检 |
| Markdown | PDF/DOCX | Pandoc 等 | Later | PLANNED | 文本/标题/图片合理 |
| 音频/视频 | 其他媒体格式 | FFmpeg | Later | PLANNED | 编解码、音轨、时长检查 |
| PDF/DOCX | PPTX（页面截图） | 图像页面转换 | Optional | PLANNED | 必须标明文本不保证可编辑 |
| PDF/DOCX | PPTX（内容重组） | 解析 + AI + PPTX 生成 | T06 | PLANNED | 文本可编辑、布局/内容检查 |
| PDF | Markdown / 思维导图 | 结构解析 + 规则/AI | Later | PLANNED | 标题、引用、图表的保留/损失说明 |

所有实际展示给用户的输出选项，都必须与当前机器上已安装且验证可用的引擎匹配；不可用时显示原因或不展示。

# 里程碑产品复盘

## 0.3 in-place review

Finder testing changed two implementation choices. The first keyboard export produced a valid JPEG but the Services handoff left Morph frontmost. The revised handoff restored Finder before presenting the nonactivating ring. The first authentic Shift-drag reordered the icon because the event's target PID identified the observer rather than Finder. Matching the foreground gesture and fresh drag pasteboard, then validating the destination's actual drop, produced a real PNG. An in-app render test alone would not have exposed either failure. [Finder evidence](IN_PLACE_OVERLAY_QA.md)

A separate source app exported a real file from a fullscreen Space. Text and promised-file drags were rejected. This supports advertising file-URL-based interaction, with examples tied to the application's actual drag payload. The existing workbench remains a deliberate entry for output settings and history. [External source tests](OTHER_APP_DRAG_QA.md) · [Visual decisions](LIQUID_GLASS_VISUAL_AUDIT.md)


## T02 · 文件入口

Finder 服务支持直接右键、多选和保持原有默认打开应用；“打开方式”提供独立的第二入口。实测中服务出现在右键底部，入口位置随系统配置变化；用户可能处理多个文件；文件提供器还会给开发包写入 FinderInfo。已将两条入口汇入同一个处理函数，并把原生构建转到临时目录。另一条路线是增加 Finder Sync 扩展，安装和生命周期成本更高。本轮保留双入口，后续可依据真实使用频率调整首次指引。

## T03 · 输出安全与质量

保留内容识别、解码后校验、独占原子交付三项设计。8 个并行任务产生 8 份可读文件。审阅发现系统解码器会接受部分截断图片、低层 PDF 页面绘制可能遗漏可见批注、编码器内部取消有延迟。已按 PNG CRC 与 JPEG 结构检验容器完整性，以 PDFKit 渲染可见批注，新增旋转裁剪、同名链接及损坏样本回归。另一条路线是引入第三方编解码器，会增加打包、许可和平台验证成本。选择系统框架，保留阶段边界取消。后续再评估大文件性能与多页策略。

## T04 — 格式面板实测与修订

- **保留**：真实山形样例一次点击即进入可用格式列表；两种外观中各格式的名称、说明、键帽均完整；批次第二个输入被移走时，面板保留第一份输出，可直接定位。后三项状态回归与样例解码见 `tests/PanelTests/PanelTests.swift`。
- **发现**：第一版完成页用临时目录的完整随机路径，510 pt 宽窗口截断了大部分路径；编码器的某些系统调用不能即时中断；同一时刻面板只能处理一组选择，新的 Finder 请求需要用户再次提交。
- **实施**：将样例结果的目录改为「临时文件夹 · Morph 样例」，完整地址可悬停查看；请求取消后显示「正在取消」，发布成功的项保留；运行中收到新选择给出提示。UI 与核心均保留实际提交边界。
- **取舍**：加入进度百分比需要编码器提供可靠进度，当前使用忙碌指示及真实文件计数。自动把第二组选择排队会引入 T05 的调度语义，本阶段先显式反馈。
- **验证**：本机隐藏 AppKit 窗口渲染并检查 `build/UIQA/empty-light.png`、`targets-light.png`、`targets-dark.png`、`result-light.png`，内容仅含程序生成的样例。独立面板测试 5/5 通过（含真实窗口分派数字键 1 并生成 JPEG），四图复现入口为 `MORPH_PANEL_CAPTURE_DIR="$PWD/build/UIQA/captures" swift test --filter PanelRenderTests`。日志 `build/UIQA/panel-tests.log`。前台 Finder、键盘与辅助功能证据以 [测试记录](TESTING.md) 为准。

## Morph 0.2 product reviews

| Review | Change made and how it was checked |
| --- | --- |
| T05 | A crash between atomic output publication and activity persistence could create duplicates on retry. A file-identity receipt now reconciles this interval, while unrelated replacements are preserved. Regression tests cover both cases. [Workflow](WORKFLOW.md) |
| Petals | Early geometry put targets farther from the file. The finished ring shortens the horizontal and vertical travel. A native pointer test also caught lost drag releases. Local AppKit tracking now verifies one action on release and zero on return to the center. English action labels and the compact list were inspected at actual window size. [Comparison and captures](UX_RESEARCH.md) |
| T06 | Object-count checks alone missed a table an independent editor rendered empty. Corrected its DrawingML namespace. The final deck shows the numeric cells, an independent chart and multilingual text. An independent editor changed the title, a cell and the chart series before rendering again. [Content QA](CONTENT_CONVERSION.md) |
| T07 | Batch throughput originally measured an in-memory model. The final tests exercise a private filesystem journal, validate saved outputs and sample idle CPU, memory and descriptors. Window-level keyboard input measures when a format is actionable. [Performance measurements](QA_WORKFLOW_V3.md) |
| T08 | A deployment dry run caught the architecture-check argument order and development paths in the Release symbol table. Corrected both, inspected the mounted bundle, and launched an installed copy with the image removed. [Install QA](INSTALL_QA.md) |

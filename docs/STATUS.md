# Morph 阶段状态
2026-11-22 · 开发分支 `codex/t01-t04-autonomous`。初始工作区只有规格和脚本，已保存初始提交 9e920fc。已核实 origin 为 Lance-Gan/Morph、PRIVATE。

| 阶段 | 状态 | 验收证据 |
|---|---|---|
| T00 | VERIFIED | macOS 26.6.1 arm64，Xcode 26.2，见 RESEARCH、DEPENDENCIES_LICENSES、COST_AND_DEPENDENCIES 与 DECISIONS |
| T01 | VERIFIED | Xcode 构建、真实启动、状态栏按钮打开与重开窗口。见 t04-final-build.log / t04-regression.log |
| T02 | VERIFIED | FinderQA 中实选单份、两份 HEIC，右键服务后窗口分别显示 1、2 及正确文件名 |
| T03 | VERIFIED | 内核最终 12 项 XCTest 通过。九条路线、文件级验证及边界见 CONVERSION_MATRIX |
| T04 | VERIFIED | 最终包实操 Finder 服务（2 HEIC → 2 JPEG）与打开方式（JPEG → PDF）。独立复读输出及比对原件通过，整体 19 项测试全绿 |
| T05 | IN_PROGRESS | v3 已授权英文文件工作流、玻璃花瓣与队列 |
| T06 | IN_PROGRESS | 本地文档提取与可编辑导出 |
| T07 | IN_PROGRESS | 原生交互、辅助功能、压力与性能验收 |
| T08 | IN_PROGRESS | 英文安装说明、打包与登录桌面安装验收 |

## 可交付物与验收边界

本机运行 `build/Morph.app`，可移植开发包 `build/Morph-debug.zip`。构建及安装见 README，验收命令、退出码、证据文件及摘要见 [TESTING.md](TESTING.md)。本轮实际运行于一块显示器的 Apple Silicon Mac；未实测项包括实际双屏、VoiceOver 语音、系统 Reduce Motion 开关、Intel 和 macOS 14 硬件环境。后续工作见 ROADMAP。

## 经 GitHub 回读的开发分支提交

远程为 [Lance-Gan/Morph](https://github.com/Lance-Gan/Morph)，2026-11-22 核实 PRIVATE。首次推送到新建空仓库，后续各次为普通快进推送。

| 检查点 | 已回读的 SHA |
|---|---|
| 原始规格 | `9e920fce86615539ee5d6f91e869ca704137a481` |
| T01 | `235c4d70cc74b43435a9a4be96a7daa1a49e90a1` |
| T02 | `e84cb42c701ee67666cd12904fa6d2e14b40aa0e` |
| T03 | `2ba573a60ecd0c7968784339b920b919ade7df2f` |
| T04 | `0a1ed2fec970d0dad253dbcd2c469fcf36f8af83`，随验收记录一起快进到达远端 |
| 验收记录 | `ea2391acf52b5d18141bfbd2f2818b1aeee8ea9b`，普通 push 退出 0，已由 GitHub REST 回读 |

T04 的 Git 归档独立构建并通过全部 19 项测试。GitHub 传输超时已恢复。最近一次回读的完整分支 SHA 另存本机 `build/evidence/github-ref.txt`，可通过 `gh api repos/Lance-Gan/Morph/git/ref/heads/codex/t01-t04-autonomous --jq .object.sha` 独立核实。

## v3 开发起点

本地 T04 基线标签 `morph-t04-baseline` 和私有远程均经核实指向 `5ee7eab6c6704e6a8f6e8035d72626be48ef4edf`。

对该提交使用 git archive 独立重建：Xcode 构建成功，19 项 XCTest 再次通过。详见本机 `build/evidence/v3-baseline-build.log`、`v3-baseline-tests.log`。

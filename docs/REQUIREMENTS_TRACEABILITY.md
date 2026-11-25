# Morph 0.4 requirement traceability

Source numbers reference the two complete briefs in [the master spec](../V04_MASTER_SPEC.md). Each task links its acceptance scope. Existing 0.3 results are historical. An open row requires evidence on this release.

| ID | Source / requirement | Priority | Stage | Acceptance | Status | Evidence, implementation and limits |
|---|---|---|---|---|---|---|
| BASE-01 | §0.1 保存稳定基线 | Mandatory | V04-00 | [Stage criteria](../tasks/V04-00.md) and all numbered items in §0.1 | Baseline verified | 20775ef · 56 baseline cases across two runs; 0.3 movies and screenshots retained in Git. |
| SYNC-01 | §0.2 GitHub 同步 | Mandatory | V04-00 | [Stage criteria](../tasks/V04-00.md) and all numbered items in §0.2 | Baseline verified | PRIVATE owner verified; 0.3 fast-forward and remote SHA 20775ef confirmed. Subsequent 0.4 sync tracked in STATUS. |
| SIGN-01 | §0.3 签名与构建检查 | Mandatory | V04-00 | [Stage criteria](../tasks/V04-00.md) and all numbered items in §0.3 | Baseline verified | Isolated injection/removal experiment in INSTALL_QA; first-build strict verification strengthened. |
| VIS-01 | §1.1 核心产品视觉方向 | Mandatory | V04-01 | [Stage criteria](../tasks/V04-01.md) and all numbered items in §1.1 | Open | InPlaceRingView.swift, Apple Liquid Glass, docs/LIQUID_GLASS_VISUAL_AUDIT.md |
| VIS-02 | §1.2 视觉研究 | Mandatory | V04-01 | [Stage criteria](../tasks/V04-01.md) and all numbered items in §1.2 | Open | InPlaceRingView.swift, Apple Liquid Glass, docs/LIQUID_GLASS_VISUAL_AUDIT.md |
| VIS-03 | §1.3 多方案实际原型 | Mandatory | V04-01 | [Stage criteria](../tasks/V04-01.md) and all numbered items in §1.3 | Open | InPlaceRingView.swift, Apple Liquid Glass, docs/LIQUID_GLASS_VISUAL_AUDIT.md |
| VIS-04 | §1.4 重新设计花瓣形态 | Mandatory | V04-01 | [Stage criteria](../tasks/V04-01.md) and all numbered items in §1.4 | Open | InPlaceRingView.swift, Apple Liquid Glass, docs/LIQUID_GLASS_VISUAL_AUDIT.md |
| VIS-05 | §1.5 简化圆环中心 | Mandatory | V04-01 | [Stage criteria](../tasks/V04-01.md) and all numbered items in §1.5 | Open | InPlaceRingView.swift, Apple Liquid Glass, docs/LIQUID_GLASS_VISUAL_AUDIT.md |
| CORE-01 | §2.1 不可妥协的产品要求 | Mandatory | V04-02 | [Stage criteria](../tasks/V04-02.md) and all numbered items in §2.1 | Open | InPlaceGestureMonitor.swift, docs/IN_PLACE_GESTURES.md, tests/FinderDragUI |
| INT-01 | §2.2 保留已经验证的入口 | Mandatory | V04-02 | [Stage criteria](../tasks/V04-02.md) and all numbered items in §2.2 | Open | InPlaceGestureMonitor.swift, docs/IN_PLACE_GESTURES.md, tests/FinderDragUI |
| INT-02 | §2.3 重点研发右键长按与纯鼠标模式 | Mandatory | V04-02 | [Stage criteria](../tasks/V04-02.md) and all numbered items in §2.3 | Open | InPlaceGestureMonitor.swift, docs/IN_PLACE_GESTURES.md, tests/FinderDragUI |
| INT-03 | §2.4 完成物理桌面真实验收 | Mandatory | V04-02 | [Stage criteria](../tasks/V04-02.md) and all numbered items in §2.4 | Open | InPlaceGestureMonitor.swift, docs/IN_PLACE_GESTURES.md, tests/FinderDragUI |
| MOT-01 | §3.1 动效设计原则 | Mandatory | V04-03 | [Stage criteria](../tasks/V04-03.md) and all numbered items in §3.1 | Open | InPlaceOverlay.swift, InPlaceRingView.swift, SwiftUI Shape and animation completion |
| MOT-02 | §3.2 强制重点：手写笔画式成功对勾 | Mandatory | V04-03 | [Stage criteria](../tasks/V04-03.md) and all numbered items in §3.2 | Open | InPlaceOverlay.swift, InPlaceRingView.swift, SwiftUI Shape and animation completion |
| MOT-03 | §3.3 自主研究更多微交互技巧 | Research / selective adoption | V04-03 | [Stage criteria](../tasks/V04-03.md) and all numbered items in §3.3 | Open | InPlaceOverlay.swift, InPlaceRingView.swift, SwiftUI Shape and animation completion |
| MOT-04 | §3.4 建立统一 Motion Design System | Mandatory | V04-03 | [Stage criteria](../tasks/V04-03.md) and all numbered items in §3.4 | Open | InPlaceOverlay.swift, InPlaceRingView.swift, SwiftUI Shape and animation completion |
| MOT-05 | §3.5 微交互选择记录 | Mandatory | V04-03 | [Stage criteria](../tasks/V04-03.md) and all numbered items in §3.5 | Open | InPlaceOverlay.swift, InPlaceRingView.swift, SwiftUI Shape and animation completion |
| ACT-01 | §4.1 自定义圆环 | Mandatory | V04-04 | [Stage criteria](../tasks/V04-04.md) and all numbered items in §4.1 | Open | WorkflowStore.swift, WorkflowView.swift, PanelModel.swift |
| ACT-02 | §4.2 二级操作与高级参数 | Mandatory | V04-04 | [Stage criteria](../tasks/V04-04.md) and all numbered items in §4.2 | Open | WorkflowStore.swift, WorkflowView.swift, PanelModel.swift |
| ACT-03 | §4.3 重新设计成功提示 | Mandatory | V04-04 | [Stage criteria](../tasks/V04-04.md) and all numbered items in §4.3 | Open | WorkflowStore.swift, WorkflowView.swift, PanelModel.swift |
| ACT-04 | §4.4 轻提示与操作引导 | Mandatory | V04-04 | [Stage criteria](../tasks/V04-04.md) and all numbered items in §4.4 | Open | WorkflowStore.swift, WorkflowView.swift, PanelModel.swift |
| FUNC-01 | §5.1 第一优先级 | Mandatory | V04-05 | [Stage criteria](../tasks/V04-05.md) and all numbered items in §5.1 | Open | ConversionEngine.swift, LocalFileIO.swift, ImageIO, PDFKit, Vision |
| FUNC-02 | §5.2 第二优先级 | Research / selective adoption | V04-05 | [Stage criteria](../tasks/V04-05.md) and all numbered items in §5.2 | Open | ConversionEngine.swift, LocalFileIO.swift, ImageIO, PDFKit, Vision |
| FUNC-03 | §5.3 后续扩展候选 | Research / selective adoption | V04-05 | [Stage criteria](../tasks/V04-05.md) and all numbered items in §5.3 | Open | ConversionEngine.swift, LocalFileIO.swift, ImageIO, PDFKit, Vision |
| PREVIEW-01 | §6.1 Before / After 真实预览 | Mandatory | V04-06 | [Stage criteria](../tasks/V04-06.md) and all numbered items in §6.1 | Open | PDFContentReader.swift, ContentEngine.swift, docs/CONTENT_CONVERSION.md |
| DOC-01 | §6.2 混合扫描页 OCR 修复 | Mandatory | V04-06 | [Stage criteria](../tasks/V04-06.md) and all numbered items in §6.2 | Open | PDFContentReader.swift, ContentEngine.swift, docs/CONTENT_CONVERSION.md |
| DOC-02 | §6.3 文档结构与插图修复 | Mandatory | V04-06 | [Stage criteria](../tasks/V04-06.md) and all numbered items in §6.3 | Open | PDFContentReader.swift, ContentEngine.swift, docs/CONTENT_CONVERSION.md |
| DOC-03 | §6.4 PPT 生成三种模式 | Mandatory | V04-06 | [Stage criteria](../tasks/V04-06.md) and all numbered items in §6.4 | Open | PDFContentReader.swift, ContentEngine.swift, docs/CONTENT_CONVERSION.md |
| DOC-04 | §6.5 本地智能能力 | Mandatory | V04-06 | [Stage criteria](../tasks/V04-06.md) and all numbered items in §6.5 | Open | PDFContentReader.swift, ContentEngine.swift, docs/CONTENT_CONVERSION.md |
| DOC-05 | §6.6 输出质量验证 | Mandatory | V04-06 | [Stage criteria](../tasks/V04-06.md) and all numbered items in §6.6 | Open | PDFContentReader.swift, ContentEngine.swift, docs/CONTENT_CONVERSION.md |
| QA-01 | §7.1 主动产品审查 | Mandatory | V04-07 | [Stage criteria](../tasks/V04-07.md) and all numbered items in §7.1 | Open | docs/TESTING.md, docs/QA_WORKFLOW_V3.md |
| QA-02 | §7.2 实际视觉质量检查 | Mandatory | V04-07 | [Stage criteria](../tasks/V04-07.md) and all numbered items in §7.2 | Open | docs/TESTING.md, docs/QA_WORKFLOW_V3.md |
| QA-03 | §7.3 重点动效对比 | Mandatory | V04-07 | [Stage criteria](../tasks/V04-07.md) and all numbered items in §7.3 | Open | docs/TESTING.md, docs/QA_WORKFLOW_V3.md |
| PERF-01 | §7.4 性能与后台稳定性 | Mandatory | V04-07 | [Stage criteria](../tasks/V04-07.md) and all numbered items in §7.4 | Open | docs/TESTING.md, docs/QA_WORKFLOW_V3.md |
| QA-04 | §7.5 系统兼容性与无障碍 | Mandatory | V04-07 | [Stage criteria](../tasks/V04-07.md) and all numbered items in §7.5 | Open | docs/TESTING.md, docs/QA_WORKFLOW_V3.md |
| RND-01 | §8.1 自主学习能力 | Mandatory | V04-08 | [Stage criteria](../tasks/V04-08.md) and all numbered items in §8.1 | Open | docs/RESEARCH.md, docs/MCP_SKILLS_POLICY.md |
| RND-02 | §8.2 MCP 与 Skills | Mandatory | V04-08 | [Stage criteria](../tasks/V04-08.md) and all numbered items in §8.2 | Open | docs/RESEARCH.md, docs/MCP_SKILLS_POLICY.md |
| RND-03 | §8.3 自主重构权限 | Mandatory | V04-08 | [Stage criteria](../tasks/V04-08.md) and all numbered items in §8.3 | Open | docs/RESEARCH.md, docs/MCP_SKILLS_POLICY.md |
| RND-04 | §8.4 强制研发循环 | Mandatory | V04-08 | [Stage criteria](../tasks/V04-08.md) and all numbered items in §8.4 | Open | docs/RESEARCH.md, docs/MCP_SKILLS_POLICY.md |
| COST-01 | §9.1 零额外预算 | Mandatory | V04-09 | [Stage criteria](../tasks/V04-09.md) and all numbered items in §9.1 | Open | docs/SECURITY.md, docs/COST_AND_DEPENDENCIES.md |
| SAFE-01 | §9.2 无人值守开发 | Mandatory | V04-09 | [Stage criteria](../tasks/V04-09.md) and all numbered items in §9.2 | Open | docs/SECURITY.md, docs/COST_AND_DEPENDENCIES.md |
| SAFE-02 | §9.3 数据与文件安全 | Mandatory | V04-09 | [Stage criteria](../tasks/V04-09.md) and all numbered items in §9.3 | Open | docs/SECURITY.md, docs/COST_AND_DEPENDENCIES.md |
| RELEASE-01 | §10.1 视觉证据 | Mandatory | V04-10 | [Stage criteria](../tasks/V04-10.md) and all numbered items in §10.1 | Open | scripts/package.sh, README.md, docs/INSTALL_QA.md |
| RELEASE-02 | §10.2 真实操作录屏 | Mandatory | V04-10 | [Stage criteria](../tasks/V04-10.md) and all numbered items in §10.2 | Open | scripts/package.sh, README.md, docs/INSTALL_QA.md |
| RELEASE-03 | §10.3 更新项目文档 | Mandatory | V04-10 | [Stage criteria](../tasks/V04-10.md) and all numbered items in §10.3 | Open | scripts/package.sh, README.md, docs/INSTALL_QA.md |
| CORE-02 | 2.1 · Background accessory and retained source focus | Mandatory | V04-02 | Trace application and windows from invocation through saved output | Open | See stage record |
| MOT-06 | 3.2 · Short downstroke and longer upstroke | Mandatory | V04-03 | Inspect first, corner and complete frames after publication | Open | See stage record |
| MOT-07 | 3.2 · Receipt expands after the complete check | Mandatory | V04-03 | Inspect time-ordered recording and check follow-up buttons | Open | See stage record |
| SAFE-03 | 9.3 · Preserve original bytes and existing destinations | Mandatory | V04-09 | Compare source hashes, conflicting names and validated output | Open | See stage record |
| FUNC-04 | 5.1 · Actual locally decoded conversion results | Mandatory | V04-05 | Open each final output with independent reader | Open | See stage record |
| QA-06 | supplement §§2–8 · Persistent complete spec, stable IDs, tasks and checkpoint protocol | Mandatory | V04-00 | Inspect source fidelity and all task links | Open | See stage record |
| QA-07 | supplement §9 · Independent final audit and eight-part report | Mandatory | V04-10 | Check against originals, shipped binary, clips and branch readbacks | Open | See stage record |
| VIS-06 | reference images 1–5 · Invocation, file-dependent actions and success storyboard | Mandatory | V04-01 | Review the interaction sequence in a real film. The five concept diagrams do not prescribe the shipping appearance. | Open | See stage record |

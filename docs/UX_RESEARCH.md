# T04 格式选择的交互决策

Finder 交来的是已经选好的文件。下一屏应直接回答「可以转换成什么」和「转换后到哪里找」。这里用 1–5 分表示设计判断，5 分表示更适合本轮目标。速度按选择文件后的动作估计，分数没有经过用户研究测量。

| 路线 | 首屏理解 | 操作速度 | Finder 兼容 | 权限简洁 | 键盘与读屏 | 辨识度 | 易于维护 | 扩展性 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| 系统服务 → 紧凑格式面板 | 5 | 4 | 5 | 5 | 5 | 4 | 5 | 4 |
| 拖动文件 → 指针轮盘 | 3 | 5（熟练后） | 3 | 3 | 2 | 5 | 2 | 2 |
| 系统服务 → 最近使用 + 全部格式 | 4 | 5（重复任务） | 5 | 5 | 4 | 4 | 3 | 5 |

## 选择紧凑面板

每个输入只有少量可用目标。一次点击或按一位数字就开始转换。格式名、压缩或透明度提示、键盘键帽同列呈现；对混合批次，仅呈现每一个输入都能转换的目标。行序按固定格式顺序排列，同一选择再次进入时位置保持稳定。完成后，每个输出有独立的 Finder 定位按钮。本轮不需要建立持久化历史。

| 参考 | 对代码的影响 |
|---|---|
| [Apple 菜单设计](https://developer.apple.com/design/human-interface-guidelines/menus) 和 [Raycast Action Panel](https://manual.raycast.com/action-panel) | 只显示适用操作，在操作旁标出快捷键。只有小量目标时省去二级菜单和搜索。 |
| [Dropzone](https://aptonic.com/) | 系统拖放可以直达目标。面板接收拖入的 URL；Finder 服务同时提供零拖动路径。 |
| OpenShelf 与 Filee 的源码走查，见 [研究记录](RESEARCH.md) | 轮盘需要管理中央取消区、拖动命中及靠近边缘的重排。2–3 个长短不一的中文格式说明和辅助技术更适合纵向按钮。 |
| [Apple Reduce Motion 环境值](https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityreducemotion) | 开启后停用状态交叉动画，进度由系统控件显示。 |

## 体验细节与验收范围

- 空态可以选择、拖入文件或生成一幅 320 × 192 的原创 PNG 山形样例。样例及其真实副本放在同一临时目录，面板明示位置。
- 检测和编码运行于后台任务。多选时逐文件显示已提交数量。中途失败或取消仍能定位之前成功写入的输出。
- Esc 在检测和转换中请求取消，其他状态关闭面板。反复按目标按钮不会创建第二个任务。忙时收到另一份 Finder 选择会提示重新提交。
- 状态采用系统文字、颜色与图形符号。按钮带完整 VoiceOver 标签，完成、出错、取消与目标就绪时通过 AppKit 公告通知辅助技术。
- 测试与截图见 [测试记录](TESTING.md)。主观评分、SwiftUI 渲染、状态机测试和通过 Finder 的系统操作是不同的证据项。

## T07 decision — petals for choosing, a list for detail

The Finder service already supplies the selection. A frequent user can choose a target as soon as the window appears. A first-time user can inspect the file, compare formats or configure an editable presentation in the same window. The interface uses English, the system font, sentence-case commands, recognizable format names and keycaps on the actions themselves.

| Design evaluated | Pointer speed, travel and likely slips | Information and keyboard access | Appearance, compatibility and upkeep |
| --- | --- | --- | --- |
| Existing compact panel | One click or one number. Travel depends on the row and initial pointer location. Wide rows tolerate imprecise aim. | Full format names and explanations fit. The source and the target can be several rows apart. Standard buttons give a straightforward reading order. | Standard controls are familiar and inexpensive to maintain. The panel covers Finder content throughout its rectangle. |
| Complete glass disc | One radial movement. Large sectors are easy to reach, but a slip across a shared boundary can change the action. | A wedge leaves limited space for English labels. Each sector needs its own focus state, keyboard equivalent and accessible action. | Distinctive silhouette. A filled disc obscures more of the source environment. Custom sector drawing and hit testing add maintenance. |
| Separate glass petals | One click, key or hub-to-petal drag. A gap between neighboring targets provides visible cancellation space. | The source remains visible in the center. Four short format names fit around it. Long explanations and export controls need another surface. | Individual buttons can use system materials and native accessibility. A fixed action cap bounds the number of glass elements. |
| **Petals with a compact detail panel** | A common conversion takes one selection. More opens a list for comparing descriptions or configuring the destination. | Stable keys within each selection, directional arrows and Return, plus explicit Preview and More. The list spells out extensions and the editable PowerPoint route. | Uses the same actions and model in both views. One additional presentation state buys space for document settings without increasing the ring diameter. |

These are interaction and engineering judgments. We did not run a timed user study or measure human error rates. The four presentations can all follow a standard Finder service without a global input monitor. The selected hybrid uses macOS 26 Liquid Glass through SwiftUI, native Material on earlier supported systems, and solid surfaces when the user requests less transparency or more contrast. One glass container groups the action nodes. The central thumbnail and long-form content use a stable foreground so the document remains readable. [Apple custom glass guidance](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views) · [Apple materials guidance](https://developer.apple.com/design/human-interface-guidelines/materials)

The radial prototype borrowed the idea of directional movement from open-source Kando. Morph tracks the pointer and drag only inside its own window. Releasing in the hub or between actions cancels a drag. The visible buttons remain directly clickable. **Preview** opens system Quick Look, and **More** opens the list of every format supported by every selected file. A saved favorite or recently completed compatible conversion can move forward. The recommendation is fixed while the current selection is open. [Kando source](https://github.com/kando-menu/kando) · [Apple continuous hover](https://developer.apple.com/documentation/swiftui/view/oncontinuoushover(coordinatespace:perform:))

### Prototype review and Mac evidence

- Light and dark window captures of the first working ring showed excessive space between the file and the actions. The final horizontal and vertical radii are 135 and 104 points, down from 162 and 123. Each petal is 108 × 60 points. A dotted orbit, a restrained edge treatment and a separate focus outline keep neighboring controls recognizable against both backgrounds. [Light](evidence/v3/petals-light.png) · [Dark](evidence/v3/petals-dark.png)
- Layout tests check three through six nodes at two supported content sizes. They assert every target center is selectable, rectangles are disjoint, the hub and outer corner cancel, and arrow navigation can reach every action. The tests describe the geometry and the selection algorithm independently of a particular display.
- A separate native window test sends arrow, Return, mouse-down, drag and mouse-up events. The first implementation dropped the hub's drag sequence in this test. A small AppKit tracking view now keeps that sequence with the hub as the pointer crosses into a petal. Dragging back to the center leaves the action count at zero. Dragging to the top petal invokes exactly one action. Up Arrow followed by Return selects the same petal without a mouse. The tracking view also reserves the hub gesture when the window background is movable.
- A Mac window test opens Morph's generated sample, invokes **M** to open the compact list, returns to a freshly presented ring, invokes shortcut **1**, checks the JPEG exists, and captures the resulting interface. The screenshots use a controlled neutral background in the test process's own window. The light and dark images include the compositor’s glass rendering. [Welcome](evidence/v3/welcome.png) · [Compact list](evidence/v3/compact.png) · [Saved result](evidence/v3/result.png) · [Panel rendering test](../tests/PanelTests/PanelRenderTests.swift)
- The first screen offers both file selection and a working sample. Screen-reader labels identify conversions by action and format, include shortcut hints, and announce selection, success, cancellation and failure. Reduce Motion removes position and scale animations. High-contrast and reduced-transparency settings use opaque button backgrounds. Window rendering exercised Aqua, Dark Aqua and the native high-contrast Aqua appearance. The test process’s additional accessibility API probe returned `kAXErrorAPIDisabled` (−25208). Spoken VoiceOver, a machine-wide accessibility preference change and a physical second monitor remain outside these window tests. [Mac verification record](TESTING.md)

### Window-scoped accessibility check

On November 22, 2026, a disposable copy of the Mac window test exercised Reduce Motion, Reduce Transparency, Increase Contrast and all three together. The Xcode 26.2 SDK exposes the documented SwiftUI environment values as read-only. The disposable harness applied SDK-specific writable projections to its hosted view and asserted the values read through the documented getters. Each case retained the 536 × 374-point content bounds, selected the top petal with Up Arrow and Return, cancelled a drag back to the center, and selected the top petal with a second drag. The four cases passed in 3.812 seconds, exit 0. The local log is `build/evidence/v3-display-injection.log`.

The app and regular test suite use public APIs. The regular appearance capture uses AppKit’s high-contrast Aqua appearance. The separate window-scoped check exercises Morph’s response after SwiftUI receives these settings. System Settings, global display preferences and VoiceOver speech were untouched.

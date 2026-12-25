# KB-0016 · 不要在按钮/行的 overlay 里放 `GeometryReader`（会改变命中/无障碍快照范围）

- **类型**：bug
- **领域**：JZUI / SwiftUI / 无障碍
- **关键词**：GeometryReader, overlay, 无障碍, 找不到标识, Heartbeat reason, 按钮点不到, hittable, 命中范围, 亮带, 高度测量, background 测量, JZPressSurface, 快照
- **状态**：active
- **首次发现**：2026-12-25（M8-10 修复轮）
- **来源**：`evidence/v3-M8-10/README.md` 第 30 行；`evidence/v3-M8-10/judge/judge-request.md` §2.2；`CHANGELOG.md` v2.5.7 修复轮；`ios-v3/Packages/JZMusicUI/Sources/JZUI/ButtonStyles.swift`（背景测量 + 普通 overlay）
- **关联**：commit `32ca5b53`；G36 R1（BUTTON need/forbid）；UI `HeartbeatUITests.testSwitchToHeartbeatShowsReasonAndMode`（run #22 通过）

## 现象（用户可观察 / UI）

- 播放页切心动模式后，`player.heartbeat.reason` 在 UI 里找不到（不是文案/逻辑没写，是控件/无障碍快照被影响）；
- 同时期 UI #20 还有 3 条别的失败（Discover 夹具时序、Recognize tick），一开始全被怀疑是新亮带 overlay 造成的，诊断后只有 Heartbeat 是真实的产品回归。

## 取证（怎么确认为真）

- UI #20（run 51728757657）4 failures：Heartbeat reason 缺失是其中之一；run #21 诊断排除了 Discover 夹具问题；run #22（只带 overlay 修复、scope `HeartbeatUITests RecognizeUITests`）HeartbeatUITests passed（165.96s）；
- 修复内容（M8-10 README）：`JZPressSurface` 的亮带 overlay 从 `GeometryReader` 改为“背景测量高度 + 普通 overlay”，保留 `JZPressShapePolicy`（≤52pt Capsule，高卡片 `Radius.card`），不复制远程图片内容；后续最终 UI ALL 56 通过。

## 根因（为什么）

- 在 Button/行的 `.overlay` 里放 `GeometryReader` 会改变控件的命中区域/无障碍快照范围（注释原话：不在 overlay 里放 GeometryReader，那会改变按钮命中/无障碍快照范围）；
- 亮带需要知道控件高度来选 Capsule/卡片圆角，所以当时图省事把 GeometryReader 塞进 overlay。

## 有效解法（现在怎么做）

- 测量尺寸用 `.background { GeometryReader { geo in Color.clear.onAppear/onChange { height = geo.size.height } } }`（背景不参与命中/无障碍）；
- 绘制仍用普通 `.overlay { ... }`，`allowsHitTesting(false)`、`accessibilityHidden(true)`；
- 不在 overlay 内放 GeometryReader / 不复制 button label 内容。

## 防再犯（闸 / 结构约束）

- G36 R1 BUTTON need：`JZPressButtonStyle` 保留缩放+压暗+最短可见，forbid `JZTapFlashBand`/`JZTapFlashDriver`/`jzPressSubtle` 在按钮里；考试覆盖“普通按钮回退扩散亮带”；
- UI `HeartbeatUITests.testSwitchToHeartbeatShowsReasonAndMode`（以及最终 UI 全量）作为回归；
- 设计约束：任何测量用 background，不改变 overlay 的命中/无障碍。

## 检索提示（下次遇到什么先看这张）

- “按钮/行的无障碍标识找不到/UI 查不到某个控件/点了没反应/hittable 变了/overlay 里要量尺寸/亮带 overlay 怎么测高度”。
- 写 SwiftUI overlay/background 量尺寸时，永远用 background 的 GeometryReader，不放进 overlay。

# KB-0001 · SwiftUI List 行内 `withAnimation` 不驱动 `scaleEffect`：扩散亮带只闪一下 → 改按真实时间逐帧驱动

- **类型**：bug
- **领域**：JZUI / 点击反馈 / SwiftUI 容器差异
- **关键词**：亮带, 扩散, 点击反馈, 只闪一下, 闪了一下, 不扩散, 收藏不一样, List, ScrollView, LazyVStack, withAnimation, scaleEffect, JZTapFlashBand, JZRowShell, SongRow, TapFlashTimeline, flashToken, 动画不生效
- **状态**：active
- **首次发现**：2026-12-25
- **关联**：`717d7b1e`；`ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/TapFlashTimeline.swift`；`ios-v3/Packages/JZMusicUI/Sources/JZUI/TapFeedback.swift`；`ios-v3/Packages/JZMusicUI/Sources/JZUI/RowButton.swift`；闸 G36；证据 `evidence/v3-M8-11/device/final/analysis/fav_row_band.txt`、`dl_row_band.txt`、`bili_chart_row_band.txt`；旧 `evidence/v3-M8-11/device/prefix-85f7616/m811_dl_row.mp4`

## 现象（用户可观察）

- 收藏页（`ScrollView + LazyVStack`）点歌曲行：白/主文字色 18% 亮带从约 52% 宽向两边铺到 100%，有“扩散”过程。
- 下载页、歌单详情、最近播放、搜索、Bilibili 全站榜等（`List`）点同一 `SongRow`：整行亮度瞬间变化一下（“闪一下”），没有铺宽过程，肉眼与收藏完全不一样。老板 2026-12-25 22:15 真机指出。

## 取证（怎么确认为真）

- 真机 RTP 录屏（30fps）→ 抽帧 → 对行中心（x 0.45–0.55）与左右边缘（x 0.008–0.03 / 0.97–0.992）分别取亮度序列。
- 收藏（ScrollView）：中心先变暗（238→198），边缘晚若干帧才变暗（238→202）= 扩散。
- 修复前 List 行（下载/歌单详情）：中心与边缘在同一帧从 239 直接掉到 203/204 = 全宽瞬间闪一下（`withAnimation` 没有驱动 `scaleEffect`；alpha 淡出仍生效，所以看起来像“闪一下”）。
- 修复后 List 行（下载、Bilibili 全站榜）：中心先暗、边缘后暗，与收藏同序列（`fav_row_band.txt` / `dl_row_band.txt` / `bili_chart_row_band.txt`）。
- 脚本：`evidence/v3-M8-11/scripts/extract_frames.py` + `analyze_band.py`（方法卡 KB-0006）。

## 根因（为什么）

- 修复前 `JZRowShell` 自己持 `flashProgress/flashAlpha`，按钮动作里用 `withAnimation(.easeInOut(duration: 0.16)) { flashProgress = 1 }`，亮带 `scaleEffect(x: max(progress, 0.001))` 靠 SwiftUI 隐式动画插值。
- 在 `List` 行（UICollectionView 单元格宿主）里，这个显式动画事务没有驱动 `scaleEffect` 的几何插值：状态直接落到 1（全宽），而 alpha 的淡出/淡入仍生效 → 肉眼“闪一下”。
- 同一组件在 `ScrollView + LazyVStack` 里正常，所以收藏页没事 —— **问题不在组件本身，在“把动画交给容器/隐式事务”这个做法**。
- 误判风险：只看截图或肉眼会把“整行闪一下”当成“扩散亮带”（静态截图无法区分）。

## 无效/错误尝试（避免重走）

- 调 `withAnimation` 曲线/时长、换 `.animation(_:value:)`：仍在依赖隐式事务，List 里不保证生效。
- 调亮带在 `.background` / `.overlay` 的位置：alpha 本来正常，问题在几何插值。
- 以为是录屏丢帧：逐帧亮度序列推翻（List 中心/边缘同帧变化，ScrollView 分帧变化）。

## 有效解法（现在怎么做）

- 不再依赖任何隐式动画事务，**按真实时间逐帧驱动**：
  - `JZCore/Policies/TapFlashTimeline.swift`：唯一时间线（与 `PressTiming` 同一组常量）——0→0.16s 从 52% ease-in-out 铺到 100%；0→0.10s alpha 0.10→0.18；停到 0.20s；0.17s 淡出到 0；Reduce Motion 不铺宽、整块 0.18 常显 0.19s 再淡出。
  - `JZUI/TapFeedback.swift`：`JZTapFlashBand(trigger:reduceMotion:)` 用 `.task(id: trigger)` 调 `JZTapFlashDriver.drive`，按 16ms 节拍把 `TapFlashTimeline.sample(elapsed:reduceMotion:)` 写进 `progress/alpha` @State（只重渲染亮带自己，不重渲染整行）。
  - `JZUI/RowButton.swift`：`JZRowShell` 只持 `flashToken`，点行 `flashToken &+= 1`；亮带作为 background 始终在，trigger=0 不播放；行动作仍走 `JZRowActionGate` 0.30s 延迟。
- 所有歌曲列表共用 `SongRow`，因此一处修好全部列表（含 ScrollView 的收藏与 List 的下载/歌单详情/榜单/搜索/最近播放）。

## 防再犯（闸 / 结构约束）

- G36 R1：
  - `need(TAP, (struct JZTapFlashBand, scaleEffect(x: max(progress…, JZTapFlashDriver, TapFlashTimeline.sample, .task(id: trigger)))`
  - `forbid(TAP, (withAnimation))`：亮带实现里禁止再出现隐式动画
  - `forbid(ROW, (withAnimation, flashProgress, flashAlpha))`：行壳不得自己持进度/用隐式动画驱动亮带
  - `need(ROW, (…JZTapFlashBand(trigger: flashToken, reduceMotion: reduceMotion), flashToken &+= 1))`
  - 考试新增 4 条红用例：亮带退回隐式动画 / 行壳自己用隐式动画 / 亮带不按时间线采样 / 亮带不随触发标记重播。
- Core 单测 `testTapFlashTimelineExpandsThenFades`、`testTapFlashTimelineReduceMotionSkipsExpansion`（G36 TEST_NAMES 必含前者）。
- 兄弟规则（同轮）：只有 `SongRow` 的 `JZRowShell(feedback: .diffuse)` 用扩散亮带；按钮/卡片/非歌曲行只走 `.jzPress` 缩放 0.95 + 压暗 0.78（G36 R1 forbid 列表 + 考试）。

## 检索提示（下次遇到什么先看这张）

- “同一个行组件，收藏里正常，别的列表只闪一下 / 动画不生效 / 亮带不铺开”
- “SwiftUI 在 List 里动画丢了 / List 和 ScrollView 表现不一样 / 几何属性动画不插值”
- 任何准备用 `withAnimation` + `scaleEffect/frame/offset` 在 `List` 行内做动画的需求：先逐帧真机验证（KB-0006），不要只靠模拟器/截图。

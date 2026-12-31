# KB-0052 · 短列表滚到底「抖」：内容装得下仍回弹 + 头部收缩跟回弹位移 → 位移↔头部高度互相驱动（T96）

- **类型**：solution
- **领域**：收藏页 / 滚动 / 头部收缩 / SwiftUI 状态
- **关键词**：抖动, 回弹, 橡皮筋, 收藏, 短列表, scrollBounceBehavior, basedOnSize, HeaderScrollCollapseObserver, onScrollGeometryChange, clampedOffset, DownloadHeaderScrollPolicy, 头部收缩, T96
- **状态**：active
- **首次发现**：2026-12-31（用户真机反馈 + 发布群录屏）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/DownloadHeaderScrollPolicy.swift`、`Sources/JZMusicUI/Sources/JZFeatures/Discover/Shared/HeaderScrollCollapse.swift`、`Sources/JZMusicUI/Sources/JZFeatures/Library/FavoritesScreen.swift`、`Sources/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift`、`Sources/JZMusicUI/Sources/JZFeatures/Discover/Shared/DiscoverListScaffold.swift`；KB-0035（滚动收缩顺滑）；任务 T96

## 现象（用户可观察）

- 收藏页只有 5 首（内容与视口几乎同高，r44 实测约 6pt 可滚动）时，在底部上划：列表内容一直上下抖、松手又弹回，头部（头图/按钮/搜索框）也跟着一起伸缩；其他 tab 没有这个现象（用户 2026-12-31 10:10：「我的收藏在划到底部的时候一直在抖动，和其他tab不一样，视觉效果特别不好」）。

## 取证（怎么确认为真）

- 发布群录屏 `tools/notify` 拉取的 `12-31_100257_4033224402.mov.mov`（540×1168@30fps，19.1s，`om_x100b7c6f33d66cb8b06939b1200bd54`）：逐帧模板匹配（`.tmp_t96/measure_jitter2.py`）——
  - 收藏页「我的收藏」大标题 y 稳定在 84/85px（头部容器顶不动），但**搜索框** y 在 339↔345px、**第一行** y 在 382↔395px 反复位移；按住底部时 382/383/384 来回 1–2px 微抖（15.0–15.6s），松手 1 帧弹回 395。
  - 布局量：5 行 × 约 69pt ≈ 347pt，与列表视口约 386pt 几乎同高；r44 实测净可滚约 6pt（首划一次到底、头部轻收 3.3pt，之后稳定段 345 帧位移 0）；修复前位移 ≈ 回弹 5pt + 头部收缩 4.4pt 叠加。
- 历史：收藏页 U52 滚动记忆（`scrollPosition(id:)`）自 2026-12-20 就在，用户 12-28 仍评价「我的收藏是很完美的」；头部收缩 T54 在 2.5.20（12-28 晚）才移植到收藏页 → 归类 **同类变体**（T52/T54 滚动收缩口径遇到短列表）。
- 代码：`HeaderScrollCollapseObserver` 直接把 `geometry.contentOffset.y + geometry.contentInsets.top` 喂给 `DownloadHeaderScrollPolicy.progress(offset:)`；头部（`FavoritesHeaderContainer`）在列表上方占布局高度（`VStack { header; content }`），收缩会改变列表视口高度；收藏页是唯一 `ScrollView + LazyVStack` 列表页（其余是 `List`），但 `ScrollView` 在内容装得下时默认仍允许上下橡皮筋回弹。

## 根因（为什么）

- 两层叠加：① 内容与视口几乎同高（本例约 6pt 可滚）时 SwiftUI `ScrollView` 默认仍回弹，上划产生回弹位移；② 头部收缩把**回弹位移**也算进滚动进度，收缩又改变了列表视口高度/回弹状态，回弹偏移 ↔ 头部高度形成反馈（头部可收缩约 121pt ≈ 240pt 行程的一半，ease-out 起点斜率 2，环增益接近 1），手指按住时持续微抖、松手回弹。
- 其他 tab 不出现：长列表滚到底时偏移远大于 240pt，头部收缩已饱和（collapse=1），回弹不再改变头部高度；收藏 5 首时偏移落在 0–240 区间内，反馈才可见。

## 有效解法（现在怎么做）

1. 唯一策略 `DownloadHeaderScrollPolicy.clampedOffset(_:contentHeight:containerHeight:topInset:bottomInset:)`：把偏移夹回 `[0, max(0, 内容高 + 上下 inset − 容器高)]`；内容装得下 → 恒 0（头部不跟回弹收缩）；底部回弹夹到最大行程、顶部下拉夹到 0。
2. `HeaderScrollCollapseObserver` 改用 `clampedOffset`（仍是唯一观察器，所有列表页共用）：头部收缩只跟真实滚动行程，不跟橡皮筋。
3. 收藏页 `ScrollView` 加 `.scrollBounceBehavior(.basedOnSize)`：真正装得下时不回弹；本例约 6pt 可滚时保持系统默认回弹，真正切断反馈的是第 1/2 条 `clampedOffset`。Discover 列表有下拉刷新，不加该策略（避免短列表丢下拉刷新）。
4. 检查：Core `DownloadHeaderScrollPolicyTests.testClampedOffsetIgnoresBounceAtBothEnds` / `testClampedOffsetIsZeroWhenContentFits`；G36 锚点（`clampedOffset` 在观察器、收藏页 `basedOnSize`）+ 红例。

## 无效/错误尝试（避免重走）

- 加 `withAnimation` / 定时器 / 防抖延迟更新 collapse：仍是症状掩盖且破跟手（见 KB-0035）。
- 只把 `collapseDistance` 改大或只关收藏页头部收缩：前者仍会在短列表底部跟回弹；后者丢掉 T54 头部收缩能力。

## 防再犯（闸 / 结构约束）

- Core 单测：`DownloadHeaderScrollPolicyTests` 回弹两端夹紧 + 内容装得下恒 0。
- 闸 G36：`HeaderScrollCollapse.swift` 必须经 `DownloadHeaderScrollPolicy.clampedOffset(`；`FavoritesScreen.swift` 必须有 `.scrollBounceBehavior(.basedOnSize)`；对应红例（改回直接跟回弹偏移 / 删 basedOnSize 即红）。
- 口径：滚动收缩的输入只允许是**真实滚动行程**；回弹/橡皮筋不参与。

## 检索提示（下次遇到什么先看这张）

- 「滚动收缩抖动/收藏页抖/短列表回弹/bottom bounce/onScrollGeometryChange 反馈/HeaderScrollCollapseObserver」→ 先看这张。
- 相关：KB-0035（收缩顺滑口径）、KB-0050（纯音乐歌词空态）。

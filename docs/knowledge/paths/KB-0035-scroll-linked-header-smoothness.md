# KB-0035 · 滚动跟手的头部收缩要“顺滑”靠三件事：行程够长 + ease-out + 每帧只重算头部子视图（不是“补帧”）

- **类型**：solution
- **领域**：下载页 / 界面动效 / SwiftUI 状态
- **关键词**：下载页头部, 滚动缩小, 不丝滑, 补帧, 缺帧, 掉帧, 每帧重算, headerCollapse, @State 整页重算, DownloadHeaderScrollPolicy, 240pt, ease-out, easeOut, DownloadHeaderScrollState, DownloadHeaderContainer, @Observable, T50, T52
- **状态**：active
- **首次发现**：2026-12-28
- **关联**：需求 `docs/requirements/2026-12-28-导入即时反馈与下载页滚动收缩手感.md`；计划 `docs/dev/v3-M8-18-plan.md`；提交 `47f1c9a3`、`847bce71`（T50）、本轮 T52；KB-0034（T50/T51 头部口径）；KB-0001（withAnimation 不驱动 scaleEffect）；KB-0016（overlay GeometryReader）；闸 G36 R15/T52；单测 `DownloadHeaderScrollPolicyTests`；UI `testHeaderCollapsesWhileScrollingAndKeepsControls`

## 现象（用户可观察）

- 2026-12-28 晚老板对 r28（2.5.17）录屏反馈：「下载tab的UI界面美观性已经可以了，但是向下滑动的过程中缩小一点都不丝滑，但是方向是对的，是不是因为没有补帧」。
- 实际观感：向下滑时「下载」大标题与「我的下载」头图卡片一两下就缩没了，之后继续滑不再变化；回顶也是突然变大。

## 取证（怎么确认为真）

- 录屏 `tools/notify/inbox/12-28_171742_424010358.mov.mov`（91s，540×1168@30fps）：逐帧量头图宽度（HSV 连通域），一次下滑里只测到 `111px → 106 → 82 → 77 → 54/55px`（0.26s 左右 4 个档位缩完）；展开→紧凑的 0.25–0.3s 对应列表前 120pt 滚动。
- 代码：`DownloadHeaderScrollPolicy.progress(offset) = clamp(offset / 120, 0, 1)` 线性；`DownloadsScreen` 用 `@State private var headerCollapse`，每帧 `onScrollGeometryChange` 写它 → `DownloadsScreen.body` 每帧重新求值（含 `listContent` 的 `model.sections`：680 行过滤/分组）。
- **真机逐帧同法对照（`screen stream` 54fps + 同一 HID 慢滑 60 步/1.6s；`evidence/v3-M8-18/device/scroll-r28-before` vs `scroll-r30-after`，脚本 `evidence/v3-M8-18/scripts/scroll_capture.py` + `analyze_scroll.py`）**：
  - r28（T50 版）：动态窗口 78 帧里只有 **25 帧整屏有更新 → 有效 ~17.4Hz**（32%），头图宽度只变 **14 次 / 15 档**；相邻帧差分 0.0 → 整屏约每 4 帧才更新一次（掉帧实锤，不是“缺帧”要补，而是每帧重算把主线程拖住了）。
  - r30（T52 版）：动态窗口 74 帧里 **56 帧有更新 → 有效 ~40.4Hz**（76%），头图宽度变 **42 次 / 43 档**（2–4px 一档，逐帧连续）；上限受 HID 输入 60 步/1.6s+XPC 延迟限制，已基本到输入上限。
- 历史查重：KB-0034 的 T50 已把「36/8 阈值 + withAnimation 跳变」改为逐帧连续——方向对；本轮是**同类变体**：行程太短、无缓动、每帧整页重算。

## 根因（为什么）

- **不是缺帧**：SwiftUI 本身就按帧渲染，代码也是每帧按滚动 offset 计算进度——没有“补帧”这回事，人为加定时器/插值反而会让头部跟手变成延迟。
- 生硬来自三点叠加：
  1. **行程太短**：总行程只有 120pt，一次普通下滑（尤其带惯性）0.2–0.3s 就冲过 0→1，之后不再有变化，观感就是“一下就没了”。
  2. **线性、无缓动**：进度与偏移等比例，最后一段没有“收拢柔和”的感觉。
  3. **每帧整页重算**：`@State headerCollapse` 放在 `DownloadsScreen`，每帧写它导致 body（含 680 行列表的 `sections` 计算与 diff）随滚动重算，真机上有掉帧风险。

## 无效/错误尝试（避免重走）

- 以为“缺帧”去加 `withAnimation`/定时器/延迟插值：T50 之前 r25 的阈值 + withAnimation 已被老板判「太生硬」；且会破坏跟手。
- 只把 `collapseDistance` 改大但继续用 `@State headerCollapse` 整页重算：只处理了行程，没处理每帧重算范围。
- 把 `DownloadHeaderScrollState` 建在 `body` 里或让 `DownloadsScreen.body` 读 `collapse`：Observation 仍会整页失效，等于没拆。

## 有效解法（现在怎么做）

1. **唯一策略** `JZCore/Policies/DownloadHeaderScrollPolicy.swift`：`collapseDistance = 240`（约 2 倍行程）；`progress(offset:) = easeOut(clamp(offset / 240, 0, 1))`；`easeOut(t) = t * (2 - t)`（起点斜率 2 → 开头跟手，终点斜率 0 → 收拢柔和）。仍无阈值布尔、无 `withAnimation`、无定时器。
2. **每帧只重算头部**：
   - 新增 `@MainActor @Observable final class DownloadHeaderScrollState { private(set) var collapse: CGFloat = 0; func update(offset: CGFloat) }`（`update` 内部走 policy，不变就不写）。
   - `DownloadsScreen` 只持有 `@State private var headerScroll = DownloadHeaderScrollState()` 并把它传给 `DownloadHeaderContainer`；**`DownloadsScreen` body 不读 `collapse`**。
   - 原头部代码（大标题「下载」、`DownloadHeader`、`DownloadActionBar`、`DownloadSearchRow`、搜索聚焦折叠）收进 `private struct DownloadHeaderContainer: View`，只有它读 `state.collapse`（经 `private var headerCollapse: CGFloat { state.collapse }`）。
   - List 上的 `DownloadsScrollCollapseObserver` 每帧只调 `headerScroll.update(offset:)` → Observation 只让读取 `collapse` 的头部容器重算，`DownloadsScreen` 与 List/680 行不跟着重算。
3. 保留 T50 的连续子曲线（`lerp` 几何/间距、`smoothstep` 文字交叉淡变与末段淡出）与 T51 的头部结构/胶囊行/多选右上，只换行程与状态归属。
4. 验证：Core 单测数值（60→0.4375、120→0.75、180→0.9375、240→1）+ 连续单调 + 单步增量上界（2×step/240）；真机慢滑录屏逐帧量头图宽度（行程 240pt 内档位数明显变多）+ 旧 r28 录屏同屏对照。
5. **实测结果（2026-12-28 r30 真机，t52 落码后）**：同法慢滑 60 步/1.6s，动态窗口 74 帧中 56 帧有整屏更新（~40.4Hz，r28 为 25/78 ~17.4Hz），头图宽度 42 次变化/43 档（r28 14 次/15 档）；回顶恢复展开、操作行/搜索框布局不变、AX 唯一性由 UI 测试覆盖。

## 防再犯（闸 / 结构约束）

- G36 R15/T52（`tools/gates/g36_m8_10_contracts.py`）：`DownloadsScreen` 必须含 `@State private var headerScroll = DownloadHeaderScrollState()`、`@Observable final class DownloadHeaderScrollState`、`private(set) var collapse: CGFloat = 0`、`func update(offset: CGFloat)`、`headerScroll.update(offset: offset)`、`DownloadHeaderContainer(`、`private var headerCollapse: CGFloat { state.collapse }`、`DownloadHeader(model: model, collapse: headerCollapse)`；**禁止** `@State private var headerCollapse` 与 `func updateHeaderCollapse(`；策略必须 `collapseDistance: Double = 240` + `easeOut(` + `return t * (2 - t)`，禁止 `collapseDistance: Double = 120`。
- 红绿考试（`g36_m8_10_contracts_test.py`）：T52 新增 5 条红例（回退整页 `@State headerCollapse`、回退 120pt、退回普通类丢失 @Observable、滚动更新不走状态对象、去掉 ease-out）；「头部收缩写死」「丢掉滚动进度策略」「丢掉操作行容器」「头部搜索框不在固定头部」改用全量替换（同锚点主视图+容器各一份）。
- 单测：`DownloadHeaderScrollPolicyTests.testProgressFollowsOffsetContinuouslyAndClamps` / `testCollapseDistanceIsLongerTravelThanT50` / `testEaseOutShapeIsMonotonicAndGentleAtEnd`。
- UI：`DownloadsUITests.testHeaderCollapsesWhileScrollingAndKeepsControls`（40pt 慢滚中间态 + 滚到紧凑 + 回顶恢复）。

## 追加（2026-12-28 晚 · T54：同一套头部收缩共享到发现榜单/详情与收藏页）

- 老板：下载 tab 顶部图标丝滑变小「非常完美」，把这一套移植到其他合适歌曲列表（酷我热歌/网易热歌/B站榜等，自行找全）。
- **共享化（单源，不另写一套）**：
  - `JZFeatures/Discover/Shared/HeaderScrollCollapse.swift`：`HeaderScrollCollapseState`（@Observable，`private(set) var collapse` + `update(offset:)`，进度仍走 `DownloadHeaderScrollPolicy.progress`，240pt + ease-out）+ `HeaderScrollCollapseObserver`（iOS 18+ `onScrollGeometryChange`，偏移 = contentOffset.y + contentInsets.top）+ `HeaderCollapseTextBlock`（展开/紧凑两态；用 `onGeometryChange` 实测展开内容的自然高度，按 collapse 连续插值到紧凑高度；展开层缩小/淡出、紧凑层淡入；非激活层 `accessibilityHidden`）。
  - `DownloadsScreen` 改只用共享状态/观察器（行为/布局不变）；旧名 `DownloadHeaderScrollState`/`DownloadsScrollCollapseObserver` 移除。
- **覆盖列表**（都走同一 `DiscoverListScaffold`，`hero` 改为 `(CGFloat) -> Hero` builder，状态由骨架持有、`CollapsingHero` 是唯一读 `collapse` 的子视图；播放全部/随机/定位/搜索/计数固定）：
  - 酷我热歌榜、网易热歌榜（`ChartSongsScreen`）与最新单曲：`DiscoverListTitleHeader` 标题块（展开两行 → 紧凑「标题 · 元信息」单行）；
  - B 站榜（`BiliChartScreen`）：只收缩标题块；榜 tabs 与期数 pill 是控件，固定可点；
  - 酷我歌单 / 网易歌单（`PlaylistDetailHero`）：封面 112→28、圆角 row→artwork，文字两态交叉淡变（紧凑「名称 · 元信息」）；
  - 歌手页（`ArtistDetailHero`）：圆头像 88→28，紧凑「名称 · 元信息/别名」；
  - 已导入歌单详情（`ImportedPlaylistHero`）：封面 96→28；
  - 收藏页 `FavoritesScreen`：`FavoritesHeaderContainer` + `FavoritesBanner`，大标题按行高压缩淡出、心形头图 96→28、紧凑「我喜欢的音乐 · N 首 · 收藏即得」；胶囊按钮行/搜索框固定。
  - **不移植**：发现首页（非歌曲列表页）、歌单广场/歌手大全（卡片网格）、搜索页（无头部 hero）、最近播放（单行头）。
- **AX 唯一性（复用 T50 教训）**：标题/hero 的两套文字都带正式 id 的激活层切换（`collapse < 0.5` 展开层用正式 id、另一层 `.expanded`/`.compact` 后缀；`>= 0.5` 反过来），避免 `screen.chart` 等出现两个。
- **防再犯**：G36 T54 锚点（共享文件/骨架/标题/3 个 hero/各 screen 传 collapse/收藏页容器；禁 `@State headerCollapse` 整页读、禁第二套状态/观察器）+ 11 条红绿考试；UI `DiscoverUITests.testChartHeaderCollapsesWithScroll`（40pt 慢滚标题仍在+搜索框上移；继续滚到紧凑仍存在、搜索框可点；回顶恢复）。
- **检索提示**：「把下载页头部缩小抄到榜单/歌单/收藏」「DiscoverListScaffold 头部收缩」「Hero collapse」「收藏页标题缩小」→ 用 `HeaderScrollCollapseState/Observer` + `HeaderCollapseTextBlock` + `DownloadHeaderScrollPolicy`；不要新建第二套状态/策略，不要在骨架 body 读 collapse，不要加 withAnimation/定时器。

## 检索提示（下次遇到什么先看这张）

- 「下载页头部缩小不丝滑 / 是不是没补帧 / 先滑一两下就缩没了 / 滚动收缩怎么调 / 每帧整页重算掉帧 / headerCollapse 改状态对象 / 榜单头部收缩 / 收藏页头部收缩」→ 先看这张；改收缩前先看 `DownloadHeaderScrollPolicy`、`HeaderScrollCollapseState/Observer`、`HeaderCollapseTextBlock` 与各页面头部容器，不要加 withAnimation/定时器，不要把状态读回整页 body。

## 追加（2026-12-28 夜 · T60/M8-20：搜索焦点不再折叠头图——口径变更）

- 本卡「有效解法」里那句「（……、搜索聚焦折叠）收进 `private struct DownloadHeaderContainer`」描述的是 T52 当时的历史；**T60 起该折叠口径被老板推翻**：搜索聚焦时头图/操作行保持可见（与收藏页一致），焦点只控制键盘/提交。
- 结构原因与防闸见 `KB-0034`「追加（2026-12-28 夜 · T60/M8-20）」：`if !focus.wrappedValue` 整块卸载头部会丢图标并造成布局跳变；G36 R15/T60 禁止该条件，UI `DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites` 钉住。

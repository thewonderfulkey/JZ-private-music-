# T126 证据（r73 切 Tab 更卡 → 修复）

老板 2027-01-02 14:5x：「查看ipa发布群最新录屏，最新包2.5.28切换到tab页更卡了」。

## 现象（真机录屏逐帧）

- 录屏 `01-02_145157_2737431689.mov`（65.43s，540×1168，sha256 `c570ae80…62c2`）；关键帧见 `device/r73-manual/`，核对记录 `device/r73-manual-verification.md`。
- 00:03.50–00:03.77（**0.27s**）「发现 → 下载」交叉淡变冻结在叠加帧（帧差 3.50s 之后连续 8 帧 ≈ 0.01，3.77s 直接跳到完成态）；下载列表 00:04.5–00:08 滚动期间有掉帧。

## 根因（归类：一类问题，KB-0064）

1. T124（0c2c60e2）把 `FavoriteModel.isFavorite(_ track:)` 从 `state.contains(id)`（O(1)）改成**逐行**构建 `track.recordingRef`（`RecordingRef.init` 会跑 `IdentityEngine.classifyVersion`，扫标题+专辑）→ `identityKey` → `sameRecordingExactTitle`。任意列表每一行、每次 body 求值都付这份钱。
2. T123 首屏补行（8→80，每拍 +4，共 18 拍）让 `DownloadsScreen` body 连算 18 次（每次最多 80 行）；`listContent` 一个 body 里又多次读 `sortedVisibleItems`（每次 `DownloadListOrdered` = 排序 683 首 + 分组）。

## 修复（0c2c60e2 之后的产品提交）

- 新增 `ios-v3/Packages/JZCoreKit/Sources/JZCore/FavoriteIdentityIndex.swift`：按 `IdentityEngine.identityKey(title:)`（便宜）先分桶；桶命中才构造 `RecordingRef` 并走唯一 `IdentityEngine.sameRecordingExactTitle`；按 TrackID + 元数据指纹记忆结果；收藏变化时整个重建（`FavoriteIdentityIndex(tracks:)`）。
- `FavoriteModel.isFavorite(track)`：`state.contains(id)` 快路径 → `favoriteIndex.matches(track)`；不再在 FavoriteModel 逐行构造 RecordingRef。
- `DownloadsScreen.listContent`：每次 body 只算一次 `ordered = sortedVisibleItems` / `paged` / `sections` / `hasMore`；`scheduleFill` 只用分页常量做前置闸（不再为此重排 683 首）；`fillStep` 按完整筛选结果算一次目标。
- 闸/测试：G38 新锚点 + 红例（FavoriteModel 禁 recordingRef/identityKey、索引必须歌名分桶且走身份引擎）；G36 R16 新锚点 + 红例（listContent 出现 >1 次 sortedVisibleItems 即红）；`FavoriteIdentityIndexTests` 7 条。

## 微基准（WSL release，683 首下载库 + 21 条收藏；`perf-before-after.log`，源在 `perf-bench.swift`）

| 操作 | 改动前 | 修复后 |
|---|---|---|
| 首屏补行 8→80（18 拍）逐行 `isFavorite(track)`（复刻 T124 写法） | **46.79 ms** | **0.43 ms**（`FavoriteIdentityIndex` 含记忆） |
| 只改「歌名分桶、不记忆」（中间实验） | — | 15.96 ms |
| 一个 body 里 6 次 `displayOrdered(683)`（T123 listContent 旧写法） | **6.91 ms** | — |
| 一个 body 1 次 `displayOrdered(683)` + page/hasMore（修复后只算一次） | — | **1.25 ms** |

（WSL x86 release 的绝对数只用于比较量级；真机更快的 CPU 会把两者等比例缩小，但 46.8ms → 0.43ms 的倍数与「逐行完整身份」这一项是否存在有关。）

## 真机录屏帧差（证明冻结）

| 时间 | 相邻帧平均差（缩略图灰度） | 画面 |
|---|---|---|
| 3.47s | 0.0 | 发现 |
| 3.50s | 31.81 | 发现+下载叠加（过渡中间态） |
| 3.53–3.73s | 0.01（连续 8 帧） | 叠加帧冻结 0.27s |
| 3.77s | 16.77 | 下载完成态 |

## CI（新 head f3d2e756）

- verify-fast #127 success（gates 34+34，logic 2045/0，含 G38/G36 T126 锚点与红例）；fast-ipa #74 success → r74；ui-targeted #115 success（重试后 20 tests / 0 failures，含 `DownloadsUITests/testLargeLibraryPagingFirstFrameAndLoadMore` 445.7s 与 FavoritesUITests 4/4）。

## 未能验证 / 如实记录

- r73 是候选包且不再交付；最终包（新构建）需要重新在真机确认切 Tab 流畅（老板已要求只出最终包）。
- 微基准是 WSL；iOS 真机数值需最终包录屏或 Instruments 才能给出。

## round2 补充（双裁判 round1 must_fix）

- T123 定位扩窗：原来用 `DownloadListQuery.sortedAll`（failed 排在 completed 前）取索引，与渲染顺序 `displayOrdered`（active → completed → failed）错位 → 已完成目标过度扩窗、失败目标扩不到不含自己的窗口；改为 `DownloadListQuery.displayOrdered`，`DownloadPagingTests` 增 `testRestCountWithoutSortingAndLocateUsesDisplayOrder`。
- 补行/继续加载的 `pagingRestCount` 原来每拍重排 683 首（`restCount(sortedVisibleItems)`）→ 改不排序的 `DownloadListPaging.restCount(visible: model.visibleItems)`（与展示顺序口径一致）；G36 R16 增锚点/红例（`restCount(visible:`、禁 `DownloadListQuery.sortedAll(`）。
- T124 范围（老板 17:5x 确认）：名字规则只覆盖「写法不同」；完全不同名字本轮保守保留两行，下轮做 T127（音频指纹/别名库）。

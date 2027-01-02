# KB-0062 · 下载 Tab 首屏分页（旧版 DownloadListPaging 迁移）+ 681 行首帧卡顿

- **类型**：rule
- **领域**：下载 / 列表性能 / 旧能力迁移
- **关键词**：下载 tab, 延迟, 681 首, 卡顿, 分页, DownloadListPaging, 首屏 8 行, 继续加载, displayOrdered, T123
- **状态**：active
- **首次发现**：2027-01-02（T123，老板真机反馈）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadPaging.swift`、`DownloadQueries.swift`（displayOrdered）、`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/DownloadsScreen.swift`、`DownloadHeaderContainer.swift`、`DownloadRow.swift`、`DownloadSupportViews.swift`（DownloadLoadMoreRow）、旧线 `ios/JZMusicHelper/Models/DownloadItem.swift`（DownloadListPaging）、`ios/JZMusicHelper/Views/DownloadsTabView.swift`、`evidence/v3-M8-26/`

## 现象（用户可观察）

- 老板 2027-01-02：下载库 681 首时，「打开 app 后切到下载 tab 会有明显的延迟」；猜测歌曲太多一次加载，建议参考旧版「一次加载 8 首、滑到底再加载」。

## 取证（怎么确认为真）

- 旧版 v2.4.53（commit `41b90e20`，2026-11-21）真机 perf.log：v2.4.52 662 首、245 失败时 `t0→t1=507–813ms`、`maxGap=676–952ms`、`rows=80`、`file=0`、`art=5` → 耗时在「页面插入 + 首屏行构建」（约 7–10ms/行），磁盘/列目录/封面已排除；旧修法 = 首屏 8 行 + 每拍 +4 补到 80 + 「继续加载」+24 + swipe/contextMenu 懒挂载 + 去行级 `.id` + 新 Tab 延迟一拍建页。
- v3 代码核查：`DownloadsScreen` 原先把 `model.sections` 全量交给 `List`（无分页窗口），每行 `.contextMenu`、`DownloadRow` 内 `swipeActions`、显式 `.id(item.id.rawValue)`；`git log -S visibleLimit -- ios-v3` 为空、v3 首次下载页提交（`22c5d4a8`）就没有分页 → KB-0018「旧能力未迁移」。启动任务已 `downloadService.start()` 读全量记录并对账文件（不在切 Tab 时读盘）。
- 计划/需求：`docs/dev/v3-M8-26-plan.md`、`docs/requirements/2026-01-02-下载Tab分页与同名歌曲取流身份.md`。

## 根因（为什么）

- v3 重写时丢失了旧版下载页的首屏窗口：681 行描述与修饰器（contextMenu/swipeActions/行级 `.id`）一次性进首帧 → 主线程秒级卡顿；`List` 的 cell body 虽懒执行，但行描述成本仍在。`DownloadListQuery.sortedAll` 的 bucket 顺序是 downloading…failed(5) → completed(6)，与分组展示顺序（active → completed → failed）不同，不能直接当分页/定位顺序。

## 有效解法（现在怎么做）

1. `JZCore/DownloadPaging.swift` 唯一策略：`firstFrame=8 / fillTarget=80 / fillChunk=4 / pageStep=24`；`page(displayOrdered, limit)` = 进行中全留 + 其余按展示顺序前 limit；`hasMore / nextLimit / nextFillLimit / restCount / shownCount / limitRevealing`。
2. `DownloadListQuery.displayOrdered(items)` = `groups(items).flatMap(\.items)`：展示顺序唯一口径（active → completed → failed），分页与定位都用它；`sortedAll` 保留给其它查询。
3. `DownloadsScreen`：`@State visibleLimit = firstFrame`；按 `DownloadListPaging.page(...)` 渲染；底部 `DownloadLoadMoreRow`（`已显示 X / Y 首` + `继续加载 N 首`，`downloads.paging`/`downloads.loadMore`），onAppear 自动加载（同一窗口只触发一次）与按钮都可加载 +24；`onAppear` 用 `DispatchQueue.main.async` 逐拍 +4 补到 80（`resetPaging` 在 `model.query` 变化时回 8）；定位前先 `limitRevealing` 扩窗再下一拍 scrollTo；去掉行级 `.id`（`scrollTo(item.id)` 用 ForEach identity）；`armedRows` 懒挂载 `.contextMenu` / `DownloadRow(showsSwipeActions:)`。
4. 拆分 `DownloadHeaderContainer.swift`（G06 文件行数上限；G36 锚点同步到新文件）。
5. 测试：`DownloadPagingTests`（6 条：首屏 8/分页单调不丢不重/补行 4→80/进行中全留与组序/筛选总数与空/扩窗/完整范围不变）；DEBUG demo 大库 `JZ_DEMO_DOWNLOAD_COUNT=681`（`DemoDownloadServing.seed(count:)`）+ `DownloadsUITests.testLargeLibraryPagingFirstFrameAndLoadMore`（打印 `T123_TAB_SWITCH_SECONDS`）。

## 防再犯（闸 / 结构约束）

- G36 R16：`DownloadPaging.swift` 必须存在且常量/limitRevealing 在（红例：firstFrame 改 80）；`DownloadQueries` 必须有 `displayOrdered`（红例：删掉）；`DownloadsScreen` 必须 `DownloadListPaging.page(` + `DownloadLoadMoreRow` + `scrollTo(rows[index].id, anchor: .center)`（红例：回退 `ForEach(model.sections)`）；`DownloadSupportViews` 必须有 `DownloadLoadMoreRow` 与 `downloads.paging/loadMore`。
- 窗口只决定渲染行：播放/全选/定位/统计仍用完整筛选结果（`visibleItems`/`sortedAll`/`playableTracks`/`allVisibleSelected` 不改）。
- 不换 `LazyVStack`（旧版 v2.4.195 教训：scrollTo 会先造全部中间行）。
- 性能类问题必须带前后实测/旧版同型数据，不拿「应该快了」当结论。

## 检索提示（下次遇到什么先看这张）

下载页卡顿 / 下载 tab 打开慢 / 列表一次渲染几百行 / 旧版能力迁移 / 分页窗口 / `ForEach(model.sections)` / 下载页定位不滚。

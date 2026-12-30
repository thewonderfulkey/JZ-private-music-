# KB-0049 · 启动时并发 `items()` 拿到空下载列表（`started` 提前置位）：后台标签预取漏掉 681 首下载库

- **类型**：bug
- **领域**：下载引擎 / 曲风标签后台预取 / 启动竞态
- **关键词**：下载列表为空, items 返回空, 启动竞态, start 重入, started 标志, DownloadEngine, 后台预取漏下载库, genre.prefetch, 标签补不全, 封面找本地旁车, 导出诊断缺下载, T90
- **状态**：active
- **首次发现**：2026-12-30（r53 真机验证 T90 时）
- **关联**：`ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadEngine.swift`、`App/AppContainer+Genre.swift`、`App/AppContainer+Cover.swift`、`JZDomainTests/DownloadEngineTests.swift`；证据 `evidence/v3-M8-23/t89-t91/`；任务 T90

## 现象（用户可观察）

- r53 真机上，启动后曲风标签后台预取只补了「收藏 + 最近播放」约 50 首；下载库里 681 首（`local_*`）一首都没进后台队列。诊断只出现 `genre.prefetch:progress:done=25` / `done=50`，之后不再推进；杀进程重启仍然一样。
- 手动播放下载库里某一首时，那一首的标签马上补齐（说明预取队列本身没卡死），但其余下载曲永远轮不到。

## 取证（怎么确认为真）

- 设备诊断 `diagnostics-2026-12-30T14-24-38Z.json`：启动后 30 秒内 `GenreStore.json` 23 → 51 条（+28 全部来自收藏/最近 50 个目标；没有一个 `local_*` 新记录）；重启后诊断 `diagnostics-2026-12-30T14-31-49Z.json`：启动 1 秒内又出现 `done=25`/`done=50`（这 50 首命中 30 天 TTL / 目标线直接跳过），随后无任何下载曲进度。
- 对照：下载页显示 681 首已完成，`DownloadServing.items()` 在启动完成后返回 681 条；说明不是下载记录丢失，是**启动早期**调用拿到的列表为空。
- 代码事实：`DownloadEngine.start()` 先 `started = true` 再 `await records.load()`；`items()` = `await start(); return itemsInternal()`；`CoverResolverLive.localCoverLocator` 在首屏封面解析（TrackArtwork / Now Playing）会先调 `downloads.items()`。首屏封面解析与 `startDownloadTasks()` 的 `downloadService.start()` 并发：前者触发加载并置位 `started`，后者进入 `start()` 直接返回；随后 `LibraryGenreTargetSource.genrePrefetchTargets()` 的 `downloads.items()` 看到 `started == true` 立即返回，而 `machines` 还没填 → 空列表。

## 根因（为什么）

- `DownloadEngine` 的「已启动」标志在异步初始化（读盘 / 对账 / 文件检查）**完成之前**就置位；`items()` 依赖 `await start()` 之后立即读内存，但并发调用看到的 `started == true` 只是「正在加载」而不是「加载完成」→ 返回空或半份列表。
- 这是 actor 重入下的状态发布问题，不是标签预取队列问题；同类调用方（封面本地旁车定位、导出诊断 `downloadItems`、下载页首帧）也可能拿到空列表。

## 无效/错误尝试（避免重走）

- 不要怀疑/改 `GenrePrefetchEngine` 的队列：手动播放某首下载曲能立即补齐，证明队列正常；也不要加固定 `sleep` 等下载记录加载完——竞态随时序变化仍会复发。
- 不要只在 `LibraryGenreTargetSource` 里重试 `items()` 或绕过 `DownloadServing` 读记录文件——那会造第二份数据源，并把同一竞态留给其它调用方。

## 有效解法（现在怎么做）

- `DownloadEngine.start()` 增加 `startInFlight` + `startWaiters`：启动进行中再来 `start()`/`items()` 的并发调用挂起等待；只有 `records.load()`、在途任务对账、`refreshFilePresence()`、`pump()` 全部完成后才置 `started = true` 并统一唤醒等待者。`items()` 等在启动完成后才读内存。
- 影响面：所有 `await items()` 的调用方（封面本地旁车、导出诊断、下载页、标签预取、无损升级）都得到完整列表；启动后第一次调用可能多等一次读盘时间，之后照常。

## 防再犯（闸 / 结构约束）

- 单测：`DownloadEngineTests.testConcurrentItemsDuringStartWaitsForLoadedRecords`（Gated `FileStore` 门住 `records.load()`；断言启动中并发 `items()` 不提前完成，放行后返回 1 条 completed）。
- 结构约束：任何「异步初始化 + 就绪标志」的服务，标志只在初始化全部完成后置位；并发调用必须等待初始化完成（或显式失败），不得返回半份状态。
- 真机验证：r54 启动后诊断出现下载库曲目记录增长与 `done=75/100…` 进度（或遇 403/429 的记录），不再止步于 50。

## 检索提示（下次遇到什么先看这张）

- 「启动后列表为空 / 后台任务漏数据 / 下载列表偶发空 / 标签补不全 / 封面找不到本地图 / 导出诊断缺下载项 / start 并发」→ 先看这张。
- 相关：KB-0045（标签预取缓存口径）、KB-0047（标签网络让位取流）。

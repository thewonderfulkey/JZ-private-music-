# T89 / T90 / T91 · 标签只读全自动 + 后台预取缓存 + 加载失败兜底（2026-12-30）

## 1 范围（老板 19:16 原话 / 19:29 确认口径）

- **T89 标签只读全自动**：播放页标签不再可点编辑；音源详情无「编辑曲风」；历史手动锁定/手动来源记录在加载迁移时丢弃，回到自动（本地 GENRE / 外部补全）。
- **T90 标签后台预取缓存**：老板选「后台预取缓存」——本地库（收藏 + 最近播放 + 已完成下载）后台逐首补齐并写入唯一 `GenreStore`（`Data/GenreStore.json`）；播放页先读本地/缓存立即显示，进入 playing/paused 后当前曲插队静默补；新歌首次出现同路径；受控逐首串行、每次外部查询前等播放解析空闲、403/429 立即停整批并记录、30 天 TTL / 无结果 `.auto` 检查标记。
- **T91 偶发加载失败/点击重试**：r52 压力切歌未复现可见失败页（0 `resolve.fail`/`retry`、5 条 `stream.nosource` 为快速切歌旧代次）；结构补强=标签网络全部收进唯一后台队列 + 每次外部查询前等 `PlaybackEngine.waitUntilResolveIdle()`；解析阶段瞬态重试覆盖 `.autoNext`（1 次 800ms 同曲重试后再按原口径跳歌，403/429/离线/取消/身份拒绝仍不重试）。
- 明确不做：固定内置静态标签表、手动编辑/锁定、付费分类/猜标签/写回音频、第二套标签库/网络引擎；不改歌词/封面/下载/搜索引擎与旧线 `ios/`。
- 需求：`docs/requirements/2026-12-30-标签内置与加载失败.md`（含 §2b 最小解与复用）。

## 2 落码（产品提交）

- **`a8c934e1`**：T89/T90/T91 首版。
  - T89：`GenreSheet.swift` 删除；`CoverPane` 曲风胶囊只读（非 Button，保留 `player.genre` 无障碍标识/标签）；`PlayerScreen`/`SourceSheet` 删编辑弹层与入口；`GenreStore` 删 `setUserGenres/clearUserLock` + 加载迁移丢弃 `locked || source == .user`（诊断 `genre-store:manual-migrated:N`）；`GenreModel` 删手动方法与 `isLocked`。
  - T90：`GenrePolicies` 限流/预取常量；`GenreLookupOutcome(rateLimited)` + 5 个适配器（iTunes/Last.fm/QQ/酷狗/网易）HTTP 403/429 与 `AppFailure` 回报；`GenreStore.cachedGenres` / `enrichIfNeeded`（唯一外部入口、`GenreEnrichOutcome{tags,rateLimited,didLookup}`、每次查询前 `waitForExternalClearance`、无结果 `.auto`+`externalCheckedAt`）；新增 `GenrePrefetchEngine`（唯一队列：逐首串行、当前曲插队、播放解析空闲等待、403/429 停批并唤醒等待者、300ms 让出、每 25 首进度诊断）；`GenreModel` 缓存立即显示 + 后台 `prefetchTask` 静默刷新；`AppContainer+Genre` 装配 `LibraryGenreTargetSource`（收藏+最近+已完成下载去重）与 `waitForResolveIdle` 闸；`startDownloadTasks` 启动触发 `genre.prefetch.start()`。
  - T91：`PlaybackEngine+ResolveIdleGate.swift`（`waitUntilResolveIdle`、`resolveBusy` 含当前曲与下一首预取解析、`publish()` 空闲唤醒）；`PlaybackEngine+ResolveRetry.swift` 覆盖 `.autoNext`。
- **`2b1692aa`**：r53 真机发现并修复 **KB-0049**：`DownloadEngine.start()` 在 `await records.load()` 前置位 `started = true`；首屏封面解析并发 `downloads.items()` → `start()` 立即返回 → `machines` 未填充返回空列表 → `LibraryGenreTargetSource` 拿不到 681 首下载目标。修法：`startInFlight` + `startWaiters`，启动中并发 `start()/items()` 等加载全部完成后才返回并统一唤醒；新增 `DownloadEngineTests.testConcurrentItemsDuringStartWaitsForLoadedRecords`。

## 3 本地判据

- 全量 Core：**1953 / 0 failures**（基线 1942→1953，+11：GenreStoreTests 净 +1、GenrePrefetchEngineTests +6、PlaybackEngineTests +3、DownloadEngineTests +1）；日志 `local-core.log`（`build/verify-logic-t89-t91.log` 即首版 1952/0；最终 1953/0 为 `build/verify-logic-t89-t91-r2.log` 与 CI #97）。
- 适配器：**53 / 0**（+403/429 `rateLimited` 断言）；日志 `local-adapters.log`。
- 静态闸：**66 / 66**（33 闸 + 33 考试，`tools/gates/run_all.py`，用时 603.0s；CI #96/#97 归档见下）；G01/G06/G13/G37 复查通过。
- 知识库：`python tools/dev/kb.py check` → 49 张通过；新建 **KB-0049**（DownloadEngine 启动重入空列表），追加 KB-0045 / KB-0047。
- 测试基线：`tools/dev/test_baseline.txt` `min_tests=1953`。
- 说明：本地全量首次跑出 1 条既有 `LosslessUpgradeTests.testStopCancelsTransferAndNeverApplies` 时序失败（与本次改动无关；单独 `--filter LosslessUpgradeTests` 连跑 5 次全 0 失败，CI #96/#97 全绿），本轮未改其代码。

## 4 CI

- **verify-fast #96 success**（run `52747995819`，head `a8c934e1`）：gates 66/66 + logic 1952/0 + adapters 53/0；`../ci/verify-fast-96/`。
- **verify-fast #97 success**（run `52774337195`，head `2b1692aa`）：gates 66/66 + logic **1953/0** + adapters 53/0；`../ci/verify-fast-97/`。
- **fast-ipa #53 success**（run `52748000733`，head `a8c934e1`）：r53 IPA **7,433,316 B**，sha256 `fee9d548f0d4affd01a6792014f81f9bce4aa0e9ab8bdce7e253ee1cf31bc370`；`../ci/fast-ipa-53/`。
- **fast-ipa #54 success**（run `52774341629`，head `2b1692aa`）：r54 IPA **7,435,388 B**，sha256 `6c6144779f2570f6b6bb63961ebb28da2985fe45dd121339b9b85507a45e5d34`；audit 16/16（`device/audit-r54.json`）；`../ci/fast-ipa-54/`。
- **ui-targeted #91 success**（run `52767269172`，head `a8c934e1`，scope `PlayerUITests/testGenreChipAndSourceDetails`，min_tests=1）：1 test / 0 failures / `TEST SUCCEEDED`（98.262s）；`../ci/ui-targeted-91/`。
- **ui-targeted #92 success**（run `52776414287`，head `2b1692aa`，scope `PlayerUITests/testGenreChipAndSourceDetails PlayerUITests/testEveryPanelOpens`，min_tests=2）：2 tests / 0 failures / `TEST SUCCEEDED`（`testEveryPanelOpens` 241.509s、`testGenreChipAndSourceDetails` 149.169s）；`../ci/ui-targeted-92/`。
- 历史：#90（head `a8c934e1`，scope `PlayerUITests` 全类）运行 40+ 分钟未出结果，被我方 #91 按 concurrency 取消（记录为 runner 容量；非断言失败）；上一轮 #89（SleepUITests，head `f8b0ce0f`）最终被取消（同上，非失败）。

## 5 真机（iPhone 15 / iOS 27.2.1）

### 5.1 r53（head `a8c934e1`，22:14:30 安装，签名包 7,638,803 B）

- **T89 只读**：播放页曲风标签点按不再弹编辑、页面保持（`device/r53-03-tag-tapped-readonly-no-sheet.png` 对比 `r53-02-player-tags-cached.png`）；音源详情显示「曲风：流行，纯音乐，2020年代 / 来源：QQ音乐 补全」且无「编辑曲风」入口（`device/r53-04-source-sheet-no-edit.png`）。
- **T89 迁移**：备份设备 `GenreStore.json`（`device/genre-store-before-injection.json`，23 条、locked 0/user 0）后注入 3 条旧记录（`device/genre-store-injected-3-legacy.json`：`kuwo_682682442` user+locked「爵士」、`kuwo_1035026` itunes+locked「摇滚」、`kuwo_611237221` user unlocked「爵士」）；启动诊断 `genre-store:manual-migrated:3`（`device/r53-diagnostics-2217-migration-prefetch.json`）；3 条记录均变为自动结果（`locked:false`、`source:itunes`，tag 非「爵士」，`source:'user'` 不再出现）；播放 `雨爱 (kuwo_1035026)` 显示 5 个自动标签「华语流行/2000年代/流行/华语/FLAC」（`device/r53-05-play-after-migration-auto-tags.png`）。
- **T90 预取（首版）**：启动 15s `GenreStore` 23→51 条（+28 自动标签；`device/r53-genre-store-after-15s.json`），诊断 `genre.prefetch:progress:done=25/50`；但下载库 681 首一个都没进队列 → 定位 KB-0049。
- **T91 压测（首版）**：连点下一首 8 次（最近播放队列，间隔 1.1s），无失败页（`device/r53-06-stress8-after.png`）；诊断（`device/r53-diagnostics-2224-stress.json`）`playback.resolve.fail=0`、`playback.resolve.retry=0`、`stream.nosource=0`（8 首均 playbackCache 命中）。
- 重启复核（`device/r53-diagnostics-2231-relaunch.json`）：启动 1s 内再出现 `done=25/50`，仍无下载库目标 → 确认 DownloadEngine 竞态而非预取队列问题。
- 数据安全：Downloads 681 条 payload hash 前后一致（仅信封 savedAt 重写）；Favorites 文件字节一致。

### 5.2 r54（head `2b1692aa`，23:05:38 安装，签名包 7,639,350 B）

- **T90 预取覆盖下载库（KB-0049 修复验证）**：启动 6s `GenreStore` 52→60 条（local 21→29）；70s 达 **105 条**（local **74**；`device/r54-genre-store-70s.json`）；首条下载曲 `local_ヨルシカ - 老人と海.flac` 自动补到 `source:qq tags:[流行,日语,2020年代]`；诊断出现 `genre.prefetch:progress:done=25/50/75/100/125`（`device/r54-diagnostics-prefetch-rate-limit-and-stress.json`）。
- **403/429 红线真机触发**：`done=131` 时 iTunes 返回 HTTP 429（`genre-itunes-http-429` → `genre-rate-limited:local_汪苏泷 - 三国杀 2.flac` → `genre.prefetch:rate-limited:stopped:done=131`），整批立即停、无后续标签请求；最终 `GenreStore` **132 条**（`device/r54-genre-store-final-132.json`，locked 0 / user 0），即受控红线按设计生效（全库未在单次会话内补完）。
- **T91 压测（r54）**：图表队列（B 站榜）连点下一首 10 次（1.1s 间隔，23:08:58–23:12:11），无可见失败页（`device/r54-03-stress10-final.png`）；11 次 `playback.resolve.ok`（6 首 playbackCache、5 首网络取流：kugou.xinghai / kuwo.yaohu / kuwo.xinghai / qq.luoyue），`playback.resolve.fail=0`、`playback.resolve.retry=0`、`stream.nosource=0`、`playback.failure=0`。
- **并发让路说明**：r54 压测开始时标签预取已于 15:07:47 因 iTunes 429 停批，未形成「预取网络 + 网络解析」真并发；并发让路由 `PlaybackEngineTests.testWaitUntilResolveIdleBlocksDuringResolveAndResumes` + `GenrePrefetchEngineTests` + `GenreStoreTests` 单测覆盖。r53 压测与预取也未同时活跃。
- 数据安全：Downloads payload hash 前后一致（681 条，`e42a31a6…`）；Favorites 文件字节一致；`GenreStore` 只增自动标签、无 locked/user。收尾：暂停播放、停在关于页（`device/r54-04-final-paused-about.png`），未卸载/未改用户其他数据。

## 6 收尾记录 / 残留

- 复盘到的真实遗留风险（如实记录，不冒充）：
  1. **T90 全库补齐**：真实 iTunes 在约 131 首后即 429；按老板口径整批立即停（本次会话不再后台查询），因此单次启动不会补完全部 681 首；同一首 429 未写 `externalCheckedAt`，下次启动会在同一首再次触发停止。建议：后续如老板同意，可加「限流冷却 + 跳过该首」策略；本轮按「立即停整批」口径未加。
  2. **T91 用户原「点击重试」**：r52/r53/r54 压力切歌均未复现可见失败页（0 resolve.fail/retry/failure）；已按已知争用源（标签单队列 + 解析空闲让路）与自动下一首瞬态重试结构收口，真并发让路由单测覆盖；不能宣称复现了用户那一次的具体现场。
  3. **歌词网络并发**：`LyricsEngine` 在切歌即发，仍与解析并发；本轮未动、未证明其导致失败，作为残留风险。
  4. **T78**：仍等硬件条件（锁屏/来电/蓝牙路由），未验不伪造。
  5. **UI 全类**：`PlayerUITests` 全类 #90 因 runner 容量中止未跑完；已跑改动直接相关的 `testGenreChipAndSourceDetails`（#91 绿）与 `testEveryPanelOpens`（#92 2/0 绿）；其余 4 条本轮 UI/逻辑未触及（CoverPane 曲风只读 / SourceSheet 去掉编辑按钮）。
- 证据文件：`device/`（20+ 张截图/诊断/GenreStore/汇总 `summary.json`）、`local-core.log`、`local-adapters.log`、`audit-r53.json`、`audit-r54.json`、`../ci/`（verify-fast-96/97、fast-ipa-53/54、ui-targeted-91/92）。

# KB-0023 · 网易歌单详情 `tracks` 默认只回 10 首：导入与发现必须共用「trackIds + song/detail」补歌取数器

- **类型**：bug
- **领域**：发现页 / 歌单详情 / 网易 / 导入
- **关键词**：BANNER, 歌单, 显示不全, 已载入 10 首, 共 20 首, 已载入 100 首, 共 120 首, 网易歌单详情, playlist/detail, tracks 只有 10 首, trackIds, song/detail, 补歌, 200, NeteasePlaylistRemote, NeteasePlaylistParser, merge, playCount, 详情截断, 一首不丢
- **状态**：active
- **首次发现**：2026-12-26
- **关联**：修复提交见 `docs/dev/v3-M8-12-plan.md` T21；`ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/PlaylistImport/NeteasePlaylistRemote.swift`、`NeteasePlaylistImportAdapter.swift`、`Discover/NeteaseDiscoverAdapter.swift`；`JZDomain/PlaylistImport/Parsing/NeteasePlaylistParser.swift`、`JZDomain/Discover/DiscoverPorts.swift`、`DiscoverRepository.swift`；`ios-v3/App/DemoDiscoverS2.swift`、`ios-v3/UITests/DiscoverUITests.swift`；旧线 `ios/JZMusicHelper/Services/PlaylistImport.swift`（commit `7091be65`）、`CHANGELOG.md` v2.4.29；证据 `evidence/v3-M8-12/`（真机 BANNER 详情）、`.tmp-m812/banner-playlist-1.png`（修复前 10/20）

## 现象（用户可观察）

- 从发现页 BANNER 点进网易歌单详情，头部显示「已载入 10 首 / 共 20 首」，列表只有 10 首；同一歌单在导入功能里却能完整导入。
- 旧线同类：网易「我喜欢的音乐」729 首只导 6 首（2026-11-19 已修，commit `7091be65`）。

## 取证（怎么确认为真）

- 真机（2.5.8 (11) r13）：BANNER → 网易歌单详情头部「已载入 10 首 / 共 20 首」（`.tmp-m812/banner-playlist-1.png`、`bp-4.png`、`bp-5.png`）。
- 源码：`NeteaseDiscoverAdapter.neteasePlaylistDetail` 当时走 `DiscoverEndpoints.neteasePlaylistDetail`（`/api/v3/playlist/detail`）+ `NeteaseDiscoverParser.parsePlaylistDetail`，服务端 `tracks` 默认只回 10 首，未按 `trackIds` 调 `api/song/detail`。
- 既有可复用实现：`NeteasePlaylistParser`（parseDetail / parseSongDetail / merge）+ `PlaylistImportAdapterSupport.chunks`（200/批）+ `NeteasePlaylistImportAdapter` 的 trackIds 补歌链；`evidence/v3-M6` D13b 曾记录发现页详情 10/107 但未修进发现页。
- 历史查重：`git log --all --oneline -S 'trackIds'` → `7091be65`（旧线导入修复）；KB-0013 是网易歌单**列表**分页（30→100/offset），不是详情截断；归类 = 旧问题复发（同一服务端截断在 v3 发现页路径复发；旧测试只覆盖导入适配器与解析器，未覆盖发现页详情 adapter）。

## 根因（为什么）

- 服务端 `/api/v3/playlist/detail`（及 v6 部分情况）的 `tracks` 只是前几首/前 10 首，完整顺序在 `trackIds`；不补 `song/detail` 就只能显示截断结果。
- 发现页与歌单导入各写了一套网易取数路径：导入早已按 `trackIds` 补歌，发现页仍走“只读 tracks”的 parser → 同一个事实出现两套取数。

## 有效解法（现在怎么做）

- 抽出共享 `NeteasePlaylistRemote.fetch(id:maxSongs:headers:transport:before:onTracksProgress:)`：v6 主腿 → v3 软失败回退（取消/离线/超时/限流立即停，不换腿再打一次）→ `trackIds` 缺 id 按 `ImportPolicies.neteaseSongBatch`（200）批补 `api/song/detail`；任一批失败整次失败；合并复用 `NeteasePlaylistParser.merge`；超过 `ImportPolicies.maxSongs`（1000）保持 `truncated` 口径。
- `NeteasePlaylistImportAdapter` 与 `NeteaseDiscoverAdapter.neteasePlaylistDetail` 都只调这个 helper（发现页把 `Track` 经 `DownloadRecordCodec.displayTrack(from:)` 转 `DisplayedTrack`，组 `PlaylistDetail`，`totalSongCount = max(reportedTotal ?? songs.count, songs.count)`）；`NeteasePlaylistPage` 补 `playCount` 字段。
- `DiscoverLimits.neteasePlaylistDetailSongs = ImportPolicies.maxSongs`（1000，经 `DiscoverPorts.swift` 扩展）；仓库 `loadNeteasePlaylistDetail` 用它；酷我详情仍用 `playlistDetailPage`（100），`neteaseHotChart` 不动。
- `DemoDiscoverS2` 网易详情夹具 120/120；UI 用例 `testBannerPlaylistDetailLoadsAllSongs`（无“已载入”说明 + 搜到第 120 首 + 计数“全部 120 首”）。

## 追加：升级后仍显示 10/20 —— 旧日缓存 v1 复用（2026-12-26 真机复验）

- 真机（2.5.9 (12) r14，修复后首次进 BANNER 网易歌单）：仍显示「已载入 10 首 / 共 20 首」（`.tmp-m812/after/08-t21-banner-playlist.png`）；**下拉刷新后**一行「已载入」消失、meta 变「20 首」，滚到底 20 首完整（`09-t21-after-refresh.png`、`10-t21-bottom.png`）→ 网络取数路径已修好，问题是**当日旧缓存**（旧版当天打开过该歌单，写入了只有 10 首的 `netease-playlist-<id>.json`；同一天内 `loadNeteasePlaylistDetail(force:false)` 直接命中缓存）。
- 口径：缓存文件名/格式随取数口径变化时必须升 key 版本，不能复用旧截断数据（对照歌单广场 `square-netease-v2-p<page>` 的先例）。
- 修复：`DiscoverCacheKey.neteasePlaylistDetail` 改为 `netease-playlist-v2-<id>.json`（`DiscoverCache.swift`）；`DiscoverCacheTests.testS2CacheKeyFileNamesAndLimits` 改断言 v2 文件名；`DiscoverRepositoryTests` 断言新 key 存在且旧 key 不复用；G36 R13 要求 `DiscoverCache.swift` 含 `netease-playlist-v2-` + 红例「缓存键回退 v1」。

## 防再犯（闸 / 结构约束）

- G36 R13：`NeteasePlaylistRemote.swift` 必须含 `enum NeteasePlaylistRemote` / `fetch(` / `neteaseSongDetail` / `NeteasePlaylistParser.merge`；`NeteaseDiscoverAdapter` 必须调 `NeteasePlaylistRemote.fetch(` 且禁止再出现 `NeteaseDiscoverParser.parsePlaylistDetail`；仓库必须用 `DiscoverLimits.neteasePlaylistDetailSongs`；ports 必须 `= ImportPolicies.maxSongs`；`DemoDiscoverS2` 必须 `neteaseDetailLoadedCount = 120`；考试红例覆盖「回退旧 parser」「limit 回退 100」「夹具回退 100」。
- 单测：`PlaylistImportParserTests`（playCount 缺失/负数、10 tracks + 20 trackIds 合并完整）、`NeteaseDiscoverAdapterTests`（10+20 补歌、401 首 200/200/1 批、补歌批次 500 整次失败、v6→v3 回退、429 不回退、totalSongCount）、`DiscoverRepositoryTests`（limit 断言）；适配器基线 31 条。
- 结构约束：网易歌单取数只有一个入口 `NeteasePlaylistRemote`（导入/发现共用）；任何新入口必须调它。

## 无效/错误尝试（避免重走）

- 在发现页解析器里把 `limit` 调大到 1000 但继续只读 `tracks`：服务端仍只回 10 首，没用。
- 给发现页另写一套补歌逻辑：违反「一套引擎」，与导入口径漂移。

## 检索提示（下次遇到什么先看这张）

- 「BANNER 歌单只有 10 首 / 已载入 X 首 共 N 首 / 网易歌单显示不全 / playlist/detail tracks 截断 / trackIds 补歌 / 网易歌单导入完整发现页不全」→ 先看这张。
- 任何“列表接口只回前 N 条、完整列表在另一个 id 数组”的源（网易歌单、歌单导入、收藏夹）：先找共享取数器，别按页面各写一套。

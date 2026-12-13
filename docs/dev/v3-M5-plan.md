# v3-M5 施工计划：收藏 + 下载 + 导入

> **片 1 交付状态（2026-12-14 01:22）**：PASS。代码 `0da1d6ee`；CI run #49136185882（r33）四 job 全绿
> （模拟器 13 条 UI 用例 0 失败，含收藏 5 条）；真机 12/12（收藏/取消/重启保留/最近播放/三处心形一致）；
> 证据包 `evidence/v3-M5/`（`judge.md` 为独立裁判 PASS；第 1 轮 FAIL 是解包时区，已修并留档）。
> 片 2（下载）/ 片 3（导入写回）/ 片 4（设置页）未开始。

> 依据：`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md` §12 M5 行（预估 3 片）、§4.10–4.12、§5.5、
> 需求 §5.8/§5.9/§5.10/§5.14；判据口径同 M4（每片：判据先红 → 实现 → 本片判据 + 相邻面回归 → 证据包 + 独立裁判 PASS）。
> 上一里程碑 M4 已 PASS（`evidence/v3-M4/judge.md`），基线 `min_tests=336`（实测 339）。

## 0 范围与切片

架构预估 3 片；本计划拆 **4 片**（把「设置页 11 组」从导入里分出来，避免一片里塞两类风险）。

| 片 | 交付 | 不做（留给后面） |
|---|---|---|
| **S1 收藏域** | `LibraryStore` 收藏/最近/识曲历史（唯一可写 + `FavoriteState` 投影 + 原子写/备份/降级）；收藏页（头图/首数/播放全部/随机/本页搜索/定位/空态）；最近播放页 + 发现页入口；心形四处一致（播放页/搜索结果/MiniPlayer/收藏页）；收藏快照展示一致；收藏栏 Tab 落地 | 疑似重复复核（FR-FAV-003，S 级，登记 M9）；识曲历史 UI（M7 产出后才有点击来源） |
| **S2 下载** | `DownloadReducer` 全事件表 + `DownloadEngine` 状态落盘（queued/resolving/downloading/verifying/completed/failed/cancelled）；下载页三组 + 搜索 + 歌手筛选；行操作（取消/删除含文件/重试/编辑多选）；唯一入口 `DownloadFlow`；三档 + 低档先问；95% 体积 + 容器复核 + 失败删残file + 不自动重试；仅 Wi-Fi 拦截；去重；文件丢失标记；本地播放；未解决清单；保存位置；后台会话 + 完成通知 | 断点续传（明确不做，架构 §4.11 已否） |
| **S3 导入/写回** | 文件选择器多选导入 + App 目录浏览；读标签（歌名/歌手/专辑/时长/封面/歌词）；`MetadataCompletionQueue`（有状态/预算/失败上限/落盘恢复）；元数据编辑 + `ManualOverrides` 锁定；对齐检查；`TagWriterPort` 写回（音频体一字节不改 + 回读校验 + 不支持容器只写旁车）；批量写回进度/停止；本地与在线去重；`StorageAudit` 存储自检 | 歌单导入（IMP 系列，架构里独立模块，登记后续片） |
| **S4 设置页** | 11 组设置页（外观/播放/存储/歌单/心动/歌词/播放缓存/识曲/下载/数据/关于）；外观三档立即生效；歌词/播放缓存条数与清空；下载开关；数据清理二次确认；关于页版本号 + 诊断条数 | Widget/Intents/车载（M8） |

## 1 S1 退出判据（本片判据表）

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| S1-1 | 收藏只有一个写入口、一个状态源 | `LibraryStore` 是唯一可写收藏；`FavoriteState` 投影；新闸 **G17 收藏第二源**（Features 层自持收藏数组 / 自建 FavoriteStore / 直写收藏文件必红，带考试） | FAV-001 |
| S1-2 | 心形四处实时一致 | 播放页心形 → 搜索结果 / MiniPlayer / 收藏页同时变；`FavoritesUITests.testHeartSyncsAcrossEverySurface` | FAV-001 |
| S1-3 | 收藏页可用 | 头图 + 首数 + 列表 + 播放全部 / 随机 / 本页搜索 / 定位 + 空态引导；`FavoritesUITests` | FAV-002 |
| S1-4 | 最近播放上限 50、最新在前、去重前移、整列队列、可清空、发现页有入口 | `LibraryStoreTests.testRecentPlaysCapAndDedupe…` + `RecentPlaysUITests` | FAV-004 |
| S1-5 | 展示一致（收藏存快照，四个界面同字段） | 单元：快照往返逐字段相等；UI：收藏页与播放页同一首字段一致 | FAV-007 |
| S1-6 | 持久化：杀进程不丢、坏文件降级不崩 | 单元：新实例重载 / 损坏文件 / 备份恢复；真机：收藏 3 首 → 杀进程 → 重开仍在 | FAV-008 |
| S1-7 | 识曲历史存储（上限 50 / 清空） | `LibraryStoreTests`（UI 留 M7） | FAV-006 |
| S1-8 | 搜索历史仍 20/去重/清空（相邻面回归） | 既有 `LibraryStoreTests` 全绿 | FAV-005 |
| S1-9 | 断言数只增不减 | `min_tests` 抬到本片实测值；0 skip | NFR-TEST-002 |
| S1-10 | 模拟器 UI 用例全绿 + 真机收藏冒烟（收藏/取消/收藏页/杀进程保留） | CI simulator job + `evidence/v3-M5/device/` | FAV-001/008 |

## 2 文件归属（并行写盘不重叠）

| 线 | 拥有文件 | 包 |
|---|---|---|
| 契约（主 Agent，先落） | `JZCore/Policies/LibraryPolicies.swift`、`JZDomain/Library/LibraryModels.swift` | JZCoreKit |
| A 域 | `JZDomain/Library/LibraryStore.swift`（含原搜索历史迁入）、`Tests/JZDomainTests/LibraryStore*Tests.swift` | JZCoreKit |
| B 收藏/最近 UI | `JZFeatures/Library/**`（`FavoriteModel`、`FavoritesScreen`、`RecentPlaysScreen`、`LibraryHeader`） | JZMusicUI |
| C 闸 | `tools/gates/g17_favorite_second_source.py` + `_test.py`、`tools/gates/run_all.py` 一行 | — |
| 集成（主 Agent） | `App/AppContainer.swift`、`FeatureFactory.swift`、`RootShellView.swift`、`SearchResultRow.swift`、`MiniPlayerBar.swift`、`CoverPane.swift`、`DiscoverPlaceholder.swift`、`UITests/FavoritesUITests.swift`、`project.pbxproj`、`test_baseline.txt`、`docs/**` | — |

## 3 关键契约（先落，后并行）

- `FavoriteState { ids: Set<TrackID>, revision: Int }` —— 只读投影，唯一状态源。
- `FavoriteReading / FavoriteWriting`：读、写、`favoriteChanges() -> AsyncStream<FavoriteState>`。
- `RecentPlayRecording`：`recordPlay` / `recentPlays`（最新在前，上限 50，TrackID 去重前移）/ `clearRecentPlays`。
- `RecognizeHistoryRecording`：上限 50，M7 接 UI。
- 收藏条目存 `DisplayedTrack` 快照 + `addedAt`；任何界面不再二次解析改写（FR-FAV-007）。

## 4 风险

| 风险 | 处置 |
|---|---|
| 两套收藏状态（旧版病根） | `FavoriteState` 唯一投影 + G17 闸；UI 只读模型、不持集合 |
| 收藏页/最近页复制一套行组件 | 共用 `SongRow`（本片抽出，搜索行改用同一行） |
| Swipe/编辑态改坏共享列表 | 收藏页本片不做左滑；左滑只留给 S2 下载页 |
| 坏文件导致启动崩 | `JSONFileStore` 已有 `.bak` + `unrecoverable` 降级；补坏文件用例 |
| 识曲历史没有产出方 | 本片只落存储 + 测试，UI 与产出登记 M7 |

## 5 真机走查发现（2026-12-14，iPhone 15 / iOS 27.2.1）

| # | 现象 | 根因 | 修法 |
|---|---|---|---|
| 1 | 真机（系统深色模式）下「最近播放 / 收藏 / 搜索结果 / 队列」列表是**黑底**，`Palette.primaryText` 深色字几乎看不见 | `List` 自带系统底色，M2 起就没盖住；模拟器用例只看元素存在、不看对比度 | 新增 `JZUI/jzListBackground()`（`scrollContentBackground(.hidden)` + `Palette.background`），5 处 List 全部接上；`JZMusicApp` 在 S4 外观三档落地前强制 `.preferredColorScheme(.light)`，避免系统深色把弹层/列表底色再翻黑 |
| 2 | 无 | 首次心脏点击未落盘：真机用固定坐标点 MiniPlayer 心形时，mini 条位置随内容变化，第一版脚本点空（`Favorites.json` 未生成） | 证据脚本改为「最近播放 → 点行起播 → 点 mini 心形」并在点击后用 AFC 读 `Documents/Data/Favorites.json` 复核，不靠截图猜 |


# v3-M6 施工计划：发现页

> **片 1（发现页内核 + 酷我/本地纵切 + 最小图片管线）状态（2026-12-15）**：**PASS** —— 被验代码 `6f5251e4`（CI run #56 四 job 全绿、53 条 UI 0 失败）；本机判据全过（18 闸 + 18 考试 + 673 tests 0 失败）；真机 D1–D11 + CLEANUP 16 轮全 PASS（`evidence/v3-M6/manifest.json` criteria 全 ok、device/discover 39 项 checks 全 true）；独立裁判 PASS（`evidence/v3-M6/judge-s1.md`，MUST_FIX 无）；证据索引 `evidence/v3-M6/S1-EVIDENCE-INDEX.md`。判据见 §1、契约见 §2、写盘归属见 §3；诚实缺口/发现见 §4/§5 与 FR-TRACE M6 段。
> **片 2（Banner/网易/B 站/我的歌单 + 10 模块收口）状态**：**未开始**——判据草案见 §1.1。
>
> 依据：`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md` §4.3/§4.5/§6/§12（M6 行）、
> 需求 §5.2 FR-HOME-001~014、§9 D-09/D-11/D-12/D-14/D-15/D-22、§10 验收与回归矩阵；
> 旧版事实与坑：`work/m6-legacy-research.md`；v3 现状接口：`work/m6-v3-context.md`；设计/验收口径：`work/m6-design-criteria.md`。
> 上一里程碑 M5 全部 4 片 PASS（`evidence/v3-M5/judge-s4.md`）；基线 `min_tests=555`（实测 555）、17 道闸 + 17 场考试全绿、37 条 UI 用例 0 失败。

## 0 范围与切片

架构预估 M6 = 2 片。本计划按「内核 + 酷我/本地」与「网易/Banner/B 站/我的歌单收口」切：

| 片 | 交付 | 不做（留给后面 / 登记缺口） |
|---|---|---|
| **S1 发现页内核 + 酷我/本地纵切 + 图片管线**（本轮） | ① `DiscoverFeedEngine` + `DiscoverRepository` + 每日缓存（本地日、首帧同步 prime）+ `DiscoverSectionPolicy` 显隐策略表 + `DiscoverPolicies`；② 最小图片管线（端口 + 平台实现 + `RemoteImage` + 策略单测）；③ 主屏 6 模块（按 D-09 相对顺序）：搜索入口、歌手大全、最近播放、最新单曲、酷我热歌、歌单广场（酷我）；④ 6 个整页/详情：酷我热歌整页（100）、最新单曲整页（100）、歌单广场整页（热门/最新、3 列、30/页、到底）、酷我歌单详情（100、「已载入/共 N 首」）、歌手大全整页（7 分类 + 热门/A–Z + 三列 + 30/页）、歌手页（50/页 + 显示更多）；⑤ 共享行/列表模板（本页搜索、定位、播放全部/随机、心形、rank）；⑥ 点行整列队列 + 收藏投影 + 三态/失败保留/下拉刷新/缓存首帧/无假数据；⑦ 新闸 **G22 发现第二源** + 考试；⑧ `DiscoverUITests` + 真机走查 + 证据包 + 独立裁判 | Banner、网易热歌榜、网易歌单（子行/来源/详情）、B 站榜（模块/整页/往期/展示身份）、我的歌单（依赖 IMP）；IMP 歌单导入；侧边栏/助眠（M7）；iPad（M8）；猜你喜欢/编辑精选；`JunkAudioRules` 删行过滤；酷我热歌种子词兜底；网易新歌补位最新单曲；搜索歌手；`FR-SRCH-012/013` |
| **S2 网易/Banner/B 站/我的歌单 + 10 模块收口** | Banner（真实网易首页块 → 网易歌单详情）、网易热歌榜（21/100）、网易歌单子行与广场来源切换（酷我/网易）、网易歌单详情、B 站榜（全站榜模块、热歌/二创、往期期数、展示身份 + 解析只取流、整列队列、失败隐藏/整页失败+重试）、我的歌单（按 IMP 状态；未就绪只验隐藏并登记）、完整 10 模块顺序/显隐、跨片回归、真机全量 + 证据 + 裁判 | IMP 歌单导入本体（另立片；M6 不伪造只读 store）；B 站视频/`MusicPlatform.bilibili`；`FR-SRCH-012/013` |

**S1 已实现模块在 D-09 中的相对顺序**（搜索入口是 UI 固定第一块，其余为数据 section）：
`搜索 → 歌手大全 → 最近播放 → 最新单曲 → 酷我热歌 → 歌单广场`。
未实现的 Banner / 我的歌单 / 网易热歌 / B 站榜 **不渲染、不占位、无标题**（策略表已为它们定义未来规则，见 §2.3）。

### 0.1 口径裁决（本计划；全部以需求原文为第一依据，冲突显式登记）

| # | 事项 | 本计划口径 | 依据 / 登记 |
|---|---|---|---|
| D1 | 模块顺序 | 按 **D-09**：搜索 → Banner → 歌手大全 → 最近播放 → 我的歌单 → 最新单曲 → 酷我热歌 → 网易热歌 → B 站榜 → 歌单广场；猜你喜欢不复活 | FR-HOME-001 正文写「见 §9 D-10」是笔误（D-10 是开屏时长）；不改需求原文，判据与追溯一律引 D-09 |
| D2 | 最新单曲数据源 | **单源酷我官方歌单 `1082685104`**（`rn=100`）：模块 12（模块只用排序后前 12）、整页 100；按 `releaseDate` 倒序、同日保原序、缺日期排最后、同 rid 去重 | FR-HOME-008 是排序唯一口径；旧版模块暗中把网易新歌 `3779629` 交替合并，与 FR-HOME-008 冲突且需求 D-09/FR-HOME/附录 A.2 均未列「网易新歌」→ **不继承**（登记缺口；如王要「功能不丢」，S2 可补网易新歌并纳入同一稳定排序） |
| D3 | 酷我热歌兜底 | **去掉 24 种子词兜底**：拉榜失败 → 内容型失败行 + 重试，绝不用四平台搜索冒充酷我热歌 | FR-HOME-003（不造假、副标题真实来源）、FR-HOME-006（官方名次）；`DiscoverRules.pick` 不进 v3 |
| D4 | 删行/筛选 | **所有发现列表不过 `JunkAudioRules`**；榜单/新歌/歌单/歌手列表按接口原序展示（榜单保持官方名次与全部行） | FR-HOME-006（不删行、不重排、不筛原唱）、FR-HOME-003；旧版 Junk 过滤会删行/错位 → 不继承（登记） |
| D5 | 缓存锚点 | **严格本地日**（`yyyy-MM-dd`，设备本地时区）：`key = section/参数 + 本地日`；当天缓存命中 → 零网络（不再写 `pub`/`rn=1` 探测、不写定时器/轮询）；跨本地日或回前台且已跨日 → 重取；下拉刷新/重试强制绕过当日缓存。**HTTP 层禁用 URLCache**（真机发现 `Cache.db` 会缓存酷我接口/图片，属第二缓存源；`URLSessionHTTPClient` 默认 ephemeral + `urlCache=nil` + 请求强制 `reloadIgnoringLocalCacheData`） | FR-HOME-005「当天只取一次；跨天/回前台再取」；架构 §4.3「后台 revalidate」与旧版 10 分钟节流不采用；换榜在跨天/下拉刷新时体现（B 站新期见 S2） |
| D6 | 有旧缓存 + 刷新失败 | 保留旧内容 + 行内非阻塞提示（`FailureCopy.discoverStaleNotice`）+ 重试；无缓存失败：内容型 → 失败行 + 重试；Banner/B 站 → 隐藏（D-14）；个性化空 → 隐藏（D-15） | FR-HOME-002/004/014；B 站有缓存失败也按 FR-HOME-004 露提示（主屏失败噪音只针对「无缓存失败」，D-14 的整块隐藏） |
| D7 | 我的歌单 | M6 不读迁移文件 `Data/ImportedPlaylists.json`；IMP 未落地 → 策略=空则隐藏（不占位、不留标题、无引导）；**FR-HOME-012「导入后出现」登记 S 级缺口**（依赖 IMP 片） | FR-HOME-012/D-15；M5 片 4 已拍板 IMP 是后续片；不在 Discover 层造第二数据源/假快照 |
| D8 | 歌手大全 | 7 个分类（全部/华语/欧美/组合/日韩男/日韩女/日韩组合）+ 热门 + A–Z（无 `#`）+ 三列 + 30/页；meta 只写真实总数（**不写「按粉丝排序」**，未核上游顺序）；歌手页手动「显示更多」（请求 `rn=50`；酷我实测每页 20 首）+ 进度；**不做搜索歌手**（FR-HOME-011/A.2 未列，登记缺口） | FR-HOME-011（「切 5 个分类」按「至少覆盖 5 个」验，实际 7 个真实分类）、FR-HOME-003 |
| D9 | 歌单详情 | 酷我详情最多 100 首；总曲数 > 已载入时显示「已载入 100 / 共 N 首」；播放全部/随机/队列 = 已载入的可见列 | FR-HOME-010 + FR-HOME-003（不制造「653 首都能播」错觉）；旧版 meta 只写 653 → 不继承 |
| D10 | 网易/Banner/B 站/网易歌单 | 全部留 **S2**；A.2「歌单广场网易保留」「关闭网易行」在 S2 落地（关闭仅失败行、本次会话、不持久化、不影响酷我）；S1 不出现相关入口/占位 | 附录 A.2 L1152/L1166、FR-HOME-010、D-14；切片边界，S2 判据见 §1.1 |
| D11 | 图片/封面 | S1 建最小图片管线；**直接吃各源封面字段**（歌手 `pic300/pic`、歌单 `img/img1`、新歌/歌单详情 `pic`、网易 `picUrl`（S2）、Banner `pic`（S2））；**不新造 CoverResolver 搜索兜底链**；酷我热歌接口无封面字段 → 行内不显示封面图（不拿解析结果/假图充数）；不改既有播放页/MiniPlayer 封面（S2 接 B 站封面身份时再接并回归） | 请求预算（100 行 × 多路兜底会放大）；FR-HOME-009 封面身份在 S2 需播放页显示封面时接图片管线；登记缺口「播放页/MiniPlayer 封面仍为占位」 |
| D12 | 浅色 accent | **本轮不改全局外观令牌**：M5 已交付并验收「浅色 accent 青绿（0.20/0.55/0.48）+ 暗色朱砂」现状；发现页统一用 `Palette` 令牌，不在页面局部写死旧朱砂色 | 改动会影响设置/播放/收藏/下载/搜索全部浅色页面，属 M5 已验收面；**登记风险**，建议单独立项（改回朱砂 + 全 App 浅色回归） |
| D13 | 队列口径 | 模块点行/点卡 = 该模块当前展示整列、当前项=点中项；最近播放模块 = 整份最近（≤50，不是 8 张）；最新单曲模块 = 12；酷我热歌模块 = 21；整页 = 当前可见列（筛选后）；播放全部=第 1 行起；随机=整列打乱不丢歌；统一 `PlayerModel.play/playAll/shuffleAll`，不造队列/不写单曲入口 | FR-HOME-007 / FR-PLAY-003/004 / G16；origin：最近 `.recent`、酷我榜 `.chart`、最新单曲 `.discover`、歌单详情 `.playlist`、歌手页 `.artist` |
| D14 | 刷新失败提示形态 | 每块行内小提示 + 重试（不弹全局模态、不清空、不闪骨架）；提示文案只来自 `FailureCopy` | FR-HOME-004/002/014；FR-MULTI-007 / G15 |

## 1 S1 退出判据（发现页内核 + 酷我/本地纵切 + 图片管线）

> 判据类型：**L** = JZCoreKit 单测；**G** = 静态闸/考试；**U** = 模拟器 XCUITest（离线 demo，确定性）；**D** = 必须真机。
> 每条判据的「判据实现」列就是裁判核对入口；未验/未覆盖必须写进 §4 缺口。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| **S1-1** | 发现页已实现模块相对顺序 = D-09（搜索 → 歌手大全 → 最近播放 → 最新单曲 → 酷我热歌 → 歌单广场）；未实现的 Banner/我的歌单/网易热歌/B 站榜不渲染、不占位、无标题；无猜你喜欢/编辑精选/侧栏占位；`screen.discover`、`search.entry`、`recent.entry` 保留，MiniPlayer 不被遮挡 | L：`DiscoverPoliciesTests.testSectionOrderMatchesD09`（9 个数据 section 全序）、`DiscoverFeedEngineTests.testRendersOnlyLoadedSectionsInD09Order`（乱序 loader → D-09 顺序）；U：`DiscoverHomeUITests.testModulesAppearInD09Order`、既有 `JZMusicHelperUITests`/`SearchFocusUITests` 全绿；G22；D：全页滚动截图/OCR | HOME-001 |
| **S1-2** | 显隐/空/失败策略集中：`DiscoverDisplayPolicy` 表覆盖 9 个数据 section ×（loading/空/失败/有旧内容失败）；内容型失败→失败行+重试；个性化空→隐藏；Banner/B 站失败→隐藏；B 站/个性化加载不露骨架；有旧内容刷新失败→旧内容+提示 | L：`DiscoverPoliciesTests.testPolicyTableCoversAllSections`、`testDisplayPolicyMatrix`（表驱动穷举）、`testStaleKeepsContentWithNotice`；G22 规则 R3（Home 层禁自写显隐判定）；U：`testOfflineShowsFailureRowsAndNoFakeRows`（demo 全失败场景）；D：断网遍历 | HOME-002/014 |
| **S1-3** | 不造假：无种子/假数据兜底；远程内容模块标题/副标题写真实来源；酷我热歌失败不走种子词；断网无缓存 → 内容模块失败行+重试、无假列表；未实现模块无标题/无占位 | L：`DiscoverCopyTests`（各 section 来源文案、无「猜你喜欢」）、`DiscoverFeedEngineTests.testFailureDoesNotFakeContent`（loader 失败 → 失败态、content 为空）；G22 规则 R4（禁 `hotSeedWords`/`DiscoverCatalog`/`guessKeywords`）、R5（`DemoDiscover` 不进产品层）；U：离线场景断言失败行且无夹具歌名；D：断网无缓存遍历 | HOME-003 |
| **S1-4** | 下拉刷新：强制重取 S1 全部远程 section（含此前失败的）与本地最近；刷新中保留旧内容、不闪骨架/不闪白；刷新失败 → 旧内容+提示+重试；单块失败不影响其他块；重试恢复单块 | L：`DiscoverFeedEngineTests.testRefreshAllRefetchesEverySection`、`testRefreshFailureKeepsOldContentAndNotice`、`testSingleSectionFailureIsolated`、`testRetryRecoversSection`；U：`testPullToRefreshKeepsContent`（hold/慢加载）/`testRefreshFailureKeepsContentWithNotice`；D：在线下拉 + 断网下拉（旧内容+提示+重试） | HOME-002/004 |
| **S1-5** | 每日缓存（本地日）：`key = section/参数 + 本地日`；同日第二次冷启动零请求 + 首帧有内容（无骨架）；跨本地日重取；回前台同日不再取、跨日再取；失败/空不写当日缓存；缓存损坏按 miss 不崩；缓存落 `Library/Caches/Discover/`（文件含 day） | L：`DiscoverPoliciesTests.testLocalDayBoundaries`（23:59→00:00、本地时区）、`DiscoverCacheTests`（round-trip/按日/损坏/写失败不影响返回）、`DiscoverFeedEngineTests.testSameDayCacheSkipsFetchAndPrimes`、`testOldDayCacheRefetchesAndKeepsContentOnFailure`、`testForegroundSameDayNoFetchCrossDayFetch`、`testFailureNotCached`；U：`testCachedFirstFrameHasContentNoSkeleton`（预置今日缓存 + hold loader）；D：第二次冷启录屏首帧 + 只读缓存快照（day/sha/mtime）；跨天：改缓存 day 为昨日后重启（在线重取/离线旧内容+提示） | HOME-005 |
| **S1-6** | 酷我热歌榜：模块 21 首（1–21）；整页 100 首（1–100）；官方顺序不重排、不删行、不过 Junk 过滤；本页搜索后仍显示官方 rank；`song_duration` 优先/`duration` 兜底；只请求手机 id `16`；空/非 200/解析空 → 失败 | L：`DiscoverParsingTests`（fixtures：rank 保序、不删 DJ 行、`song_duration=189` 不被 `duration=4` 覆盖、空 `musiclist`/非 200 → failure）、`DiscoverChartRulesTests`（搜索后 rank 不变；模块取前 21）；U：`testChartShowsOfficialRankAndOrder`、`testChartSearchKeepsOfficialRank`；D：模块/整页截图 OCR 与只读源快照对照 | HOME-006 |
| **S1-7** | 最新单曲：酷我 `1082685104` 100 首；稳定排序：`releaseDate` 倒序、同日保原序、缺日期最后、同 rid 去重；模块 12 与整页 100 同源同序；来源 meta 真实 | L：`DiscoverParsingTests.testLatestOrderStableByReleaseDate`（乱序/同日/缺日期/重复 rid）、`testLatestModulePrefixTwelve`；U：`testLatestSongsShowDateDescendingOrder`；D：模块/整页抽查与只读源快照对照 | HOME-008 |
| **S1-8** | 点行整列队列：酷我热歌模块点第 5 行 → 队列=21 首且当前第 5；整页点行 → 100 首/当前项；最新单曲模块点卡 → 12 首；歌单详情/歌手页同理；播放全部/随机整列不丢歌；最近播放模块点卡 → 整份最近（≤50）；筛选后队列=可见列；不出现单曲队列 | L：既有 `PlaybackQueueTests` 回归 + `DiscoverQueueRulesTests`（列/当前项/筛选后）；U：`testTappingKuwoRowQueuesWholeColumn`（第 5 行 → `player.showQueue` → `sheet.queue` 21 行/当前第 5）、`testTappingRecentCardQueuesAllRecent`、`testPlayAllAndShuffleKeepWholeColumn`；D：点酷我第 5 行 → 播放页/队列/实际出声 | HOME-007 / PLAY-003/004 |
| **S1-9** | 歌单广场：酷我热门/最新两排序、3 列封面墙、30/页、滚动到底自动加载、到底「没有更多了」、无曲风筛选/假筛选、分页去重且同页不重发、点卡进详情、下拉刷新当前排序、失败/空态 | L：`DiscoverParsingTests`（square 字段/https/total）、`DiscoverSquarePagingTests`（merge/dedup/shouldRequest/hasMore/addedNothing）；U：`testSquareSwitchSortAndLoadToEnd`、`testSquareCardOpensDetail`；D：切排序/滚动继续加载新行/点卡进详情（「没有更多了」真机不可达——酷我最新 9095 张≈304 页，由 U 夹具 total=75 覆盖，见 §4-11） | HOME-010 |
| **S1-10** | 歌单详情（酷我）：头图/名称/创建者/总曲数/播放量真实（「更新时间」FR-HOME-010 未要求、契约无此字段——判据更正见 §4-12）；列表=接口顺序最多 100；`总曲数 > 已载入` 显示「已载入 100 / 共 N 首」；播放全部/随机/本页搜索/定位/心形；点行可见列整列；下拉刷新失败保留旧内容+提示；缓存按本地日；失败态+重试 | L：`DiscoverParsingTests`（detail 顺序、mm:ss 时长、https、total、不排序）；`DiscoverCacheTests.testPlaylistDetailKeyDay`；U：`testPlaylistDetailShowsLoadedCountAndActions`、`testPlaylistDetailSearchAndQueue`；D：头图/名称/创建者/播放量/「已载入」文案 | HOME-010 / IMP-005（参考） |
| **S1-11** | 歌手大全：7 分类 + 热门 + A–Z；三列头像墙；30/页自动加载 + 到底提示；分类/字母真实传参（不本地假筛）；点歌手进歌手页；失败/空态；无搜索歌手占位框 | L：`DiscoverParsingTests`（artistInfo 字段/分类/https/total）、`DiscoverArtistPagingTests`（appendUnique/addedNothing/hasMore）、`DiscoverPoliciesTests`（分类映射 7 项 + 字母表 热门+A–Z 无 #）；U：`testArtistDirectorySwitchesCategoriesAndLetter`（≥5 分类 + 点 Z）、`testArtistDirectoryLoadsMoreAndOpensArtist`；D：真实数据切分类/字母/滚到底/进详情 | HOME-011 |
| **S1-12** | 歌手页：头像/名字/别名/粉丝/歌曲数/专辑数（>0 才显示）；歌曲接口顺序分页（请求 `rn=50`；酷我实测返回 20/页）；「显示更多」手动翻页 + 进度「已显示 X / Y」+ 失败重试 + 到头「已全部加载 · N 首」；按 TrackID 去重；播放全部/随机/本页搜索/定位/心形；点行可见列整列 | L：`DiscoverParsingTests`（artistMusic 字段/mm:ss/分页）、`DiscoverArtistPagingTests`（progress/ended/retry 语义）；U：`testArtistDetailLoadsMoreAndPlays`；D：进歌手页/播放全部/显示更多/进度 | HOME-011 / HOME-007 |
| **S1-13** | 最近播放模块 + 整页：上限 50（既有）；横滑卡片 + `recent.entry` 整页；点卡队列=整份最近；无历史整块隐藏（无标题/无占位）；播 1 首后出现；清空后消失；与最近页一致；回到发现页刷新 | L：既有 `LibraryStoreTests` 回归；`DiscoverPoliciesTests`（recent 空 → hidden）；U：`testRecentModuleAppearsAfterPlayAndHidesAfterClear`、既有 `FavoritesUITests.testRecentPlaysRecordsCurrentSong`；D：播一首出现/清空消失/整页 | HOME-013 / FAV-004 |
| **S1-14** | 图片管线：远程封面/头像/歌单图加载（https 升级、kwcdn→kuwo.cn 映射）；内存+磁盘缓存、同 URL 单飞去重、取消、字节/超时上限、失败占位不崩；视图不直接碰 URLSession/URL(string:)；统一 `RemoteImage`；G02/G12 绿 | L：`ImagePolicyTests`（https 升级、host 映射、cache key、大小/类型策略）；U：发现页封面/头像/歌单图出现、失败占位（可由 demo 无图/坏 URL 场景覆盖）；D：真机图片正常显示与占位；G02/G12 回归 | HOME-001/003/009（前置） |
| **S1-15** | 共享行/列表模板与相邻面：`SongRow` 扩展可选 rank/封面（既有调用默认不变）；新列表页共用一套头部动作/本页搜索/定位/心形/空匹配；既有搜索/收藏/最近/下载/播放页/设置页回归；5 Tab 可达；焦点逐字符用例仍过；深色/浅色下发现页可读、无硬编码颜色字号（G12） | 既有 37 条 UI 用例全绿 + 新增 `DiscoverUITests`；G12/G02/G07 回归；U：`testDarkAppearanceDiscoverReadable`；D：浅色/深色发现页 + 搜索入口键盘 + 相邻面冒烟 | HOME-001/014, NFR-UI |
| **S1-16** | 断言只增不减、0 skip；静态闸 + 考试（18 闸 + 18 考试，含 G22）；G13 文档追溯；旧线冻结；pbxproj 通过 | `test_baseline.txt` 555 → 实测值；`run_all.py` 全绿；`verify.sh` 全绿；`local-verify.txt`/`gates.txt`/`swift-test.txt` | NFR-TEST-002 |
| **S1-17** | 模拟器 UI 全绿 + 真机走查 + 证据包 + 独立裁判 PASS | CI 四 job（gates/logic/simulator/ipa）；真机轮次（PROBE→离线→在线→缓存第二启→跨天/刷新→榜单→队列→最新→广场→歌手→最近→相邻/深色→cleanup）；`evidence/v3-M6/` manifest（`device/discover` 切片 ok）；`judge-s1.md` PASS；FR-TRACE M6 段；计划状态行 | FR-HOME（本片） |

### 1.1 S2 退出判据（草案，下轮再定稿）

| # | 判据 | FR |
|---|---|---|
| S2-1 | Banner：真实网易首页 Banner 图/标题（过滤规则沿用 `BannerRules` 语义：有图 + 歌单目标 + 标题清洗）；4s 自动轮播（单张不轮播、Reduce Motion 不自动位移）；点卡 → 网易歌单详情；空/失败隐藏、无假文案 | HOME-001/002/003/014 |
| S2-2 | 网易热歌榜：模块 21 / 整页 100、官方顺序/rank、不重排不删行；失败行+重试；本地日缓存（模块与整页共用 100 首缓存）；来源 meta 真实 | HOME-006/007/005/003 |
| S2-3 | 网易歌单子行 + 歌单广场来源（酷我/网易）+ 网易歌单详情（≤100、播放全部/随机/本页搜索/定位/心形、本地日缓存）；失败行+重试；关闭网易行（仅失败行、本次会话、不持久化、不影响酷我/广场网易来源） | HOME-010/014；A.2 L1152/L1166 |
| S2-4 | B 站榜模块：全站榜（实际条数按接口）、标题「Bilibili全站音乐榜」+ 期数、官方 rank；无缓存失败整块隐藏（D-14）；有缓存刷新失败保留旧块+提示；不造假 | HOME-009/002/006/014；D-14 |
| S2-5 | B 站榜整页：热歌榜/二创榜切换（默认热歌榜=已上线代码；如需改默认值先登记）、往期期数（`all_period` 平铺或按年登记）、官方 rank、本页搜索、失败态+重试、本地日/按期缓存、下拉刷新强制绕过缓存 | HOME-006/010（B 站）；BILI 设计 |
| S2-6 | **B 站展示身份（FR-HOME-009）**：解析只用于取流；行/播放页/队列/MiniPlayer 的歌名/歌手/封面全部取榜单行；队列=整列（解析后台补齐，不丢行）；解析失败保留行并提示；不新增 `MusicPlatform.bilibili`；解析缓存键含 `(music_id, list_id)` 或读时重套展示字段；真机逐字段/封面比对（历史「雨爱」样例） | HOME-009/007 |
| S2-7 | 我的歌单：无 IMP → 隐藏（不占位）；IMP 就绪则接模块/整页/详情（零网络）；未就绪在 FR-TRACE 记缺口、不造假 | HOME-012 |
| S2-8 | 10 模块收口：D-09 完整顺序、无假模块/占位；`FR-HOME-001~014` 逐条追溯 | HOME-001~014 |
| S2-9 | 跨片回归（S1 全量 + 相邻面 + 深色/AX/Reduce Motion）+ 真机全量 + 证据包 + 独立裁判 PASS | 全 |
| S2-10 | 文档/FR-TRACE/计划/证据索引/缺口登记齐全 | NFR-ARCH-010 |

## 2 关键契约（S1 先落，后并行）

### 2.1 本地日与缓存（`JZCore/Policies/DiscoverPolicies.swift` + `JZDomain/Discover/DiscoverCache.swift` + `JZPlatform/DiscoverCacheLive.swift`）

- `LocalDay`：`yyyy-MM-dd` 本地日历日（`Calendar.current` + 设备本地时区）；提供 `today(now:calendar:)`、`from(date:calendar:)`；测试用注入 `now`/`calendar`。跨天判据：`cachedDay == today`。
- 缓存目录：`<App>/Library/Caches/Discover/`（真机/证据路径 `Library/Caches/Discover`；系统可清、存储自检可统计；不迁旧版 `UserDefaults` 缓存）。
- 每个 key 一个文件：`<key>.json`；内容 `{schema:1, day:"yyyy-MM-dd", savedAt, payload}`；原子写。
  - section 键：`section-artists` / `section-recentPlays`（本地不落盘）/ `section-newReleases` / `section-kuwoHot` / `section-playlistSquare` / `section-banner` / `section-neteaseHot` / `section-bilibiliChart`（后四者 S2）。
  - 详情键：`square-<hot|new>-p<page>`（`hot-p1` 复用 section 键 `section-playlistSquare`）；`playlist-<pid>`；`artists-<category|all>-<prefix|hot>-p<page>`（只缓存 p1）；`artist-<id>-p<page>`（只缓存 p1）。
  - 第 2 页起的内存分页不进磁盘（分页在页面模型内存里，随页面销毁）。
- 同步 prime：`AppContainer.init`（@MainActor、首帧前）同步读 S1 section 文件 → `DiscoverPrimed`（各 section 的 `day` + 已解码内容）传给 `DiscoverFeedEngine`。缓存命中（含旧日）→ 初始状态 `.loaded(content)`；当日命中 → 不发请求；旧日命中 → 先显示旧内容再后台重取（失败 → `.stale` 保留旧内容 + 提示）。
- 写缓存：仅成功且内容非空才写（空/失败不写）；写失败只记诊断，不影响本次展示（`do/catch` + `diagnostics.record`，不许 `try?`）；损坏/超大/不可解码按 miss 处理、不崩。
- `DiscoverCacheBacking`（端口）：`readSync(fileName:) -> Data?`、`write(_:fileName:) async throws(AppFailure)`、`remove(fileName:) async`、`listFileNames() -> [String]`。测试用内存实现。

### 2.2 数据模型与端口（`JZDomain/Discover/DiscoverModels.swift`、`DiscoverPorts.swift`）

- 展示负载：
  - `DiscoverRelease { track: DisplayedTrack, releaseDate: String? }`（`releaseDate` 空/缺 → 排最后）
  - `KuwoChartPage { publishedDate: String?, songs: [DisplayedTrack] }`（接口原序；模块 21、整页 100）
  - `ArtistSummary { id, name, alias?, avatarURL?, fans, songCount, albumCount }`
  - `ArtistPage { total: Int, items: [ArtistSummary] }`
  - `ArtistSongPage { total: Int, items: [DisplayedTrack] }`
  - `PlaylistSummary { id, name, coverURL?, creator, songCount, playCount }`
  - `PlaylistSquarePage { total: Int, items: [PlaylistSummary] }`
  - `KuwoPlaylistDetail { id, name, coverURL?, creator, totalSongCount: Int, playCount: Int, songs: [DisplayedTrack] }`
  - `PlaylistSquareSort: String, CaseIterable { case hot, new }`
  - S2 追加：`BannerItem`、`BiliChart*`、`MyPlaylist*` 等。
- `DiscoverSectionContent`（S1 枚举）：`.artists(ArtistPage)` `.recentPlays([DisplayedTrack])` `.newReleases([DiscoverRelease])` `.kuwoHot(KuwoChartPage)` `.playlistSquare(PlaylistSquarePage)`；`sectionID`、`isEmpty`。S2 追加 banner/myPlaylists/neteaseHot/bilibiliChart。
- `DiscoverSectionState`：`.loading` / `.loaded(DiscoverSectionContent)` / `.stale(DiscoverSectionContent, AppFailure)` / `.failed(AppFailure)`。
- `DiscoverSectionSnapshot { id, state, display }`；`DiscoverFeedSnapshot { sections: [DiscoverSectionSnapshot] }`。
- `DiscoverSectionLoader { id, load: @Sendable () async -> Result<DiscoverSectionContent, AppFailure> }`（远程 loader 调 repository；最近 loader 读 `RecentPlayRecording`）。**只有带 loader 的 section 才出现在快照里**（未实现模块不出现在 UI、不占位）；引擎按 `DiscoverSectionID.allCases` 顺序输出。
- 端口：
  - `DiscoverRemoteSourcing`：`artists(category:prefix:page:)`、`artistSongs(artistID:page:)`、`kuwoHotChart(limit:)`、`latestReleases(limit:)`、`playlistSquare(sort:page:)`、`playlistDetail(id:limit:)` → 全部 `async -> Result<..., AppFailure>`（S2 扩 banner/netease/bilibili）。
  - `DiscoverCaching`/backing 见 §2.1。
  - `DiscoverRepositoryProtocol`（供 engine 与测试 fake）：`loadSection(_:force:)`、`loadSquarePage(sort:page:force:)`、`loadPlaylistDetail(id:force:)`、`loadArtistDirectory(category:prefix:page:force:)`、`loadArtistSongs(artistID:page:force:)`、`loadChartSongs(force:)`、`loadLatestSongs(force:)`。

### 2.3 显隐/状态策略表（`JZCore/Policies/DiscoverPolicies.swift`：`DiscoverPolicies` 规则/顺序 + `DiscoverDisplayPolicy` 映射；唯一源）

| section | D-09 位 | 加载中 | 空数据 | 无缓存失败 | 有旧内容失败 | 缓存/自动取数 |
|---|---|---|---|---|---|---|
| banner | 2（S2） | 骨架 | 隐藏 | 隐藏 | 内容+提示 | 本地日 |
| artists | 3 | 骨架 | 失败行+重试 | 失败行+重试 | 内容+提示 | 本地日 |
| recentPlays | 4 | 隐藏 | 隐藏 | 隐藏 | 隐藏 | 本地，无日缓存（本地读取恒返回成功；stale 分支线上不触发） |
| myPlaylists | 5（S2） | 隐藏 | 隐藏 | 隐藏 | 隐藏 | 本地，无日缓存（同上） |
| newReleases | 6 | 骨架 | 失败行+重试 | 失败行+重试 | 内容+提示 | 本地日 |
| kuwoHot | 7 | 骨架 | 失败行+重试 | 失败行+重试 | 内容+提示 | 本地日 |
| neteaseHot | 8（S2） | 骨架 | 失败行+重试 | 失败行+重试 | 内容+提示 | 本地日 |
| bilibiliChart | 9（S2） | 隐藏 | 隐藏 | 隐藏 | 内容+提示 | 本地日（D-14） |
| playlistSquare | 10 | 骨架 | 失败行+重试 | 失败行+重试 | 内容+提示 | 本地日 |

- `DiscoverSectionRuntime`：`.loading` / `.loaded(isEmpty:)` / `.stale(isEmpty:)` / `.failed(AppFailure)`；`DiscoverDisplayPolicy.display(runtime:rule:) -> DiscoverSectionDisplay`。**stale（有旧内容失败）对全部 section 统一 = 内容 + `discoverStaleNotice` 提示**（FR-HOME-004）；个性化 section 的本地 loader 恒返回 `.success`，线上不出现 `.stale`/`.failed`，空则隐藏。
- `DiscoverSectionDisplay`：`.skeleton` / `.content(notice: String?)` / `.failure(reason: String)` / `.hidden`；`reason`/`notice` 只来自 `FailureCopy`（新增 `discoverEmpty`、`discoverStaleNotice`、`discoverRetry`? 重试复用 `FailureCopy.retry`）。
- 引擎把自身状态映射为 runtime 再套策略；Feature 层只渲染 `DiscoverSectionDisplay`（Home 层禁止 `isEmpty`/`.hidden`/`.stale`/`.failed` 判定与 `DiscoverDisplayPolicy`/`DiscoverPolicies` 调用 → G22 R3）。
- 引擎快照同时给 `sections`（全部 loader，按 D-09 序；测试/诊断用）与 `visibleSections`（过滤 `.hidden`；Feature 只用它）。未实现的 section 没有 loader → 不出现在 `sections`/`visibleSections` 里（不占位）。
- 本页搜索：`DiscoverListSearchPolicy.matches(track:query:)`（JZCore，复用 `IdentityEngine.identityKey` 做包含匹配；不另造相似度口径）。

### 2.4 引擎行为（`JZDomain/Discover/DiscoverFeedEngine.swift`）

- 并发：最多 4 路（分批/信号量）；单块失败不影响其他块；每块完成即更新并 `yield` 快照（`updates()` 流）。
- 构造：`DiscoverFeedEngine(loaders:primed:now:calendar:)`；`DiscoverSectionLoader.load(Bool)` 的 `force` 用于下拉/重试绕过当日缓存。`nonisolated static func initialSnapshot(loaderIDs:primed:) -> DiscoverFeedSnapshot` 供 `AppContainer` 首帧同步取初值（缓存命中直接有内容、未命中按策略出骨架/隐藏；绝不闪错的骨架）；`DiscoverModel.init(engine:initial:)` 用它在首帧渲染。
- `loadIfNeeded()`：对每个 loader：本地 section 若已有内容则保留并刷新（无内容则加载）；远程 section 若 `cachedDay == today` 跳过（**零请求**）；否则加载（有旧内容时保留内容，失败→`.stale`；无内容失败→`.failed`）；`attemptedDay` 记为 today。
- `refreshAll()`：强制重取全部 loader（远程 `force=true`，本地重读）；期间不清空、不切骨架；失败→有内容 `.stale`、无内容 `.failed`；成功写缓存并 `cachedDay=today`。
- `retry(id)`：单块强制重取，语义同 refresh 单块。
- `handleForeground()`：本地 section 重读；远程 section 若 `cachedDay == today` 或 `attemptedDay == today` → 跳过；否则加载（跨日/未尝试时再取）。
- 「当天只取一次」：自动取数每个远程 section 每天最多一次（成功缓存或失败尝试都算）；手动下拉/重试不受限。

### 2.5 图片管线（`JZCore/Policies/ImagePolicies.swift`、`JZPlatform/RemoteImageLoaderLive.swift`、`JZUI/RemoteImage.swift`）

- `ImagePolicy`：`upgradedURLString(_:)`（`http://` → `https://`；`img1.kwcdn.kuwo.cn` → `img1.kuwo.cn`；空/非法 → nil）；`cacheKey(for:)`（MD5）；`maxBytes`（单图上限）；`isImageData/isCacheable` 魔数校验（拒绝 HTML/JSON/空体/过大）。
- `RemoteImageLoading`（JZCore）：`func load(urlString: String, maxPixel: Int) async -> ImageLoadResult`；`ImageLoadResult = .data(Data) | .failed(AppFailure)`。
- `RemoteImageLoaderLive`（JZPlatform，actor）：内存缓存（NSCache/字典有上限）+ 磁盘缓存 `Library/Caches/Images/<md5>` + 单飞去重（同 URL 并发只发 1 请求，`TimeBudget.image` 超时）+ 失败不缓存；用注入的 `HTTPTransport`；失败返回 `.failed`。
- `RemoteImage`（JZUI）：`RemoteImage(urlString: String?, identifier: String? = nil, contentMode: .fill)`；读环境 `remoteImageLoader`（`maxPixel` 只保留在加载端口，解码缩图留 S2 接 Banner 前评估）；loading→占位（`Palette.surface` + 音符/无图符号，不闪白）；成功显示；失败显示占位（不崩、不重试循环）；不在视图里拼 URL/开网络/读文件；`import UIKit // gate-g02-ok 仅用于把已下载图片字节解码为 UIImage 显示`（唯一例外，注释写明理由）。
- 注入：`AppContainer.imageLoader` → `JZMusicApp` 在根层 `.environment(\.remoteImageLoader, container.imageLoader)`；`RootShellView` 不动。
- 尺寸：`maxPixel` 用于限制解码尺寸（Banner 1400 等，见 `ImagePolicy`）。

### 2.6 解析与列表规则（`JZDomain/Discover/Parsing/*`、`DiscoverRules.swift`）

- 酷我热歌：`musiclist[]` → `id/name/artist/album/song_duration`（`duration` 兜底）；**保留全部行、原序**（不过 Junk）；`pub` 存 `publishedDate`；`musiclist` 空/非数组/HTTP 非 2xx → failure；`code` 字段若存在须 200（`ksong.s` 无 code，按 `musiclist` 判空）。
- 酷我歌单/新歌/详情：`code == 200`；`data.musicList[]` → `rid/name/artist/album/duration/songTimeMinutes/pic/releaseDate`；时长 `mm:ss` 优先规则（`|秒 - mm:ss| > 5` 取 mm:ss，`秒<=0` 取 mm:ss）；`pic` 升 https；新歌 `ordered` 稳定排序（去重按 TrackID、同日保原序、缺日期最后）；歌单详情保持接口顺序、`totalSongCount = data.total`、`playCount = data.listencnt`、`creator = data.userName`、`coverURL = data.img`。
- 酷我广场：`code == 200`；`data.data[]` → `id/name/img|img1/uname/total/listencnt`；`total = data.total`；https 封面；空 → failure。
- 酷我歌手目录：`code == 200`；`data.artistList[]` → `id/name/pic300|pic|pic120/aartist/artistFans/musicNum/albumNum`；`total = data.total`；`category` 映射（0/11/13/12/4/5/6），字母 `A…Z`；`https` 头像。
- 酷我歌手歌曲：`code == 200`；`data.list[]` → `rid/name/artist/album/duration/songTimeMinutes/pic|albumpic`；`total = data.total`；保持接口顺序；https 封面。
- 分页规则：广场 `SquareMerge`（按 id 去重合并、`hasMore = loaded < total`、同页不重发、失败允许重试）；歌手目录 `ArtistPaging`（按 id 去重追加、`addedNothing` 收敛 total、`hasMore`、进度文案）；歌手页 `ArtistPaging`（同，按 TrackID）。
- 搜索保持官方 rank：榜单/新歌等页面在模型里保存 `TrackID -> 官方序号`，本页搜索只过滤显示，行 rank 仍显示官方值。
- 队列：全部经 `PlayerModel.play/playAll/shuffleAll`；不新造 `PlayQueue`、不写单曲入口（G16）。

### 2.7 总线与标识（Feature / UI / UI 用例）

- 保留既有标识：`screen.discover`、`search.entry`、`recent.entry`、`tab.*`、`player.*`、`sheet.queue*`、`search.*`、`favorites.*`、`downloads.*`、`settings.*`。发现页首屏必须立即出现 `screen.discover`/`search.entry`（不等网络；`SearchFocusUITests`/`JZMusicHelperUITests` 不带 `JZ_DEMO`）。
- 新增（Home）：`discover.section.<id>`（每块容器）、`discover.failure.<id>`、`discover.retry.<id>`、`discover.skeleton.<id>`、`discover.notice.<id>`、`discover.viewAll.<id>`、`discover.banner.card`（S2）、`discover.artist.card`、`discover.recent.card`、`discover.new.card`、`discover.kuwoHot.row`、`discover.square.card`。
- 新增（详情）：`screen.chart`、`screen.newSongs`、`screen.square`、`screen.playlist`、`screen.artists`、`screen.artist`；`discover.list.search`、`discover.list.locate`、`discover.list.playAll`、`discover.list.shuffle`、`discover.list.noMatch`、`discover.list.count`、`discover.list.notice`、`discover.list.retry`；行：`discover.chart.row`、`discover.newSongs.row`、`discover.playlist.row`、`discover.artist.row`（心形 `discover.<kind>.row.favorite`）；广场：`discover.square.sort.hot`、`discover.square.sort.new`、`discover.square.end`、`discover.square.card`；歌手目录：`discover.artists.category.<id>`、`discover.artists.letter.<A|Z|hot>`、`discover.artists.card`、`discover.artists.end`；歌手页：`discover.artist.more`、`discover.artist.progress`。
- 导航：`NavigationStack` + `NavigationLink` push；不用全局 router；搜索入口 `NavigationLink { SearchScreen(...) }` 照占位实现；整页返回后发现页状态保留（模型在 AppContainer 常驻）。
- 深色/浅色：只用 `Palette`/`Typography`/`Spacing`/`Radius`（`DesignTokens.swift` 可新增 `Typography.sectionTitle`/`Typography.subtitle`/`Typography.micro`、`Radius.artwork` 等；G12 白名单）。

### 2.8 测试钩子（仅 `#if DEBUG`；Release 不认）

- `JZ_DEMO=1`：`AppContainer` 用 `DemoDiscoverServing`（`App/DemoDiscover.swift`）替换真实网络源，返回确定性夹具（S1 五个 section + 最近由真实 `RecentPlayRecorder` 产生；夹具歌名用明显演示名，不冒充真实内容）。
- `JZ_DISCOVER_FAIL=kuwoHot`（逗号分隔）：指定 section 的 demo loader 失败；`JZ_DISCOVER_FAIL_ONCE=kuwoHot`：首次失败、重试后成功（验证失败行 + 重试恢复）。
- `JZ_DISCOVER_CACHED=1`：用内存 backing 预置今日缓存 + 挂起 loader（永不返回）→ 验证缓存首帧有内容、无骨架（模型层值来自缓存 prime）。
- `JZ_DISCOVER_SLOW=1`：loader 延迟 1.5s 返回 → 验证刷新中旧内容仍在/不闪骨架。
- 既有 `JZ_DEMO` UI 用例行为不变；`DemoDiscover` 只在 App 调试路径，不进入产品层（G22 R5）。

## 3 文件归属（并行写盘不重叠；S1）

| 线 | 拥有文件 | 包/路径 |
|---|---|---|
| **契约 + 集成（主 Agent，先落）** | `JZCore/Policies/DiscoverPolicies.swift`（`LocalDay`、`DiscoverSectionID`、规则表、`DiscoverDisplayPolicy`、`DiscoverLimits`、`DiscoverSourceIDs`、`DiscoverCopy`、`DiscoverListSearchPolicy`、`DiscoverArtistDirectory`）；`JZDomain/Discover/DiscoverModels.swift`、`DiscoverPorts.swift`；`JZCore/FailureCopy.swift`（新增 discover 文案）；`JZUI/DesignTokens.swift`（新增 section/subtitle tokens）；`JZCoreTests/DiscoverPoliciesTests.swift`（策略表/顺序/本地日/本页搜索/文案）；`App/AppContainer.swift`、`App/JZMusicApp.swift`、`JZFeatures/FeatureFactory.swift`、`JZFeatures/Shell/RootShellView.swift`（替换占位/注入）；`ios-v3/App/DemoDiscover.swift` + `ios-v3/UITests/DiscoverUITests.swift` 的 pbxproj 登记；`project.pbxproj`；`test_baseline.txt`；`docs/**`；`tools/dev/evidence_v3.py`、`device_discover_evidence.py`、场景 JSON、checklist、judge 请求/索引 | — |
| **A 数据源（解析 + 适配器）** | `JZDomain/Discover/Parsing/**`（酷我榜/歌单/广场/歌手解析）；`JZDomain/Discover/DiscoverRules.swift`（latest 排序、SquareMerge、ArtistPaging）；`JZDomain/Discover/Parsing/DiscoverJSON*`（共享 JSON/清洗/时长工具）；`JZNetwork/Discover/DiscoverEndpoints.swift`、`DiscoverAdapters.swift`（酷我 + registry）；测试 `JZDomainTests/DiscoverParsingTests.swift`、`DiscoverRulesTests.swift` + `Fixtures/Discover/*` | JZCoreKit + JZMusicAdapters |
| **B 引擎（缓存 + 仓库 + 状态机）** | `JZDomain/Discover/DiscoverCache.swift`、`DiscoverRepository.swift`、`DiscoverFeedEngine.swift`；测试 `JZDomainTests/DiscoverCacheTests.swift`、`DiscoverFeedEngineTests.swift`、`DiscoverRepositoryTests.swift` | JZCoreKit |
| **C 图片管线** | `JZCore/Policies/ImagePolicies.swift`（含 `RemoteImageLoading` 协议、`ImageLoadResult`、`ImagePolicy`）；`JZPlatform/RemoteImageLoaderLive.swift`；`JZUI/RemoteImage.swift`；测试 `JZCoreTests/ImagePolicyTests.swift` | JZCoreKit + JZMusicAdapters + JZMusicUI |
| **D 闸 G22** | `tools/gates/g22_discover_second_source.py` + `_test.py`；`tools/gates/run_all.py`（GATES/TESTS 加 G22）；`tools/gates/README.md`（G22 段） | — |
| **E 发现主屏 UI** | `JZFeatures/Discover/Home/**`（`DiscoverScreen.swift`、`DiscoverModel.swift`、`DiscoverCards.swift`、`DiscoverSectionViews.swift`、`DiscoverSkeletons.swift`、`DiscoverFailureRow.swift`） | JZMusicUI |
| **F 详情页 + 共享列表** | `JZFeatures/Discover/Shared/**`（`DiscoverListScaffold.swift`、`DiscoverSearchState.swift`、`DiscoverListFooter.swift` 等）；`JZFeatures/Discover/Detail/**`（`ChartSongsScreen.swift`、`NewSongsScreen.swift`、`PlaylistSquareScreen.swift`、`PlaylistDetailScreen.swift`、`ArtistDirectoryScreen.swift`、`ArtistDetailScreen.swift` 及各自 Model）；`JZFeatures/Library/SongRow.swift`（可选 `rank`/`artworkURL` 扩展，默认保持既有行为） | JZMusicUI |
| **G Demo 源 + UI 用例** | `ios-v3/App/DemoDiscover.swift`（`#if DEBUG` 夹具源 + 场景环境变量解析）；`ios-v3/UITests/DiscoverUITests.swift`；与主 Agent 约定 pbxproj 登记（主 Agent 执行） | App + UITests |

**共享文件纪律**：`DiscoverPolicies.swift`/`DiscoverModels.swift`/`DiscoverPorts.swift`/`FailureCopy.swift`/`DesignTokens.swift`/`AppContainer.swift`/`FeatureFactory.swift`/`RootShellView.swift`/`JZMusicApp.swift`/`project.pbxproj`/`test_baseline.txt`/`docs/**` 只有主 Agent 写；其他线需要改契约先告知主 Agent。`SongRow.swift` 只 F 线写；E 线不写。F 线的共享组件命名/签名先落，E 线按需引用（或 E 线自持 Home 专用卡片，避免交叉依赖）。解析/规则只 A 线写；仓库/引擎只 B 线写；图片只 C 线写；G22 只 D 线写。

## 4 风险与缺口

| # | 风险/缺口 | 处置 |
|---|---|---|
| 1 | **IMP/我的歌单未排片**：FR-HOME-012「导入后出现」无法在 M6 验；S1/S2 只验隐藏态 | 登记 S 级缺口；不在 Discover 层读迁移文件/造假 store；IMP 另立片后接模块与详情（可复用 S2 接口） |
| 2 | **网易/Banner/B 站/网易歌单留 S2**：FR-HOME-001 完整 10 模块在 S2 才收口 | S1 判据按已实现 6 模块相对顺序；S2 判据 §1.1 负责全量；A.2「歌单广场网易/关闭网易行」S2 落地 |
| 3 | **图片管线是 S1 新增前置**：`JZPlatform`/`JZUI` 无测试 target，图片解码/缓存主要靠真机/模拟器观察 + 策略单测 | 策略单测（JZCore）+ 真机封面/头像/歌单图/坏图占位；失败占位不崩；不加 `AsyncImage` |
| 4 | **UI 只能在 macOS CI 编译**（本地 WSL 只能 `swift test` JZCoreKit + `swiftc -parse` 语法检查） | 契约先落、UI 按现有文件风格写；落码后先 WSL 语法检查 + 人工互审；CI 第一次失败按日志修，重跑 |
| 5 | **酷我接口真实返回与旧文档漂移**（字段/空/风控）：S1 未联网复核；parser 夹具来自旧版 SelfTest 真实样本 | 真机走查核对真实数据；失败行/空判失败兜底；不造假；若字段漂移，按真机响应修 parser 并重跑本机/UI/真机受影响轮次 |
| 6 | **浅色 accent 青绿 vs 旧设计朱砂**（M5 已交付现状） | 本轮不改全局令牌；登记；建议单独立项改回朱砂 + 全 App 浅色回归 |
| 7 | **播放页/MiniPlayer 封面仍占位**（`CoverPane`/`MiniPlayerBar` 未接图片管线） | S1 不改；S2 接 B 站封面身份时把播放页封面接 `RemoteImage` 并回归；登记缺口 |
| 8 | **旧版能力不继承**：网易新歌补位、Junk 过滤、酷我种子兜底、pub/10 分钟探测、搜索歌手、`rid_pic`、`DiscoverCatalog` | 已逐条在 §0.1 登记理由；FR-TRACE 缺口/备注写明；裁判请求点名 |
| 9 | **真机断网/跨天/单源失败取证** | 断网：用无外网 Wi-Fi 或机主配合切飞行模式（HID 限制）；跨天：优先用改缓存 day 注入（只读拉取→改 day→用 `device_push_import.py` 类工具写回或临时场景）+ 记录步骤/前后快照，不改系统日期；单源失败用模拟器 + 真机整机断网，诚实登记 |
| 10 | **时间顺序/证据链**：先 commit 代码 → CI + 真机 → 生成 manifest；证据提交在代码之后用 `--code-sha` 对齐 | 按 M5 模板；独立 `evidence/v3-M6/` round；不混旧图；裁判请求逐条列 manifest 字段预期 |
| 11 | **S1-9 到底文案「没有更多了」真机不可达**：酷我「最新」total 9095、30 张/页 ≈ 304 页 | 真机 D8 验「滚动 10 次后出现新行」+ 截图；到底文案由模拟器夹具 `testSquareSwitchSortAndLoadToEnd`（total=75）与分页单测覆盖；走查清单 §3 / 判决点名 |
| 12 | **S1-10 判据笔误「更新时间」**：需求 FR-HOME-010 只要求热门/最新、按页加载、到底提示；契约 `KuwoPlaylistDetail` 无更新时间字段、界面不显示 | 判据按唯一源（需求）更正为头图/名称/创建者/总曲数/播放量/已载入说明；不新增字段、不改需求 |

## 5 真机走查发现（落码/走查后回填）

- **HTTP 缓存第二源（2026-12-15，D1 重录排查）**：真机 `Library/Caches/com.jz.musichelper/Cache.db` 会把酷我接口响应/图片存进 URLCache（`ksong.s`、`artistInfo` 等，`Date` 与缓存文件同秒），造成「清掉 Discover/Images 后断网仍出旧内容」。`URLSessionHTTPClient` 改为 ephemeral + `urlCache=nil` + 请求 `reloadIgnoringLocalCacheData`（结构性修复：发现页数据只剩 `Library/Caches/Discover` 与 `Images` 两个缓存源）。**首轮真机包 f5837e5d 不含该改动** → 该改动提交并出新包后，D1–D11 与 CLEANUP 全部用新包重跑，最终证据只取新包轮次（首轮保留作历史，不作数）。
- **首轮走查包 CI run 55 失败**：`DiscoverUITests.testOfflineShowsFailureRowsAndNoFakeRows` 把本地「最近播放」卡片里的 `Demo 新歌 001` 误判为假数据；断言改为「全屏命中数 − 最近播放 section 子树命中数」（只排除本机最近播放，D-15）。未改 App 行为。
- **D8 场景按真机实测修订（首轮 21/27 全是脚本/判据问题）**：①「没有更多了」真机不可达（§4-11）；② 本页搜索 `zzz` 实际匹配 2 首（匹配歌手/专辑字段），改 `zzzx`；③ 无匹配态的「清除搜索」按钮被键盘/迷你条遮住，且键盘未收起时后续点 (0.30,0.84) 会敲到键盘 → 场景改为先「播放全部 → 队列」，最后再做本页搜索（`zzzx` 断言 `没有匹配` + `共 0 首`）。
- **离线轮手动操作要点**：开飞行模式后等 10 秒再开 App（首轮 13:43 切飞行 3 秒后开 App，无线电未断干净，内容其实联网取得）；录屏前不要在线打开 App；见走查清单顶部。
- **歌手页每页实际 20 首**：酷我 `artistMusic` 请求 `rn=50`，真机实测每页返回 20 首（林俊杰：已显示 20/1223 → 显示更多 → 40/1223）；需求 FR-HOME-011 只要求分页加载，计划「50/页」是请求值（S1-12/D8 已注）。另：A–Z 字母胶囊 OCR 不可读，D9 脚本改为横滑到底后坐标点选 `Z`；Z 列表 30 个名字全是拼音 Z 首字母（周/张/郑/卓/甄/曾等）+ `Zyboy忠宇`，截图见 Z 橙色高亮。
- **走查期间勿扰**：15:17 演练时一条 10086 短信横幅盖住队列顶部「来自歌单」，造成一次 OCR 误判；真机轮次前请开勿扰/专注并临时关闭通知横幅（走查清单顶部已写）。
- **最终试跑（被验包 6f5251e4 / CI run #56）**：CI 四 job 全绿（simulator 53 tests 0 failures，含修复后的 `testOfflineShowsFailureRowsAndNoFakeRows`）；真机 D1–D11 + CLEANUP 共 16 轮全 PASS（D1/D3B/D4B/D5 离线为机主飞行模式录屏 + `discover_manual_verify.py` 抽帧 OCR）；证据 `evidence/v3-M6/manifest.json` 全部 criteria ok（device/discover checks 全 true、436 张截图）；索引 `evidence/v3-M6/S1-EVIDENCE-INDEX.md`；独立裁判 `evidence/v3-M6/judge-s1.md`。
- **手动轮 manifest**：`discover_manual_verify.py` 增加 `--manifest-json/--case`，把 expect/forbid 结果写成 mtc_runner 同结构 `manifest.json`（`manual.video` / `manual.expect:*` / `manual.forbid:*`）：D1 14 条、D3B 6 条、D4B 5 条、D5 离线 5 条。
- **播放后 `Cache.db` 的来源**：D2 快照 `url_cache.exists=false`；D6–D9 播放后 `Cache.db` 再出现，内容只有 `NowPlayingCenter` 用 `URLSession.shared` 取到的 3 条专辑封面（`notes/cache-db-after-playback.txt`），**不含发现接口响应**。属播放子系统（不在 M6-S1 范围），登记后续统一。
- **自动补搜污染搜索历史（M2/M3 遗留，非本片判据）**：`SearchRescue` 复用带 `history` 的 `SearchEngine`，播放取流兜底时 `SearchEngine.search` 把「歌名 歌手」写进搜索历史（本轮 16:30:45「如愿 王菲」；`notes/auto-rescue-search-history.txt`）。D10 前在设置清空搜索历史，D10 后搜索历史只剩 'love' 1 条，CLEANUP 后 0。**本轮不改代码**（改了要重新出包+全部重跑）；建议后续片结构解：自动补搜不得写用户历史（SearchEngine 注入不带 history 的实例或 search 加 recordHistory 参数）并补单测。
- **D9 细节**：字母胶囊 OCR 不可读；脚本横滑字母行 6 次到底后坐标点选 Z（截图橙色高亮）；`z-prefix-check.json` 用 pypinyin 核对 30 个名字全是拼音 Z（含姓氏「曾」= zeng）或 `Zyboy忠宇`；「显示更多」放在热门歌手页（林俊杰 1223 首，20→40）验证，Z 歌手页只验进页（避免遇到歌少的 Z 歌手）。
- **D10 细节**：全局搜索用 HID `type love` 注入（中文拼音键盘逐键点会因候选条/动画丢键）；提交按钮小字靠 `mtc_runner.tap_text` 对带 `region` 的步骤改为区域放大 OCR 才能稳定找到。
- **D5 跨天**：4 个 section 的 `day` 改为 `2026-12-14`（payload/savedAt 不变）；离线后 day/sha 保持（离线录屏 OCR 命中提示+旧内容）、在线重取后回 `2026-12-15` 且 savedAt/sha 全变、提示消失。

# v3-M6 施工计划：发现页

> **片 1（发现页内核 + 酷我/本地纵切 + 最小图片管线）状态（2026-12-15）**：**PASS** —— 被验代码 `6f5251e4`（CI run #56 四 job 全绿、53 条 UI 0 失败）；本机判据全过（18 闸 + 18 考试 + 673 tests 0 失败）；真机 D1–D11 + CLEANUP 16 轮全 PASS（`evidence/v3-M6/manifest.json` criteria 全 ok、device/discover 39 项 checks 全 true）；独立裁判 PASS（`evidence/v3-M6/judge-s1.md`，MUST_FIX 无）；证据索引 `evidence/v3-M6/S1-EVIDENCE-INDEX.md`。判据见 §1、契约见 §2、写盘归属见 §3；诚实缺口/发现见 §4/§5 与 FR-TRACE M6 段。
> **片 2（Banner/网易/B 站/我的歌单 + 10 模块收口）状态（2026-12-16）**：**PASS（真机 + 证据 + 独立裁判）**——被验代码 `71e212c8`（= `c384d56f` + pbxproj 修复 `003cd408` + CI #58 修复 `cd4b2e7f` + CI #59 用例/artifact 修复 `71e212c8`）；本机 `verify.sh` 全绿（**19 闸 + 19 考试**、790 tests/0 失败、pbxproj 95 对象）；**CI run #60（`49561339968`）四 job 全绿**（`v3-uitest.log` **74 tests / 0 failures / 0 skipped**；`DiscoverUITests` 37 条）；G23 变异演练 M1–M5 红证（`evidence/v3-M6/g23-identity-drill.log`，HEAD=`71e212c8`）；**真机 D12–D18 + D15a/D15b + 可选 D15c/D15d + cleanup/post 全 PASS**（`evidence/v3-M6/manifest.json` `device/discover-s2` **77 checks 全 true**、`optional_rounds.skipped=["d16b"]`；S1 `device/discover` 39 checks 仍 true）；证据索引 `evidence/v3-M6/S2-EVIDENCE-INDEX.md`；独立裁判 `evidence/v3-M6/judge-s2.md` **PASS，MUST_FIX 无**（裁判指出 4 处纯文档措辞已修，见索引 §7）。判据见 §1.1、口径见 §0.2、归属见 §3.1、真机发现见 §5.1 与 `v3-M6-S2-device-checklist.md` §8、历史停止线见 §6。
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

### 0.2 S2 口径裁决（2026-12-15 定稿；全部以需求原文为第一依据，冲突显式登记）

| # | 事项 | 本计划口径 | 依据 / 登记 |
|---|---|---|---|
| E1 | Banner 来源与显隐 | 真实网易首页块 `/api/homepage/block/page` → `HOMEPAGE_BANNER`；**只收有图 + 歌单目标（`targetType==1000` 且 `targetId` 非空）**；标题取 `typeTitle ?? mainTitle` 走 `DiscoverCopy.neteaseBannerCaption`；空/失败/无可用项 → 隐藏（无假文案、无占位）；有旧内容刷新失败 → 旧 Banner + `discoverStaleNotice` 提示；落地：Banner 图走 `RemoteImage`，`BannerRules.maxPixel=1400`、4s 自动轮播（>1 张；Reduce Motion 不自动位移）；点卡只去「网易歌单详情」 | FR-HOME-001/002/003/014；旧 `DiscoverBanner.swift`/`BannerRules.swift`/`DISCOVER §2.1`；B-09 沿用"网络失败不露假图"；失败行规格：Banner 是可选编辑内容，无缓存失败隐藏（策略表 `.banner` 已定） |
| E2 | 网易热歌榜 | 单源 `id=3778678`；`/api/v3/playlist/detail?id=3778678&n=100`，v3 失败/空回退 v1 `/api/playlist/detail?id=3778678`；解析 `playlist.tracks[]`（`artists|ar`、`album|al`、`duration|dt` 毫秒→秒、`album.picUrl`）；**不过 Junk、不重排、不删行**（D4 同口径）；rank=原序下标+1；空/坏/非 2xx → failure；模块 21 / 整页 100 **共用 `section-neteaseHot` 一份 100 首日缓存**；来源 meta「共 N 首 · 网易官方榜 · 每日更新」；点行队列=当前可见整列 | FR-HOME-003/005/006/007/014；旧 `NeteaseDiscover.swift`；D4 |
| E3 | 网易歌单 / 歌单广场来源 | ① 首页「歌单广场」模块在酷我卡片下方增加**网易歌单子行**：`/api/playlist/list?cat=全部&limit=30&offset=0` 前 8 张卡；独立 sub-row 状态（骨架/失败行含重试+关闭/旧内容+提示）；**关闭只作用于失败行（`.failed` 或空数据失败行）、仅本次会话、不持久化、不影响酷我卡片与广场网易来源**；子行渲染为歌单广场 section 之后的**平行块**（酷我内容/骨架/失败时都渲染，`FAIL=all` 时子行失败行也出现；沿用旧版「酷我失败仍露网易行」）；② 歌单广场整页来源 chips「酷我/网易」：酷我时显示排序 chips（热门/最新，原样）；网易时**隐藏排序 chips**（旧版行为）、3 列 30 张卡、无分页（网易只一页；底部 `已显示 30 张 · 网易歌单` = `DiscoverCopy.squareNeteaseShown`，不声称「没有更多了」；酷我保持「没有更多了」）、失败行+重试、点卡进网易歌单详情；③ 网易歌单详情：`playlist/detail`（v3→v1 回退，同 E2），≤100 首、头图/名称/创建者/首数、播放全部/随机/本页搜索/定位/心形、失败+重试、下拉刷新、本地日缓存；详情行**不显示 rank**（对齐酷我详情）；`creator` 有则显示、`playCount > 0` 才显示、`totalSongCount > 已载入` 才显示「已载入 N / 共 M 首」；④ 首页子行与广场网易来源**共用同一请求/缓存** `square-netease-p1.json`（一次成功两份可用；失败各自重试互不影响展示）；⑤ 网易列表复用 `PlaylistSummary`（`creator=""`、`playCount=0`、`songCount=0` 哨兵；卡片只显示 `N 首`/`网易歌单`，不显示 0 播放/空创建者，不伪造 total）；解析：`artists` 按 `ar/artists` 逐项保留（不劈 `A&B`）、时长精确 `/1000`、`playCount`/`updateTime` 有则解析 | FR-HOME-010/014；A.2 L1152/L1166；旧 `PlaylistSquareView`/`NeteasePlaylistView`/`DiscoverView.neteasePlaylistRow`；C6/G3 拍板：A 纳入 |
| E4 | B 站数据与默认榜 | `all_period?list_type=1|3&web_location=333.934` + `music_list?list_id=&web_location=333.934`；**默认热歌榜（list_type=1，全站音乐榜）= 旧线上代码**；设计稿"默认二创"未批准，登记不改；整页实际条数按接口**全量不截断**（全站 20 / 二创 30）；模块 = 全站榜最新期前 21（实际 20）；**不 ±1/不奇偶/不写死 list_id**；期数副标题「第N期 · 每周X更新」由最新期 `publish_time` 推导（固定东八区，避免 CI 时区漂移；`BiliChartPage.previousPublishedAt` 由仓库从 `all_period` 相邻项填；两期间隔 7±1 天 → 每周；否则/单期退化为「第N期 · M月D日更新」）；往期按 `all_period` 年份 key 分组（降序）、当前期打勾；`music_list` 按 `list_id` 缓存（同日不重复取；`force` 同 listID 也重取）；`all_period` 本地日缓存；跨日/下拉强制刷新后查询新期，**新期上线自动换**；主屏无缓存失败隐藏（D-14，无额外入口）；有旧内容刷新失败 → 旧块+`discoverStaleNotice` 提示（FR-HOME-004 优先；不露失败行）；整页失败态+重试、空 chart 也按失败态+重试（`bili-chart-empty`）；下拉刷新强制绕过；热度显示 `heat`（复用 `shortCount` → `6.4万热`/`9999热`），榜行素材**只取 `mv_cover`**（http→https；`creation_cover` 是二创视频封面，不兜底；空→nil 占位）；整页/切榜/切期/刷新失败保留旧内容+提示 | FR-HOME-006/009/002/014；D-09/D-13/D-14；BILI-REQ §3；BILI-REPORT §4–§9；旧 `BiliChart.swift`/`BiliChartFeed.swift` |
| E5 | **B 站展示身份与取流种子（S2 核心结构）** | ① 不新增 `MusicPlatform.bilibili`；B 站榜行在队列/收藏/最近/下载里用**合成行身份** `DisplayedTrack`（唯一构造点 `JZDomain/Discover/BiliSeedRules.swift` 的 `BiliRowRules.track(from:)`）：`id = TrackID(platform: "bilibili", raw: music_id)`、`platform = .local`（仅表示"非四平台直连身份"；展示来源由 `track.isBilibiliChartRow` 判「B站」）、`artists = [singer 原串]`（`artistLine` 与榜单行逐字一致；身份匹配仍走 `IdentityEngine.singerTokens` 拆分）、`duration = 0`（`creation_duration` 是视频时长，不能当歌长）、`title/album/coverURL` 原样（cover 升 https）；② 队列 = 当前可见**整列**（含未解析行，不丢行），当前项=点中行；③ 解析只用于取流：`PlaybackTarget(display:seed:)` 的 seed 由 `TrackSeedProviding` 解析（`BilibiliSeedResolver`：复用 `SearchEngine` + `IdentityEngine`/`BiliSeedPolicies`，版本闸/歌手/歌名证据，B 站无时长不做时长闸；查询变体最多 4 条、累积候选 + 完美早停、每条查询与子预算 `TimeBudget.externalSeedResolve`（4s，从 8s 首播预算切出）竞速；**不写搜索历史**；**seed 取候选身份**（platform/id/title/artists/album/duration/cover 取通过闸的候选；展示仍取行）；缓存只存 seed、按行身份 key（`musicID|title|singer|album`）、单飞、失败不缓存、上限 400、进程内不落盘；**本地/缓存早退**：已下载/已缓存 B 站行断网也能播；展示字段永不从解析结果回写（结构上解析器拿不到展示字段的写入口 + G23 闸）；④ 播放页/MiniPlayer/队列/收藏/最近/下载展示全部取行快照（`CoverPane`/`MiniPlayerBar` 封面接 `RemoteImage(row.coverURL)`，保留 `player.cover` 标识）；解析失败：用户点播停在当前首显示 `FailureCopy`「没搜到这首歌的原曲，稍后再试」、行仍在列表/队列（自动续播按 reducer 跳过规则，连跳上限归既有策略）；⑤ 下载走同一 seed（`DownloadEngine` 注入）；B 站行下载记录 `Track.platform` 用 `id.platform`（"bilibili"）保证本地回放定位；下载验真时长 0 缺口登记；⑥ **歌词=缺口**：不接 `PlayerModel`（G23 R2e 保持绿）；B 站行仅 Lrclib 名字源可能命中、官方/逐字词跳过、首载时长 0 不对齐 → FR-TRACE 登记；⑦ 真机逐字段/封面比对（历史「雨爱」样例）：行 vs 播放页/队列/MiniPlayer；⑧ 闸 G23「B站展示身份」（19 闸 + 19 考试）+ 本机变异演练红证 | FR-HOME-009/007/006；NFR-ARCH-004；旧 `BiliSongResolver.displayIdentity` 语义；`work/m6-s2-bili-identity.md` |
| E6 | 我的歌单 | M6 不读迁移文件/不建只读假 store；无 IMP → 恒隐藏（不占位、无标题）；`FR-HOME-012`「导入后出现」登记 S 级缺口（IMP 另立片）；10 模块收口按「搜索 + 9 数据 section（我的歌单按策略隐藏）、D-09 顺序」验收 | FR-HOME-012/D-15；D7 |
| E7 | 自动补搜不写用户搜索历史（M2/M3 遗留） | `SearchRequest.recordHistory: Bool = true`；`SearchEngine` 只在 true 时写历史；`SearchRescue`、B 站 seed 解析、`MetadataMatchingLive` 自动补全传 `false`；UI 搜索默认 true；补单测；真机快照验证播放/解析后 `search_history` 不增长 | S1 §5 发现 #4；本轮结构修 |
| E8 | 网易新歌补位最新单曲 | 不继承（D2 不变）；S2 不补 | FR-HOME-008；D2 |

### 1.1 S2 退出判据（**定稿** 2026-12-15）

> 判据类型：**L** = JZCoreKit 单测；**G** = 静态闸/考试；**U** = 模拟器 XCUITest（离线 demo，确定性）；**D** = 必须真机。
> S2 终点 = **真机前停止线**（§6）：L/G/U 与 CI 四 job 全绿 + 代码提交推送 + 真机清单/场景就绪；**D 轮次、证据包、独立裁判在机主接手机后由下一段会话完成**（判据保留在本表，不因本轮未跑而改口径）。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| **S2-1** | Banner：真实网易首页图/标题/歌单目标；`BannerRules` 过滤（有图 + `targetType==1000` + `targetId` 非空）+ 标题清洗；4s 自动轮播（>1 张；单张不轮播；Reduce Motion 不自动位移）；点卡→网易歌单详情；空/失败隐藏、无假文案；有旧内容刷新失败→旧 Banner+提示；本地日缓存 | L：`NeteaseDiscoverParsingTests`（Banner 过滤/标题/空）、`BannerRulesTests`（±轮播/nextIndex/usable/caption/自动）、`DiscoverRepositoryTests`（banner 日缓存/空不写）、`DiscoverFeedEngineTests`（空/失败→hidden、stale→content+notice）；U：Banner 真图/点卡进网易歌单、失败隐藏；G22；D：D12/D16 | HOME-001/002/003/014 |
| **S2-2** | 网易热歌榜：模块 21 / 整页 100、官方序/rank、不重排不删行；v3→v1 回退；失败行+重试；本地日缓存（模块与整页共用 100 首）；来源 meta 真实；点行队列=21/100；本页搜索保持官方 rank；整页定位/播放全部/随机/心形 | L：`NeteaseDiscoverParsingTests`（保序/不删非原唱/rank/毫秒/回退/空/坏包）、`DiscoverRepositoryTests`（共用缓存/日缓存/失败不写）、`DiscoverFeedEngineTests`（失败行/stale）；U：网易热歌模块顺序/点行队列/整页/本页搜索；D：D13 | HOME-003/005/006/007/014 |
| **S2-3** | 网易歌单子行（8 卡、骨架、失败行+重试+关闭仅失败行/本次会话/不持久化/不影响酷我与广场网易来源、stale 提示）；广场来源 chips 酷我/网易（网易隐藏排序 chips、30 卡 3 列、失败+重试、点卡进详情）；网易歌单详情（≤100、头图/名称/创建者/首数、播放全部/随机/本页搜索/定位/心形、失败+重试、下拉刷新、本地日缓存、与酷我/广场共用 `playlist/detail` 解析口径） | L：`NeteaseDiscoverParsingTests`（列表/详情/边界）、`DiscoverRepositoryTests`（`square-netease-p1` 日缓存/`netease-playlist-<id>` 日缓存/共享）、`DiscoverFeedEngineTests`（子行成功/失败/关闭会话内/刷新/重试/首帧 prime）、`DiscoverPoliciesTests`（子行策略表）；U：网易子行成功/失败关闭+重试、广场来源切换+网易 30 卡+点卡详情、详情动作；D：D13/D17 | HOME-010/014；A.2 L1152/L1166 |
| **S2-4** | B 站榜模块：无缓存失败整块隐藏（D-14）；有旧内容刷新失败→旧块+提示；期数副标题（东八区推导，不写死）；官方 rank；全站榜前 21（实际 20）；本地日缓存；不造假 | L：`BiliChartParsingTests`（all_period 年份/排序/期数、music_list rank/heat/https/空/坏）、`DiscoverFeedEngineTests`（无失败隐藏/有旧内容 stale/顺序）、`DiscoverRepositoryTests`（日缓存/新旧期自动换/按期缓存）；U：模块出现/无缓存失败隐藏/老缓存刷新失败保留；D：D12/D15 | HOME-002/003/006/009/014；D-14 |
| **S2-5** | B 站整页：热歌榜/二创榜切换（默认热歌榜）、往期期数按年分组+当前打勾+切期、官方 rank、本页搜索、播放全部/随机/定位/心形、失败态+重试、空态、下拉刷新强制绕过缓存、按期缓存、新期自动换 | L：`BiliChartParsingTests`（两榜/往期跨年）、`DiscoverRepositoryTests`（按 listID 缓存/新期/force 绕过/失败保留）、`BiliPeriodRules`（分组/标签/东八区）；U：切榜/往期 sheet/切期/失败重试/搜索/队列；D：D14 | HOME-006/010（B 站）/005 |
| **S2-6** | **B 站展示身份（FR-HOME-009）**：展示身份取榜单行（行/播放页/队列/MiniPlayer/收藏/最近/下载）；解析只用于取流；队列=整列（未解析行不丢）；解析失败保留行并提示；不新增 `MusicPlatform.bilibili`；解析缓存只存 seed、按行身份、失败不缓存、不写搜索历史；下载走同一 seed + 本地回放定位；G23 + 考试 + 变异红证 | L：`BiliSeedPoliciesTests`（查询变体/版本闸/歌手/歌名证据/择优）、`BiliSeedResolverTests`（缓存/单飞/失败不缓存/不写历史/非 B 站透传）、`PlaybackEngineTests`（display 永不回写、seed 注入、解析失败停当前首、自动续播跳过、整列队列）、`DownloadEngineTests`（B 站行走 seed/记录 round-trip/本地定位）、`SearchEngineTests`（recordHistory）、`ShareTextTests`/`SongRow` 来源标签；G：G23 红绿样本 + 考试；U：点 B 站行→播放页 title/artist=行、队列整列；D：D14（行 vs 播放页/队列/MiniPlayer 逐字段+封面） | HOME-009/007 |
| **S2-7** | 我的歌单：无 IMP → 隐藏（不占位、无标题、无引导）；不读迁移文件、不造假；FR-TRACE 记缺口 | L：`DiscoverFeedEngineTests`/`DiscoverPoliciesTests`（无 loader 不出现 + 策略 hidden）；U：发现页无「我的歌单」；D：D17 | HOME-012/D-15 |
| **S2-8** | 10 模块收口：D-09 完整顺序（搜索 + Banner/歌手/最近/我的歌单(隐)/最新/酷我/网易/B 站/广场）；无假模块/占位；`FR-HOME-001~014` 逐条追溯 | L：`DiscoverPoliciesTests.testSectionOrderMatchesD09`、`DiscoverFeedEngineTests.testFullD09OrderWithS2Loaders`；U：10 模块顺序/我的歌单不出现；D：D12/D17 全页；G13 | HOME-001~014 |
| **S2-9** | 跨片回归：S1 全部判据不退化 + 相邻面（搜索/收藏/最近/下载/播放页/设置/五 Tab）+ 深色 + Reduce Motion + 既有 37 条 UI 用例全绿（S1 断言按 S2 新模块口径更新，不削弱） | CI 四 job；`run_all.py` 全绿；`verify.sh` 全绿；U 全量；D：D18 | 全 / NFR-TEST |
| **S2-10** | 断言只增不减、0 skip；静态闸+考试（新增 G23 后闸/考试数同步）；G13 文档追溯；旧线冻结；pbxproj；`test_baseline.txt` 抬高；A-1 演练 | `local-verify.txt`/`gates.txt`/`swift-test.txt`/`test_baseline.txt` | NFR-TEST-002 |
| **S2-11** | 自动补搜不写用户搜索历史（E7）：`SearchRescue`/B 站解析 `recordHistory=false`，UI 搜索仍写；单测 + 真机快照 | L：`SearchEngineTests`（默认写/false 不写）、`SearchRescue`/`BiliSeedResolverTests` 不写；D：D12/D14 快照 `search_history` 不因播放/解析增长 | M2/M3 遗留；S1 §5 #4 |
| **S2-12** | 文档/FR-TRACE/计划/证据索引/缺口登记/真机清单与场景就绪（真机前停止线 §6） | 计划状态行、`FR-TRACE` M6 段、`docs/dev/v3-M6-S2-device-checklist.md`、`tools/dev/scenarios/mtc/M6_DISC_*.json`、`evidence_v3.py`/`device_discover_evidence.py` 更新 | NFR-ARCH-010 |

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

### 3.1 S2 文件归属（并行写盘不重叠；2026-12-15）

| 线 | 拥有文件 | 包/路径 |
|---|---|---|
| **契约 + 集成（主 Agent，先落）** | `JZCore/Policies/DiscoverPolicies.swift`（S2 文案/上限/来源 id/`DiscoverSubRowID`/`DiscoverSubRowRuntime`/`DiscoverSubRowDisplayPolicy`/`isBilibiliChartRow`）；`JZCore/Stream.swift`（`TrackSeedProviding` + `IdentityTrackSeedProvider`）；`JZCore/DisplayedTrack.swift`（如需要）；`JZCore/ShareText.swift`；`JZCore/FailureCopy.swift`；`JZDomain/Discover/DiscoverModels.swift`、`DiscoverPorts.swift`、`DiscoverEndpoints.swift`、`DiscoverRules.swift`（`BannerRules`）、`DiscoverCache.swift`、`DiscoverRepository.swift`、`DiscoverFeedEngine.swift`；`JZDomain/Playback/PlaybackEngine.swift`（seed 注入）；`JZDomain/Download/DownloadEngine.swift`、`DownloadModels.swift`（seed + 记录平台）；`JZDomain/Search/SearchModels.swift`、`SearchEngine.swift`、`JZDomain/Stream/SearchRescue.swift`（recordHistory）；`JZCoreKit/Tests/JZCoreTests/DiscoverPoliciesTests.swift`、`JZCoreTests/ShareTextTests.swift`、`JZDomainTests/Discover*Tests.swift`、`PlaybackEngineTests.swift`、`DownloadEngineTests.swift`、`SearchEngineTests.swift` 等既有测试更新；`ios-v3/App/AppContainer.swift`；`JZFeatures/FeatureFactory.swift`、`Shell/RootShellView.swift`（仅按需）；`JZFeatures/Player/PlayerModel.swift`（B 站歌词 seed 解析，若落地）；`project.pbxproj`；`test_baseline.txt`；`docs/**`；`tools/dev/evidence_v3.py`（与 verify 线协调） | — |
| **A 网易 + Banner 数据层** | `JZDomain/Discover/Parsing/NeteaseDiscoverParser.swift`、`BannerParser.swift`（新）；`JZMusicAdapters/Sources/JZNetwork/Discover/NeteaseDiscoverAdapter.swift`（新）；`JZDomainTests/NeteaseDiscoverParsingTests.swift`、`BannerRulesTests.swift`（新）+ `Fixtures/Discover/` 下网易/Banner 夹具；`work/m6-s2-netease-banner.md`（`DiscoverAdapters.swift` 的注册表由主 Agent 写） | JZCoreKit + JZMusicAdapters |
| **B B 站数据层 + 种子解析** | `JZCore/Policies/BiliSeedPolicies.swift`（新：查询变体/候选闸/择优纯函数）；`JZDomain/Discover/Parsing/BiliChartParser.swift`（新）；`JZDomain/Discover/BiliSeedRules.swift`（新：期数标签/年份分组/行映射）；`JZDomain/Discover/BiliSeedResolver.swift`（新）；`JZMusicAdapters/Sources/JZNetwork/Discover/BiliDiscoverAdapter.swift`（新）；`JZDomainTests/BiliChartParsingTests.swift`、`BiliSeedPoliciesTests.swift`、`BiliSeedResolverTests.swift`（新）+ `Fixtures/Discover/bili_*.json`；`work/m6-s2-bili-identity.md` | JZCoreKit + JZMusicAdapters |
| **C UI + Demo + UI 用例** | `JZFeatures/Discover/**`（Home/Detail/Shared 新增/修改）；`JZFeatures/Library/SongRow.swift`（可选 `sourceLabel`/`trailingText` 默认不变）；`ios-v3/App/DemoDiscover.swift`（S2 夹具/场景/`DemoBiliSeedProvider`）；`ios-v3/UITests/DiscoverUITests.swift`；`work/m6-s2-ui-plan.md` | JZMusicUI + App + UITests |
| **D 闸/证据/真机清单** | `tools/gates/g23_*`（新，或 G22 扩展）+ `_test.py`；`tools/gates/run_all.py`、`README.md`；`tools/dev/device_discover_evidence.py`、`discover_source_snapshot.py`、`discover_manual_verify.py`（按需）；`tools/dev/scenarios/mtc/M6_DISC_*.json`（S2 新增）；`docs/dev/v3-M6-S2-device-checklist.md`；`tools/dev/evidence_v3.py`（与主 Agent 协调：S2 criteria/rounds）；`work/m6-s2-verify-plan.md` | — |

**共享文件纪律（S2）**：上表主 Agent 行的文件只有主 Agent 写；A/B/C 各自只写自己行的文件；需要改共享契约（类型/方法/文案）先回报主 Agent，由主 Agent 落。跨线文件（`DiscoverAdapters.swift`、`DemoDiscover.swift`、`AppContainer.swift`）由主 Agent 在集成阶段收口，C 的 Demo 改动需与主 Agent 契约一致后才能编译（本地 WSL 无法编译 UI/Demo，CI 才是第一道完整编译闸）。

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

### 5.1 S2 发现与落地记录（2026-12-15 真机前；2026-12-16 真机后回填）

- **CI run #57（`c384d56f`）暴露并修掉的一处真坑**：gates/logic 绿；ipa/simulator 红在 `xcodebuild: Unable to read project ... missing semicolon in dictionary on line 78` —— `pbxproj` 里 `path = AppContainer+Discover.swift;` 未加引号，Xcode 旧式 plist 解析器不认 `+`。**结构修**：`003cd408` 把 path 改为 `"AppContainer+Discover.swift"`，并给 `tools/ios/check_pbxproj_v3.py` 新增 `check_unquoted_paths`（未加引号的 `path =` 只允许 `[A-Za-z0-9_./-]`；先红后绿实证：旧行被新检查器判红 → 加引号后 95 对象通过），以后这类错误在本地/CI gates 就红、不再等 Xcode。
- **CI run #58（`003cd408`）**：gates ✅ / logic ✅ / ipa ✅（pbxproj 引号修复生效，device Release 编译+出包闸通过）；**simulator 红** = 65min 上限到点被取消 + 3 条 UI 用例失败（跑完 Discover 37 条 + 其余 17 条，第 54/74 条被取消；Discover 套件实测 42.7min、全量 UI 预估约 60min、job 约 72min）。修复（CI run #59 复跑）：
  1. **`testBilibiliPeriodSheetSwitchesPeriod` 失败（「2026 年」缺失）**：SwiftUI `Text("\(section.year) 年")` 走 `LocalizedStringKey` 的 Int 插值，把 2026 格式化成 `2,026 年` → 年份分组头结构化：`DiscoverCopy.biliPeriodYear(_:)`（文案唯一处 + 单测钉 `2026 年`）+ `BiliPeriodSheet` 改用 `Text(verbatim:)` + 显式 `accessibilityLabel`；UI 用例仍按「2026 年 / 2025 年」断言。
  2. **`testModulesAppearInD09Order` 失败（Failed to get matching snapshot）**：`frameOrderedSections` 先 `.exists` 再取 `.frame`，Banner `TabView` 自动轮播/懒加载刷新树时出现快照竞态 → 改为**一次** `app.snapshot()` 遍历 identifier/frame（不再逐元素查询）。
  3. **`testBilibiliUnresolvedSeedKeepsRowAndMessage` 失败（首行 20s 未出现，紧随上一条失败之后；失败行/页头均为否，疑似前一条带 sheet 失败后的级联/负载抖动）**：首行等待 20→30s，失败信息带失败行/页头/计数诊断；待 run #59 观察是否复现（若复现再查页面实际态）。
  4. **simulator `timeout-minutes` 65→100**（`.github/workflows/ios-v3.yml`；S2 Discover 37 条长页滚动实测 42.7min，65min 不够；100min 覆盖全量 74 条 + 余量）。
- **CI run #59（`cd4b2e7f`）**：gates ✅ / logic ✅ / ipa ✅；simulator 跑完 **74/74 条**（~60min；100min 超时余量足）但 2 条红，均为**用例问题**、产品/数据正常：
  1. `testBilibiliUnresolvedSeedKeepsRowAndMessage`：**用例 identifier 写错** —— B 站**整页**行是 `discover.bili.row`（`BiliChartScreen`），用例误用首页**模块**行的 `discover.bilibili.row`（`DiscoverBilibiliSection`），导致行/队列断言查不到；页面实录（该用例 Screen Recording 逐帧核对）证明热歌 234、20 行、无失败行、行 1 已收藏（前序用例收藏持久化）皆正常。修：三处改 `discover.bili.row` + 注释说明两套 identifier 的分工（`discover.bilibili.*`=首页模块，`discover.bili.*`=整页）。
  2. `testNeteaseSubRowCardsAndDetailActions`：子行 8 卡在树里但第一张卡未滚到可点位置（`hittableElement` 只等不滚；前一条失败后的清理/滚动时机导致）→ 改 `scrollToHittable`（滚到可点再断言）。
  - 另：#58 的两处修复在 #59 验证通过（`testBilibiliPeriodSheetSwitchesPeriod`、`testModulesAppearInD09Order` 转绿；`DiscoverUITests` 35/37 过；其余 7 套 37 条全过）。
  - **artifact 体积治理（#59 实测 549MB）**：`v3-simulator-evidence` 里 xcresult 附件含 2 段失败录屏（14MB/26MB）+ 全量截图，导致 artifact 549MB、不可能入库/难下载。改为：导出 step 选 **player-cover/player-lyrics + 16 张 S2 关键发现页截图**（`evidence-v3-shots/discover/<slug>.png`，`sips` 压到长边 1400px）；导出后删 `evidence-v3-shots/xc`；上传不再含 `*.xcresult`。artifact 预期降至数 MB；证据 `simulator/` 只留日志+关键截图（S1 的旧 xcresult 可从 `905501bd` 取）。
- **CI run #60（`71e212c8`，最终被验代码）**：**gates ✅ / logic ✅ / simulator ✅ / ipa ✅ 四 job 全绿**；`v3-uitest.log` **74 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（Discover 37 = S1 16 更新 + S2 21 新增；Downloads 8 / Favorites 5 / ImportMetadata 5 / JZMusicHelper 1 / Player 5 / SearchFocus 3 / Settings 10 全过）；模拟器 artifact 改为「日志 + player 2 张 + 16 张 S2 关键截图（`simulator/evidence-v3-shots/discover/`）」约数 MB（#59 为 549MB）；`ipa` = `JZ-Music-v2.5.0-71e212c-r60-ios-unsigned.ipa`（版本仍 2.5.0(1)）。run #60 之前的三轮红/修均已闭环：#57 pbxproj 引号 → #58 三处 UI/超时 → #59 两处用例/artifact → #60 全绿。
- **G23「B站展示身份」铸闸 + 变异演练**：独立 G23（`tools/gates/g23_bili_identity.py` + 考试；闸数 18→19、考试 18→19；G22 经 `gate_util` 共享件重构后行为不变）。规则 R1 `MusicPlatform` 封闭 5 case / R2 B 站行展示身份（`.local`+榜单字段+合成 id、禁回写助手、provider/Playback/Player/Features/App 不得造 B 站行）/ R3 取流种子唯一通道（Feature/Network 禁构造；Playback/Download 必须注入 `TrackSeedProviding` 且 `PlaybackTarget` 带非 nil seed）/ R4 Feature 的 Discover 层不得持有 `resolved*/seed*`/`unresolved*`/`visibleSongs` 等 / R5 B 站 seed 不自造同曲判定（走 `IdentityEngine`）。变异演练（本机 WSL，副本 `build/g23-drill/`，不动工作树）：M1 `case bilibili` → R1a 红；M2 B 站行 `.local`→`.kuwo` → R2a + `BiliPeriodRulesTests` 红；M3 `PlaybackTarget(display:)` 去 seed → R3e + `PlaybackEngineTests` 红；M4 用 seed 重建 `DisplayedTrack` → R2e + 同单测红（display/封面/trackID 被覆盖）；M5 Feature 注入 `resolvedRows` → R4 红；日志 `build/g23-identity-drill.log`（commit 后重跑对齐 sha）。
- **拆类型满足 G06**：`AppContainer` 448 行 → 发现装配拆 `ios-v3/App/AppContainer+Discover.swift`（extension，独立计行；pbxproj 登记：95 对象/3 target）；`DiscoverFeedEngine` 487 行 → 子行状态机拆 `JZDomain/Discover/DiscoverSubRowTracker.swift`（独立类型，引擎委托）。`DemoDiscover.swift` 592 行（<600）；S2 夹具在 `ios-v3/App/DemoDiscoverS2.swift`（pbxproj 登记）。
- **子行（网易歌单）**：引擎 `DiscoverSubRowLoader`/`DiscoverSubRowSnapshot`/`DiscoverSubRowDisplayPolicy`；`DiscoverScreen` 把子行作为 `playlistSquare` 之后的**平行兄弟块**渲染（酷我内容/失败/骨架都显示，`FAIL=all` 时失败行也出现）；`dismissSubRow` 允许 `.failed` 与空数据失败行（`.loaded([])`/`.stale([])`，策略都映射失败行），关闭仅本次会话、不持久化、不刷新复活、不影响酷我与广场网易来源。
- **网易/Banner**：v3→v1 回退（`NeteaseDetailFallback`，两次请求共享 20s deadline；`.offline/.cancelled` 不回退；硬失败优先）；Banner 解析器只产可用项（图+歌单目标；空→`netease-banner-empty`），`BannerRules.usable` 幂等再滤；`artists` 按 `ar/artists` 逐项保留；时长精确 `/1000`；`playCount`/`updateTime` 有则解析（0 播放不显示）；网易列表 `creator=""`/`playCount=0`/`songCount=0` 哨兵（卡片只显示 `N 首`/`网易歌单`，不伪造 total）；网易来源底部 `已显示 N 张 · 网易歌单`（不声称「没有更多了」）。
- **B 站**：`BiliChartPage.previousPublishedAt`（`all_period` 相邻项）→ 模块副标题 7±1 天（东八区日历日）→ `每周X更新`，否则/单期 → `第N期 · M月D日更新`；整页全量不截断（全站 20 / 二创 30）；`mv_cover` 唯一封面（不拿 `creation_cover` 视频封面冒充）；`BiliRowRules.track(from:)` 唯一行映射（`id.platform="bilibili"`、`platform=.local`、`artists=[singer]`、`duration=0`）；`BilibiliSeedResolver`（候选身份 seed；`IdentityEngine` 闸 + 版本/歌手/题名/专辑择优；累积候选+完美早停；逐 query 与 4s 子预算竞速；本地/缓存早退；LRU 400 单飞；失败不缓存；不写历史）；`StreamEngine.expectedDuration` 用 seed 时长（占位/码率/时长语义）；`DownloadRecordCodec.makeRecord` 的 `Track.platform` 用 `id.platform`（B 站行下载记录可被 `LocalAudioLocator` 定位）。
- **自动补搜不写用户搜索历史（E7 结构修）**：`SearchRequest.recordHistory: Bool = true`；`SearchEngine` 只在 true 时写；`SearchRescue`、B 站 seed 解析、`MetadataMatchingLive` 传 `false`；UI 搜索默认 true；单测覆盖（`SearchEngineTests.testRecordHistoryFalseDoesNotPolluteUserHistory`、解析/补源不写）。
- **封面身份**：`CoverPane`/`MiniPlayerBar` 接 `RemoteImage(row.coverURL)`（保留 `player.cover`，新增 `player.mini.cover`），S2-6 真机可逐字段/封面比对；`RemoteImage` 增 `maxPixel:`（Banner 用 `BannerRules.maxPixel=1400`）。
- **本机判据（真机前）**：`bash tools/dev/verify.sh` 全绿 = 19 闸 + 19 考试 + `swift test` **790 tests / 0 failures**（基线 `test_baseline.txt` 673→790；S2 增量 117）；`check_pbxproj_v3.py` 95 对象/3 target；全量改动 Swift 文件 `swiftc -parse` 0 错；`JZNetwork` target 本地构建通过（B 站/网易适配器 + 组合源）。
- **UI 用例**：`DiscoverUITests` 16→37（16 条 S1 按 S2 口径更新 + 21 条新增）；既有 37 条相邻面 UI 用例保持；UI 总数 53→74（CI simulator 实测为准）。新场景：`JZ_DISCOVER_STALE=1`（昨日 prime + 全失败 → 旧内容+notice）、`JZ_DISCOVER_BANNER_SINGLE=1`、`JZ_DISCOVER_BILI_UNRESOLVED=1`；`JZ_DISCOVER_FAIL/FAIL_ONCE/CACHED/SLOW` 扩到 banner/netease/bili 键。
- **S2 诚实缺口/风险（真机前登记；真机后回填）**：
  1. **B 站行歌词**：不接 `PlayerModel`（G23 R2e 保持绿）；仅 Lrclib 名字源可能命中，四平台官方/逐字词跳过、首载时长 0 不对齐 → 登记缺口。
  2. **下载验真时长 0**：`DownloadVerifier` 用 `item.track.duration`（B 站行=0）→ 占位/码率时长闸失效（大小/HTML/加密/容器仍验）。
  3. **解析期无时长闸**：B 站无原曲时长；版本闸+歌手+题名+专辑+引擎顺序已挡 DJ/翻唱/Live/伴奏，同歌手无词不同录音仍可能错配（D-01 ±25s 未在解析期落地）。
  4. **新期当天不自动出现**：本地日缓存 + 无定时器（FR-HOME-005）；周五 18:00 后 App 常驻不自动换，下拉刷新/跨日/回前台才换（真机 D14 验证下拉刷新换期）。
  5. **B 站 seed 缓存进程内**（不落盘）；冷启动首次点行需解析（≤4s 子预算，q1 通常 <1s）；已下载/已缓存可离线早退。
  6. **定位不跨源**：B 站行 `bilibili_<musicID>`，从搜索播放同曲（`kuwo_…`）后在 B 站榜定位不到（D-22 提示「不在列表里」）。
  7. **首帧时长 0**：B 站行首载 `state.duration=0`（首次 tick 后正常）；`artistKeyword` 多人原串（播放页点歌手按整串搜）。
  8. **网易新歌补位最新单曲**：仍不继承（D2）。
  9. **真机/证据/独立裁判（已完成，2026-12-16）**：D12–D18 + D15a/D15b + 可选 D15c/D15d + cleanup/post 全 PASS；`evidence/v3-M6/manifest.json` 的 `device/discover-s2` **77 checks 全 true**（71 必选 + D15c 3 + D15d 3；D16b 未做、`optional_rounds.skipped=["d16b"]`）；`device/discover` S1 39 checks 仍 true；独立裁判 `judge-s2.md` **PASS，MUST_FIX 无**；详见 `S2-EVIDENCE-INDEX.md` 与 checklist §8。
  10. **UI 模拟器首跑风险（已解除）**：CI #57–#59 的三类问题（pbxproj 引号、B 站年份头 `Text(verbatim:)`、用例 identifier/可点滚动、simulator 65→100min、artifact 549MB→数 MB）均已闭环；run #60 四 job 全绿、74 UI 0 失败。
  11. **真机发现 1（子行关闭按钮，非产品 bug）**：失败行最右是 **× 图标**，`关闭这一行` 是 a11y label（`DiscoverCopy.neteasePlaylistDismiss` + `accessibilityLabel`），屏幕上没有这四个字；v1.0 清单把它误写成可见文案，导致 D15c 首次 OCR `关闭这一行` 0 命中。**结构修**：`discover_manual_verify.py` 增 `--vanish/--keep-after`（文本先出现、之后至少 2 帧消失、且「歌单广场/网络不可用」仍在 → 证关闭生效而非滚走）；`evidence_v3` 改判 `manual.vanish:*` + `manual.keep_after:*`；D15b stale「无 ×」由帧人工核对 + UI `testStaleContentKeepsBlocksWithNotice` 覆盖；D15a/D15c 均真实点 × 取证。产品代码未改。
  12. **真机发现 2（D18 状态行 OCR，非产品 bug）**：搜索状态行「QQ 20 · 网易 20 · 酷我 20 · 酷狗 20 · 合并 80 条 · 去重 11 条」字小、低对比，整屏 OCR 漏认 `合并`；截图实际存在。**修**：`M6_DISC_D18.json` 给 `d18-search-status` 加 region `[0.0,0.25,1.0,0.30]` 放大 OCR；重跑 25/25 PASS。判据未放宽。
  13. **真机发现 3（`evidence_v3` 判据 bug）**：`d15c_no_fake_cache` 原写 `not section(d15c,"bilibiliChart")`，真实快照里该 key 仍在（`{"present": false}`）→ dict 真值为真导致误红；改为 `.get("present")` 判假，并把自测夹具改成真实形状（`present:false`）防回归。修正后 manifest 77 checks 全 true。
  14. **真机顺序调整（记录）**：D15b 从 D14 后挪到 D18 后、cleanup 前（机主集中录屏）；before/snapshot 均为 recent=35/search=1，轮内不搜索/不播放，7 section sha 与 detail/bili 缓存不变；D15a 需缓存空/最近 0/搜索 0，仍在 cleanup 后。实际顺序：`s2_pre→s2-source→d12→d13a/b/c→d14a/b→d16→d17→d18→d15b→d15d→d15c→s2_cleanup→d15a→s2_post`。
  15. **D16b 未做（诚实缺口）**：老板选 B 方案（D15d + D15c + D15a），未在系统设置里开/关 Reduce Motion；真机未验，由 `BannerRulesTests.shouldAutoAdvance` + `accessibilityReduceMotion` + UI `testBannerAutoAdvancesAndSingleStays` 覆盖；`manifest.optional_rounds.skipped=["d16b"]` 已登记。
  16. **真机数据要点**：D16 Banner 5.2s 内区域像素差 0.3494、4 张与源 count/title/imageURL/playlistID 全一致、点卡进 20 首网易歌单；D17 顺序 24/24 且 7 section sha==D12（同日零请求）、无我的歌单；D18 深色可读、五 Tab/收藏/搜索键盘、appearance 复原 system；D15d B 站整页失败无行；D15c B 站整块隐藏、网易子行失败行点 × 后 14 帧未再出现且歌单广场仍在；D15a 无缓存全失败行 + 子行点 × 后 7 帧未再出现、缓存仍空；D14b 3 行 title/singer/cover 全过（0.856/0.806/0.847）、flip_count=0、search 不增。

## 6 真机前停止线（S2 本轮终点，2026-12-15 老板指令；**2026-12-16 已解除并完成**）

> **2026-12-16 更新**：本停止线已解除——真机 D12–D18 + D15a/b + D15c/d + cleanup/post 已全部执行并 PASS，证据包与独立裁判已完成（`judge-s2.md` PASS，MUST_FIX 无）；详见 §5.1 与 `v3-M6-S2-device-checklist.md` §8；本节保留为历史口径（下一段 = 本次真机段）。
>
> 老板：「继续 session-66668946 后面的任务，**需要用到真机实测的时候停下来叫我**。」
> 所以 S2 拆成两段：**本轮**（真机前）与**下一段**（机主接手机后：真机 + 证据包 + 独立裁判）。

**本轮（真机前）必须做到**：
1. S2 全部代码落地（契约/数据层/种子与播放接线/UI/Demo/测试），工作区干净、commit 并 push；
2. 本机判据全过：`bash tools/dev/verify.sh`（WSL）全绿 = 静态闸+考试（含新增 G23）+ `swift test` 断言数 ≥ `test_baseline.txt` + 0 skip；`tools/ios/check_pbxproj_v3.py`；
3. CI 四 job 全绿：gates / logic / simulator（含新增/更新的 `DiscoverUITests` 全过）/ ipa（出未签名包）；
4. 真机准备就绪：`docs/dev/v3-M6-S2-device-checklist.md`（轮次/场景/机器判据/快照/诚实限制）、S2 场景 JSON、`device_discover_evidence.py` S2 checks、`discover_source_snapshot.py` 网易/B 站只读源对照、无待拍板歧义；
5. 文档回填：本计划 §5 S2 发现、FR-TRACE M6 段（S2 状态/缺口）、真机前状态行；
6. 停在真机前，向老板报告：CI run 号、本机判据、真机清单入口、需要老板做什么（装包/飞行模式/录屏）+ 未验项。

**本轮不做（下一段/后续）**：真机 D12–D18 执行与录屏/截图/快照、证据包 `evidence/v3-M6/` 的 S2 轮次与 manifest、独立裁判、最终包发群；IMP 歌单导入；`FR-SRCH-012/013`；iPad/M7。

### 6.1 真机前自检（2026-12-15，结果）

| 项 | 结果 |
|---|---|
| 代码 commit/push | ✅ `c384d56f`（S2 主体）+ `003cd408`（pbxproj 引号修复 + 检查器规则）；branch `v3/m5-library` |
| 工作区干净（S2 范围） | ✅ S2 源/测试/工具/文档/场景已提交；仅历史遗留未跟踪文件（archive/probes/work 等，赛前既有，不属 S2）未入库 |
| `verify.sh` 本机全绿 | ✅ 19 闸 + 19 考试（含 G23）+ pbxproj 95 对象/3 target + `swift test` **790 / 0 failures**（基线 790，0 skip）；证据 `evidence/v3-M6/{local-verify,gates,swift-test}.txt` |
| G23 变异演练 | ✅ M1–M5 预期红；副本 `build/g23-drill`；日志 `evidence/v3-M6/g23-identity-drill.log`（HEAD=`71e212c8`，173.4s；最终代码重跑） |
| 全量改动 Swift 语法 | ✅ `swiftc -parse` 0 错（含 UI/Demo/UITests；本机无 Xcode，UI 首次编译以 CI 为准） |
| CI 四 job（run #60，`71e212c8`，id `49561339968`） | ✅ **四 job 全 success**：gates（19 闸+19 考试+pbxproj 95 对象+旧线冻结）/ logic（790 tests ≥ 基线 790）/ simulator（build + A-1 + 74 UI 0 失败 0 跳过 + 16 张关键截图）/ ipa（`JZ-Music-v2.5.0-71e212c-r60-ios-unsigned.ipa`，2.5.0(1)） |
| 真机准备 | ✅ `docs/dev/v3-M6-S2-device-checklist.md` v1.0（仅余 10 项坐标/区域 TBD 待 PROBE/D12 校准）；12 个 `M6_DISC_*.json` 场景；`evidence_v3.py` S2 entry（71 必选 + 可选共 80 checks 自测通过；真实 S1 entry 仍 ok 39 checks/16 runs）；`device_discover_evidence.py` S2 命令自测（banner 4/netease 9/playlists/detail/bili 20+30 等）；`discover_source_snapshot.py --sources`（7 GET 计划，未联网）；`judge-v3.md` M6-S2 段 |
| 文档/归档 | ✅ 计划 §0.2/§1.1/§5.1/§6、`FR-TRACE` M6 片 2 段、`evidence/v3-M6/S2-EVIDENCE-INDEX.md`（真机前草稿）、`s1-archive/`（S1 关键元数据 + README） |
| 已知未验 | 真机 D12–D18、S2 manifest/证据包、独立裁判（下一段，等机主接手机）；其余本机/CI 项均已验 |

# UI 测试分层（150 条 → 主路径 23 条）· v3/m5-library @ 013bac30

- 日期：2026-12-23
- 范围：`ios-v3/UITests/*.swift` 共 15 个测试类、150 条 `func test...`（含 `FavoritesScrollMemoryUITests` 1 条）。

> 状态（2026-12-24）：
> - **第一批（108 条删除）已落地**：UI 测试 150 → **42 条**（23 条主路径 + 19 条待第二批）。`ImportMetadataUITests.swift`
>   文件与 pbxproj 登记已删；`FavoritesScrollMemoryUITests` 类已删；产品代码 0 改动。
> - **第二批待做**：19 条「先补逻辑断言再删 UI」+ 8 条改薄。阻塞：19 条里 13 条的源头在
>   `JZMusicUI`（视图模型/路由/TuningStore）——该包没有测试 target，且 Sources 无条件 `import UIKit`，
>   不能在 macOS/Linux 宿主上 `swift test`；要继续只有两条路：① 新建 iOS 单元测试 target（`xcodebuild test`，CI 时间+成本）；
>   ② 把纯规则抽到 `JZCoreKit`（会动产品代码，需单独评审）。**未擅自选，待老板/管家拍板。**
> - 本文件的分类是**只读分析**结论（源码 + r126 模拟器日志逐条耗时）；耗时是 r126 实测，不等于删减后的实际耗时。

- 分析阶段只读（未改产品代码/测试/workflow、未跑 CI/真机）；第一批落地只删「UI 测试方法 + pbxproj 登记」，未改产品代码。
- 数据来源：
  - UI 测试源码：`ios-v3/UITests/`（逐条读 `func test...` 方法体）。
  - 逻辑测试：`ios-v3/Packages/JZCoreKit/Tests/`（约 1684 条 `func test...`，按测试名与关键断言核对覆盖）。
  - 耗时：`.tmp_video_1222/r126a2/sim/build/v3-uitest.log`，可解析 150 条 `Test Case ... passed/failed (N seconds)`，**单条耗时来自日志，不是估算**；总测试时间 6632.9s（110.5 min），不含构建。
- 基线提醒：r126 并非全绿，150 条中 2 条 failed：`DownloadsUITests.testSearchAndArtistFilterAreBothRequired`（31.5s）、`JZMusicHelperUITests.testAllFiveTabsAreReachable`（24.0s，切到 downloads 后 5s 内没等到 `screen.downloads`）。
- 分类只能五选一：`保留主路径` / `下沉逻辑` / `删-布局耦合` / `删-重复` / `改薄`。`下沉逻辑` 再分：`已覆盖→可直接删 UI 版` 与 `需新增逻辑断言`（部分覆盖/待定也归入后者，避免第一批误删）。

## 0. 结论摘要

- **分类总数**：保留主路径 **15** ｜ 改薄 **8** ｜ 下沉逻辑 **102**（其中已覆盖→可直接删 **83**，需新增逻辑断言 **19**）｜ 删-布局耦合 **19** ｜ 删-重复 **6**。合计 150。
- **第一批（低风险先做）**：删 **108** 条（19 条布局耦合 + 6 条重复 + 83 条已有逻辑覆盖），按 r126 单条耗时合计 **约 84.6 分钟**；删后剩 42 条（23 条主路径 + 19 条待补逻辑）。
- **第二批**：先为 **19** 条“需新增逻辑断言”补逻辑测试，再删这 19 条 UI（约 13.4 分钟），同时锁定主路径套件 **23** 条（15 保留 + 8 改薄，r126 合计约 12.6 分钟）。
- **目标终态**：UI 主路径 **23 条（≤30）**；15 个类缩为 **12 个类**；`ImportMetadataUITests`、`FavoritesScrollMemoryUITests`、`TuningUITests` 整体删除（Tuning 是否保留调试工具待定）。
- **最大风险**：逻辑测试主要覆盖 JZCore/JZDomain 的规则与引擎；**JZMusicUI 没有测试 target**，`BiliChartModel`、`SearchModel`、`RootShell/AppIntentRouter` 等视图模型状态与接线并没有逻辑测试。第一批删 108 条后，屏幕级集成（尤其是切榜/切期 commit-on-success、Intent/深链路由、字号单一真源）会出现“规则有测、接线无测”的空白；把 19 条放在第二批正是为此，但其余 83 条仍依赖规则层测试，建议删完第一批先跑一次逻辑全量 + 保留的 23 条主路径 UI 再继续。次风险：主路径中的 `testAllFiveTabsAreReachable` 在 r126 已失败，若不先处理 waits/稳定性，主路径套件会带红。

## 1. 分类口径

| 分类 | 含义 | 处置 |
|---|---|---|
| 保留主路径 | 关键用户旅程/系统入口；终态主路径套件成员 | 保留（可顺手改薄） |
| 改薄 | 有主路径价值，但当前夹带布局/像素/长断言 | 保留一条薄版，删细断言与绕路 |
| 下沉逻辑 | 断言的是可判定的规则/数据/状态（排序、分页、队列、解析、持久化、失败态、文案模板） | 已覆盖→第一批删 UI；需新增→第二批补逻辑后删 UI |
| 删-布局耦合 | 在断言像素/行高/坐标/具体文案/动画时序/滚动/命中区/入口显隐 | 直接删，视觉回归交给截图/真机走查 |
| 删-重复 | 与其它 UI 用例或同一规则的已覆盖用例重复 | 直接删 |

判定说明：
- “它到底在断言什么”按测试体里的断言判断，不按测试名猜。
- “规则/数据/状态”与“关键用户旅程”冲突时：若删掉后该用户旅程完全无 UI 守门，偏 `保留主路径`/`改薄`；若规则层已有等价断言且屏幕只是一个通用展示壳，偏 `下沉逻辑`。
- 逻辑覆盖只认 `JZCoreKit/Tests/`（及 `JZMusicAdapters/Tests/`）里能对上规则的断言；“已覆盖”指规则口径已覆盖，不等于端到端集成已覆盖。

## 2. 逐类明细

### DiscoverUITests — 44 条 / 约 45.3 min / 保留主路径 2、改薄 1、下沉逻辑 37（已覆盖 31 + 需新增 6）、删-布局耦合 4、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `DiscoverUITests.testModulesAppearInD09Order` | 保留主路径 | 发现页首屏：screen/search/recent/banner 出现，滚动时 section 按 D-09 顺序加载；关键首页旅程。建议改薄：删 44 次小步滚动与禁用模块文案，只留“首屏已加载模块可见” | 顺序规则另有覆盖：`DiscoverPoliciesTests.testSectionOrderMatchesD09`、`DiscoverFeedEngineTests.testRendersOnlyLoadedSectionsInD09Order` |
| `DiscoverUITests.testCachedFirstFrameHasContentNoSkeleton` | 下沉逻辑 | 今日缓存首帧直接出内容，不闪骨架/失败行，各模块命中缓存夹具 | `DiscoverFeedEngine` + `DiscoverCache`；`DiscoverFeedEngineTests.testInitialSnapshotUsesPrimedDayAndOrder`、`testSameDayCacheSkipsFetchAndPrimes`、`DiscoverCacheTests.testPrimeSectionsReturnsDecodableSectionsIncludingOldDay` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testOfflineShowsFailureRowsAndNoFakeRows` | 下沉逻辑 | 离线全失败→失败行+重试、不造夹具假数据、Banner/B站整块隐藏、子行失败行 | `DiscoverFeedEngine` + `DiscoverPolicies`；`DiscoverFeedEngineTests.testFailureDoesNotFakeContent`、`testSingleSectionFailureIsolated`、`DiscoverFeedEngineTests.testBannerEmptyOrFailureHiddenAndStaleKeepsContent`、`DiscoverFeedEngineTests.testBiliHiddenOnNoCacheFailureAndStaleKeepsOldContent` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testSingleSectionFailureRetriesAndRecovers` | 下沉逻辑 | 酷我热歌单块失败隔离、重试后恢复官方第 1–3 名与翻页 | `DiscoverFeedEngine`；`testSingleSectionFailureIsolated`、`testRetryRecoversSection` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testTappingKuwoRowQueuesWholeColumn` | 下沉逻辑 | 21 行逐页官方序、点第 5 行→当前第 5、队列=整列 21、来源“来自榜单” | `PlaybackQueue`/`QueueStarter`/`PlaybackReducer`；`PlaybackQueueTests.testMakeUsesWholeVisibleColumnAsQueue`、`QueueStarterShuffleTests`、`PlaybackReducerTests` + `DiscoverParsingTests.testChartKeepsOfficialOrderAndDoesNotDropRows` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testShuffleDoesNotAutoOpenPlayer` | 改薄 | 榜单随机只起播、不自动开播放页，出现 MiniPlayer；抽洗规则另有覆盖 | 保留一条 P6 对照；`QueueStarterShuffleTests` 已覆盖抽洗规则 |
| `DiscoverUITests.testLatestSongsShowDateDescendingOrder` | 下沉逻辑 | 最新单曲 12 卡日期倒序、点第一张→队列 12 首/来源“来自发现” | `DiscoverRules`/`DiscoverParsing` + `PlaybackQueue`；`DiscoverParsingTests.testLatestOrderStableByReleaseDate`、`testLatestModulePrefixTwelve`、`DiscoverRulesTests.testOrderedSortsByReleaseDateDescendingWithStableSameDay` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testSquareSwitchSortAndLoadToEnd` | 下沉逻辑 | 歌单广场切“最新”真实重取、分页 75/75、“没有更多了”、不造假卡 | `DiscoverRules`/`DiscoverRepository`/`DiscoverEndpoints`；`DiscoverRepositoryTests.testSquarePageHotP1ReusesSectionAndNewP1Caches`、`DiscoverRepositoryTests.testSquarePageBeyondFirstPageIsNeverCachedOrBlockedByForce`、`DiscoverRulesTests.testHasMoreBoundaries` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions` | 保留主路径 | 歌单广场→歌单详情→“已载入 100 首 / 共 120 首”→播放全部→队列“来自歌单”；关键“发现/歌单”旅程。建议改薄：删计数文案精确断言 | `DiscoverPoliciesTests.testCopyFormats` 覆盖“已载入/共 N 首”文案口径 |
| `DiscoverUITests.testArtistDirectorySwitchesCategoriesAndLetter` | 下沉逻辑 | 歌手大全 7 分类切换、字母 Z、计数 45/3、点 Z 卡进歌手页 | `DiscoverPolicies`/`DiscoverRules`/解析器；`DiscoverPoliciesTests.testArtistDirectoryCategoriesAndLetters`、`DiscoverRulesTests.testKuwoArtistDirectoryCarriesCategoryAndOptionalPrefix`、`DiscoverParsingTests.testArtistDirectoryParsesFieldsAndAvatarPrecedence` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testArtistDetailLoadsMoreAndPlays` | 下沉逻辑 | 歌手页 50/70→显示更多→70/70、行高 80、第 70 行队列 70 首/来源“来自歌手” | `DiscoverRules`；`DiscoverRulesTests.testArtistSongsPagingProgressAndEnd` + `PlaybackQueueTests` 已覆盖→可直接删 UI 版（行高为布局） |
| `DiscoverUITests.testArtistDirectoryLoadsMoreAndOpensArtist` | 下沉逻辑 | 歌手大全 30+15 分页到底、末位 045、点进歌手页 | `DiscoverRules`；`DiscoverRulesTests.testArtistDirectoryPagingAndEnd` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testRecentModuleAppearsAfterPlayAndHidesAfterClear` | 下沉逻辑 | 最近播放模块随记录出现、清空确认后模块整块消失 | `LibraryStore`/`RecentPlayRecorder` + `DiscoverFeedEngine`/`DiscoverPolicies`；`LibraryFavoritesTests.testRecentPlaysCapDedupeAndFrontOrder`、`DiscoverFeedEngineTests.testLocalSectionReloadKeepsContentWhileLoading`、`DiscoverPoliciesTests.testDisplayPolicyMatrix` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testRecentPageRefreshesAfterTabReentry` | 下沉逻辑 | Tab 切走再回后最近页重读数据源（旧行消失/空态/计数 0） | 源头：JZMusicUI `TabReentrySignal`/`RecentPlaysScreen`，无 JZCore 规则；现有逻辑未覆盖 **→ 需新增逻辑断言**（重入信号触发重读） |
| `DiscoverUITests.testTappingRecentCardQueuesAllRecent` | 下沉逻辑 | 点最近卡→当前所点、队列=整份最近（非卡片数/单曲）、来源“来自最近播放” | `LibraryStore` + `PlaybackQueue`；`LibraryFavoritesTests.testRecentPlaysCapDedupeAndFrontOrder`、`PlaybackQueueTests.testMakeUsesWholeVisibleColumnAsQueue` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testChartShowsOfficialRankAndOrder` | 删-布局耦合 | 官方名次之外还断言 80pt 行高/80pt 行距、不重复计数行、meta 文案精确值 | 排名口径由 `DiscoverParsingTests.testChartKeepsOfficialOrderAndDoesNotDropRows` 覆盖；80pt 是 `SongRow` 布局 |
| `DiscoverUITests.testListLocateShowsToastWhenCurrentNotInList` | 下沉逻辑 | 榜单页定位当前曲不在列表→Toast 文案“不在这个列表里” | `ListLocate`；`ListLocateTests.testNotInVisibleListReportsLocatedElsewhere` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testChartSearchKeepsOfficialRank` | 下沉逻辑 | 本页搜索“005”→官方第 5 名仍保留、筛后计数 1 | `DiscoverPolicies`/`IdentityEngine`；`DiscoverPoliciesTests.testListSearchPolicyUsesIdentityKeys`、`SearchRulesTests`/`IdentityEngineTests` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testPlaylistDetailSearchAndQueue` | 下沉逻辑 | 歌单详情搜索“050”→仅 1 行、队列=当前可见列 1 首 | `DiscoverPolicies`/解析 + `PlaybackQueue`；`testListSearchPolicyUsesIdentityKeys`、`PlaybackQueueTests.testMakeUsesWholeVisibleColumnAsQueue` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testBannerAutoAdvancesAndSingleStays` | 删-布局耦合 | 4s 自动轮播时序、单张不显示页码点、页码 label 格式 | 轮播语义由 `BannerRulesTests.testBannerRulesShowAutoAdvanceWrap` 覆盖；4s 时序与页码点是 UI |
| `DiscoverUITests.testBannerCardOpensNeteasePlaylist` | 下沉逻辑 | Banner 单张卡→对应网易歌单详情→返回仍见 Banner | `BannerRules`；`BannerRulesTests.testBannerRulesUsableFiltersImageAndPlaylistTarget`、`testBannerCaptionAndAccessibilityFallback` 覆盖目标/可用性；跳转接线为通用导航 → 可直接删 UI 版 |
| `DiscoverUITests.testBannerHiddenOnFailure` | 下沉逻辑 | Banner 无缓存失败整块隐藏，无假标题/占位 | `DiscoverFeedEngine`；`testBannerEmptyOrFailureHiddenAndStaleKeepsContent` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testNeteaseHotModuleQueuesWholeColumn` | 下沉逻辑 | 网易热歌 3 行/页×7 页官方序、点第 5 行→队列 21/来源“来自榜单” | `NeteaseDiscoverParsing`/`DiscoverParsing` + `PlaybackQueue`；`NeteaseDiscoverParsingTests.testHotChartV3FieldsOrderUpdateTimeAndNoJunkFilter`、`PlaybackQueueTests.testMakeUsesWholeVisibleColumnAsQueue` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testNeteaseHotPageRankSearchAndHeart` | 下沉逻辑 | 网易热歌整页 rank/搜索保留 rank/收藏/80pt 行高 | `NeteaseDiscoverParsing` + `DiscoverPolicies` + `LibraryFavorites`；`NeteaseDiscoverParsingTests.testHotChartV3FieldsOrderUpdateTimeAndNoJunkFilter`、`testListSearchPolicyUsesIdentityKeys`、`LibraryFavoritesTests.testToggleFavoriteReturnsPostState` 已覆盖→可直接删 UI 版（行高为布局） |
| `DiscoverUITests.testNeteaseHotFailureRowRetries` | 下沉逻辑 | 网易热歌失败行+重试→恢复第 1 页 3 行/第 2 页含第 5 名 | `DiscoverFeedEngine`；`testSingleSectionFailureIsolated`、`testRetryRecoversSection` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue` | 下沉逻辑 | B 站模块官方 rank/热度、展示身份=榜单行、队列 20/来源“来自榜单”、不出现解析候选名 | `BiliChartParser`/`BiliSeedResolver`/`BiliPlaybackWiring`；`BiliChartParsingTests.testParseChartKeepsOfficialOrderAndRank`、`BiliPlaybackWiringTests.testQueueWholeColumnBeforeResolution`、`BiliSeedPoliciesTests` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testBilibiliHiddenOnFailure` | 下沉逻辑 | B 站无缓存失败整块隐藏，不影响网易热歌/歌单广场 | `DiscoverFeedEngine`；`testBiliHiddenOnNoCacheFailureAndStaleKeepsOldContent` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testStaleContentKeepsBlocksWithNotice` | 下沉逻辑 | 刷新失败保留 Banner/网易热歌/B站/歌单广场旧块 + notice，不闪骨架/失败行 | `DiscoverFeedEngine`/`DiscoverPolicies`；`testRefreshFailureKeepsOldContentAndNotice`、`testStaleKeepsContentWithNoticeForEveryContentType` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testBilibiliUnresolvedSeedKeepsRowAndMessage` | 下沉逻辑 | 解析失败保留 B 站行、播放页失败文案、队列仍 20 | `BiliSeedResolver`/`BiliSeedPolicies` + `PlaybackEngine`/`FailureCopy`；`BiliSeedResolverTests.testFailureClassification`、`PlaybackEngineTests.testBiliSeedFailureStopsOnCurrentRowAndKeepsRow`、`BiliPeriodRulesTests.testBiliCopyFormats` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart` | 下沉逻辑 | 整页切热歌/二创、期数 pill、计数、播放全部队列、心形、80pt 行高 | 数据规则由 `BiliPeriodRulesTests`/`BiliChartParsingTests`/`BiliPlaybackWiringTests` 覆盖；`BiliChartModel.selectKind` 的提交状态未覆盖 **→ 需新增逻辑断言** |
| `DiscoverUITests.testBilibiliKindSwitchFailureKeepsOldContent` | 下沉逻辑 | 切二创失败保留旧热歌+notice、tab 保持/回退热歌 | `BiliChartModel` 的 commit-on-success 规则；现有逻辑测试未覆盖 **→ 需新增逻辑断言** |
| `DiscoverUITests.testBilibiliPageSearchKeepsOfficialRank` | 下沉逻辑 | B 站整页搜索保留 rank/热度、筛后计数 | `BiliChartParser` + `DiscoverPolicies`/`IdentityEngine`；`testParseChartKeepsOfficialOrderAndRank`、`testListSearchPolicyUsesIdentityKeys` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testBilibiliPageSearchNoMatch` | 下沉逻辑 | 无匹配文案“没有匹配「zzzx」的歌”、计数 0、清除按钮 | `DiscoverPolicies`/`DiscoverCopy`；`DiscoverPoliciesTests.testCopyFormats`、`testListSearchPolicyUsesIdentityKeys` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testBilibiliPeriodSheetSwitchesPeriod` | 下沉逻辑 | 往期按年分组、当前打勾、切第 233/185 期→pill/行/计数更新、旧期行消失 | `BiliPeriodRules`/`BiliChartParser`/`DiscoverRepository` 覆盖期数据与缓存；`BiliChartModel.selectPeriod` 的选择/提交状态未覆盖 **→ 需新增逻辑断言** |
| `DiscoverUITests.testBilibiliPageFailureRetries` | 下沉逻辑 | 整页首次失败→失败态（网络不可用）→重试成功恢复 | `DiscoverRepositoryTests.testBiliChartFailureNotCachedAndOldDayKept` 覆盖失败不缓存；`BiliChartModel` failed/retry 状态未覆盖 **→ 需新增逻辑断言** |
| `DiscoverUITests.testNeteaseSubRowCardsAndDetailActions` | 下沉逻辑 | 网易子行 8 卡→详情已载入 100/120、播放量、收藏、播放全部、搜索队列 | `NeteaseDiscoverParsing` + `DiscoverFeedEngine`/`DiscoverPolicies` + `PlaybackQueue`/`LibraryFavorites`；`NeteaseDiscoverParsingTests.testPlaylistDetailMapsFieldsAndDropsInvalidRow`、`testSubRowLoadsSameDaySkipsAndRefreshForces`、`testCopyFormats` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testNeteaseSubRowFailureRetries` | 下沉逻辑 | 网易子行失败行（标题+网络原因+重试/关闭）→重试出 8 卡 | `DiscoverFeedEngine`；`testSubRowRetryRecoversFromFailure` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testNeteaseSubRowCloseKeepsSquareNeteaseSource` | 下沉逻辑 | 关闭子行失败行后，歌单广场网易来源仍可用（30 卡、无酷我排序、诚实汇总） | `DiscoverFeedEngine` + `NeteaseDiscoverParsing`/`DiscoverRepository`；`testSubRowFailureDismissOnlyFromFailureAndSessionScoped`、`NeteaseDiscoverParsingTests.testPlaylistListParsesFieldsAndNoFabrication`、`testNeteaseSquareAndDetailCacheDaily` 已覆盖→可直接删 UI 版（两源独立性由仓储隔离，接线待定） |
| `DiscoverUITests.testSquareSourceSwitchKuwoNetease` | 下沉逻辑 | 广场来源切酷我/网易：排序 chip 显隐、30 卡、切回状态保持 | 解析/缓存规则已由 `NeteaseDiscoverParsingTests`、`DiscoverRepositoryTests` 覆盖；来源切换状态在 JZMusicUI 模型未覆盖 **→ 需新增逻辑断言** |
| `DiscoverUITests.testDarkAppearanceDiscoverS2Readable` | 删-布局耦合 | 深色下 Banner/网易热歌/B站/子行卡“存在/可见”（可读性冒烟） | 配色与对比度由 `AppearanceThemeTests.testDarkPaletteMeetsContrastThresholds` 覆盖；可见性属布局 |
| `DiscoverUITests.testMyPlaylistsModuleAppearsInD09OrderWithDemoImport` | 删-布局耦合 | 我的歌单模块出现、300×100 卡尺寸、D-09 位置、卡 label 文案 | 顺序规则由 `DiscoverMyPlaylistsTests.testMyPlaylistsAppearsBetweenRecentPlaysAndNewReleases` 覆盖；300×100 是布局 |
| `DiscoverUITests.testMyPlaylistsDetailPlaySearchLocateHeartAndDelete` | 下沉逻辑 | 我的歌单详情播放全部/搜索重排名次/定位/收藏/删除后模块消失 | `PlaylistImportEngine`/`DiscoverPolicies`/`ListLocate`/`LibraryFavorites`/`PlaybackQueue`；`PlaylistImportEngineTests.testImportDedupeReplaceAndPersistence`、`testRemoveAndRemoveAll`、`testListSearchPolicyUsesIdentityKeys` 已覆盖→可直接删 UI 版 |
| `DiscoverUITests.testMyPlaylistsViewAllImportRefreshesPageAndModule` | 下沉逻辑 | 查看全部→导入 QQ 长链→整页 2 行、新在前、发现模块刷新为 2 个 | `PlaylistImportEngine`；`testImportDedupeReplaceAndPersistence`、`testOver1000IsCappedAndReportedAsTruncated` 已覆盖→可直接删 UI 版（页面刷新接线待定） |
| `DiscoverUITests.testMyPlaylistsClearShowsEmptyStateAndHidesModule` | 下沉逻辑 | 清空已导入→空态→返回发现模块整块隐藏 | `PlaylistImportEngine` + `DiscoverFeedEngine`/`DiscoverMyPlaylists`；`testRemoveAndRemoveAll`、`DiscoverMyPlaylistsTests.testMyPlaylistsEmptyFailureAndLoadingAreHidden` 已覆盖→可直接删 UI 版 |

### DownloadsUITests — 17 条 / 约 12.4 min / 保留主路径 2、改薄 2、下沉逻辑 7（已覆盖 5 + 需新增 2）、删-布局耦合 5、删-重复 1

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `DownloadsUITests.testGroupsCountSizeAndRowsAppear` | 改薄 | 下载页首数/体积非空、进行中/已完成/失败三组标题、行可见；分组口径已有逻辑覆盖 | 保留一条下载页主路径薄版即可；`DownloadReducerTests.testGroupsOrderAndSkipEmpty`、`testCompletedSummary` 已覆盖口径 |
| `DownloadsUITests.testHeaderShowsMyDownloadsBanner` | 删-布局耦合 | 大标题“下载”、头图“我的下载”、首数/体积/按钮/breadcrumb 精确值、导入入口/全部歌手胶囊布局 | breadcrumb 口径由 `ImportEngineTests.testDownloadBreadcrumbSingleGenerator` 覆盖；其余是头图布局/文案 |
| `DownloadsUITests.testHeaderScrollsAwayWithList` | 删-布局耦合 | 上滑后页头（播放全部/歌手条）滚出可点区 | 纯滚动布局 |
| `DownloadsUITests.testEmptyDownloadsShowsImportCallToAction` | 改薄 | 空下载页→“导入本地音乐”主按钮→导入弹层→关闭回空态；建议并入导入主路径薄版 | 空态文案/布局为呈现 |
| `DownloadsUITests.testImportEntryOpensImportSheetFromNonEmptyDownloads` | 保留主路径 | 非空下载页可见导入入口→导入弹层→关闭回下载页；“下载/导入”关键入口 | UI 主路径 |
| `DownloadsUITests.testCompletedRowRightColumnUsesTwoLineLayout` | 删-布局耦合 | 右列“04:00 / 高品 · 3.2 MB”两行排版、状态行只留“下载完成” | 版式/文案断言 |
| `DownloadsUITests.testArtistChipsFilterAndAllRestores` | 下沉逻辑 | 歌手胶囊筛选周杰伦→晴天在/Yesterday 消失、选中态、全部恢复 | `DownloadReducer`/`DownloadQueries`；`testArtistCountsMatchMatchesArtist`、`testArtistsDedupedAndSorted` 已覆盖→可直接删 UI 版 |
| `DownloadsUITests.testSearchAndArtistFilterAreBothRequired` | 下沉逻辑 | 本页搜索+歌手筛选取“且”、无结果空态、键盘/页头联动；r126 失败 | `DownloadReducer`；`testSearchAndArtistAreAnded`、`testSearchCoversAlbumAndArtist` 已覆盖→可直接删 UI 版（删掉也消掉一个基线失败） |
| `DownloadsUITests.testProgressOnlyOnDownloadingRow` | 下沉逻辑 | 进度指示只出现在下载中行、状态行含“下载中” | `DownloadReducer`；`testProgressOnlyCountsWhileDownloading` 已覆盖→可直接删 UI 版 |
| `DownloadsUITests.testStatusLineAndSelectionCircleAreTappable` | 删-布局耦合 | 状态条整行命中→开播放页；勾选圈 44pt 命中→选中/取消 | 命中区/手势布局 |
| `DownloadsUITests.testTappingCompletedRowAutoOpensPlayer` | 保留主路径 | 点已完成行→起播并自动打开播放页、标题正确；“下载→播放”关键旅程 | UI 主路径 |
| `DownloadsUITests.testRetryFailedRowLeavesFailedGroup` | 下沉逻辑 | 失败行左滑重试→失败组消失、行回进行中 | `DownloadEngine`/`DownloadReducer`；`DownloadEngineTests.testRetryFailedStartsAgain`、`DownloadReducerTests.testRetryResetsFailureAndAllowsCompletedMissingFile` 已覆盖→可直接删 UI 版 |
| `DownloadsUITests.testSwipeDeleteCompletedRow` | 下沉逻辑 | 已完成行左滑删除→行消失（下载记录+文件删除） | `DownloadEngine.delete` 无对应逻辑断言（现有 `testCancelRemovesPartialFile` 只覆盖取消）；**需新增逻辑断言**（删记录+删文件+持久化，扫多选删除） |
| `DownloadsUITests.testEditModeMultiDeleteNeedsConfirm` | 下沉逻辑 | 编辑态多选两首→删除→二次确认→都消失 | 多选删除数据规则未覆盖；确认/按钮为 UI；**需新增逻辑断言**（与上一条共用 delete 断言） |
| `DownloadsUITests.testUnresolvedSheetListsFailedAndFileMissing` | 下沉逻辑 | 未解决清单含失败“七里香”和文件丢失“夜曲” | `DownloadReducer`；`testUnresolvedIncludesFailedAndMissingFiles` 已覆盖→可直接删 UI 版 |
| `DownloadsUITests.testPlayerDownloadEntryOpensUnifiedPanel` | 删-重复 | 播放页下载入口→统一下载面板（三档按钮） | 与 `PlayerUITests.testEveryPanelOpens` 的下载弹层覆盖重复；`StreamRulesTests` 覆盖三档规则 |
| `DownloadsUITests.testDownloadPanelDragHandleDismisses` | 删-布局耦合 | 下拉指示条关闭下载面板；关闭按钮仍通 | 拖拽手势/布局 |

### FavoritesUITests — 10 条 / 约 3.2 min / 保留主路径 1、改薄 2、下沉逻辑 4（已覆盖 4）、删-布局耦合 2、删-重复 1

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `FavoritesUITests.testHeartSyncsAcrossPlayerMiniAndFavoritesPage` | 改薄 | 播放页收藏→Mini/收藏页心形同步、取消收藏只取消不播行；夹带 80pt 行高断言。建议改薄保留心形同步 | 状态规则 `LibraryFavoritesTests.testFavoriteChangesSendsCurrentStateThenEveryWrite` 已覆盖；80pt 是布局 |
| `FavoritesUITests.testSearchResultHeartLandsInFavoritesPage` | 改薄 | 搜索结果心形→收藏页出现；夹带 80pt 行高。建议并入收藏主路径薄版 | 收藏写入 `LibraryFavoritesTests` 已覆盖；80pt 是布局 |
| `FavoritesUITests.testHeaderShowsMyFavoritesBanner` | 删-布局耦合 | 大标题“我的收藏”、头图“我喜欢的音乐”、首数、按钮、本页搜索布局 | 页面结构与文案 |
| `FavoritesUITests.testTappingFavoriteRowAutoOpensPlayer` | 保留主路径 | 收藏行点击→自动打开播放页并显示当前曲；关键旅程 | UI 主路径 |
| `FavoritesUITests.testTappingSearchResultRowAutoOpensPlayer` | 删-重复 | 搜索结果行点击→自动开播放页 | 与收藏行同一个 P6 自动开页规则，保留其一 |
| `FavoritesUITests.testFavoritesSurviveRelaunch` | 下沉逻辑 | 杀进程重启后收藏仍在 | `LibraryFavorites`；`LibraryFavoritesTests.testFavoritesSurviveNewStoreInstance` 已覆盖→可直接删 UI 版 |
| `FavoritesUITests.testLocateToastWhenFilteredOut` | 下沉逻辑 | 本页搜索过滤后定位当前曲→Toast“不在这个列表里” | `ListLocate`；`ListLocateTests.testNotInVisibleListReportsLocatedElsewhere` 已覆盖→可直接删 UI 版 |
| `FavoritesUITests.testRecentPlaysRecordsCurrentSong` | 下沉逻辑 | 起播写入最近播放、最近页能查到 | `LibraryStore`/`RecentPlayRecorder`；`LibraryFavoritesTests.testRecentPlaysCapDedupeAndFrontOrder` 已覆盖→可直接删 UI 版 |
| `FavoritesUITests.testRecentRowHeartsShowFavoriteState` | 下沉逻辑 | 最近行心形常显且与收藏态一致 | `LibraryFavorites`；`testToggleFavoriteReturnsPostState`、`LibraryFavoritesTests.testFavoriteChangesSendsCurrentStateThenEveryWrite` 已覆盖→可直接删 UI 版 |
| `FavoritesUITests.testEmptyFavoritesShowsGuidance` | 删-布局耦合 | 清空收藏后空态引导文案 | 空态呈现 |

### FavoritesScrollMemoryUITests — 1 条 / 约 1.1 min / 保留主路径 0、改薄 0、下沉逻辑 0、删-布局耦合 1、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `FavoritesScrollMemoryUITests.testFavoritesRestoresScrollAnchorAfterTabSwitch` | 删-布局耦合 | 30 首种子收藏→行高/行距 80→上滑→切发现再回→顶部行仍是上次位置（滚动锚点） | 滚动像素/行高属 UI；当前无逻辑锚点规则可下沉（待定：若产品要守“锚点 id”可另抽逻辑，当前无） |

### HeartbeatUITests — 8 条 / 约 6.8 min / 保留主路径 1、改薄 0、下沉逻辑 6（已覆盖 6）、删-布局耦合 1、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `HeartbeatUITests.testSwitchToHeartbeatShowsReasonAndMode` | 保留主路径 | 切心动→保留当前曲→理由条/不感兴趣入口→next 消费首推荐（Demo 心动 001，下载理由） | 心动主路径；规则由 `HeartbeatEngineTests`/`HeartbeatPlaybackTests`/`HeartbeatCopyTests` 覆盖，UI 留旅程 |
| `HeartbeatUITests.testNextConsumesUpcomingAndReasonChanges` | 下沉逻辑 | next 消费 upcoming、理由随曲更新、队列只追加、prev 回退 | `HeartbeatPlaybackTests`、`HeartbeatEngineTests.testEveryPickCarriesReasonAndReasonReflectsSignals`、`PlaybackReducerTests.testHeartbeatAdvanceAppendsAndPlaysWithHeartbeatIntent` 已覆盖→可直接删 UI 版 |
| `HeartbeatUITests.testQueueShowsUpcomingAndPlayNow` | 下沉逻辑 | 队列 upcoming 段/理由/点播切当前曲、弹层自动关 | `HeartbeatEngineTests.testDislikeUpcomingRemovesBackfillsAndPlayNowUpcoming`、`HeartbeatPlaybackTests.testCommandNextAsksProviderAndPlayNowUpcomingAppends` 已覆盖→可直接删 UI 版 |
| `HeartbeatUITests.testQueueUpcomingDislikeRemovesRowWithoutInterruptingCurrent` | 下沉逻辑 | upcoming ✕ 只移出 upcoming、不打断当前、补位、不关弹层 | `HeartbeatEngineTests.testDislikeUpcomingRemovesBackfillsAndPlayNowUpcoming` 已覆盖→可直接删 UI 版 |
| `HeartbeatUITests.testMoreMenuDislikeOnlyInHeartbeat` | 删-布局耦合 | “不感兴趣”仅在心动模式的更多菜单出现；点击换曲、切回列表循环消失 | 菜单项显隐/文案属布局 |
| `HeartbeatUITests.testColdStartShowsHotReason` | 下沉逻辑 | 冷启动首推荐=热榜首、理由“热歌榜第 1 名”、upcoming 同源 | `HeartbeatEngineTests.testColdStartPicksFromHotChartWithOfficialRankAfterFiltering`、`HeartbeatCopyTests.testHotReasonUsesOfficialChartRank` 已覆盖→可直接删 UI 版 |
| `HeartbeatUITests.testPlanFailureShowsNoticeWithoutSpinning` | 下沉逻辑 | 规划失败回列表顺序、提示“暂无新歌，先按列表继续”、不转圈、队尾不回绕 | `HeartbeatEngineTests.testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed`、`testFallbackAtEndPausesWithoutWrapping` 已覆盖→可直接删 UI 版（转圈指示为 UI） |
| `HeartbeatUITests.testDislikeCountRestoreAndModePersistence` | 下沉逻辑 | 两次不感兴趣计数 2、跨重启保留计数/心动模式、设置页恢复归零 | `HeartbeatSignalStoreTests.testStateFilePathAndPersistReloadDislikeRestore`、`HeartbeatEngineTests.testRestoreNotInterestedClearsAndAllowsArtistAgain`、`PlaybackEngineTests.testModePersistsAcrossRestart` 已覆盖→可直接删 UI 版 |

### ImportMetadataUITests — 5 条 / 约 2.4 min / 保留主路径 0、改薄 0、下沉逻辑 2（已覆盖 2）、删-布局耦合 1、删-重复 2

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `ImportMetadataUITests.testDownloadMoreMenuShowsImportEntryAndOpensSheet` | 删-重复 | 下载页“⋯”→导入本地音乐→导入弹层结构/无空胶囊 | 与 `DownloadsUITests.testImportEntryOpensImportSheetFromNonEmptyDownloads` 重复同一导入入口/弹层 |
| `ImportMetadataUITests.testClosingImportSheetReturnsToDownloadsPage` | 删-重复 | 关闭导入弹层→回下载页 | 关闭行为已并入导入主路径（Downloads 的导入用例） |
| `ImportMetadataUITests.testStorageAuditSheetShowsDirectoriesAndCloses` | 下沉逻辑 | 存储自检弹层：目录占用区、四类垃圾、关闭 | `StorageAuditRules`；`StorageAuditTests.testLegacyReferencedAudioIsNotOrphan` 等已覆盖分类口径→可直接删 UI 版（sheet 结构为呈现） |
| `ImportMetadataUITests.testBatchWritebackEntryOpensSheetAndShowsReport` | 下沉逻辑 | 编辑多选两首→“写回所选”→批量写回弹层报告非空 | `WritebackBatch`/`TagWriteback`；`WritebackBatchTests.testBatchWritebackWritesEveryTargetAndReportsCounts`、`TagWritebackTests.testWritebackOrchestratesAndVerifies` 已覆盖→可直接删 UI 版 |
| `ImportMetadataUITests.testEditEntryAbsentWithoutOpenRowAndPageDoesNotCrash` | 删-布局耦合 | 没打开行菜单时页面上无“编辑信息/对齐检查”入口；空数据页面不崩 | 入口显隐属布局；页面不崩已被下载页用例覆盖 |

### JZMusicHelperUITests — 1 条 / 约 0.4 min / 保留主路径 1、改薄 0、下沉逻辑 0、删-布局耦合 0、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `JZMusicHelperUITests.testAllFiveTabsAreReachable` | 保留主路径 | 五个 Tab（discover/favorites/recognize/downloads/settings）能点、对应 screen 出现 | 主路径“五 Tab 可达”；r126 已失败（downloads 5s 内没出现 screen.downloads），保留前需加固等待/确认是否性能问题 |

### PlayerUITests — 6 条 / 约 3.0 min / 保留主路径 2、改薄 0、下沉逻辑 3（已覆盖 2 + 需新增 1）、删-布局耦合 1、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `PlayerUITests.testEveryPanelOpens` | 保留主路径 | 播放页→队列/音源/下载/更多弹层都能打开关闭；播放页关键入口。建议改薄：留进播放页+队列，其余弹层降为一条冒烟 | UI 主路径 |
| `PlayerUITests.testLyricsLineSeekAndBackToCurrent` | 保留主路径 | 歌词行两击选中→seek、位置文本变化、滚开出现“回到当前”；歌词关键旅程 | UI 主路径（当前行/偏移规则由 `LyricsPolicyTests` 覆盖） |
| `PlayerUITests.testDoubleTapLyricsHeaderReturnsToCover` | 删-布局耦合 | 双击歌词头部回到封面、歌词头部消失 | 手势命中区/布局 |
| `PlayerUITests.testOffsetButtonsChangeOffset` | 下沉逻辑 | 偏移 +/-/归零，“偏移 0ms”，歌词面板仍在 | `LyricsCacheStoreTests.testOffsetIsPerSong`、`testZeroOffsetRemovesTheEntry`、`testOffsetPersistsThroughSettingsReload`、`LyricsPolicyTests` 已覆盖→可直接删 UI 版 |
| `PlayerUITests.testDownloadSheetShowsThreeTiers` | 下沉逻辑 | 下载弹层 standard/high/lossless 三档按钮存在 | `QualityTier` 三档；`StreamRulesTests.testTierIsDerivedFromMeasuredKbps`、`testHighTierPreferredOverStandard`、`testLosslessOnlyWinsWhenAskedFor`、`DownloadEngineTests` 已覆盖→可直接删 UI 版 |
| `PlayerUITests.testFontSizeSyncsBetweenSettingsAndPlayer` | 下沉逻辑 | 设置选“特大”→播放页字号同步→播放页循环回“跟随系统”→设置同步 | `SettingsPoliciesTests.testClamp(.string("extraLarge"), for: .lyricFont)` 只覆盖取值；设置↔播放页同一真源读取未覆盖 **→ 需新增逻辑断言** |

### RecognizeUITests — 12 条 / 约 8.0 min / 保留主路径 1、改薄 1、下沉逻辑 10（已覆盖 10）、删-布局耦合 0、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `RecognizeUITests.testRecognizeStartsCountdownAndCancels` | 保留主路径 | 识曲 idle→聆听→倒计时→取消回 idle；听 N 秒菜单；切离 Tab 自动停；识曲关键旅程。建议改薄：删时长菜单/切 Tab 细分支 | UI 主路径 |
| `RecognizeUITests.testMainPlayQueuesMainPlusOtherVersions` | 改薄 | 结果卡信息→点播放→自动开播放页→队列=主+其它版本（来源“来自识曲”）；夹带 72pt 行高/徽标/证据文案。建议改薄保留“结果卡→播放→队列” | 引擎/规则由 `RecognizeEngineTests`/`RecognizeRulesTests` 覆盖；72pt 是布局 |
| `RecognizeUITests.testOtherVersionRowQueuesOtherVersions` | 下沉逻辑 | 点其它版本行→队列=其它版本整列、当前=所点行 | `RecognizeRulesTests.testOtherVersionsKeepsSameSongExcludesMainAndDedupes`、`testOtherVersionsSortOrder`、`RecognizeEngineTests`、`PlaybackQueueTests` 已覆盖→可直接删 UI 版 |
| `RecognizeUITests.testClipIsNotChosenAsMain` | 下沉逻辑 | 片段候选不当主结果，片段进其它版本 | `RecognizeEngineTests.testClipCandidateDoesNotBecomeMainAndStudioWins`、`RecognizeRulesTests.testResolveRejectsClipCandidateAndClipResult` 已覆盖→可直接删 UI 版 |
| `RecognizeUITests.testCoverFallsBackToPlatformOriginal` | 下沉逻辑 | 翻唱不抢主，回落平台原唱、徽标/证据含候选 | `RecognizeEngineTests.testFallbackToPlatformOriginalWhenNoCandidatePassesGate`、`RecognizeRulesTests.testFallbackOriginalPicksPlatformMarkedOriginalSameSongNonClip` 已覆盖→可直接删 UI 版 |
| `RecognizeUITests.testSameNameOtherSingerDoesNotAutoplay` | 下沉逻辑 | 同名不同歌手不给主结果播放键/不自动播；其它版本可播 | `RecognizeEngineTests.testSameTitleDifferentSingerDoesNotAutoplay` 已覆盖→可直接删 UI 版 |
| `RecognizeUITests.testNoMatchShowsRetry` | 下沉逻辑 | “这次没听出来”→重试按钮/文案、不显示结果卡→重试回聆听 | `RecognizeEngineTests.testBothChannelsEmptyIsNoMatch`、`RecognizeRulesTests.testRecognizeCopyLiteralsAndTemplates` 已覆盖→可直接删 UI 版 |
| `RecognizeUITests.testChannelFailureShowsReason` | 下沉逻辑 | “识别没成功”→酷狗/网易失败原因、再试一次 | `RecognizeEngineTests.testBothChannelsFailProducesChannelFailedWithReadableReason`、`RecognizeRulesTests.testFailureCopyRecognizeEntries` 已覆盖→可直接删 UI 版 |
| `RecognizeUITests.testNoPermissionShowsSettingsGuidance` | 下沉逻辑 | 无麦克风权限标题/说明/“去设置”/再试一次 | `RecognizeEngineTests.testPermissionDeniedFailsWithoutPausingOrStartingCapture`、`RecognizeCopy` 文案已覆盖→可直接删 UI 版（“去设置”系统跳转属集成） |
| `RecognizeUITests.testQuietEnvironmentShowsTooQuietCopy` | 下沉逻辑 | “几乎没听到声音”说明/再试一次 | `RecognizeEngineTests.testTooQuietFailsAndThresholdBoundaryPasses`、`RecognizeRulesTests.testRecognizeCopyLiteralsAndTemplates` 已覆盖→可直接删 UI 版 |
| `RecognizeUITests.testNeteaseUnavailableDegradesToKugou` | 下沉逻辑 | 网易不可用/酷狗成功→照常出结果、证据标酷狗不标早命中 | `RecognizeEngineTests.testNeteaseFailureKugouSuccessUsesKugou` 已覆盖→可直接删 UI 版 |
| `RecognizeUITests.testHistoryAppearsPlaysAndClears` | 下沉逻辑 | 识别写历史、点历史行整列队列、设置清空归零、空态 3 条提示 | `RecognizeEngineTests.testHistoryReadWriteAndClearForwarding`、`LibraryDataAdminTests.testClearRecognizeHistoryZeroesOnlyRecognizeHistory` 已覆盖→可直接删 UI 版 |

### SearchFocusUITests — 7 条 / 约 1.9 min / 保留主路径 1、改薄 1、下沉逻辑 3（已覆盖 3）、删-布局耦合 1、删-重复 1

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `SearchFocusUITests.testKeyboardSurvivesEveryCharacter` | 改薄 | 逐字符输入后文本正确、键盘一直在；建议并入搜索主路径一次断言 | 键盘/焦点为 UI 呈现；`SearchSuggestionPolicyTests` 覆盖输入门槛 |
| `SearchFocusUITests.testSubmitShowsStatusOrFailure` | 保留主路径 | 提交搜索→状态行或失败提示出现、键盘收起；搜索关键旅程 | UI 主路径（状态文案由 `SearchStatusTextTests` 覆盖） |
| `SearchFocusUITests.testSingleLatinCharacterDoesNotShowSuggestions` | 下沉逻辑 | 单拉丁字符不弹联想、未提交不出结果、键盘保持 | `SearchSuggestionPolicy`；`SearchSuggestionPolicyTests.testSingleLatinCharacterDoesNotSuggest`、`testDebounceAndLimitHaveSingleSource` 已覆盖→可直接删 UI 版 |
| `SearchFocusUITests.testEditingAfterResultsKeepsResultsBehindAndResubmitDismissesKeyboard` | 删-重复 | 结果后继续编辑键盘回来、旧结果保留、再提交收键盘 | 与 `testSubmitShowsStatusOrFailure` 的提交/键盘主路径重复；结果保留是 UI 呈现 |
| `SearchFocusUITests.testClearReturnsToPlaceholder` | 删-布局耦合 | 清空按钮→空/占位文案、键盘保持 | 占位文案与焦点呈现 |
| `SearchFocusUITests.testScopePillsSwitchResultsAndEmpty` | 下沉逻辑 | 范围胶囊（综合/歌手）切换→结果/空态/选中态 | `SearchRulesTests`（scope all/title/artist/album）、`SearchEngineTests.testArtistScopeRequiresStrictArtistEquality`、`SearchPolicies` 已覆盖→可直接删 UI 版 |
| `SearchFocusUITests.testLocateButtonInResults` | 下沉逻辑 | 当前曲在结果里→定位不报错 Toast、结果列表不丢 | `ListLocate`；`ListLocateTests.testExactIDReturnsScroll` 已覆盖→可直接删 UI 版 |

### SettingsUITests — 13 条 / 约 12.2 min / 保留主路径 1、改薄 0、下沉逻辑 11（已覆盖 8 + 需新增 3）、删-布局耦合 1、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `SettingsUITests.testSettingsShowsElevenGroupsAndNoRetiredEntries` | 删-布局耦合 | 11 组齐全/标题、各控件存在、应下线项不出现、开关集合固定 | 页面结构与文案（非像素，但属布局/呈现） |
| `SettingsUITests.testAppearancePersistsAcrossRelaunchAndDarkKeepsTabsReachable` | 保留主路径 | 设置→深色→重启保留；深色下五 Tab 可达；关键设置旅程。建议改薄：删五 Tab 遍历（五 Tab 已有 JZMusicHelper 用例） | 设置主路径；`AppearanceThemeTests` 覆盖配色/对比度，`DataFoundationTests.testSetPersistsAndReloads` 覆盖持久化 |
| `SettingsUITests.testLyricsFontPersistsAndCacheClearNeedsConfirm` | 下沉逻辑 | 歌词字号“特大”重启保留；歌词缓存上限步进；清空取消不变/确认归零 | `LyricsCacheStoreTests.testClearEmptiesAndKeepsZeroCount`、`testLimitEvictsOldestFirst`、`SettingsPoliciesTests.testClamp(.string(...))` 覆盖清空/取值；跨重启字号单一真源未覆盖 **→ 需新增逻辑断言** |
| `SettingsUITests.testPlaybackCacheClearNeedsConfirmAndZeroesUsage` | 下沉逻辑 | 播放缓存上限/用量文案、清空取消不变/确认归零 0 首 0.0 MB | `MediaCacheUsageRulesTests` 覆盖用量口径；清空动作（删音频+sidecar、下载不受影响）在适配层无逻辑测试 **→ 需新增逻辑断言** |
| `SettingsUITests.testDataClearActionsZeroCounts` | 下沉逻辑 | 最近播放/搜索/识曲三类清空取消不变、确认归零 | `LibraryDataAdminTests.testClearSearchHistoryZeroesOnlySearchHistory`、`testClearRecentPlaysZeroesOnlyRecentPlays`、`testClearRecognizeHistoryZeroesOnlyRecognizeHistory` 已覆盖→可直接删 UI 版 |
| `SettingsUITests.testStorageBackupReadbackAndExportNote` | 下沉逻辑 | iCloud 开关→读回状态切换、提示文案；导出收藏提示 | `SettingsPoliciesTests` 覆盖 bool clamp、`FavoritesExporterTests`/`ExportPoliciesDiagnosticsTests` 覆盖导出；备份排除读回状态映射无逻辑测试 **→ 需新增逻辑断言** |
| `SettingsUITests.testAboutShowsVersionCopyrightRetentionAndDiagnostics` | 下沉逻辑 | 关于页版本格式、数据/续签/保留/诊断/反馈/导出/版权文案、导出诊断成功 | `AboutCopyTests`（全部文案 + G15 禁词）、`DiagnosticsExportBuilderTests`、`ExportPoliciesDiagnosticsTests`、`DiagnosticsExporterTests` 已覆盖→可直接删 UI 版 |
| `SettingsUITests.testPlaybackDiagnosticsPageShowsCountLastLaunchAndCopy` | 下沉逻辑 | 播放诊断页“记录最近 200 条”、记录条数、上次启动、复制全部/空态 | `LaunchStateStoreTests`（上次启动/干净退出）、`DiagnosticsExportBuilderTests`、`ExportPoliciesDiagnosticsTests` 已覆盖→可直接删 UI 版 |
| `SettingsUITests.testSaveLocationOpensSharedSheetAndCloses` | 下沉逻辑 | 设置保存位置行→共享弹层（新建/恢复默认/关闭）→回设置 | `DownloadEngineTests.testSaveLocationDelegatesAndRejectsUnwritable` 覆盖校验；sheet 结构为呈现 → 可直接删 UI 版 |
| `SettingsUITests.testDownloadAndRecognizeSettingsPersistAcrossRelaunch` | 下沉逻辑 | 车载自动播放/识曲 20 秒/仅 Wi‑Fi/后台下载/通知开关重启保留、通知默认关、权限不弹窗 | `SettingsPoliciesTests`（默认/取值/clamp）、`DataFoundationTests.testSetPersistsAndReloads`、`RecognizeEngineTests.testDurationNormalizationDrivesCountdownAndTotal`、`DownloadNotificationCopyTests` 已覆盖→可直接删 UI 版 |
| `SettingsUITests.testHeartbeatFamiliaritySliderAndDislikeCount` | 下沉逻辑 | 熟悉度滑杆两端/默认档文案、不感兴趣 0 首、恢复 disabled | `SettingsPoliciesTests.testFamiliarityTextBoundaries`、`HeartbeatMixTests.testOldShareScheduleMatchesFamiliarityText`、`HeartbeatSignalStoreTests` 已覆盖→可直接删 UI 版 |
| `SettingsUITests.testPlaylistImportEntryShowsCountAndOpensScreen` | 下沉逻辑 | 设置→歌单入口“已导入 1 个”→导入页列表/清空/返回计数仍在 | `PlaylistImportEngineTests.testImportDedupeReplaceAndPersistence`、`testRemoveAndRemoveAll`、`PlaylistImportParserTests` 已覆盖→可直接删 UI 版 |
| `SettingsUITests.testPlaylistImportScreenImportsLinkShowsTruncationFailureAndClears` | 下沉逻辑 | QQ 链接导入成功/截断文案、乱文失败不落盘、清空二次确认回空态 | `PlaylistImportEngineTests.testOver1000IsCappedAndReportedAsTruncated`、`testRemoveAndRemoveAll`、`testAdapterFailureDoesNotWriteOrOverwrite`、`PlaylistImportRulesTests.testSuccessCopyTruncationAndMismatch`、`testFailureCopyRoutesImportCodes`、`PlaylistImportParserTests` 已覆盖→可直接删 UI 版 |

### SleepUITests — 14 条 / 约 10.6 min / 保留主路径 1、改薄 1、下沉逻辑 11（已覆盖 11）、删-布局耦合 1、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `SleepUITests.testSidebarEntryOpensSleepWithoutPlaceholder` | 保留主路径 | 侧栏唯一入口→助眠页、无占位/第二入口、返回；关键入口旅程。建议改薄：删品牌/占位文案精确断言 | UI 主路径 |
| `SleepUITests.testPreparingShowsLoadingCopyAndAccessibilityThenPlaying` | 下沉逻辑 | preparing→“正在加载”→卡片 a11y 加载中→“正在播放”、不提前说在播 | `SleepEngine`/`SleepCopy`；`SleepEngineTests.testSnapshotStreamPublishesPreparingThenPlaying`、`SleepCopyTests.testMixBarCopy`/`testAccessibilityCopy` 已覆盖→可直接删 UI 版 |
| `SleepUITests.testPrefetchOnEntryAndCategorySwitchWarmsCacheWithoutDownloads` | 下沉逻辑 | 进页预热缓存 21MB→切分类 25MB→点播命中不增缓存、不标下载 | `SleepEngine`/`SleepAssetStore`；`SleepEngineTests.testPrefetchWarmsCurrentCategoryAndBuiltInPresetsWithoutOwnerOrPhaseChange`、`SleepAssetStoreTests.testPrefetchPopulatesCacheOnlyAndSkipsDownloadsOrCache` 已覆盖→可直接删 UI 版 |
| `SleepUITests.testThreeLayersMixBarAndPerLayerVolume` | 改薄 | 三层混音、摘要、单层音量、关层/全关；助眠核心混音旅程。建议保留薄版：开三层+摘要+关一层 | 规则已由 `SleepEngineTests.testToggleThreeLayersAddsThreeTrimVolumesAndSummary`、`SleepEngineTests.testSetLevelClampsAppliesImmediatelyAndKeepsInactiveLevel`、`SleepCopyTests.testMixBarCopy` 覆盖 |
| `SleepUITests.testBuiltInPresetApplyCustomSaveDelete` | 下沉逻辑 | 内置“雨夜”应用、自定义保存、重置、应用、删除、空名默认“我的组合” | `SleepPresetRulesTests`、`SleepPresetStoreTests`、`SleepEngineTests.testSavePresetRulesAndPersistence`/`SleepEngineTests.testApplyPresetReplacesLayersSetsLevelsAndResumes` 已覆盖→可直接删 UI 版 |
| `SleepUITests.testCustomPresetPersistsAcrossRelaunch` | 下沉逻辑 | 自定义组合“keep2026”跨重启保留并可应用 | `SleepPresetStoreTests.testReloadFromNewStoreInstanceRestoresCustom` 已覆盖→可直接删 UI 版 |
| `SleepUITests.testTimerDialogChoicesCustomValidationAndCancel` | 下沉逻辑 | 定时 15/30/60/90/自定义/取消、1–720 校验、倒计时、关闭定时 | `SleepRulesTests.testTimerClampCustomRange`、`SleepCopyTests.testTimerCopyAndCountdown`、`SleepEngineTests` timer 已覆盖→可直接删 UI 版 |
| `SleepUITests.testDownloadCategoryCacheUsageAndRemoveAll` | 下沉逻辑 | 整类下载雨 8 条、缓存/本地字节、清理缓存、删除全部、菜单项出现/消失 | `SleepAssetStoreTests.testDownloadCategoryFollowsCatalogOrderSkipsExistingAndContinuesOnFailure`、`testRemoveAllDownloadsKeepsCache`、`testClearCacheKeepsDownloads`、`SleepAssetStoreTests.testUsageCountsOnlyPlayableExtensionsAndKnownDownloadedIDs` 已覆盖→可直接删 UI 版 |
| `SleepUITests.testSingleDownloadDeleteInSheet` | 下沉逻辑 | 弹层单条下载→下载徽标/删除按钮→删除恢复 | `SleepAssetStoreTests.testRemoveSingleDownloadLeavesCacheAndOtherDownloads`、`testDownloadSkipsAlreadyDownloadedWithoutRequest` 已覆盖→可直接删 UI 版 |
| `SleepUITests.testOfflineUndownloadedNoticeAndDownloadedStillPlays` | 下沉逻辑 | 离线已下载可播/未下载提示不选中、提示持续、关闭不打断 | `SleepAssetStoreTests.testOfflineUndownloadedThrowsOfflineWithoutRequest`、`SleepEngineTests.testOfflineUndownloadedSetsOfflineNoticeWithoutMixerCalls`、`testNoticePersistsUntilDismissedOrRetrySucceeds` 已覆盖→可直接删 UI 版 |
| `SleepUITests.testSourceFailureAndDownloadFailureNotice` | 下沉逻辑 | 取流失败/单条下载失败/整类下载失败提示，不冒充成功、不选中/不绿勾 | `SleepEngineTests.testDownloadFailureSetsNoticeAndRetryClears`、`SleepEngineTests.testSourceUnavailableNoticeAndFirstLayerFailureDoesNotResumeMusic`、`SleepCopyTests.testSleepFailureMessagesNameTheSound`/`testSleepFailureMessagesIncludeNextStep` 已覆盖→可直接删 UI 版 |
| `SleepUITests.testLeaveReturnRetainsMixAndPauseResume` | 下沉逻辑 | 离页返回保留混音/暂停/恢复、重置清空、再进不残留 | `SleepEngineTests` retained/pause/reset 已覆盖→可直接删 UI 版（离页保活接线待定） |
| `SleepUITests.testMiniPlayerHiddenOnSleepAndRestored` | 删-布局耦合 | 助眠页隐藏歌曲 MiniPlayer、切 Tab/返回恢复 | 显隐布局 |
| `SleepUITests.testSleepPausesMusicAndMusicStopsSleep` | 下沉逻辑 | 开层暂停音乐、音乐起播让位保留层、按钮状态 | `AudioSessionArbiterTests`、`PlaybackEngineTests.testSleepAcquirePausesMusicViaArbiter`、`testPlayAcquiresSessionAndTakesOverFromSleep`、`SleepEngineTests.testMusicAcquireYieldsSleepAndUserPlayResumes` 已覆盖→可直接删 UI 版 |

### SplashUITests — 3 条 / 约 0.5 min / 保留主路径 1、改薄 0、下沉逻辑 1（已覆盖 0 + 需新增 1）、删-布局耦合 0、删-重复 1

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `SplashUITests.testSplashHoldsUntilTapped` | 保留主路径 | 冷启动开屏出现并停住、首页不可点、点开屏进首页；“启动”主路径 | UI 主路径；`SplashTimelineTests` 覆盖三拍/Reduce Motion 时长，`LaunchGateTests` 覆盖门 |
| `SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash` | 下沉逻辑 | 开屏期间 `/player` 深链不弹播放页，点开后放行 | `LaunchGateTests.testWaitBeforeMarkSuspendsThenResumes` 覆盖等待门语义；App 路由/开屏接线未覆盖 **→ 需新增逻辑断言** |
| `SplashUITests.testSkipSplashEnvironmentGoesStraightToHome` | 删-重复 | 只守 `JZ_SKIP_SPLASH=1` 测试缝；其它 UI 用例启动已隐式覆盖 | 测试基础设施守卫，非用户规则 |

### SystemSurfaceUITests — 8 条 / 约 2.4 min / 保留主路径 1、改薄 0、下沉逻辑 6（已覆盖 1 + 需新增 5）、删-布局耦合 1、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `SystemSurfaceUITests.testSearchIntentOpensSearchWithKeywordAndResults` | 保留主路径 | 搜索 Intent→搜索页填“晴天”→结果行→状态、不停在其他 Tab/不弹播放页；“系统入口”主路径 | UI 主路径；`AppLinkPolicyTests`/`IntentInboxTests` 覆盖解析/队列，路由接线保持由本条 UI 守 |
| `SystemSurfaceUITests.testRecognizeIntentStartsListening` | 下沉逻辑 | 识曲 Intent→自动聆听/倒计时→舞台取消回 idle | `RecognizeEngineTests` 覆盖权限/计数/取消，`IntentInboxTests` 覆盖消息队列；`AppIntentRouter` 接线无逻辑测试 **→ 需新增逻辑断言** |
| `SystemSurfaceUITests.testPlayFavoritesIntentPlaysFavorites` | 下沉逻辑 | 真实收藏一首→playFavorites Intent→收藏页整列随机起播、队列来源“来自收藏”、不自动弹播放页 | `QueueStarterShuffleTests`、`PlaybackQueueTests`、`LibraryFavoritesTests`、`IntentInboxTests` 覆盖规则；路由接线无逻辑测试 **→ 需新增逻辑断言** |
| `SystemSurfaceUITests.testOpenDownloadsIntentLandsOnDownloads` | 下沉逻辑 | openDownloads Intent→落下载页、不弹播放页 | `AppLinkPolicyTests` 覆盖 URL 路由，`IntentInboxTests` 覆盖队列；Intent→Tab 路由无逻辑测试 **→ 需新增逻辑断言** |
| `SystemSurfaceUITests.testWidgetDeepLinkOpensDiscover` | 下沉逻辑 | `jzmusic://discover`→发现页根部、不弹播放页、无未知提示 | `AppLinkPolicyTests.testEveryKnownRouteParsesFromLiteralURLs`、`testEveryKnownRouteBuildsExpectedURLAndParsesBack` 覆盖解析；RootShell 应用路由无逻辑测试 **→ 需新增逻辑断言** |
| `SystemSurfaceUITests.testUnknownDeepLinkShowsNoticeAndStaysDiscover` | 下沉逻辑 | 未知深链→发现页+“没有对应页面”提示条、可关闭 | `AppLinkPolicyTests.testUnknownTargetsFallBackToDiscoverWithUnknownFlag` 覆盖回退；提示文案为呈现 → 可直接删 UI 版 |
| `SystemSurfaceUITests.testShareEntryExistsInMoreMenu` | 删-布局耦合 | 播放页更多菜单存在分享入口且可点、弹层能关闭 | 菜单项显隐/布局 |
| `SystemSurfaceUITests.testOpenArtistOpensSearchWithResults` | 下沉逻辑 | 更多→查看歌手→关播放页→搜索填“周杰伦”、范围选中“歌手”、出结果 | `SearchRulesTests.testScopeArtistRequiresStrictEquality`、`SearchEngineTests.testArtistScopeRequiresStrictArtistEquality`、`SearchRulesTests`/`SearchEngineTests` 覆盖范围筛选；播放页→搜索的路由无逻辑测试 **→ 需新增逻辑断言** |

### TuningUITests — 1 条 / 约 0.4 min / 保留主路径 0、改薄 0、下沉逻辑 1（已覆盖 0 + 需新增 1）、删-布局耦合 0、删-重复 0

| 方法 | 分类 | 它断言什么 / 判断 | 下沉源头与逻辑覆盖 |
|---|---|---|---|
| `TuningUITests.testTuningPanelAdjustsSavesAndPersistsAcrossRelaunch` | 下沉逻辑 | 调参入口（正式包无）→面板/封面/歌词/全局模式→圆角滑块→保存→重启保留→恢复 22pt | `VisualTuningValues` 文档编解码由 `VisualPoliciesTests.testTuningDocumentRoundTripsAndKeepsMetadata`、`testTuningDecodeRejectsUnknownSchemaAndGarbage` 覆盖；`UITuningStore` 的文件读写/防抖/重置未覆盖 **→ 需新增逻辑断言**（或按调试工具整体删，待定） |

## 3. 全表汇总

### 3.1 分类总数

| 分类 | 条数 | 占 150 |
|---|---:|---:|
| 保留主路径 | 15 | 10.0% |
| 改薄 | 8 | 5.3% |
| 下沉逻辑（已覆盖→可直接删） | 83 | 55.3% |
| 下沉逻辑（需新增逻辑断言） | 19 | 12.7% |
| 删-布局耦合 | 19 | 12.7% |
| 删-重复 | 6 | 4.0% |
| **合计** | **150** | **100%** |

说明：主路径套件终态 = 保留主路径 15 + 改薄 8 = **23 条**；下沉逻辑合计 102 条（83 + 19）。

### 3.2 各类耗时与分类计数（r126）

| 类 | 条数 | 本类耗时 | 保留 | 改薄 | 下沉-已覆盖 | 下沉-需新增 | 布局 | 重复 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| DiscoverUITests | 44 | 45.3 min | 2 | 1 | 31 | 6 | 4 | 0 |
| DownloadsUITests | 17 | 12.4 min | 2 | 2 | 5 | 2 | 5 | 1 |
| FavoritesUITests | 10 | 3.2 min | 1 | 2 | 4 | 0 | 2 | 1 |
| FavoritesScrollMemoryUITests | 1 | 1.1 min | 0 | 0 | 0 | 0 | 1 | 0 |
| HeartbeatUITests | 8 | 6.8 min | 1 | 0 | 6 | 0 | 1 | 0 |
| ImportMetadataUITests | 5 | 2.4 min | 0 | 0 | 2 | 0 | 1 | 2 |
| JZMusicHelperUITests | 1 | 0.4 min | 1 | 0 | 0 | 0 | 0 | 0 |
| PlayerUITests | 6 | 3.0 min | 2 | 0 | 2 | 1 | 1 | 0 |
| RecognizeUITests | 12 | 8.0 min | 1 | 1 | 10 | 0 | 0 | 0 |
| SearchFocusUITests | 7 | 1.9 min | 1 | 1 | 3 | 0 | 1 | 1 |
| SettingsUITests | 13 | 12.2 min | 1 | 0 | 8 | 3 | 1 | 0 |
| SleepUITests | 14 | 10.6 min | 1 | 1 | 11 | 0 | 1 | 0 |
| SplashUITests | 3 | 0.5 min | 1 | 0 | 0 | 1 | 0 | 1 |
| SystemSurfaceUITests | 8 | 2.4 min | 1 | 0 | 1 | 5 | 1 | 0 |
| TuningUITests | 1 | 0.4 min | 0 | 0 | 0 | 1 | 0 | 0 |
| **合计** | **150** | **110.5 min** | **15** | **8** | **83** | **19** | **19** | **6** |

（Discover 日志求和 45.3 min，与给定“44/45min”一致；Sleep 10.6 min 与给定“10.5min”差 0.1 为四舍五入。）

### 3.3 第一批（低风险先做）

**范围**：19 条布局耦合 + 6 条重复 + 83 条已有逻辑覆盖 = **108 条**。
**预计删除**：108 条；按 r126 单条耗时合计 **约 84.6 分钟**（不含构建/重试/查询开销变化）。
**删后剩余**：42 条（23 条主路径 + 19 条待补逻辑）。
**前置建议**：先把 19 条“需新增”留作灰区，不删；删完跑一次逻辑全量 + 23 条主路径 UI 冒烟。

精确清单（108 条；按类分组，组首给出完整 `类.方法`，组内后续方法名均沿用组首类名，即 `组首类名.方法名`）：

- **DiscoverUITests（35）**：`DiscoverUITests.testArtistDetailLoadsMoreAndPlays`、`testArtistDirectoryLoadsMoreAndOpensArtist`、`testArtistDirectorySwitchesCategoriesAndLetter`、`testBannerAutoAdvancesAndSingleStays`、`testBannerCardOpensNeteasePlaylist`、`testBannerHiddenOnFailure`、`testBilibiliHiddenOnFailure`、`testBilibiliModuleDisplayIdentityAndQueue`、`testBilibiliPageSearchKeepsOfficialRank`、`testBilibiliPageSearchNoMatch`、`testBilibiliUnresolvedSeedKeepsRowAndMessage`、`testCachedFirstFrameHasContentNoSkeleton`、`testChartSearchKeepsOfficialRank`、`testChartShowsOfficialRankAndOrder`、`testDarkAppearanceDiscoverS2Readable`、`testLatestSongsShowDateDescendingOrder`、`testListLocateShowsToastWhenCurrentNotInList`、`testMyPlaylistsClearShowsEmptyStateAndHidesModule`、`testMyPlaylistsDetailPlaySearchLocateHeartAndDelete`、`testMyPlaylistsModuleAppearsInD09OrderWithDemoImport`、`testMyPlaylistsViewAllImportRefreshesPageAndModule`、`testNeteaseHotFailureRowRetries`、`testNeteaseHotModuleQueuesWholeColumn`、`testNeteaseHotPageRankSearchAndHeart`、`testNeteaseSubRowCardsAndDetailActions`、`testNeteaseSubRowCloseKeepsSquareNeteaseSource`、`testNeteaseSubRowFailureRetries`、`testOfflineShowsFailureRowsAndNoFakeRows`、`testPlaylistDetailSearchAndQueue`、`testRecentModuleAppearsAfterPlayAndHidesAfterClear`、`testSingleSectionFailureRetriesAndRecovers`、`testSquareSwitchSortAndLoadToEnd`、`testStaleContentKeepsBlocksWithNotice`、`testTappingKuwoRowQueuesWholeColumn`、`testTappingRecentCardQueuesAllRecent`
- **DownloadsUITests（11）**：`DownloadsUITests.testArtistChipsFilterAndAllRestores`、`testCompletedRowRightColumnUsesTwoLineLayout`、`testDownloadPanelDragHandleDismisses`、`testHeaderScrollsAwayWithList`、`testHeaderShowsMyDownloadsBanner`、`testPlayerDownloadEntryOpensUnifiedPanel`、`testProgressOnlyOnDownloadingRow`、`testRetryFailedRowLeavesFailedGroup`、`testSearchAndArtistFilterAreBothRequired`、`testStatusLineAndSelectionCircleAreTappable`、`testUnresolvedSheetListsFailedAndFileMissing`
- **FavoritesUITests（7）**：`FavoritesUITests.testEmptyFavoritesShowsGuidance`、`testFavoritesSurviveRelaunch`、`testHeaderShowsMyFavoritesBanner`、`testLocateToastWhenFilteredOut`、`testRecentPlaysRecordsCurrentSong`、`testRecentRowHeartsShowFavoriteState`、`testTappingSearchResultRowAutoOpensPlayer`
- **FavoritesScrollMemoryUITests（1）**：`FavoritesScrollMemoryUITests.testFavoritesRestoresScrollAnchorAfterTabSwitch`
- **HeartbeatUITests（7）**：`HeartbeatUITests.testColdStartShowsHotReason`、`testDislikeCountRestoreAndModePersistence`、`testMoreMenuDislikeOnlyInHeartbeat`、`testNextConsumesUpcomingAndReasonChanges`、`testPlanFailureShowsNoticeWithoutSpinning`、`testQueueShowsUpcomingAndPlayNow`、`testQueueUpcomingDislikeRemovesRowWithoutInterruptingCurrent`
- **ImportMetadataUITests（5）**：`ImportMetadataUITests.testBatchWritebackEntryOpensSheetAndShowsReport`、`testClosingImportSheetReturnsToDownloadsPage`、`testDownloadMoreMenuShowsImportEntryAndOpensSheet`、`testEditEntryAbsentWithoutOpenRowAndPageDoesNotCrash`、`testStorageAuditSheetShowsDirectoriesAndCloses`
- **PlayerUITests（3）**：`PlayerUITests.testDoubleTapLyricsHeaderReturnsToCover`、`testDownloadSheetShowsThreeTiers`、`testOffsetButtonsChangeOffset`
- **RecognizeUITests（10）**：`RecognizeUITests.testChannelFailureShowsReason`、`testClipIsNotChosenAsMain`、`testCoverFallsBackToPlatformOriginal`、`testHistoryAppearsPlaysAndClears`、`testNeteaseUnavailableDegradesToKugou`、`testNoMatchShowsRetry`、`testNoPermissionShowsSettingsGuidance`、`testOtherVersionRowQueuesOtherVersions`、`testQuietEnvironmentShowsTooQuietCopy`、`testSameNameOtherSingerDoesNotAutoplay`
- **SearchFocusUITests（5）**：`SearchFocusUITests.testClearReturnsToPlaceholder`、`testEditingAfterResultsKeepsResultsBehindAndResubmitDismissesKeyboard`、`testLocateButtonInResults`、`testScopePillsSwitchResultsAndEmpty`、`testSingleLatinCharacterDoesNotShowSuggestions`
- **SettingsUITests（9）**：`SettingsUITests.testAboutShowsVersionCopyrightRetentionAndDiagnostics`、`testDataClearActionsZeroCounts`、`testDownloadAndRecognizeSettingsPersistAcrossRelaunch`、`testHeartbeatFamiliaritySliderAndDislikeCount`、`testPlaybackDiagnosticsPageShowsCountLastLaunchAndCopy`、`testPlaylistImportEntryShowsCountAndOpensScreen`、`testPlaylistImportScreenImportsLinkShowsTruncationFailureAndClears`、`testSaveLocationOpensSharedSheetAndCloses`、`testSettingsShowsElevenGroupsAndNoRetiredEntries`
- **SleepUITests（12）**：`SleepUITests.testBuiltInPresetApplyCustomSaveDelete`、`testCustomPresetPersistsAcrossRelaunch`、`testDownloadCategoryCacheUsageAndRemoveAll`、`testLeaveReturnRetainsMixAndPauseResume`、`testMiniPlayerHiddenOnSleepAndRestored`、`testOfflineUndownloadedNoticeAndDownloadedStillPlays`、`testPrefetchOnEntryAndCategorySwitchWarmsCacheWithoutDownloads`、`testPreparingShowsLoadingCopyAndAccessibilityThenPlaying`、`testSingleDownloadDeleteInSheet`、`testSleepPausesMusicAndMusicStopsSleep`、`testSourceFailureAndDownloadFailureNotice`、`testTimerDialogChoicesCustomValidationAndCancel`
- **SplashUITests（1）**：`SplashUITests.testSkipSplashEnvironmentGoesStraightToHome`
- **SystemSurfaceUITests（2）**：`SystemSurfaceUITests.testShareEntryExistsInMoreMenu`、`testUnknownDeepLinkShowsNoticeAndStaysDiscover`

（清单合计 35+11+7+1+7+5+3+10+5+9+12+1+2 = 108。）

### 3.4 第二批

#### A. 先补逻辑断言，再删 UI（19 条，约 13.4 min）

> 说明：JZMusicUI 当前没有测试 target。下列“模型/路由”类断言建议先把纯规则抽到 JZCore/JZDomain，或在 `ios-v3/Packages/JZMusicUI/Tests/` 新建测试 target 后落测；文件名为建议，不是现有文件。

| 要补的 UI 用例（待删） | 产品源头 | 需要补的逻辑断言（建议落点） |
|---|---|---|
| `DiscoverUITests.testRecentPageRefreshesAfterTabReentry` | JZMusicUI `TabReentrySignal`/`RecentPlaysScreen` | 重入信号触发重读；数据清空后重读得到空态/计数 0。建议抽信号规则到 JZCore，或新建 JZMusicUI 测试 target |
| `DiscoverUITests.testBilibiliKindSwitchFailureKeepsOldContent` | JZMusicUI `BiliChartModel`（commit-on-success） | selectKind 失败不提交 kind、保留旧 rows/旧选中态，保留 notice；成功才同源提交。建议 `BiliChartModelTests`（JZMusicUI 新 target 或先把提交规则抽到 JZDomain `BiliRules`） |
| `DiscoverUITests.testBilibiliPageFailureRetries` | JZMusicUI `BiliChartModel` | 无内容失败→phase failed+重试；重试成功清失败/出内容；`DiscoverRepositoryTests.testBiliChartFailureNotCachedAndOldDayKept` 只覆盖仓储层 | 
| `DiscoverUITests.testBilibiliPeriodSheetSwitchesPeriod` | JZMusicUI `BiliChartModel` + `BiliPeriodRules` | selectPeriod 成功才提交 selectedPeriod/pill/tracks；切期失败保留旧期；旧期行不再出现 | 
| `DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart` | JZMusicUI `BiliChartModel` | selectKind 成功后 kind/pill/count/rows/tab 选中同源；热歌↔二创切换清理旧期 | 
| `DiscoverUITests.testSquareSourceSwitchKuwoNetease` | JZMusicUI `PlaylistSquareModel`/`NeteasePlaylistSquareModel` | 酷我↔网易来源状态：网易隐藏排序 chip、30 卡、切回不丢缓存；建议抽来源状态规则后落测 | 
| `DownloadsUITests.testSwipeDeleteCompletedRow` | `JZDomain/Download/DownloadEngine.delete` | 删除已完成记录同时删文件/持久化；与多选删除共用。建议加到 `DownloadEngineTests` |
| `DownloadsUITests.testEditModeMultiDeleteNeedsConfirm` | `DownloadEngine.delete`（批删） | 多选删除全部生效、记录/文件/持久化一致（确认弹窗不测，属 UI） |
| `PlayerUITests.testFontSizeSyncsBetweenSettingsAndPlayer` | `SettingsStore` `.lyricFont` + 播放页读取 | 同一个 key 是唯一真源：设置写→播放页读到同值；播放页循环写回→设置读同值。建议新增 `JZDomainTests/SettingsFontSyncTests.swift` |
| `SettingsUITests.testLyricsFontPersistsAndCacheClearNeedsConfirm` | `SettingsStore` + `LyricsCacheStore` | 字号跨新 store 保留；清空缓存归零。建议补 `LyricsCacheStoreTests` / `SettingsPoliciesTests` |
| `SettingsUITests.testPlaybackCacheClearNeedsConfirmAndZeroesUsage` | MediaCache（`JZMusicAdapters/MediaCacheLive`）/`MediaCacheUsageRules` | clear 后用量 0、下载文件不受影响；建议在 JZDomain 用 fake 端口测，或把清理计划抽到 JZCore |
| `SettingsUITests.testStorageBackupReadbackAndExportNote` | `BackupExclusionLive`/`SettingsAdminPorts` | iCloud 开关 ON/OFF→读回状态文案映射；导出提示。建议新增 `BackupExclusionStatusTests` 或补 `SettingsAdminTests` |
| `SystemSurfaceUITests.testRecognizeIntentStartsListening` | `AppIntentRouter`/`IntentInbox` | startRecognition→识曲 Tab + 自动 listening；建议新增 `AppIntentRouterTests` |
| `SystemSurfaceUITests.testPlayFavoritesIntentPlaysFavorites` | `AppIntentRouter` + `QueueStarter.shuffleAll(origin: .favorites)` | playFavorites→收藏页 + 整列随机起播、origin=收藏、不自动开播放页 |
| `SystemSurfaceUITests.testOpenDownloadsIntentLandsOnDownloads` | `AppIntentRouter` | openDownloads→下载 Tab、先关播放页 |
| `SystemSurfaceUITests.testWidgetDeepLinkOpensDiscover` | `AppLinkPolicy` + RootShell 路由 | `jzmusic://discover`→发现页根部、无未知提示；解析已有，补路由应用断言 |
| `SystemSurfaceUITests.testOpenArtistOpensSearchWithResults` | 播放页更多→搜索路由 + `SearchRules` | 查看歌手→关键词=歌手、scope=artist、提交出结果、关播放页 |
| `SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash` | `LaunchGate` + App 路由 | 开屏未 mark 前深链 pending，mark 后才放行；`LaunchGateTests` 已有门语义，补接线断言 |
| `TuningUITests.testTuningPanelAdjustsSavesAndPersistsAcrossRelaunch` | `JZMusicUI/UITuningStore`（`VisualTuningValues`） | 保存/重开读回/恢复默认/防抖；`VisualPoliciesTests` 只覆盖文档编解码。**待定**：若这是调试工具，按整体删除处理即可，不一定补逻辑 |

#### B. 锁定“主路径套件”（23 条，约 12.6 min）

| 覆盖主题 | 建议保留的精确方法 |
|---|---|
| 启动 | `SplashUITests.testSplashHoldsUntilTapped` |
| 五 Tab 可达 | `JZMusicHelperUITests.testAllFiveTabsAreReachable` |
| 搜索 | `SearchFocusUITests.testSubmitShowsStatusOrFailure`、`SearchFocusUITests.testKeyboardSurvivesEveryCharacter`（改薄） |
| 播放页 | `PlayerUITests.testEveryPanelOpens`（建议改薄）、`DownloadsUITests.testTappingCompletedRowAutoOpensPlayer` |
| 歌词 | `PlayerUITests.testLyricsLineSeekAndBackToCurrent` |
| 下载/导入 | `DownloadsUITests.testImportEntryOpensImportSheetFromNonEmptyDownloads`、`DownloadsUITests.testGroupsCountSizeAndRowsAppear`（改薄）、`DownloadsUITests.testEmptyDownloadsShowsImportCallToAction`（改薄） |
| 收藏 | `FavoritesUITests.testTappingFavoriteRowAutoOpensPlayer`、`FavoritesUITests.testHeartSyncsAcrossPlayerMiniAndFavoritesPage`（改薄）、`FavoritesUITests.testSearchResultHeartLandsInFavoritesPage`（改薄） |
| 发现/歌单 | `DiscoverUITests.testModulesAppearInD09Order`（建议改薄）、`DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions`（建议改薄）、`DiscoverUITests.testShuffleDoesNotAutoOpenPlayer`（改薄） |
| 设置 | `SettingsUITests.testAppearancePersistsAcrossRelaunchAndDarkKeepsTabsReachable`（建议改薄） |
| 识曲 | `RecognizeUITests.testRecognizeStartsCountdownAndCancels`（建议改薄）、`RecognizeUITests.testMainPlayQueuesMainPlusOtherVersions`（改薄） |
| 心动 | `HeartbeatUITests.testSwitchToHeartbeatShowsReasonAndMode` |
| 助眠 | `SleepUITests.testSidebarEntryOpensSleepWithoutPlaceholder`（建议改薄）、`SleepUITests.testThreeLayersMixBarAndPerLayerVolume`（改薄） |
| 系统入口 | `SystemSurfaceUITests.testSearchIntentOpensSearchWithKeywordAndResults`（建议改薄） |

小计：1（启动）+ 1（五 Tab）+ 2（搜索）+ 2（播放页）+ 1（歌词）+ 3（下载/导入）+ 3（收藏）+ 3（发现/歌单）+ 1（设置）+ 2（识曲）+ 1（心动）+ 2（助眠）+ 1（系统入口）= 23 条。覆盖了任务要求的：启动/五 Tab、搜索、播放页、歌词、下载/导入、收藏、发现/歌单、设置、识曲、心动、助眠、系统入口。

#### C. 目标终态

- **UI 主路径 ≤30 条**：终态 23 条（上表）。
- **保留的类（12 个）**：`DiscoverUITests`（3）、`DownloadsUITests`（4）、`FavoritesUITests`（3）、`HeartbeatUITests`（1）、`JZMusicHelperUITests`（1）、`PlayerUITests`（2）、`RecognizeUITests`（2）、`SearchFocusUITests`（2）、`SettingsUITests`（1）、`SleepUITests`（2）、`SplashUITests`（1）、`SystemSurfaceUITests`（1）。
- **整体删除的类（3 个）**：`ImportMetadataUITests`（5 条：入口/关闭/自检/写回/负向）、`FavoritesScrollMemoryUITests`（1 条：滚动锚点）、`TuningUITests`（1 条：调参工具，**待定**是否保留调试工具本身）。
- **可合并**：`FavoritesScrollMemoryUITests` 若将来要保滚动记忆，可并回 `FavoritesUITests` 一条薄用例，而不是独立类；但当前判定为布局耦合，建议删。
- **终态耗时**：23 条按 r126 单条合计约 **12.6 min**（构建/设备启动另计）。

## 4. 慢测试 Top 15

> r126 日志有可解析的单条耗时（`Test Case ... passed/failed (N seconds)`），因此本表不是估算；为便于核对，附上该条在改造方案中的归属。

| # | 类.方法 | 耗时 | 归属 |
|---:|---|---:|---|
| 1 | `DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue` | 292.9s | 第一批删（S-已覆盖） |
| 2 | `DiscoverUITests.testTappingKuwoRowQueuesWholeColumn` | 188.3s | 第一批删（S-已覆盖） |
| 3 | `DiscoverUITests.testNeteaseHotModuleQueuesWholeColumn` | 173.0s | 第一批删（S-已覆盖） |
| 4 | `DiscoverUITests.testArtistDirectorySwitchesCategoriesAndLetter` | 137.8s | 第一批删（S-已覆盖） |
| 5 | `DiscoverUITests.testArtistDetailLoadsMoreAndPlays` | 121.6s | 第一批删（S-已覆盖） |
| 6 | `SettingsUITests.testDownloadAndRecognizeSettingsPersistAcrossRelaunch` | 119.8s | 第一批删（S-已覆盖） |
| 7 | `DownloadsUITests.testEditModeMultiDeleteNeedsConfirm` | 115.9s | 第二批（需新增 delete 逻辑断言） |
| 8 | `SettingsUITests.testSettingsShowsElevenGroupsAndNoRetiredEntries` | 110.1s | 第一批删（L-布局耦合） |
| 9 | `DownloadsUITests.testArtistChipsFilterAndAllRestores` | 109.9s | 第一批删（S-已覆盖） |
| 10 | `DiscoverUITests.testBilibiliPageSearchKeepsOfficialRank` | 107.2s | 第一批删（S-已覆盖） |
| 11 | `SettingsUITests.testLyricsFontPersistsAndCacheClearNeedsConfirm` | 96.4s | 第二批（需新增字号单一真源断言） |
| 12 | `RecognizeUITests.testHistoryAppearsPlaysAndClears` | 94.5s | 第一批删（S-已覆盖） |
| 13 | `DownloadsUITests.testRetryFailedRowLeavesFailedGroup` | 90.9s | 第一批删（S-已覆盖） |
| 14 | `DiscoverUITests.testSquareSwitchSortAndLoadToEnd` | 90.5s | 第一批删（S-已覆盖） |
| 15 | `DiscoverUITests.testMyPlaylistsDetailPlaySearchLocateHeartAndDelete` | 86.6s | 第一批删（S-已覆盖） |

按类看（r126 类级合计，来自同一日志）：
- Discover 45.3 min / 44 条（最大头）、Settings 12.2 min / 13 条、Downloads 12.4 min / 17 条、Sleep 10.6 min / 14 条、Recognize 8.0 min / 12 条。
- 第一批删除的 108 条覆盖了 Top 15 中的 13 条；Top 15 里只剩 2 条（115.9s、96.4s）在第二批。

## 5. 局限与待定

- **只读、未运行**：所有结论基于读源码 + r126 日志；没有验证删除第一批后模拟器上的真实通过率，也没有在真机/CI 上跑过任何一条。构建时间未计入（实际 CI 总时长还含构建）。
- **只解析了一次运行的耗时**：r126 是 2026-12-23 的一次模拟器运行，包含 XCUITest 查询、等待、动画与设备波动；单条耗时不等同于删减后的耗时。r126 基线本身有 2 条失败。
- **逻辑覆盖按规则层判断**：`JZCoreKit/Tests` 约 1684 条测试覆盖强；但 `JZMusicUI` 没有测试 target，视图模型状态（BiliChartModel 的 commit-on-success/切期、SearchModel 的编辑态、RootShell/AppIntentRouter 路由、TabReentrySignal、UITuningStore 持久化）没有逻辑测试。本稿把“规则已覆盖”与“屏幕接线/模型状态未覆盖”分开写了，19 条“需新增”就是后者的保守清单。
- **部分“已覆盖”只到规则层，接线仍需人工确认（标“待定”或备注）**：Banner 卡跳网易歌单、网易子行关闭后广场网易来源独立性、我的歌单整页导入后自动刷新、设置页歌单入口计数、助眠离页保活。这些在第一批建议删除，但删后若相关接线出问题，需要补的是路由/模型断言而不是恢复 UI 弹层细节。
- **布局/文案删除后的视觉回归**：深色可读性、页头滚动、80pt 行高、命中等 19 条布局耦合删掉后，没有像素级自动化守门；建议用截图/真机走查覆盖，不在本次只读任务范围内。
- **待定项**：
  - `TuningUITests`：是调试工具，不是用户路径；如果决定保留调参能力，可只补 `UITuningStore` 持久化逻辑测试并删 UI 用例；如果调试工具也删，则整类直接删。
  - `FavoritesScrollMemoryUITests`：滚动锚点无逻辑规则可下沉；若产品仍要“切 Tab 回原位”，需要先在 State 层抽出锚点 id 规则，再补逻辑测试，当前建议删。
  - `SystemSurfaceUITests` 5 条 Intent/路由用例：需要先做“纯路由规则可测”的抽取（目前 `AppIntentRouter` 在 JZMusicUI 且无测试 target），否则第二批无法真正删 UI。
  - `BilibiliChartModel` 的期数/切榜：如果不想为视图模型新建测试 target，可把这些 UI 用例保留为 `改薄` 而不是“下沉逻辑”；当前分类按“规则已覆盖 + 模型未覆盖 → 需新增”处理。
- **未核对**：没有逐个打开 1684 条逻辑测试的断言体做代码级逐行复核，只核对了测试名与关键断言/上下文；若把“已覆盖”清单用于删除决策，建议在第一批落地时让实现者按 `3.3` 清单逐类跑逻辑测试并抽检关键断言（尤其下载删除、设置缓存清空、备份读回这 3 个明确标为需新增的点）。

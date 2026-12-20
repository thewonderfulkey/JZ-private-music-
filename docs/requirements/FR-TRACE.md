# FR 追溯表（NFR-ARCH-010 · 架构 §11.6）

> 规则：每个 FR 登记 `FR-ID → 判据实现位置（测试名/闸号/真机用例）→ 证据路径 → 状态`。
> 状态四级：**未开始 / 有判据 / 通过（自动） / 已验（真机）**。
> 涉及真机的 FR 不写「已验」就是未完成（只有真机跑过才叫已验）。

## M1 数据地基（2026-12-13）

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-DATA-001 旧数据全量迁移（九类枚举；需求原文「八类」= 除播放缓存外的八类必须无损） | `MigrationEngineTests.testDryRunCountsAllNineCategories`（九类计数）；真机用 v2.4.234 数据跑 dry-run：收藏 252 / 最近 50 / 搜索 20 / 识曲 36 / 歌单 1 / 下载记录 688（文件 688/688 在）/ 设置 12 键 / 旁车 1359 / 播放缓存 21 | [dryrun-real.json](../../evidence/v3-M1/device/dryrun-real.json)、[device/README.md](../../evidence/v3-M1/device/README.md) | **有判据**（复制比对留 M9 真机迁移实跑） |
| FR-DATA-002 幂等 / 完成标记 / 断点续跑 / 失败不丢原数据 | `testSecondRunIsIdempotentAndSkipsDoneWork`、`testResumeAfterInterruptionContinuesRemainingCategories`、`testWritesOnlyUnderDataDirectory` | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **通过（自动）** |
| FR-DATA-003 回滚安全（旧文件永不改写，只写新目录） | `testWritesOnlyUnderDataDirectory`（写入路径全在 `Data/` 下）+ `LegacySource` 协议无写方法（结构性：编译器挡住写旧文件） | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **通过（自动）** |
| FR-SET-001 设置分组/键集合（M1 只落存储层，页面在 M5） | `SettingsStoreTests.testDefaultsBeforeAnySave`（16 个类型化 key 的默认值） | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **通过（自动）**（11 组页面见 M5 片 4） |
| FR-SET-002 外观三档切换立即生效、重启保留 | `testSetPersistsAndReloads`（写入→重载仍是新值）、`testClampingOnSet`（非法值回默认） | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **通过（自动）**（三档 UI / 重启保留见 M5 片 4） |
| FR-SET-013 设置唯一实例（禁止第二份 SettingsStore） | `testTwoConsumersSeeSameValueAndChanges`（同一实例两个消费者都收到变更）+ 闸 G05（禁止 `static let shared`）+ 闸 **G21 设置第二源**（Feature 层 UserDefaults/@AppStorage、自建 SettingsStore、设置文件/键字面量，见 M5 片 4） | [gates.txt](../../evidence/v3-M1/gates.txt) | **通过（自动）** |

## M1 新增的可执行闸

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| G05 | 新增 `static let shared` / 文件级可写全局 | `g05_singleton_whitelist_test.py`（6 种写法必红 / 合规必绿） | [gates.txt](../../evidence/v3-M1/gates.txt) |
| G10 | `Diagnostics` 读 API 出现在非诊断模块 | `g10_diagnostics_read_test.py`（读 API 必红 / 写诊断必绿） | [gates.txt](../../evidence/v3-M1/gates.txt) |

## M2 身份 + 搜索（2026-12-13）

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-SRCH-001 四平台并发 + 单平台 8 秒 | `SearchEngineTests.testDefaultBudgetIsEightSecondsAndReachesAdapters`（默认预算 = `TimeBudget.searchAllPlatforms` = 8s，且四家都收到调用）、`testInjectedBudgetTimesOutSlowPlatformWithoutBlockingSearch`（注入 300ms + 睡 10s 的 Fake → 总耗时 <1.5s、该平台 `.timeout`） | 本片 `swift-test.txt` | **通过（自动）** |
| FR-SRCH-002 合并去重（同录音一条，被合并版本留补源候选） | `testMergeDeduplicatesSameSongAcrossPlatforms`（`dedupedCount=1`、`alternates` 有 1 条）、`testMergeKeepsBracketedLiveVersionSeparate`（`晴天` 与 `晴天 (Live)` 保留 2 条） | 同上 | **通过（自动）** |
| FR-SRCH-003 平台状态行（各家条数/超时 + 合并去重数） | `testOnePlatformOfflineFailureDoesNotDropOtherPlatforms`、`testOnePlatformTimeoutKeepsOtherPlatformCounts`（失败平台 `resultCount == nil`）+ `SearchModel.statusText`（UI，`search.status` 标识） | 同上 | **有判据**（真机外观未走查） |
| FR-SRCH-004 四档范围 | `SearchRulesTests.testScopeAllMatchesAnyKeyword`、`testScopeTitleMatchesByContainment`、`testScopeAlbumMatchesByContainment`、`testScopeArtistRequiresStrictEquality` | 同上 | **通过（自动）** |
| FR-SRCH-005 范围匹配规则（包含 / 歌手严格相等 / 繁简折叠） | `SearchRulesTests.testScopeTitleFoldsTraditionalAndCase`、`testScopeArtistFoldsTraditionalVariants`、`testScopeArtistDoesNotTreatAliasOrCaseVariantAsMatch`、`testScopeArtistMatchesAnyArtistEntry` | 同上 | **通过（自动）** |
| FR-SRCH-006 联想（300ms 防抖 + 2.5s 预算 + 框下展开） | `SearchEngineTests.testSuggestDeduplicatesCapsAndSkipsFailedPlatforms`（上限 8、去重、失败平台不进）；防抖与面板位置在 `SearchModel` / `SearchHeader`（固定 header 下沿） | 同上；UI 待模拟器截图 | **有判据** |
| FR-SRCH-007 未提交不出空态 / 清空回未搜索态 | `SearchModel.Phase` 状态机（`input != submitted` 时回 `.typing`；`clearInput` 回 `.idle`）+ `SearchFocusUITests.testClearReturnsToPlaceholder` | 同上 | **有判据** |
| FR-SRCH-008 搜索历史 20 条去重 / 点胶囊 / 清空 | `LibraryStoreTests.testRecordDedupesAndMovesKeywordToFront`、`testHistoryIsCappedAtTwentyNewestFirst`、`testClearSearchHistoryEmptiesAndPersists`、`testHistorySurvivesNewStoreInstance`、`testLoadTruncatesOversizedStoredHistory` | 同上 | **通过（自动）** |
| FR-SRCH-009 点行 = 当前结果列整列队列 | **M3 已接**：`PlaybackQueueTests.testMakeUsesWholeVisibleColumnAsQueue` + `SearchScreen` 回调改为 `([DisplayedTrack], TrackID)` + 闸 G16 | 本片 `swift-test.txt`、`gates.txt` | **通过（自动）**（真机点行待 M3 收尾）；**UI 对齐片（2026-12-20）**：P6-A 已拍板「自动打开播放页」= **点行 + 播放全部**自动开、**随机不自动开**；旧版实测 `SearchTabView:425 showPlayer=true`；**阶段 1：点行/播放全部/随机都不自动开**；**阶段 2 实施**（见文末「UI 对齐片」） |
| FR-SRCH-010 结果行收藏 | — | — | **未开始**（LibraryStore 收藏在 M5） |
| FR-SRCH-011 分页（每页 20 / 上限 400 / 到底提示） | `testHasMoreFalseWhenResultsBelowLimit`、`testHasMoreTrueOnFirstPageAndFalseOnLastPage`；「已经到底了」在 `SearchScreen` | 同上 | **有判据** |
| FR-SRCH-012 无音源置灰 | — | — | **未开始**（M4 播放页） |
| FR-SRCH-013 定位当前播放 | — | — | **未开始**（M4 播放页）；**UI 对齐片（2026-12-20）**：已拍板（P11/P12，U34/U27）→ **阶段 2 实施**（见文末「UI 对齐片」） |
| FR-SRCH-014 播放页点歌手开歌手档搜索 | — | — | **未开始**（播放页 M4） |
| FR-SRCH-015 焦点硬判据（逐字符键盘不丢） | 闸 **G07**（TextField 在 List/Form/Section header/if 块必红，带考试）+ `SearchFocusUITests.testKeyboardSurvivesEveryCharacter`（逐字符断言键盘存在） | `gates.txt`；模拟器日志待 CI | **有判据**（真机逐字符待 M9 矩阵） |
| FR-FAV-005 搜索历史（与 FR-SRCH-008 同） | 同 FR-SRCH-008 | 同上 | **通过（自动）** |

## M2 新增的可执行闸

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| G07 | `TextField` 出现在 `List`/`Form`/`Section(header:)`/`if` 条件块（焦点丢失根因） | `g07_focus_structure_test.py`（三种红样本必红 / 固定 header 必绿 / 同行逃逸） | `gates.txt` |
| G09 | 白名单外另写 `normTitle`/`identityKey`/`titleSimilarity`/`VersionClass`，或 `lowercased()+contains` 判同曲 | `g09_identity_second_source_test.py`（四种红样本必红 / 调用 IdentityEngine 必绿） | `gates.txt` |

## M3 取流 + 播放（2026-12-13）

> 状态口径：**通过（自动）** = 本机 `swift test` 已断言；**有判据** = 判据存在但还有一半在真机/模拟器；**未开始** = 本片明确不做。

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-SRC-001 取流顺序固定（本地→缓存→本平台并行→择优→补源→验真） | `StreamEngineTests.testLocalFileWinsOverNetworkWithoutAnyRequest`、`testCacheIsUsedWhenIdentityMatches`、`testCrossPlatformRescueIsUsedWhenOwnPlatformFails`、`testRescueIsNotTriedWhenOwnPlatformSucceeds` | 本片 `swift-test.txt` | **通过（自动）** |
| FR-SRC-002 禁串行叠加，总预算 ≤8s | `TimeTests.testTimeBudgetMatchesRequirementTable`（8s/3s/4s/2s 常量）+ `StreamEngineTests.testSlowBackendIsCutAtItsDeadlineWithoutBlockingTheRest`（慢腿睡 10s，整轮 <5s 返回） | 同上 | **通过（自动）** |
| FR-SRC-003 音源可替换（新增后端只改适配器） | 结构性：`StreamAdapting` + `StreamAdapterRegistry`；新增 = 一个实现文件 + 注册一行 | 同上 | **有判据（结构性）** |
| FR-SRC-004 接口自报不可信，端上验真 | `StreamRulesTests.testSniffRecognizesEverySupportedContainer`、`testSniffFindsContainerBehindLeadingJunk`、`testBitrateIsBytesTimesEightOverDuration` | 同上 | **通过（自动）** |
| FR-SRC-005 物理合理性闸（伪无损/离谱码率） | `testImplausibleBitrateIsRejectedByContainerCeiling`、`testRejectsFakeLosslessBitrate`、`testDurationMismatchUsesSameRecordingTolerance` | 同上 | **通过（自动）** |
| FR-SRC-006 占位/加密/假 200 拒收 | `testPlaceholderDetectedOnlyWhenDurationSuggestsRealSong`、`testRejectsPlaceholderAudio`、`testEncryptedPackagesAreRejected`、`testRejectsEncryptedURL`、`testMarkupIsRejected`、`StreamEngineTests.testFakeHTML200IsRejected` | 同上 | **通过（自动）** |
| FR-SRC-007 坏源黑名单（切歌清空 / 同曲最多 3 条） | `testBlacklistClearsWhenTrackChanges`、`testBlacklistStopsAfterThreeSources`、`testBlacklistDoesNotDuplicateSameURL` | 同上 | **通过（自动）** |
| FR-SRC-008 离线短路 ≤1s、不换源、不跳歌 | `StreamEngineTests.testOfflineWithoutCacheReturnsOfflineWithoutHittingNetwork`（不发任何请求）、`PlaybackReducerTests.testOfflineNeverSkipsForAnyIntent` | 同上 | **通过（自动）** |
| FR-SRC-009 失败分类驱动不同行为 | `AppFailure` 枚举 + `PlaybackReducerTests.testUserTappedFailureStaysOnThatSong` / `testAutoNextFailureSkipsButStopsAfterLimit`（两类失败两种行为） | 同上 | **通过（自动）** |
| FR-SRC-010 音源详情（不暴露直链） | `ResolvedAudio` 不含对外直链字段；详情 UI 在 M4 | — | **未开始**（M4 页面） |
| FR-SRC-011 音质三档 | `QualityTier` 三档 + `QualityPicker.tier(for:container:)`；档位 UI 在 M5 设置页 | 同上 | **有判据**（UI 未做） |
| FR-SRC-012 非 https 只许白名单 | 结构性：接口地址集中在 `StreamEndpoints`，一律 https | — | **有判据（结构性）** |
| FR-PLAY-001 基础控制（播放/暂停/上下首/拖动松手才 seek） | `PlaybackReducerTests.testPauseAndResumeFollowPhase`、`testSeekClampsWithinDuration`、`testNextAndPreviousFollowMode` | 同上 | **通过（自动）** |
| FR-PLAY-002 四模式固定顺序 + 持久化 | `PlaybackQueueTests.testModeCycleFollowsFixedOrder`、`PlaybackReducerTests.testSetModeToShuffleBuildsDeterministicOrder`、`PlaybackEngineTests`（`settings.savePlaybackMode`） | 同上 | **通过（自动）** |
| FR-PLAY-003 点行 = 整列队列（唯一入口） | `PlaybackQueueTests.testMakeUsesWholeVisibleColumnAsQueue`、`testMakeReturnsNilWhenTappedTrackIsNotInVisibleColumn`、`testMakeReturnsNilForEmptyColumn`；闸 **G16**（`g16_queue_entry.py` + 考试：手工造 `PlayQueue` / `playSingle` / 只收一首的入口必红） | 同上 + `gates.txt` | **通过（自动）** |
| FR-PLAY-004 播放全部 / 随机不丢歌 | `testAllKeepsOrderAndOrigin`、`testShuffledLosesNoTrackAndIsDeterministicForSameSeed`、`testShuffledDiffersAcrossSeeds`；**UI 对齐片（2026-12-20）**：P6-A 旧版实测「播放全部」自动开播放页、「随机」不自动开（`LibraryView:235`/`DownloadsTabView:1356`/`BiliChartView:518` 只 `replaceQueue`）；阶段 1 两者均不自动开；阶段 2 实施 | 同上 + [S1 证据索引](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md)（P6 未做） | **通过（自动）**；**UI 对齐片：阶段 1 未做自动开页；阶段 2 实施**（见文末「UI 对齐片」） |
| FR-PLAY-005 推进（单曲重播/列表取模/随机不重复/心动末尾不回） | `testRepeatOneKeepsSameIndex`、`testRepeatAllWrapsAround`、`testHeartbeatStopsAtEndInsteadOfWrapping`、`testShufflePlaysEveryTrackExactlyOncePerRound`、`testShuffleReshuffleDoesNotStartWithJustFinishedTrack` | 同上 | **通过（自动）** |
| FR-PLAY-006 失败不替用户跳歌（自动续播最多连跳 3） | `testUserTappedFailureStaysOnThatSong`、`testAutoNextFailureSkipsButStopsAfterLimit`、`testAutoNextFailureDoesNotSkipPastQueueEnd`、`PlaybackEngineTests.testUserTapFailureKeepsCurrentSong`、`testAutoNextFailureAdvancesUntilLimit` | 同上 | **通过（自动）** |
| FR-PLAY-007 预取窗口 20–30s、重试 ≤2 | `testPrefetchTriggersInsideTwentyToThirtySecondsWindow`、`testPrefetchDoesNotTriggerOutsideWindow`、`testPrefetchRetriesThenFails` | 同上 | **通过（自动）** |
| FR-PLAY-008 后台连播接续 ≤1s | 真机锁屏：`final-07-lock-woken.png` `1:39` → `final-08-lock-woken2.png` `1:59`（20 秒内继续前进） | [evidence/v3-M3/device](../../evidence/v3-M3/device/README.md) | **已验（真机 2026-12-13）** |
| FR-PLAY-009 锁屏/控制中心/耳机键 | `NowPlayingPort` + `NowPlayingCenter`；`PlaybackEngineTests.testRemoteCommandIsForwardedToReducer`；真机锁屏页显示封面/歌名/歌手/进度 `1:39 / -2:51` + 暂停键 | 同上 | **已验（真机 2026-12-13）** |
| FR-PLAY-010 拔耳机/断蓝牙暂停并落盘 | `testHeadphoneUnplugPausesAndPersists`、`PlaybackEngineTests.testHeadphoneUnplugPausesViaAudioEvent` | 同上 | **通过（自动）** |
| FR-PLAY-011 播放缓存（整首/只存验真/复用复核身份/上限淘汰） | 读/复核：`testCacheIsRejectedWhenIdentityDoesNotMatch`、`testCacheIsUsedWhenIdentityMatches`；**写入接线（M5 S4 补，原 M3 缺口）**：`StreamEngine.resolve` 播放解析成功后异步 `cache.store`（下载档位入口不写、本地/缓存源不写）；`MediaCacheLive.store` 带请求头整首下载 + 落盘后再验（体积/容器/非 HTML/非加密）+ 侧车；测试 `testPlaybackResolveStoresVerifiedNetworkAudioInCache`、`testDownloadQualityResolveDoesNotWritePlaybackCache`、`testLocalFileResolveDoesNotWritePlaybackCache`；设置页统计/清空见 M5 片 4 | 本片 `swift-test.txt` + 真机 `device/settings/`（播在线歌→已缓存 1 首→清空归零） | **有判据**（写入+统计 + 真机；离线播已缓存留 M9） |
| FR-PLAY-012 当前曲记忆（**M8-S1 r2 覆盖：起播即记住、重开暂停、自然播完归 0、仅无历史热门**） | 旧「恢复三条件」已退役；`PlaybackReducerTests`（`testRestoreLoadsMemoryAsPausedWithoutResolveOrPlay`、`testRestoreKeepsAnyProgressIncludingShortAndNearEnd`、`testRestoreNormalizesCompletedMemoryToZero`、`testRestoreRejectsOnlyInvalidQueueMemory`、`testPlayFromRestoredPauseStartsAtSavedProgress`、`testPlayFromCompletedPauseRestartsFromZero`）；`PlaybackEngineTests`（`testSnapshotIsRestoredAsPausedWithoutAutoPlay`、`testCompletedSnapshotRestoresPausedAtZero`、`testModePersistsAcrossRestart`）；`CarAudioRulesTests`/`CarAudioCoordinatorTests`（任意进度→restore、自然播完→restore+play、无有效记忆→热门）；`AudioSessionArbiterTests`（启动混音路由观察不占 owner）；真机新口径待 D-C / 自动轮（`sys.car.resume_gate` 等，**人工未验**） | `swift-test.txt`（1514/0）、`device/system`（自动轮已跑：pre/about/export/share；人工段待跑） | **本机通过（r2）；真机人工段未验** |
| FR-PLAY-013 起播状态重置只有一份实现 | 结构性：`AudioPlayerPort.load(_:at:)` 是唯一入口（从头播 = `at: 0`）；`PlaybackEngineTests.testStartQueueResolvesLoadsAndPlays` 断言 `loadedPositions == [0]` | 同上 | **有判据（结构性）** |
| FR-PLAY-014 音频会话（不主动打断别的 App） | `AudioSessionPort` + `AudioSessionLive` | — | **有判据**（真机未验） |
| FR-PLAY-015 进度/总时长以实测为准 | `AudioFacts.measuredDuration` + `PlaybackReducerTests.testResolveSuccessLoadsAudio`（实测时长覆盖种子时长） | 同上 | **通过（自动）** |
| FR-PLAY-016 分享不含直链 | — | — | **未开始**（M5/M8） |
| FR-PLAY-017 播放页可到达 | — | — | **未开始**（M4 播放页） |
| FR-SYS-001 锁屏显示封面/歌名/进度 | `NowPlayingCenter`（`MPNowPlayingInfoCenter`）；真机锁屏页 + 控制中心均显示封面/歌名/歌手/进度 | [evidence/v3-M3/device](../../evidence/v3-M3/device/README.md) | **已验（真机 2026-12-13）** |
| FR-SYS-002 后台音频不静默停 | `Info.plist` 后台音频模式；`testEnterBackgroundPersistsSnapshot`；真机锁屏 20 秒后进度 `1:39` → `1:59` | 同上 | **已验（真机 2026-12-13）** |

## M3 新增的可执行闸

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| G16 | 手工构造 `PlayQueue`（绕过唯一工厂）、`playSingle`/`playOnly` 类辅助、只收单首歌的播放入口 | `g16_queue_entry_test.py`（4 种红样本必红 / 工厂调用·整列入口·白名单·同行逃逸 必绿） | `gates.txt` |

## M3 未接线说明（诚实登记）

- 播放页（FR-PLAY-017）、音源详情（FR-SRC-010）、分享（FR-PLAY-016）属 M4/M5 页面，本片只交引擎与数据。
- 真机项已在 2026-12-13 用 iPhone15,4（iOS 27.2.1，包 `4f721c31` / CI run #19）跑完：点歌出声、锁屏与控制中心显示、锁屏后台连播（1:39→1:59）、断点恢复（快照 15.0 → 冷启动 0:26 → 0:47）全部通过。**FR-PLAY-011 播放缓存只有单元判据，真机复核留 M9。**
- 真机走查修掉两个真问题：搜索历史胶囊文字不可见（`f528c0fa`）、断点快照被误清（`4f721c31`）。

## M2 未接线说明（诚实登记）

- 收藏心形、无源置灰、定位当前播放分别依赖 M5/M4，本片不做。
- 搜索页尚未接进 5 Tab（架构无搜索 Tab）：入口是发现页占位顶部的搜索框（`search.entry`），点进去 push `SearchScreen`。

## M1 未接线说明（诚实登记）

- `MigrationEngine` 已实现且判据通过，但**尚未接进 App 启动**：真正跑复制属于 M9「迁移实跑」，本片只交引擎 + 只读演练证据，避免在无 UI 提示时改写用户数据。
- 设置页（FR-SET-001 的界面）在 M5；本片只交唯一实例与持久化，AppContainer 已注入并加载。

## M4 歌词 + 播放页（2026-12-13）

> 状态口径同 M3：**通过（自动）** = 本机 `swift test` 断言；**有判据** = 判据存在但一半在模拟器/真机。

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-LYR-001 取词单一入口 / 8s 硬截止 / 并发共享 | `LyricsEngineTests.testConcurrentCallsShareOneNetworkRound`（3 路并发只发 1 次）、`testHardDeadlineCutsHangingSource`（300ms 预算切掉挂死源） | 本片 `swift-test.txt` | **通过（自动）** |
| FR-LYR-002 每条候选过身份闸 | `LyricsPolicyTests.testIdentityGateRejectsLiveLyricsPastedOntoStudioSong`、`LyricsEngineTests.testIdentityRejectedCandidateNeverBecomesLyrics`、`LyricsAdapterParsingTests.testKugouSearchRejectsLiveCandidateForStudioSong` | 同上 | **通过（自动）** |
| FR-LYR-003 逐字 / 行级 / Reduce Motion | 解析：`LyricsParsingTests.testRealKrcDecryptsToSixtyThreeLinesWithAbsoluteWordTimes`、`LyricsAdapterParsingTests.testNeteaseYrcProducesWordLevelLines`、`testKugouKrcDownloadDecodesSixtyLinesWithWordLevel`；渲染：`LyricsPane.lineText`（有 words 才逐字，Reduce Motion 跳行） | 同上 + [真机逐字/普通两屏](../../evidence/v3-M4/device/README.md) | **已验（真机）** |
| FR-LYR-004 当前行强调 / 点行 seek / 回到当前 | `PlayerUITests.testLyricsLineSeekAndBackToCurrent`（点第 3 行 → 位置变化；滚开 → 回到当前）；真机 `M4_LYR_EVIDENCE.json`（点「泪也小心翼翼的流」→ `00:14→00:41`，滚开出现「回到当前」）；**UI 对齐片（2026-12-20，P10-A/C8）**：当前行加粗白（调参可定）、其他行 17pt/白 55%、行距 3、点行 seek 带触觉、4s 自动回位；`PlayerUITests`、`VisualPoliciesTests.testLyricInteractionMetricsMatchApprovedDecision` | `build/v3-uitest.log` + [真机 seek 三屏](../../evidence/v3-M4/device/README.md) + [S1 证据索引](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md)（C8） | **已验（真机 M4 旧版点行/回到当前）**；**UI 对齐片：阶段 1 已落码（模拟器 UI 回归进行中；真机逐字/4s 自动回位未验）** |
| FR-LYR-005 偏移按单曲记忆 | `LyricsOffsetStoreTests.testOffsetIsPerSong`、`testZeroOffsetRemovesTheEntry`、`testOffsetPersistsThroughSettingsReload` | `swift-test.txt` | **通过（自动）** |
| FR-LYR-006 缓存 4h TTL / 条数可配 / 清空 | `LyricsEngineTests.testCacheHitSkipsEveryAdapter`、`testExpiredCacheIsIgnoredAndRefetched`、`LyricsCacheStoreTests.testLimitEvictsOldestFirst`、`testLimitIsClampedToFiftyThroughThousand`、`testClearEmptiesAndKeepsZeroCount` | 同上 | **通过（自动）**（设置页在 M5） |
| FR-LYR-007 三态 + 原因 + 重试 | `LyricsEngineTests.testEverySourceTimedOutReturnsFailure`、`testTooFewLinesReturnsEmptyReason`、`testOfflineOutranksTimeoutInFailureClassification`；UI：`FailureCopy.lyricsEmpty` / `message(for:)` + 重试键 | 同上 + 模拟器 | **有判据** |
| FR-LYR-008 翻译与繁简 | 繁简：`LyricsParsingTests.testLrcFoldsTraditionalChineseAndKeepsPunctuation`（LRCLIB 繁体夹具实测） | `swift-test.txt` | **通过（自动）**（翻译接口未接，登记 M9） |
| FR-LYR-009 不串歌硬判据 | `LyricsEngineTests.testCacheWithDifferentVersionIsRejected`、`testCacheWithDifferentVersionIsRejected` + 酷狗 Live 拒收 + 缓存条目带 `RecordingRef` | 同上 | **通过（自动）** |
| FR-LYR-010 对齐按实测时长、比例写入来源 | `LyricsEngineTests.testAlignmentRatioIsRecordedWhenDurationDiffers`、`testNoStretchWithoutDeclaredDuration`、`LyricsPolicyTests.testAlignmentScalesLineAndWordTimesByDeclaredRatio`、`testAlignmentIsSkippedWithoutDeclaredDuration`；UI 来源行显示「已对齐 ×1.02」 | 同上 | **通过（自动）**（UI 行真机未看） |
| FR-LYR-011 字号三档 | `LyricType`（JZUI 三档令牌）+ `PlayerModel.cycleFont` + UI 键；**UI 对齐片（2026-12-20）**：只放大当前行（22/28/34）、其他行固定 17；`PlayerUITests.testFontSizeSyncsBetweenSettingsAndPlayer`；`TuningFont` 走 `UIFontMetrics` | 模拟器 + [S1 证据索引](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md)（C8） | **有判据**；**UI 对齐片：阶段 1 已落码（模拟器 UI 回归进行中；真机 AX 档/系统字号联动未验）** |
| FR-PLAY-016 分享不含直链 | `ShareTextTests`（3 条：字段齐、无 http/直链/封面地址、空专辑不留空段） | `swift-test.txt` | **通过（自动）** |
| FR-PLAY-017 播放页 9 面板无死按钮 | `PlayerUITests.testEveryPanelOpens`（队列/音源/下载/更多）、`testDownloadSheetShowsThreeTiers`、`testOffsetButtonsChangeOffset` | `build/v3-uitest.log` | **有判据**（模拟器） |
| FR-SRC-010 音源详情（不暴露直链） | `SourceSheet`（后端/容器/实测码率/体积/解析方式/身份结论）；`ResolvedAudio.url` 只在模型层，视图不引用 | 模拟器截图 | **有判据** |
| FR-DL-002 三档 + 只拿到低档先问 | `DownloadEngineTests.testPrepareReportsActualQualityAndAsksUserWhenLower`（96kbps m4a → standard + needsConfirmation）、`DownloadSheet` 的「只有 X，还要下载吗」 | `swift-test.txt` | **通过（自动）** |
| FR-DL-003 下载只解所选档 + 验真 | `testPrepareReportsActualQualityAndAsksUserWhenLower`（`askedQualities == [.lossless]`）、`testCommitRejectsHTMLBody`、`testCommitRejectsPlaceholderSize`、`testCommitRejectsImplausibleBitrate` | 同上 | **通过（自动）** |
| FR-SRCH-014 播放页点歌手 → 歌手档搜索 | `RootShellView.openArtist`（切发现 Tab + 范围=歌手 + 关键词）；未做程序化 push（需 NavigationPath，M8） | 模拟器 | **有判据**（半程） |

## M4 新增的可执行闸

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| G06 | 单文件 >600 行 / 单类型 >400 行 | `g06_size_limit_test.py`（601/401 必红，600/400 必绿） | `gates.txt` |
| G12 | 视图层写死字号/颜色/`UIColor`/`colorLiteral` | `g12_design_tokens_test.py`（三种红样本必红，令牌/白名单/同行逃逸必绿） | `gates.txt` |
| G15 | 失败/空态文案写死在视图里（失败/错误/无法/超时/重试/暂无/网络…） | `g15_error_copy_test.py`（写死红，`FailureCopy`/普通文案/注释必绿） | `gates.txt` |

## M4 未接线说明（诚实登记）

- **FR-SRCH-012 无音源置灰 / FR-SRCH-013 定位当前播放**：本片未做。前者要给每行做可用性探测（会变成逐行网络请求，成本与 M9 矩阵重叠），后者是搜索页滚动定位；两项都随 M6 搜索/发现片一起做更合适。FR-TRACE 里记「未开始」，不写成已完成。（2026-12-20 更新：FR-SRCH-013 已拍板，改由 **UI 对齐片阶段 2** 实施；FR-SRCH-012 仍不纳入本轮，见文末「UI 对齐片」）
- **收藏心形（FR-FAV 系列）**：播放页暂不摆心形，M5 与 `LibraryStore` 收藏域一起上（避免先摆一个点不动的键）。
- **翻译接口（FR-LYR-008 后半）**：只做了繁简折叠，翻译行未接；M9 真机矩阵前补。
- **QQ musicu 名字搜源**：六源里记为「LDDC 本地算法」的酷狗 KRC 链已接；QQ musicu 会话版未接（需要 cookie 会话舞步，风险高于收益），登记 M9。
- **QQ QRC 逐字**：本片 QQ 适配器只解析线上返回的 `lyric`（LRC，行级）；QRC 解密/解析有单测（`LyricsCrypto` + 合成夹具），但**没有接进 QQ 取词链**。真机逐字目前由网易 YRC 与酷狗 KRC 提供（`evidence/v3-M4/device/README.md` 实测「来源：网易 · 逐字」）。QQ QRC 线接需 musicu 会话舞步，登记 M9。
- **真机三条（逐字 / 普通 / 点行回当前）**：本片交付时用 iPhone15,4 跑，结果写 `evidence/v3-M4/device/README.md`。

## M5 收藏 + 下载 + 导入（片 1：收藏域，2026-12-14）

> 状态口径同前：**通过（自动）** = 本机 `swift test` 断言；**有判据** = 判据存在但一半在模拟器/真机。

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-FAV-001 四处收藏态实时一致、单一状态源 | `LibraryStore` 是唯一写入口 + `FavoriteState` 投影（`FavoriteModel` 只读）；`FavoriteChangesSendsCurrentStateThenEveryWrite`；UI：`FavoritesUITests.testHeartSyncsAcrossPlayerMiniAndFavoritesPage`（播放页 → MiniPlayer → 收藏页 → 取消后回同步）；闸 **G17** 抓第二套收藏 | 本片 `swift-test.txt` / `build/v3-uitest.log` / `gates.txt` / [真机记录](../../evidence/v3-M5/device/favorites/README.md) | **已验（真机 2026-12-14）** |
| FR-FAV-002 收藏页（头图/首数/播放全部/随机/本页搜索/定位/空态） | `FavoritesScreen`（固定 header + 本页过滤 + 定位 + 空态）；`FavoritesUITests.testEmptyFavoritesShowsGuidance`；**UI 对齐片（2026-12-20）**：大标题「我的收藏」+ 96 渐变头图内「我喜欢的音乐」+ 首数；行补封面（52/72）；阶段 1 仅行 + 标题改大字号（**实测标题文案仍为「我喜欢的音乐」、大标题「我的收藏」未改 → 阶段 2 补**）；96 头图 / 点行 + 播放全部自动开页、随机不自动开（P6-A）阶段 2 | 同上 + [真机收藏页/空态](../../evidence/v3-M5/device/favorites/a/m5-01-favorites-saved.png) + [S1 证据索引](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md)（C9） | **已验（真机 2026-12-14，旧版行/画面）**；**UI 对齐片：阶段 1 部分（行/大字号）→ 头图/大标题文案/P6 自动开页阶段 2 待做** |
| FR-FAV-003 疑似重复复核（合并/不是同一首/撤销） | — | — | **未开始**（S 级；登记 M9） |
| FR-FAV-004 最近播放上限 50 / 整列队列 / 可清空 / 发现页入口 | `LibraryFavoritesTests.testRecentPlaysCapDedupeAndFrontOrder`、`testClearRecentPlaysPersistsEmptyAndReloads`；录入 `RecentPlayRecorder`（`.playing` 才记、同曲连播不重复）；UI：`FavoritesUITests.testRecentPlaysRecordsCurrentSong` + 发现页 `recent.entry`；**UI 对齐片（2026-12-20）**：P6-A 点行自动开播放页（阶段 1 仍不自动开；阶段 2 实施） | 同上 + [真机最近播放](../../evidence/v3-M5/device/favorites/a/m5-03-recent.png) | **已验（真机 2026-12-14）**；**UI 对齐片：阶段 1 不自动开页；P6 阶段 2 实施** |
| FR-FAV-005 搜索历史 20 / 去重 / 清空 | 既有 `LibraryStoreTests` + `testSearchHistoryRegressionAndDomainIsolation`（四域互不串） | 同上 | **通过（自动）** |
| FR-FAV-006 识曲历史上限 50 / 可清空 | `testRecognizeHistoryCapDedupeClearAndReload` | 同上 | **通过（自动）**（UI 待 M7 产出入库） |
| FR-FAV-007 展示一致性（存快照、不再二次解析） | `testFavoriteStoresFullDisplayedTrackSnapshot`（title/artists/album/duration/coverURL/platform 逐字段） | 同上 + 设备 `Favorites.json` 快照（含 coverURL/duration/platform） | **已验（真机·字段快照）** |
| FR-FAV-008 持久化（原子写/杀进程不丢/坏文件降级） | `testFavoritesSurviveNewStoreInstance`、`testCorruptFavoritesFileGivesEmptyStateAndOneDiagnostic`、`testFavoritesRecoverFromBackupWhenMainIsCorrupt`、`testFavoriteSaveFailureRecordsDiagnosticWithoutThrowing`；UI：`testFavoritesSurviveRelaunch` | 同上 + [真机冷启动后仍在](../../evidence/v3-M5/device/favorites/b/m5-11-favorites-kept.png) | **已验（真机 2026-12-14）** |
| FR-SRCH-010 结果行收藏 | `SearchResultRow` → 共用 `SongRow` 心形；UI：`FavoritesUITests.testSearchResultHeartLandsInFavoritesPage` | 同上 | **有判据**（模拟器 UI 已过；真机未单测） |
| FR-SET-002 外观三档（UI 生效） | 见「M5 片 4 设置页」（S4） | — | 见 M5 片 4 |

## M5 新增的可执行闸

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| G17 | 收藏第二源：Features 层自持收藏集合 / `@State` 收藏 / 自建收藏存储类型 / 绕开 `MigrationPaths` 直写收藏路径字面量 | `g17_favorite_second_source_test.py`（19 个红/绿样本 + 同行逃逸 + 变异测试） | `gates.txt` |
| G18 | 下载第二源：Features 层构造 `DownloadEngine(`/`DownloadRecordStore(`、记录路径字面量/`DownloadPolicies.recordsPath` 出 `JZDomain/Download`、视图层自算进度（`DownloadProgress(` / `.progress =` / 字节除法） | `g18_download_second_source_test.py`（红/绿样本 + 遮蔽样本防假绿） | `gates.txt` |
| G21 | 设置第二源：Features 层 `UserDefaults`/`@AppStorage`（`gate-g02-ok` 不放行）、Features 构造 `SettingsStore(`、`Data/Settings.json` 字面量（`MigrationPaths` 定义处除外）、17 个旧版/私设设置键字面量（`SettingsPolicies.legacyKey` 表除外；`player.lyricFont` 任何处都红）；逃逸 `// gate-g21-ok` 必须同行且写理由 | `g21_settings_second_source_test.py`（23 组红样本 + 11 组绿样本 + 3 环境断言 = 37 子进程；17 键逐键） | `gates.txt` |

## M5 片 2：下载域（2026-12-14）

> 状态口径同前：**通过（自动）** = 本机 swift test 断言；**有判据** = 判据存在但一半在模拟器/真机。

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-DL-001 四处入口唯一 | `DownloadModel` 是 Feature 侧唯一状态入口（`.downloadOverlay` 四入口共用同一 `DownloadPanel`）；`DownloadEngine` 唯一下载实现；闸 **G18** 抓「Features 造引擎/记录存储」与「进度自算」；UI：`DownloadsUITests.testPlayerDownloadEntryOpensUnifiedPanel` | 本片 `gates.txt` / `build/v3-uitest.log` / 真机 `device/downloads`（A·E 播放页入口、A·D 收藏页入口、G 搜索结果长按入口、A 下载页入口） | **已验（模拟器 + 真机）** |
| FR-DL-002 三档 + 只拿到低档先问 | `DownloadReducerTests.testLowerQualityStopsAndAsksBeforeTransfer`、`DownloadEngineTests.testLowerQualityWaitsForUserConfirmation`（确认前 `transport.started` 为空）；真机：点无损 → 「只有标准，还要下载吗？」→ 继续下载 | 同上 + 真机 E 轮 | **已验（自动 + 真机）** |
| FR-DL-003 只解所选档 + 验真 | `DownloadEngineTests.testEnqueueResolvesTransfersVerifiesAndPersists`（`askedQualities == [.lossless]`）、`testShortFileFailsVerificationAndDeletesResidual`、`testMarkupBodyIsRejectedAsFakeHTTP200` | 同上 | **通过（自动）** |
| FR-DL-004 完整性 95% + 容器 + 失败删残 + 不自动重试 | `DownloadVerifier`（体积比例/假 200/加密包/占位/码率）+ `DownloadReducerTests.testVerificationFailureDeletesResidual`、`testTransferFailureIsTerminalWithoutRetry`、`DownloadEngineTests.testTransferFailureMarksFailedAndDoesNotAutoRetry` | 同上 | **通过（自动）** |
| FR-DL-005 后台 + 完成通知（**r2：设置开关默认关、仅打开时请求权限**） | `BackgroundDownloadTransfer`（URLSession background + `reconcile()`）+ `DownloadNotifierLive`（r2：只经 `DownloadNotificationCenter.deliveringEnabled` 发通知，不再 prepare/自动请求）+ `DownloadNotificationCenterTests`（11：默认关不请求/打开才请求/允许/拒绝/关开关/撤权对账/下载不受影响）+ `DownloadEngineTests`（入队不碰权限、完成只通知一次）+ `SettingsUITests`（开关默认关/打开重启保留/无系统窗）+ AppDelegate 前台横幅/点击；真机：锁屏后台下载旧证（M5）；r2 默认关/允许/拒绝/点击待 D-N（**人工未验**） | `swift-test.txt`（1514）、`device/system`（D-N 待人工） | **本机通过（r2）；真机后台锁屏旧证；通知开关链路人工未验** |
| FR-DL-006 仅 Wi-Fi 拦截 | `DownloadEngineTests.testCellularIsRejectedWhenWifiOnly`（started 为空、`.rejected(.cellularBlocked)`） | 同上 | **通过（自动）** |
| FR-DL-007 文件名 + 三目录 + 容器按头 | `DownloadFileNaming`（歌手 - 歌名.ext）+ `DownloadPolicies.musicDirectory = Download/Music`（与旧版目录一致）；`LegacyLayoutTests.testDownloadDirectoriesMatchRequirement` | 同上 + 真机 AFC（E 轮文件 `程小实 - 你比从前快乐.m4a` 落在 `Download/Music`） | **已验（自动 + 真机）** |
| FR-DL-008 下载页主体 | `DownloadsScreen/DownloadHeader/DownloadRow`（首数/体积/路径/播放全部/随机/三组/搜索/歌手筛选）；`DownloadQueriesTests.testSearchAndArtistAreAnded`、`testGroupsOrderAndSkipEmpty`；UI：`DownloadsUITests` 前 2 条 | 同上 + 真机 A/B/C/D | **已验（模拟器 + 真机）** |
| FR-DL-009 行操作 | 左滑取消/删除/重试 + 编辑多选 + 二次确认；UI：`testRetryFailedRowLeavesFailedGroup`、`testSwipeDeleteCompletedRow`、`testEditModeMultiDeleteNeedsConfirm`；真机：F 轮左滑删除（删后文件与记录都清）、C 轮重新下载 | 同上 + 真机 C/D/F | **已验（模拟器；真机删除/重下已验，编辑多选与左滑重试仅模拟器）** |
| FR-DL-010 点已完成行播本地 | 本地优先在 `StreamEngine` 既有链路（`LocalAudioLocator` 读同一份 `Data/Downloads.json`，已支持相对路径）；真机 A 轮点已完成行起播、播放位置持续推进；**机主录屏**：飞行模式（无 Wi-Fi/蜂窝）下点已完成行，音频连续 32.75s；**UI 对齐片（2026-12-20）**：P6-A 点行/播放全部自动开播放页、随机不自动开（阶段 1 仍不自动开；阶段 2 实施） | 真机 A 轮 + 记录 `streamURL` 为空 + `device/downloads/offline-playback/`（录屏重算的音频包络 + 状态栏拼图） | **已验（真机，含断网）**；**UI 对齐片：阶段 1 不自动开页；P6 阶段 2 实施** |
| FR-DL-011 保存位置 | `DownloadFileWriter` 书签/探针/reset + `DownloadEngineTests.testSaveLocationDelegatesAndRejectsUnwritable` + 保存位置 sheet | 同上 | **有判据**（模拟器；换目录仅实现层验过，真机未测） |
| FR-DL-012 进度条只在下载中 | `DownloadRow` 仅 `.downloading` 显示进度；UI：`testProgressOnlyOnDownloadingRow`；`DownloadReducerTests.testProgressOnlyCountsWhileDownloading` | 同上 | **已验（模拟器）** |
| FR-DL-013 去重 | `DownloadEngineTests.testDoubleTapDoesNotCreateSecondRecord`（同 id / alreadyDownloaded / 记录数 1）；真机 D 轮：已下载再点标准 → 面板「下载完成」、下载页仍 1 首 | 同上 + 真机 D 轮 | **已验（自动 + 真机）** |
| FR-DL-014 未解决清单 | `DownloadQueriesTests.testUnresolvedIncludesFailedAndMissingFiles`（含整段文案）+ UI：`testUnresolvedSheetListsFailedAndFileMissing` | 同上 | **已验（模拟器；真机未测）** |
| FR-DL-015 记录-文件一致 | `DownloadEngineTests.testMissingFileIsMarked` + `DownloadModel.refreshFilePresence()`（进下载页/回前台对账）；真机 C 轮：AFC 删文件 → 刷新后标「文件丢失」→「重新下载」→ 已完成 | 真机 C 轮 | **已验（自动 + 真机）** |

## M5 片 3 导入 / 写回（2026-12-14）

> 口径：导入的本地曲目进 `Data/Downloads.json`（列表唯一真值源，不另建列表文件）；
> `LocalLibrary` 只负责标签/补全/编辑/写回/对齐/存储自检。纯逻辑（容器解析重建）在 `JZDomain/LocalLibrary/TagContainers/`，
> 平台层只做文件 I/O 与时长探测；写回三道闸（音频体自检 / 回读逐字段 / 封面存在）只在 `TagWriteback` 实现一份。

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-LIB-001 导入：选择器多选 + App 目录浏览；有进度、可取消 | `ImportEngineTests`（11 用例：进度 1/3→3/3、暂存必空、不支持/超大/stage 失败三档、重名加序号、中途取消只留已完成、批量插入失败回滚、去重跳过、封面旁车）；UI `ImportMetadataUITests`（入口/关闭）；闸 **G20 导入第二源** | `swift-test.txt`（477/0）、`simulator/build/v3-uitest.log`（26 条）、`device/import/a/manifest.json`（17/17） | **已验（自动 + 真机 A）**：真机从 App 目录导入 5 首，报告`导入 5 首`、下载页 5 首出现、`Cache/ImportStaging` 空。**缺口**：系统「选择文件」选择器只在模拟器断言入口按钮存在，未实际点开/选文件；真机只走 App 目录导入 |
| FR-LIB-002 读标签 + 补全队列有状态/预算/失败上限/落盘恢复 | `ImportEngineTests`（缺字段进补全）、`MetadataCompletionQueueTests`（12 用例：pending/processing 续跑、done 不重跑、幂等、预算、失败上限 3 次、超上限先丢旧 done、读坏降级）；`MetadataMatchingLive`（复用 SearchEngine + IdentityEngine） | `swift-test.txt`；Q/Q2 真机：`q/queue-before.json`（5 pending/attempts 0）→ `q/queue-after-run.json`（5 pending/attempts 1/no-match）→ `q/queue-after-relaunch.json`（重启后仍 5 pending/attempts 1）；`q/`、`q2/` manifest + 截图 | **已验（自动 + 真机 Q/Q2）**：队列落盘、跑一轮失败计数、杀进程重启后续跑。**口径**：假夹具在线无命中（no-match），队列状态与重启由 Q/Q2 证；真歌「自动匹配命中」由 C2 证 |
| FR-LIB-003 元数据编辑 + 手填锁定不被自动覆盖 | `MetadataOverridesTests`（12 用例：空歌名拒绝、改过字段入 locked、锁定字段 merge 不被覆盖、解锁后被覆盖、matched 空字段不倒退）；UI `MetadataEditorScreen` | `swift-test.txt`；真机 C（18/18）：`c/after-edit-record.json`（title=导入测试一X、locked=[title]、coverURL=null）；真机 C2（23/23）：`c2/after-rematch-record.json`（《晴天》重新匹配命中 `source=auto-matched`/`matchedPlatform=qq`/`matchedID=0039MnYb0qxYhV`，锁定后 title 仍 `晴天X`） | **已验（自动 + 真机 C/C2）**：手改保存、锁定落盘、真歌自动匹配命中后仍不被覆盖。**缺口**：相册选封面未真机点（模拟器/单测覆盖） |
| FR-LIB-004 对齐检查逐字段 一致/不一致/缺失/空 + 以文件为准 | `AlignmentCheckerTests`（11 用例：字段×状态组合、facts nil/unreadable 全 missing 不假装一致、以文件为准不覆盖空字段）；UI 编辑器对齐面板；真机 D 发现并修「只改歌名伪造封面旁车」 | `swift-test.txt`；`device/import/d/manifest.json`（15/15）+ 截图（不一致 → 以文件为准 → 一致）；`WritebackBatchTests.testManualEditWithoutNewCoverDoesNotFabricateCoverURL` | **已验（自动 + 真机 D）**：改「导入测试二」为 Y → 逐字段不一致 → 以文件为准 → 不一致消失、列表回到`导入测试二` |
| FR-LIB-005 写回只替换标签帧、音频体一字节不改、回读校验、失败保留原文件 | `TagWritebackTests`（24 用例：mp3/flac/m4a faststart/m4a moov-tail 音频体逐字节相等、stco 整体 +delta、回读字段相等、时长不变、幂等、注入回读不一致/音频体被改/failed 保留原文件；含 ffmpeg 真夹具 ID3 UTF-16 回归）；`TagWriteback.perform` 三道闸 | `swift-test.txt`；`device/import/writeback-proof.json`（AFC 拉回 vs fixture：audio body sha256 相等、ffmpeg 读到 title=导入测试一X/artist=测试歌手甲/album=导入专辑、时长 3s）；E 轮 10/10 + 截图 | **已验（自动 + 真机 E）**：真机修掉 ID3 UTF-16 剥尾 0 bug 后写回成功、第三方可读、音频体一字节不改 |
| FR-LIB-006 不支持容器只写旁车并明确告知 | `TagWritebackTests.testWavIsSidecarOnly`；`TagWritingLive` `.sidecarOnly` → `LocalLibrary.writeback` 写旁车并计入报告；UI 报告`只写旁车` | `swift-test.txt`；真机 F（10/10）：`f/sidecar.json`（lrc 内容 `sidecar-lyric-test`）、`f/wav-hash.json`（wav sha256 == fixture）、截图 m5imp-94 | **已验（自动 + 真机 F）**：wav 写回提示`只写旁车 1 首`，wav 本身字节不变，歌词旁车落盘 |
| FR-LIB-007 批量写回/批量编辑有进度可停止 | `LocalLibrary.writeback(_:)` 逐条广播 `WritebackProgress`、`stopWriteback()` 条间检查；`WritebackBatchTests`（4 用例：两首全写/报告计数；**停止后已完成保留、不再开始下一首**）；`BatchWritebackSheet`（进度/停止/停止提示/报告）；UI `testBatchWritebackEntryOpensSheetAndShowsReport` | `swift-test.txt`；`simulator/build/v3-uitest.log`；真机 G（10/10）：`g/writeback-proof-2.json`、`g/writeback-proof-3.json`（两首音频体不变、文件字节已变）、截图 a3/a4/a5 | **已验（自动 + 真机 G）**：批量写回 2 首成功、进度/报告弹层正常；**缺口**：2 首小文件瞬间写完，真机截不到进行中态，停止语义由 Domain 单测证明 |
| FR-LIB-008 本地与在线同一首去重（复用身份引擎） | `LocalDedupeTests`（9 用例：同歌手同歌名同时长判重、不同歌手/版本类/超容差不判重、双向 verdict）；`LocalDedupe` 只用 `IdentityEngine.verdict`（G20 抓第二套相似度） | `swift-test.txt`；真机 H（11/11）：导入与已下载在线歌《你比从前快乐》（origin=network，184s）同元数据的本地 mp3 → `跳过重复 1 首`；`h/records-after.json`（count=6、在线记录仍在） | **已验（自动 + 真机 H）**：本地文件命中在线来源记录，被跳过、不新增第二条 |
| FR-DATA-004 存储自检 + 安全清理（二次确认） | `StorageAuditRules`（旧版 688 条记录引用保护+读坏保守跳过孤儿；四类判定；隐藏/阈值）+ `StorageAuditTests`（8 用例）；`LocalStorageAuditLive` 不跳过隐藏文件（`.Trash`/`.jz-tag-*.tmp`）、`directoryBytes` 按受检目录归并；UI `StorageAuditSheet`（8 目录 + 4 类 + 二次确认） | `swift-test.txt`；UI `testStorageAuditSheetShowsDirectoriesAndCloses`；真机 I（16/16）：`i/storage-before.json`（四类垃圾均非零、旧版 688/688 在、新记录 6）→ `i/storage-after.json`（四类归零、旧版 688/688 仍在、新记录 6 不变、`Download/Music` 只少 2MB 孤儿、废纸篓清空）；截图 m5imp-80/81/82/83/84 | **已验（自动 + 真机 I）**：真机先验证「旧版未迁移歌曲不会被当孤儿」再清理四类垃圾；列表歌曲不受影响。**备注**：首次 I 轮清理把 `.Trash` 旧版留下的 9 个诊断包（2.9MB）一并清掉；最终轮用自造 `.Trash/zz-自检废纸篓-可删.txt` 取证 |

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| **G20** | 导入第二源：第二份本地列表文件、Features 自持 `[DownloadItem]`、Features 造导入引擎/自己 `copyItem`、选择器出 `JZPlatform`、Features 调 `.rewrite`/构造 `TagFieldSet`、`TagWritingPort` 实现出允许目录、LocalLibrary 自造相似度/距离 | `g20_import_second_source_test.py`（23 红样本 + 14 绿样本 + 3 环境断言） | `gates.txt` |

## M5 片 3 诚实缺口与事故（2026-12-14 真机走查）

- **系统「选择文件」选择器**：真机只走「从 App 目录导入」；模拟器 UI 用例只断言入口按钮存在（`import.pickFile`），未实际点开系统选择器/选文件；真机也未选文件。
- **批量写回进行中态**：2 首小文件瞬间写完，真机只截到结果态；停止语义由 `WritebackBatchTests` 证明，进度/停止按钮代码与弹层同源。
- **相册选封面**：Domain 支持 `cover` 写入（`WritebackBatchTests` 覆盖新封面落旁车），但真机未点系统相册。
- **删除记录后的尾巴（已知限制，未在片 3 修）**：App 删除下载/导入记录只删音频与记录，不回收同名 Cover/Lyrics 旁车，也不清理 `Data/MetadataQueue.json` 里对应任务；旁车 <1MB 不会被「孤儿」规则列出，队列任务会在后续补全轮里以 no-match 失败逐步消化。分类登记到设置/清理收口。
- **清理事故（已恢复，详见 `evidence/v3-M5/device/import/INCIDENT-legacy-companions-restored.md`）**：
  走查收尾清理测试数据时误删了旧版《周杰伦 - 晴天》的旁车 `.lrc/.jpg`；已从旧版 URLCache 的 QQ 歌词响应和 FLAC 内嵌封面恢复，封面/歌词目录数量回到 688/671，旧 688 首音频未动；无法保证与原旁车逐字节一致。
  首次「存储自检 → 清理」按语义清空了旧版 `.Trash` 的 9 个旧诊断包（2.9MB）；最终轮改用自造 `.Trash` 测试文件取证。

## M5 片 4 设置页（2026-12-15）

> **交付状态（2026-12-15）**：**PASS**。被验代码 `7dfe2171`（CI #52 四 job 全绿）；真机 13 轮 + cleanup 全 PASS（`device/settings/`，`device/settings` 26 项 checks 全 true、post 状态复原、旧数据未动）；独立裁判 PASS 见 `evidence/v3-M5/judge-s4.md`；证据索引 `evidence/v3-M5/S4-EVIDENCE-INDEX.md`。
> 范围口径（老板 2026-12-15 拍板）：11 组全落；歌单组只放说明行（IMP 后续片，不放占位入口）；心动模式组只做熟悉度滑杆
> （不感兴趣计数/恢复等 M7）；关于页做版本/构建号/版权声明/数据保留规则/诊断条数（完整一键导出诊断 FR-MULTI-004 与
> 关于页四项 FR-MULTI-006 留 M8）；存储组保留 iCloud 备份开关（FR-SET-010，控制系统 iCloud 备份是否含下载/导入文件），
> 不做 App 级备份/同步/多档案（FR-SET-014 / D-23）。
> **真机前补的缺口（老板拍板本轮接上）**：`MediaCacheLive` 有 `store` 实现、`StreamEngine` 只读缓存，全仓没有任何地方调
> `cache.store` —— 播放缓存写入在 M3 未接线；S4 补「播放解析成功后异步整首落缓存（带请求头、落盘再验、下载入口不写）」+
> 3 条测试，并在真机播在线歌验证「已缓存 N 首 · X MB → 清空归零」。

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-SET-001 11 组设置页 | `SettingsScreen` + `SettingsSection*.swift`（卡片分组：外观/播放/存储/歌单/心动模式/歌词/播放缓存/识曲/下载/数据/关于）；UI `SettingsUITests.testSettingsShowsElevenGroupsAndNoRetiredEntries`（11 组标题 + 各组控件/说明 + 9 项下线短语 0 命中 + 开关集合恰 4 个） | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/settings/a/` | **通过（真机 A 46/46；UI + 单测）** |
| FR-SET-002 外观三档立即生效 + 重启保留 | `AppearanceTheme`（明/暗纸墨朱砂令牌 + 对比度数学）+ `DesignTokens` 动态色 + `RootShellView.preferredColorScheme` + `SettingsModel.setAppearance`；`AppearanceThemeTests`（9 条：正文 ≥4.5、onAccent/accentFill ≥4.5、accent ≥3、令牌锁值、黑白=21）；UI `testAppearancePersistsAcrossRelaunchAndDarkKeepsTabsReachable`；真机三档截图 + 重启保留 + 深色下五 Tab | `device/settings/b1/`、`b2/`、`swift-test.txt`、`simulator/build/v3-uitest.log` | **通过（真机 B1 8/8、B2 12/12）** |
| FR-SET-003 歌词缓存 + FR-LYR-011 歌词字号 | 字号唯一源 `.lyricFont`（`PlayerModel` 去掉 UserDefaults 第二源；`SettingsModel.setLyricFont`）；缓存上限 Stepper（50–1000 步进 50）；`LyricsCachePort.count/clear`；`SettingsPoliciesTests`（步进/范围/换算）+ `LyricsCacheStoreTests` 回归；UI `testLyricsFontPersistsAndCacheClearNeedsConfirm` + `PlayerUITests.testFontSizeSyncsBetweenSettingsAndPlayer`；真机：设置改字号→播放页生效；清空后 0 首 | `device/settings/c2/`、`swift-test.txt`、`simulator/build/v3-uitest.log` | **通过（真机 C2 27/27；字号双向同步）** |
| FR-SET-004 播放缓存 + FR-PLAY-011 写入 | `SettingsPolicies`（5–300 步进 5 默认 50）+ `MediaCacheUsageRules`（有效条目=音频+侧车；字节只算音频）+ `MediaCacheLive.usage/clear`；`SettingsModel` 上限/清空；`StreamEngineTests`（播放写缓存/下载不写/本地不写）；UI `testPlaybackCacheClearNeedsConfirmAndZeroesUsage`；真机：播在线歌→已缓存 1 首·MB→清空归零→`Library/Caches/Media` 空 | `device/settings/c1/`、`c2/`、`swift-test.txt` | **通过（真机 C1 15/15 写入、C2 27/27 清空）** |
| FR-SET-005 识曲聆听时长 | 12/15/20 分段写 `.recognizeSeconds`；`SettingsPoliciesTests`；UI `testDownloadAndRecognizeSettingsPersistAcrossRelaunch`（20 秒→重启保留→12 秒）；消费方（识曲倒计时）在 M7 | `device/settings/d1/`、`d2/` | **通过（真机 D1/D2；倒计时消费在 M7）** |
| FR-SET-006 下载组（**r2 新增「下载完成通知」开关，默认关**） | 仅 Wi-Fi / 后台下载 Toggle 写设置；**「下载完成通知」Toggle `settings.downloadNotifications` + 说明/被拒提示 `.note`（`DownloadNotificationCopy`；`SettingsModel.setDownloadNotifications` 经 `DownloadNotificationCenter`，仅打开时请求权限）**；已下载数；保存位置入口；UI `SettingsUITests`（11 条方法，开关集合 5 个；默认关→打开→重启保留→恢复关；无系统权限窗）；真机 D1/D2 旧证；r2 开关/权限待 D-N（人工未验） | `swift-test.txt`（1514）、`device/system`（D-N 待人工） | **本机 + CI（模拟器）通过（r2）；真机人工未验** |
| FR-SET-007 数据清理 | `LibraryDataAdmin`（3 count + 3 clear，复用 `LibraryStore` 懒加载；`LibraryDataAdminTests` 8 条：计数/清空/收藏原字节不动）；`SettingsDataSection` 三行 + 二次确认；UI `testDataClearActionsZeroCounts`；真机：清空后计数 0、搜索页无历史、最近播放页空 | `device/settings/d3/`、`swift-test.txt` | **通过（真机 D3 25/25）** |
| FR-SET-008 心动模式滑杆 | `SettingsPolicies.heartbeatOldShareRange/Step` + `familiarityText`；`SettingsHeartbeatSection` Slider + 换算文案；`SettingsPoliciesTests`；UI 组 1 断言；真机：滑杆存在/换算文案与默认值落盘（本轮未拖滑杆） | `device/settings/a/`、`d1/`、`swift-test.txt` | **通过（真机按默认值读回，未拖滑杆；写入逻辑由单测/UI 覆盖）** |
| FR-SET-009 播放组 + 播放诊断 + FR-APP-011 | 车载自动播放 Toggle（值落盘；消费在 M8）+ 说明；播放诊断页：`DiagnosticsReading.recentEntries(limit: 200)`（G10 读口 + 同行标记）+ `LaunchStateStore`（`Data/LaunchState.json`，阶段/正常切后台/未正常退出/回前台重置）+ `PlaybackDiagnosticsModel` 复制（`ClipboardWriting`）；`LaunchStateStoreTests`（12 条）；UI `testPlaybackDiagnosticsPageShowsCountLastLaunchAndCopy`；真机：杀进程重开显示未正常退出、切后台后显示正常、复制显示已复制 | `device/settings/f1/`、`f2/`、`f3/` | **通过（真机 F1/F2/F3）** |
| FR-SET-010 存储组 | iCloud 备份开关（写 `.iCloudBackup`）+ `BackupExclusionLive`（`Documents/Download` 递归 `isExcludedFromBackup` + 读回；`BackupPoliciesTests`）+ 后果文案随开关变化；导出收藏数据（`FavoritesExporter` 原样字节→`诊断/favorites-<stamp>.json`；`FavoritesExporterTests` 8 条）；UI `testStorageBackupReadbackAndExportNote`；真机：读回随开关变化、拉回导出文件与 `Data/Favorites.json` 逐字节相等 | `device/settings/e1/`、`e2/`、`e1/export-proof.json` | **通过（真机 E1/E2；导出逐字节相等）** |
| FR-SET-011 关于 + FR-MULTI-002 数据保留规则 | `AboutScreen`（版本+构建号来自 `BundleVersionLive`→Info.plist 单一源；版权声明；数据保留三句；诊断条数）；`AppVersionTests`；UI `testAboutShowsVersionCopyrightRetentionAndDiagnostics`；真机截图核对包内版本 `2.5.0 (1)` | `device/settings/a/`、`simulator/build/v3-uitest.log` | **通过（真机 A 关于页）** |
| FR-SET-012 9 项下线行为 | 设置页不出现：音质偏好/无源自动换源/跨平台补源/无源自动跳过/连续跳过上限/逐字动画/QQ 歌词源/默认偏移/清空所有偏移；UI `testSettingsShowsElevenGroupsAndNoRetiredEntries` 逐屏断言 0 命中；真机 OCR 逐屏 `expect_no_text` | `device/settings/a/`、`simulator/build/v3-uitest.log` | **通过（真机 A 46/46；UI）** |
| FR-SET-013 设置唯一实例 | 唯一 `SettingsStore` 在 `AppContainer` 构造并注入；Feature 全部经 `SettingsModel`/`PlayerModel` 读写；**G21 设置第二源**（23 红 + 11 绿 + 3 环境，17 键逐键；HEAD 修复前 `PlayerModel.swift:55/56` 先红留档）；G05 回归；`SettingsStoreTests` 回归 | `gates.txt`、`device/settings/*/snapshot.json` | **通过（G21 + 真机设置落盘）** |
| FR-SET-014 无备份/同步/多档案 | 设置页只有 11 组；无 App 级备份/同步/多档案入口（iCloud 备份开关属 FR-SET-010 系统备份控制）；UI 开关集合恰 4 个（车载/iCloud/Wi-Fi/后台下载）；真机 11 组截图核对 | `device/settings/a/` | **通过（真机 A 46/46）** |
| FR-DATA-005 / FR-LYR-006 计数归零 | 歌词/播放缓存上限与清空后计数归零；`SettingsPoliciesTests` + `MediaCacheUsageRulesTests` + UI 用例 3/4 | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/settings/c1/`、`c2/` | **通过（真机 C1/C2；单测 + UI）** |
| FR-MULTI-004 / FR-MULTI-006 关于页四项与一键导出诊断 | —（M8） | — | **未开始**（M8；本片存储组只做「导出收藏数据」，关于页做版本/版权/留存规则/诊断条数） |

### M5 片 4 诚实缺口（登记）

- **歌单组**：歌单导入（IMP 系列）是后续片，本轮只放「导入歌单 · 歌单导入功能上线后可用」说明行，**不放占位入口**（老板拍板）。
- **心动模式「不感兴趣」计数 / 一键恢复**：属 M7 心跳引擎；本轮只做熟悉度滑杆（写 `.heartbeatOldShare` + 换算文案），不显示假 0 首（老板拍板）。
- **识曲聆听时长消费**：值已落盘可配；倒计时消费在 M7 识曲引擎。
- **车载自动播放消费**：开关值已落盘；车载续播规则在 M8。
- **完整一键导出诊断（FR-MULTI-004）/ 关于页四项（FR-MULTI-006）**：留 M8；本片只做存储组「导出收藏数据（排查用）」（FR-SET-010）。
- **FR-PLAY-011 离线播已缓存歌**：本片真机验「播放缓存写入/统计/清空」；飞行模式播已缓存歌留 M9 真机矩阵。
- **自定义保存位置的 iCloud 备份排除**：`BackupExclusionLive` 只对 `Documents/Download` 生效；自选外部目录不受 App 备份控制（系统文件 App 管理）。

## M5 未接线说明（诚实登记）

- **片 1/片 2/片 3/片 4 已交**：收藏域（FAV 系列）+ 下载域（DL 系列）+ 导入/写回（FR-LIB 系列）+ 设置页（FR-SET 系列，见上）。
- **FR-FAV-003 疑似重复复核**：S 级，本片未做；需要「高相似 + 同时长」的复核 UI 与撤销栈，登记 M9。
- **识曲历史 UI**：存储与判据已就绪，写入方（识曲引擎）属 M7，本片只落数据层。
- **歌单导入（IMP 系列）**：设置页歌单组只有说明行；引擎/适配器/我的歌单 UI 登记后续片。
- **关于页四项 / 一键导出诊断**：M8。

## M6 发现页 · 片 1（发现页内核 + 酷我/本地纵切 + 图片管线，2026-12-15）

> 范围：`docs/dev/v3-M6-plan.md` §1（S1-1~S1-17）；本片交付 6 个模块（搜索入口、歌手大全、最近播放、最新单曲、酷我热歌、歌单广场-酷我）+ 6 个整页/详情 + 每日缓存 + 三态/刷新 + 图片管线 + G22。
> 未实现的 Banner / 我的歌单 / 网易热歌 / 网易歌单 / B 站榜留 **S2**（§1.1），本表对应行标「S2 待做」/「缺口」。
> 被验代码 `6f5251e4`（CI run #56 四 job 全绿；含 URLSessionHTTPClient 禁 URLCache）；证据 `evidence/v3-M6/manifest.json`（device/discover checks 全 true、16 轮 PASS、436 张截图）；独立裁判 `evidence/v3-M6/judge-s1.md`；真机清单 `docs/dev/v3-M6-S1-device-checklist.md`；证据索引 `evidence/v3-M6/S1-EVIDENCE-INDEX.md`。

| FR | 判据实现位置 | 证据 | 状态 |
|---|---|---|---|
| FR-HOME-001 10 模块与顺序（S1 相对顺序） | `DiscoverSectionID`/`DiscoverPolicies`（D-09 唯一顺序源）；`DiscoverPoliciesTests.testSectionOrderMatchesD09`、`DiscoverFeedEngineTests.testRendersOnlyLoadedSectionsInD09Order`；UI `DiscoverUITests.testModulesAppearInD09Order`（5 个已实现 section 顺序 + 未实现模块无标题/占位）；真机 D2 截图/OCR + D1 无未实现标题 | 本片 `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/d1`、`d2` | **PASS**（完整 10 模块顺序在 S2 收口） |
| FR-HOME-002 每模块三态；失败不清空已有内容 | `DiscoverPolicies` 规则表 + `DiscoverDisplayPolicy.display`（`DiscoverPoliciesTests.testRuleTableCoversEverySection` / `testDisplayPolicyMatrix` / `testStaleKeepsContentWithNoticeForEveryContentType`）；引擎 `DiscoverFeedEngineTests`（失败隔离/旧内容 stale/空→策略/单块重试）；UI `testOfflineShowsFailureRowsAndNoFakeRows`、`testSingleSectionFailureRetriesAndRecovers`；真机 D1（无缓存失败行）、D4B/D5（旧内容+提示）；G22 R3 | `swift-test.txt`、`gates.txt`、`simulator/build/v3-uitest.log`、`device/discover/` | **PASS** |
| FR-HOME-003 数据不造假；副标题真实来源 | `DiscoverCopy`（来源文案唯一处）+ `DiscoverPoliciesTests.testCopyTruthfulness`；无种子兜底/猜你喜欢（G22 R4/R5）；引擎 `testFailureDoesNotFakeContent`；UI `testOfflineShowsFailureRowsAndNoFakeRows`（夹具歌名 0 命中）；真机 D1（断网无假列表、无未实现模块标题）、D2（来源 meta 真实） | 同上 + `device/discover/d1`、`d2` | **PASS** |
| FR-HOME-004 下拉刷新强制重取；刷新中不闪白/不清空；失败保留旧内容+提示 | 引擎 `testRefreshAllRefetchesEverySection`、`testRefreshFailureKeepsOldContentAndNotice`、`testRetryRecoversSection`；UI 刷新失败/保留旧内容由引擎 + 真机 D4/D4B 覆盖（模拟器下拉手势未单独写 UI 用例，登记）；真机 D4（四块 savedAt 均变、内容仍在）、D4B（离线刷新旧内容+提示、缓存未重写）；G22 R3 | `swift-test.txt`、`device/discover/d4`、`d4b` | **PASS**（U 层下拉手势未自动化，由真机+引擎单测覆盖） |
| FR-HOME-005 按本地日缓存；当天只取一次；跨天/回前台再取；缓存首帧无骨架 | `LocalDay` + `DiscoverPoliciesTests.testLocalDayBoundaries`；`DiscoverCacheTests`（round-trip/按日/损坏/写失败）；引擎 `testSameDayCacheSkipsFetchAndPrimes`、`testOldDayCacheRefetchesAndKeepsContentOnFailure`、`testForegroundSameDayNoFetchCrossDayFetch`、`testFailureNotCached`；UI `testCachedFirstFrameHasContentNoSkeleton`；真机 D3（同日缓存 sha 不变 + 录屏首帧）、D3B（离线仍显示缓存）、D4/D5（刷新/跨天） | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/d3`、`d3b`、`d5` | **PASS** |
| FR-HOME-006 榜单保持官方名次、不重排不删行 | `KuwoChartParser`（保序、不 Junk、`song_duration` 优先、空→失败）+ `DiscoverParsingTests.testChart…`；`DiscoverListScaffold`/`ChartSongsModel`（官方 rank 映射，搜索后仍显示官方名次）；UI `testChartShowsOfficialRankAndOrder`、`testChartSearchKeepsOfficialRank`；真机 D6：源快照 vs 缓存顺序 `order_equal`、整页 100、`共 100 首` | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/d6`（`source-compare-kuwoHot.json`） | **PASS** |
| FR-HOME-007 模块点行 = 当前展示整列队列 | 全部经 `PlayerModel.play/playAll/shuffleAll`（G16）；UI `testTappingKuwoRowQueuesWholeColumn`（第 5 行→队列 21/当前 4）、`testLatestSongsShowDateDescendingOrder`（12）、`testTappingRecentCardQueuesAllRecent`（整份最近）、`testArtistDetailLoadsMoreAndPlays`（70）、`testPlaylistDetailSearchAndQueue`（筛选后可见列）；真机 D6（第 5 行→播放页标题一致 + 队列来源「来自榜单」+ 截图）、D7/D8/D9（来源：发现/歌单/歌手）；G16 回归；**UI 对齐片（2026-12-20）**：P6-A 点行 + 播放全部自动开播放页、随机不自动开（旧版实测；阶段 1 不自动开；阶段 2 实施） | `simulator/build/v3-uitest.log`、`device/discover/d6`~`d9` | **PASS**；**UI 对齐片：P6 阶段 1 不自动开页，阶段 2 实施** |
| FR-HOME-008 最新单曲按发行日倒序（同日保原序、缺日期最后） | `DiscoverLatestRules.ordered` + `KuwoPlaylistParser.parseLatest`（`DiscoverParsingTests.testLatest…`、`DiscoverRulesTests`）；UI `testLatestSongsShowDateDescendingOrder`；真机 D7：源顺序按同规则重算 vs 缓存 `order_equal`、整页 100 | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/d7` | **PASS** |
| FR-HOME-009 B 站榜展示身份取榜单行 | —（B 站榜属 S2 片 2） | — | **S2 待做** |
| FR-HOME-010 歌单广场（热门/最新、按页、到底、无曲风假筛选） | `KuwoPlaylistParser`（square）、`DiscoverSquarePaging`（`DiscoverParsingTests`/`DiscoverRulesTests`）；`PlaylistSquareScreen`（3 列、30/页、到底 `没有更多了`）；UI `testSquareSwitchSortAndLoadToEnd`、`testPlaylistDetailShowsLoadedCountAndActions`、`testPlaylistDetailSearchAndQueue`；真机 D8（切最新、滚动 10 次出现新行、无「曲风」、点卡详情、`共 N 首`、播放全部/队列「来自歌单」、本页搜索 `zzzx` 无匹配、定位）；**「没有更多了」真机不可达**（酷我最新 9095 张≈304 页）→ 模拟器 `testSquareSwitchSortAndLoadToEnd`（夹具 total=75）+ 分页单测覆盖；**已载入 100 首 / 共 N 首**真机现场歌单 ≤100 首显示「共 N 首」→ 模拟器 `testPlaylistDetailShowsLoadedCountAndActions`（total=120）+ 单测覆盖；**网易来源/网易歌单留 S2** | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/d8` | **PASS**（网易来源 S2；两处真机不可达文案由模拟器覆盖，见计划 §4-11） |
| FR-HOME-011 歌手大全（分类+A–Z+三列、点歌手进页、分页） | `KuwoArtistParser`（directory/songs）、`DiscoverArtistPaging`；`ArtistDirectoryScreen`（7 分类 + 热门+A–Z + 三列 + 30/页 + 到底）+ `ArtistDetailScreen`（请求 rn=50、酷我实测每页 20 首→手动显示更多 + 进度 + 到头）；UI `testArtistDirectorySwitchesCategoriesAndLetter`、`testArtistDirectoryLoadsMoreAndOpensArtist`、`testArtistDetailLoadsMoreAndPlays`；真机 D9（≥5 分类落缓存、`artists-all-Z-p1.json` 30 名全为拼音 Z/Zyboy（`z-prefix-check.json` ok=true）、Z 橙色高亮截图、歌手页/显示更多 20→40/播放全部/队列「来自歌手」）；**搜索歌手不做（登记缺口）** | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/d9` | **PASS**（搜索歌手缺口；每页 20 首见计划 §5） |
| FR-HOME-012 我的歌单仅导入后渲染 | 策略表 `myPlaylists`（空/加载/失败→隐藏）；S1 未接 IMP（不渲染、不占位、无标题——UI `testModulesAppearInD09Order` 断言无「我的歌单」；真机 D1/D2 `expect_no_text 我的歌单`）；「导入后出现」待 IMP | `gates.txt`、`simulator/build/v3-uitest.log`、`device/discover/d2` | **缺口（部分）**：未导入隐藏已验；导入后出现依赖 IMP 后续片（S2 视排片接入） |
| FR-HOME-013 最近播放（横滑+整页、≤50、点卡整列、空隐藏、清空消失） | 既有 `LibraryStore`/`RecentPlayRecorder`（M5 回归）+ `RecentPlayRecorder(onRecorded:)` 通知发现页重读 + `RecentPlaysScreen(onCleared:)`；UI `testRecentModuleAppearsAfterPlayAndHidesAfterClear`、`testTappingRecentCardQueuesAllRecent`、既有 `FavoritesUITests.testRecentPlaysRecordsCurrentSong`；真机 D10（出现→最近页→清空→空态→返回模块消失、`recent_plays.count==0`） | `simulator/build/v3-uitest.log`、`device/discover/d10` | **PASS** |
| FR-HOME-014 模块显隐/空数据规则集中定义 | `DiscoverPolicies` 规则表 + `DiscoverDisplayPolicy`（9 section 穷举）；G22 R3 禁 Home 自写显隐/判空/引策略；引擎 `visibleSections`；UI 离线/单块失败/缓存场景 | `gates.txt`、`swift-test.txt`、`simulator/build/v3-uitest.log` | **PASS** |

### M6 片 1 新增的可执行闸

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| G22 发现第二源 | R1 `JZFeatures/**` 出现 DiscoverCache* 6 token；R2 `JZNetwork/**` 同 6 token；R3 `JZFeatures/Discover/Home/**` 出现策略/状态类型 5 个或 `.hidden`/`.stale`/`.failed`/`isEmpty`；R4 三个 Discover 目录出现 `hotSeedWords`/`DiscoverCatalog`/`guessKeywords`/`guessSignature`；R5 产品包出现 `DemoDiscover*`/`JZ_DISCOVER_*`/`JZ_DEMO*` | `g22_discover_second_source_test.py`（18 红 + 13 绿 + 3 环境；逃逸/注释/跨行/多行字符串） | `gates.txt` |

### M6 片 1 诚实缺口（登记）

- **Banner / 网易热歌 / 网易歌单（子行+广场来源+详情）/ B 站榜 / 我的歌单**：S2 片 2 交付；S1 不渲染、不占位（D1/D2 真机断言无标题）。
- **FR-HOME-012「导入后出现」**：依赖歌单导入（IMP 系列，后续片）；S1 只验未导入隐藏；不读迁移文件、不造假 store。
- **FR-HOME-009（B 站展示身份）**：S2；需把播放页/MiniPlayer 封面接 `RemoteImage` 后逐字段/封面核对（历史「雨爱」3 修）。
- **FR-HOME-004 模拟器下拉手势**：未单独写 UI 用例（G 线未触发 `.refreshable` 手势）；由引擎单测（refreshAll/失败保留）+ 真机 D4/D4B 覆盖；登记不冒充 U 层判据。
- **FR-SRCH-012 无音源置灰 / FR-SRCH-013 搜索定位当前播放**：不属 M6 发现页范围（FR-HOME）；仍**未开始**，留 M9 搜索收口（更正 M2/M4 追溯注「随 M6 一起做」的旧判断）。（2026-12-20 更新：FR-SRCH-013 已拍板改由 **UI 对齐片阶段 2** 实施，不再留 M9；FR-SRCH-012 仍不纳入本轮，见文末「UI 对齐片」）
- **搜索歌手**（旧版 2026-12-02 能力）：FR-HOME-011/A.2 未列；S1 不做、无占位；登记后续片。
- **旧版能力不继承**（口径见 `docs/dev/v3-M6-plan.md` §0.1）：最新单曲网易新歌补位、酷我热歌 24 种子词兜底、`JunkAudioRules` 删行过滤、`pub`/`rn=1` 10 分钟探测、`rid_pic` 封面兜底、`DiscoverCatalog` 冷启动种子、猜你喜欢/编辑精选。
- **播放页 / MiniPlayer 封面仍占位**（`CoverPane`/`MiniPlayerBar` 未接图片管线）：S2 接 B 站封面身份时一起接并回归；本片图片管线只服务发现页新 UI。
- **浅色 accent 与旧设计朱砂不一致**（M5 已交付现状：浅色 accent 青绿、暗色朱砂）：本轮不改全局外观令牌（避免动 M5 已验收面），登记建议单独立项。
- **网易/Banner/B 站/我的歌单的真机取证**、**FR-PLAY-011 飞行模式播缓存**、**AX5/VoiceOver 全量**、**iPad** 留 S2/M8/M9。
- **歌单广场「没有更多了」真机不可达**（酷我最新 9095 张、30/页 ≈304 页）：真机 D8 验「滚动 10 次后出现新行」+ 截图；到底文案由模拟器 `DiscoverUITests.testSquareSwitchSortAndLoadToEnd`（夹具 total=75）与分页单测覆盖（计划 §4-11）。
- **「已载入 100 首 / 共 N 首」真机未直接出现**：现场歌单 18/23/49 首，显示「共 N 首」；>100 文案由模拟器 `testPlaylistDetailShowsLoadedCountAndActions`（total=120）与单测覆盖。
- **歌手页每页实测 20 首**（请求 `rn=50`）：进度 20/1223 → 40/1223；需求 FR-HOME-011 只要求分页加载（计划 §5）。
- **A–Z 字母胶囊 OCR 不可读**：D9 横滑到底后坐标点选 `Z`（截图橙色高亮）；`artists-all-Z-p1.json` 30 名全为拼音首字母 Z / Zyboy忠宇（`d9/z-prefix-check.json` ok=true）。
- **自动补搜污染搜索历史（M2/M3 遗留，非 M6 判据）**：`SearchRescue` 复用带 `history` 的 `SearchEngine`，播放取流兜底会把「歌名 歌手」写进搜索历史（本轮 16:30:45「如愿 王菲」实测；`evidence/v3-M6/notes/auto-rescue-search-history.txt`）；D10 前清空，D10 后仅 'love'。建议后续片结构解（自动搜不写用户历史）并补单测。
- **播放后 `Cache.db` 仍出现**：仅 `NowPlayingCenter` 用 `URLSession.shared` 取的 3 条专辑封面（`evidence/v3-M6/notes/cache-db-after-playback.txt`），不含发现接口；发现页网络层 URLCache 已禁（D2 `url_cache.exists=false`）。
- **S1-10 判据更正**：需求 FR-HOME-010 未要求「更新时间」、契约无该字段（计划 §4-12）；按需求口径判。

## M6 发现页 · 片 2（Banner/网易/B 站/我的歌单隐藏 + 10 模块收口，2026-12-15）

> 范围：`docs/dev/v3-M6-plan.md` §1.1 S2-1~S2-12、§0.2 E1~E8；交付 Banner、网易热歌（模块+整页）、网易歌单（首页子行+广场来源+详情）、B 站榜（模块+整页热歌/二创+往期+展示身份+取流种子）、我的歌单隐藏、10 模块收口、G23、自动补搜不写历史、封面身份。
> **状态（真机 + 证据 + 独立裁判完成，2026-12-16）**：被验代码 `71e212c8`；本机 `verify.sh` 全绿（**19 闸 + 19 考试**、`swift test` **790 / 0 failures**、`test_baseline` 790、pbxproj 95 对象/3 target）、G23 变异演练 M1–M5 红证（`evidence/v3-M6/g23-identity-drill.log`，HEAD `71e212c8`）、**CI run #60（`49561339968`）四 job 全绿**、`v3-uitest.log` **74 tests / 0 failures / 0 skipped**（`DiscoverUITests` 37 条 = S1 16 更新 + S2 21 新增；UI 总数 53→74）；**真机 D12–D18 + D15a/D15b + 可选 D15c/D15d + cleanup/post 全 PASS**（`evidence/v3-M6/manifest.json`：`device/discover-s2` **77 checks 全 true**、`optional_rounds.skipped=["d16b"]`；S1 `device/discover` 39 checks 仍 true）；独立裁判 `evidence/v3-M6/judge-s2.md` **PASS，MUST_FIX 无**；证据索引 `S2-EVIDENCE-INDEX.md`；真机发现与判据更正见 `docs/dev/v3-M6-S2-device-checklist.md` §8（子行关闭为 × + a11y「关闭这一行」→ 改用 vanish/keep-after；D18 状态行加 region；D16b 未做登记）。

| FR | 判据实现位置 | 本机/CI + 真机证据 | 状态 |
|---|---|---|---|
| FR-HOME-001 10 模块与顺序 | `DiscoverSectionID`/`DiscoverPolicies.sectionOrder`（D-09 唯一源）、`AppContainer+Discover.discoverLoaderIDs`（8 数据 section；我的歌单无 IMP 无 loader）；`DiscoverPoliciesTests.testSectionOrderMatchesD09`、`DiscoverFeedEngineTests.testFullD09OrderWithS2LoadersAndMyPlaylistsAbsent`；UI `testModulesAppearInD09Order`（8 section 顺序 + 无「我的歌单」） | `swift-test.txt`、`simulator/build/v3-uitest.log`、`gates.txt`（G22/G23）、`device/discover/{d12,d17}` | **本机 + CI + 真机 PASS**（D12/D17） |
| FR-HOME-002 每模块三态；失败不清空已有内容 | `DiscoverPolicies` 规则表 + `DiscoverDisplayPolicy`（9 section 穷举；Banner 空/失败隐、B 站无缓存失败隐、网易/子行失败行）；引擎 `DiscoverFeedEngineTests`（`testBannerEmptyOrFailureHiddenAndStaleKeepsContent`、`testBiliHiddenOnNoCacheFailureAndStaleKeepsOldContent`、子行 stale/failed/恢复）；UI `testOfflineShowsFailureRowsAndNoFakeRows`、`testStaleContentKeepsBlocksWithNotice`、`testSingleSectionFailureRetriesAndRecovers`、`testNeteaseHotFailureRowRetries`、`testNeteaseSubRowFailureRetries`、`testBilibiliPageFailureRetries`、`testBilibiliKindSwitchFailureKeepsOldContent` | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/{d15a,d15b,d15c,d15d,d13a,d14b}` | **本机 + CI + 真机 PASS**（D15a/D15b/D15c/D15d） |
| FR-HOME-003 数据不造假；副标题真实来源 | `DiscoverCopy`（来源/热度/期数/页码文案唯一处）+ `DiscoverPoliciesTests.testS2CopyFormats`；无种子兜底/猜你喜欢（G22 R4/R5）；Banner 只收真实首页块、空/失败隐藏；网易/ B 站空/失败不造假（解析器 failure 标签）；UI `testOfflineShowsFailureRowsAndNoFakeRows`（含新增假夹具排除 `Demo 网易/ Demo B站/ Demo 候选`）、`testBannerHiddenOnFailure`、`testBilibiliHiddenOnFailure` | `swift-test.txt`、`simulator/build/v3-uitest.log`、`gates.txt`、`device/discover/{d12,d15a,d15b,d15c,d15d}` | **本机 + CI + 真机 PASS**（D12/D15a/D15b/D15c/D15d） |
| FR-HOME-004 下拉刷新强制重取；失败保留旧内容+提示 | 引擎 `testRefreshAllRefetchesEverySection`、`testSubRowLoadsSameDaySkipsAndRefreshForces`、`testBiliChartNewPeriodAutoSwitchesAndCachesByListID`（force 绕过期数+榜单）、`testBiliChartFailureNotCachedAndOldDayKept`；UI stale 场景（`JZ_DISCOVER_STALE=1`）`testStaleContentKeepsBlocksWithNotice`；模拟器下拉手势未单独自动化，由引擎单测+真机 D4/D4B/D15b 覆盖（登记） | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/d15b` | **本机 + CI + 真机 PASS**（D15b） |
| FR-HOME-005 本地日缓存；当天只取一次；跨天/回前台再取；首帧无骨架 | `LocalDay` + `DiscoverCacheKey` S2 键（`square-netease-p1`/`netease-playlist-<id>`/`bili-periods-<kind>`/`bili-chart-<listID>`）+ `DiscoverCacheCodec.primeSubRows`；`DiscoverCacheTests.testS2CacheKeyFileNamesAndLimits`/`testS2PayloadRoundTripAndPrimeSubRows`；仓库 `testNeteaseHotSectionSharedCacheBetweenModuleAndPage`/`testNeteaseSquareAndDetailCacheDaily`/`testBiliChartNewPeriodAutoSwitchesAndCachesByListID`/`testPrimeSubRowsReadsSharedNeteaseSquareCache`；引擎 `testSubRowLoadsSameDaySkipsAndRefreshForces`/`testSubRowPrimeFirstFrameAndOldDayStale`/`testBiliHiddenOnNoCacheFailureAndStaleKeepsOldContent`；UI `testCachedFirstFrameHasContentNoSkeleton` | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/{d12,d14a,d14b,d16,d17,d15b}` | **本机 + CI + 真机 PASS**（D12/D14a/D14b/D16/D17/D15b） |
| FR-HOME-006 榜单保持官方名次、不重排不删行 | 网易：`NeteaseDiscoverParser`（保序、不 Junk、不重排；`NeteaseDiscoverParsingTests`）、`ChartSongsSource`（rank=原序下标+1，搜索后仍官方 rank）；B 站：`BiliChartParser`（接口原序、rank 缺省下标+1、保官方 rank）、`BiliRowRules.ranks`、`BiliChartModel`（搜索后仍官方 rank）；UI `testChartShowsOfficialRankAndOrder`、`testChartSearchKeepsOfficialRank`、`testNeteaseHotPageRankSearchAndHeart`、`testBilibiliPageSearchKeepsOfficialRank`、`testNeteaseHotModuleQueuesWholeColumn`；真机 D13/D14 与只读源对照（`device_discover_evidence.py --order-compare-json` 扩 `neteaseHot/biliHot/biliCreation`） | `swift-test.txt`、`simulator/build/v3-uitest.log`、G22/G23、`device/discover/{d13a,d14a,d14b}` | **本机 + CI + 真机 PASS**（D13a/D14a/D14b，源对照 order_equal/fields_equal） |
| FR-HOME-007 模块点行 = 当前展示整列队列 | 全部经 `PlayerModel.play/playAll/shuffleAll`（G16）；UI `testNeteaseHotModuleQueuesWholeColumn`（21）、`testTappingKuwoRowQueuesWholeColumn`、`testBilibiliModuleDisplayIdentityAndQueue`（全站榜前 21/实际 20、当前行）、`testBilibiliPageKindSwitchPlayAllAndHeart`（30/切榜）、`testBilibiliUnresolvedSeedKeepsRowAndMessage`（队列仍整列）；`PlaybackEngineTests`（队列=整列含未解析行、解析失败不丢行）；G23 R4；**UI 对齐片（2026-12-20）**：P6-A 点行 + 播放全部自动开播放页、随机不自动开（阶段 1 不自动开；阶段 2 实施） | `swift-test.txt`、`simulator/build/v3-uitest.log`、`gates.txt`、`device/discover/{d13a,d13b,d14a,d14b}` | **本机 + CI + 真机 PASS**（D13a/D13b/D14a/D14b 队列/来自榜单/当前项）；**UI 对齐片：P6 阶段 1 不自动开页，阶段 2 实施** |
| FR-HOME-008 最新单曲按发行日倒序 | 同 S1（`DiscoverLatestRules`）；S2 未改。网易新歌补位不继承（D2） | S1 `swift-test.txt` | **PASS**（S1）；缺口见下 |
| FR-HOME-009 B 站榜展示身份取榜单行（解析只取流） | 结构：`BiliRowRules.track(from:)` 唯一行映射（id.platform="bilibili"、platform=.local、artists=[singer]、duration=0）+ `TrackSeedProviding`（`BilibiliSeedResolver`，候选身份 seed，展示字段永不回写）+ `PlaybackTarget(display:seed:)`；`PlaybackEngineTests`（`testBiliRowSeedResolvedWithoutRewritingDisplayIdentity`/`testBiliSeedFailureStopsOnCurrentRowAndKeepsRow`/`testBiliSeedFailureOnAutoNextSkipsToResolvableRow`）、`BiliSeedResolverTests`（16）、`BiliSeedPoliciesTests`（11）、`BiliPlaybackWiringTests`（10：本地/缓存早退、SearchRescue 不写历史、StreamEngine 期望时长）、`DownloadEngineTests`（B 站行下载走 seed + 记录 round-trip）、`ShareTextTests`/`DiscoverPoliciesTests`（B 站来源=B站）；封面 `CoverPane`/`MiniPlayerBar` 接 `RemoteImage`；**G23**（19 闸 + 19 场考试；含 G23 闸 + G23 考试）+ 变异演练 M1–M5 红证；UI `testBilibiliModuleDisplayIdentityAndQueue`（点行→播放页 title/artist=榜单行、候选不进 UI）、`testBilibiliUnresolvedSeedKeepsRowAndMessage`、`testBilibiliPageKindSwitchPlayAllAndHeart`（心形=行身份） | `swift-test.txt`、`gates.txt`、`build/g23-identity-drill.log`、`simulator/build/v3-uitest.log`、`device/discover/{d14a,d14b}` | **本机 + CI + 真机 PASS**（D14a/D14b：3 行 title/singer/cover 全过、flip_count=0、队列/MiniPlayer、search 不增；`historical_sample_present=true`；`bili-identity.json` ok） |
| FR-HOME-010 歌单广场（热门/最新、按页、到底） | 酷我 S1 原样；S2 增来源 chips 酷我/网易（`PlaylistSquareSource` 由 UI `NeteasePlaylistSquareModel` 表达）：网易隐藏排序 chips、30 卡 3 列、无分页（底部 `已显示 30 张 · 网易歌单`）、失败+重试、点卡进网易详情、与首页子行共用 `square-netease-p1` 缓存；`DiscoverParsingTests`（网易列表/详情）、`DiscoverRepositoryTests`（共用缓存/日缓存/仅 p1）、`NeteaseDiscoverParsingTests`（列表/详情/回退）；UI `testSquareSwitchSortAndLoadToEnd`、`testSquareSourceSwitchKuwoNetease`、`testNeteaseSubRowCardsAndDetailActions`、`testNeteaseSubRowCloseKeepsSquareNeteaseSource` | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/discover/{d13b,d13c,d15c}` | **本机 + CI + 真机 PASS**（D13b/D13c/D15c：10/107 详情、网易 30 卡、来源切换、子行失败+×关闭） |
| FR-HOME-011 歌手大全 | 同 S1；S2 未改（回归） | S1 证据 + S2 UI 回归 | **PASS**（S1 + S2 CI 回归） |
| FR-HOME-012 我的歌单仅导入后渲染 | 策略表 `myPlaylists` 隐藏；无 IMP 不注册 loader、不读迁移文件、不造假（E6）；`DiscoverFeedEngineTests.testFullD09OrderWithS2LoadersAndMyPlaylistsAbsent`；UI `testModulesAppearInD09Order`（无 `discover.section.myPlaylists`/无「我的歌单」）；**「导入后出现」S 级缺口（IMP 另立片）** | `swift-test.txt`、`simulator/build/v3-uitest.log` | **隐藏口径 PASS（本机 + CI）**；导入后出现=缺口（登记） |
| FR-HOME-013 最近播放 | 同 S1；S2 UI 回归（`testStaleContentKeepsBlocksWithNotice` 注：stale 场景 recent 可显示本地旧数据）；`LibraryStore`/`RecentPlayRecorder` 未改 | S1 证据 + S2 UI 回归 | **PASS**（S1 + S2 CI 回归） |
| FR-HOME-014 模块显隐/空数据规则集中定义 | `DiscoverPolicies`（9 section）+ `DiscoverSubRowDisplayPolicy`（网易子行：骨架/空→失败行/失败→失败行/旧内容+提示/关闭→隐藏）；G22 R3 禁 Home 自判；引擎 `visibleSections`/`visibleSubRows`；`DiscoverPoliciesTests.testSubRowPolicyCoversNeteasePlaylists`；UI 离线/单块失败/缓存/stale 场景 | `swift-test.txt`、`simulator/build/v3-uitest.log`、`gates.txt`、`device/discover/{d15a,d15b,d15c,d15d}` | **本机 + CI + 真机 PASS**（D15a/D15b/D15c/D15d；子行关闭 × 用 vanish/keep-after 验证） |

### M6 片 2 新增的可执行闸

| 闸 | 抓什么 | 证据 |
|---|---|---|
| **G23 B站展示身份**（新；19 闸 + 19 考试） | `MusicPlatform` 封闭 5 case / B 站行展示身份（`.local`+榜单字段+合成 id、禁回写助手、provider/Playback/Player/Features/App 不得造 B 站行）/ 取流种子只走 `TrackSeedProviding`+`PlaybackTarget(display:seed:)`（Playback/Download 必须注入）/ Feature 的 Discover 层拿不到 `resolved*/seed*`（队列天然=展示整列）/ B 站 seed 不自造同曲判定；红绿样本 40+18 组 + 逃逸；变异演练 M1–M5 红证 | `gates.txt`、`g23_bili_identity.py` + `_test.py`、`build/g23-identity-drill.log` |
| G22 回归 | 发现第二源（R1–R5）：S2 新增 `JZDomain/Discover/**`、`JZNetwork/Discover/**`、`JZFeatures/Discover/**` 自动纳入扫描；共享件 `gate_util` 上提后 G22 行为不变 | `gates.txt` |

### M6 片 2 诚实缺口（登记；真机后回填）

- **B 站行歌词**：不接 `PlayerModel`（G23 R2e 保持绿）；仅 Lrclib 名字源可能命中，四平台官方/逐字词跳过、首载时长 0 不对齐。
- **下载验真时长 0**：`DownloadVerifier` 用 `item.track.duration`（B 站行=0）→ 占位/码率时长闸失效（大小/HTML/加密/容器仍验）。
- **解析期无时长闸**：B 站无原曲时长；版本闸+歌手+题名+专辑+引擎顺序已挡 DJ/翻唱/Live/伴奏；同歌手无词不同录音仍可能错配（D-01 ±25s 在解析期未落地）。
- **新期当天不自动出现**：本地日缓存 + 无定时器（FR-HOME-005）；跨日/回前台/下拉刷新才换（真机 D14 验证下拉换期）。
- **B 站 seed 缓存进程内**（不落盘）；冷启动首点需解析（≤4s 子预算；已下载/已缓存离线早退）。
- **定位不跨源**：B 站行 `bilibili_<musicID>`，从搜索播同曲后在 B 站榜定位不到（D-22 提示不在列表）。
- **首帧时长 0 / 多人 `artistKeyword` 原串**：B 站行首载 `state.duration=0`（首次 tick 后正常）；播放页点歌手按整串搜。
- **FR-HOME-012「导入后出现」**：依赖 IMP（另立片）；S2 只验未导入隐藏、不读迁移文件、不造假。
- **网易新歌补位最新单曲**：仍不继承（D2）。
- **网易/B 站真实数据抽样复核（已完成）**：真机 D12/D13a/D14a/D14b 与只读源对照（`s2-source` 7 GET；`source_compare`）：neteaseHot 100/100、neteasePlaylists 30/30、banner 4/4、biliHot 20/20、biliCreation 30/30 全 `order_equal`/`fields_equal`；`bili-identity.json` 3 行 title/singer/cover（0.856/0.806/0.847）、flip_count=0、队列/MiniPlayer 一致、search 不增。
- **真机/证据包/独立裁判（已完成，2026-12-16）**：D12–D18 + D15a/D15b + 可选 D15c/D15d + cleanup/post 全 PASS；`manifest.json` `device/discover-s2` **77 checks 全 true**（`optional_rounds.skipped=["d16b"]`）；独立裁判 `judge-s2.md` **PASS（MUST_FIX 无）**；S2 索引 `S2-EVIDENCE-INDEX.md`；真机发现：子行关闭可见为 ×（a11y「关闭这一行」不是可见文字）→ 判据改 `--vanish/--keep-after`；D18 搜索状态行加 region；`evidence_v3` 的 `d15c_no_fake_cache` 真值 bug 修正；D15b 实际在 D18 后做（before/snapshot 同为 35/1、轮内不搜索/不播放）。


## M7 识曲 + 心动 + 助眠 · 片 1（识曲，2026-12-16）

> 范围：`docs/dev/v3-M7-plan.md` §0.1 R1–R16、§1 S1-1~S1-14；交付识曲全链（采集/双通道/结果闸/其它版本/历史/UI/音频会话/去设置）、G24、真机前清单/场景/证据工具。
> **状态（真机修复链，2026-12-17）**：代码链 **`099da8fb`**（主体 `d6540eb6` → … → `099da8fb`；CI #66 四 job 全绿、917/0）→ 真机 sweep 暴露 r3b `tooQuiet` 不可达 → 修复 **`2391140b`**（200ms 窗 AC-RMS + 有效时长判静音、6s 静音不发早问、诊断 `peak/rms/active`；CI #67 四 job 全绿、`swift test` 927/0）→ 该 build 真机自动轮 `r1 28/28`、`r2 29/29`、`r3a 11/11` 全 PASS，但 r3b 两次仍落 `noMatch`（安静底噪 rms 0.0052 > 旧门槛 0.004）→ **2026-12-17 二次标定**：阈值 `0.004→0.010`（-40dBFS）、窗口 RMS 分布/多门槛探针、6s 早问也记画像、`swift test` **933 / 0**、20 闸 + 20 考试全绿、CI #68 四 job 全绿（详见 `evidence/v3-M7/S1-EVIDENCE-INDEX.md`、checklist §8.7）；**2026-12-17 21:26–22:38 新 build 整套真机重跑完成**：`r1 28/28`、`r2 29/29`、`r3a 11/11`、**`r3b 20/20`**（遮麦→`几乎没听到声音`、`act0.004=2.54` 旧线会误判 / `act0.010=0.00` 新线正确、0 通道请求）、`r3c 10/10`、`r4 10/10`+机主录屏、`r5 25/25`、`r6a 19/19`、`r6b 15/15`、`r7 27/27`+2 diff、`r8 38/38`、`cleanup 25/25` → `post==pre`；`manifest.json` **7 criteria**（6 预设备 + `device/recognize`）+ ci **全绿**、`device/recognize` **37 checks 全 true**、`issues=[]`；预算 **10/12**（`probe`/`dark`/`d16` skipped）；**独立裁判 `judge-s1.md`：PASS（无阻断项）**；**涉及真机的 FR 当前一律写「有判据」，不写「已验」**。

| FR | 判据实现位置 | 本机/CI + 真机证据（2026-12-17 回填） | 状态 |
|---|---|---|---|
| FR-REC-001 单按钮/停止/12-15-20/再点取消 | `RecognizeEngineTests`（`testDurationNormalizationDrivesCountdownAndTotal`、`testCancelWhileListeningStopsCaptureAndReturnsIdle`、`testRestartFromResultStartsFreshAndWritesNewHistory`）、`RecognizeRulesTests.testRecognizePoliciesNormalizeAndConstants`；UI `testRecognizeStartsCountdownAndCancels`（20 秒档倒计时/取消/菜单禁用/切 Tab 停止）；r1/R5 | `swift-test.txt`、`build/v3-uitest.log`、`device/recognize/{r1,r5}` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-REC-002 采集前暂停/离开自动停/只内存不落盘不上传 | `RecognizeEngineTests`（`testPausePlaybackBeforeStartingCapture`、`testCancelWhileListeningStopsCaptureAndReturnsIdle`、`testCancelWhileResolvingDoesNotEmitLateResultOrWriteHistory`、`testCancelInTerminalStatesIsNoOpAndPreservesResult`）、`testPauserPausesOnlyActivePlaybackAndDoesNotResume`；G24 R3/R4/R5（使用点唯一/只内存/无文件写）；UI `testRecognizeStartsCountdownAndCancels`（切 Tab 自动停）；r7（播放中进识曲自动暂停/离开即停）、`audio_files` 全程无新增 | `swift-test.txt`、`gates.txt`、`build/v3-uitest.log`、`device/recognize/{pre,r1..r8,post}` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-REC-003 双通道/6s 早问/早命中提前收工 | `RecognizeEngineTests`（`testEarlyKugouHitStopsAtSixSecondsAndSkipsNetease`、`testEarlyMissThenFullRunQueriesBothChannels`、`testKugouFailureNeteaseSuccessUsesNetease`、`testNeteaseFailureKugouSuccessUsesKugou`）；`RecognizeProtocolTests`（酷狗签名 golden/请求/解析、网易表单/解析、指纹 PCM 19 条）；r1（早命中 <12s、诊断 `recognize.channel.kugou`）、r5（20s 档 6s 未中→酷狗+网易两通道均请求，诊断两条） | `swift-test.txt`、`device/recognize/{r1,r5}/manifest.json`（`expect_text recognize.channel.*` 诊断页截图） | **有判据**（本机 + 真机 D-REC PASS） |
| FR-REC-004 官方顺序 + 身份/5s 时长闸 + 平台原唱兜底 | `RecognizeRulesTests`（`testOrderedCandidates*`、`testResolveDurationGateBoundaryAtFiveSeconds`、`testResolveRejectsClipCandidateAndClipResult`、`testResolveRejectsLiveCoverInstrumentalRemixAndClipResults`、`testFallbackOriginal*`）；`RecognizeEngineTests`（`testClipCandidateDoesNotBecomeMainAndStudioWins`、`testFallbackToPlatformOriginalWhenNoCandidatePassesGate`、`testNoPassAndNoPlatformOriginalGivesMainNilAndOthersFromBroad`）；UI `testClipIsNotChosenAsMain`、`testCoverFallsBackToPlatformOriginal`；r1/R3 | `swift-test.txt`、`build/v3-uitest.log`、`device/recognize/r1` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-REC-005 主结果歌手硬闸 | `RecognizeRulesTests`（`testResolveRejectsSameTitleDifferentSinger`、`testResolveRejectsWhenEitherSingerSideIsEmpty`、`testFallbackOriginalEnforcesSingerGate`）；`RecognizeEngineTests`（`testSameTitleDifferentSingerDoesNotAutoplay`）；UI `testSameNameOtherSingerDoesNotAutoplay`；r1/R3 | `swift-test.txt`、`build/v3-uitest.log`、`device/recognize/{r1,r3}` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-REC-006 结果卡=将播放那一条（同源）/候选只进依据 | `RecognizeRulesTests`（`testEvidence*`、`testMainBadgeMatrix`）；`RecognizeEngineTests`（`testClipCandidateDoesNotBecomeMainAndStudioWins` 等 result 组装）；UI `testMainPlayQueuesMainPlusOtherVersions`（卡 title/artist/album/badge/evidence + 播放页标题一致）；r2（卡 vs 播放页/队列逐字段） | `swift-test.txt`、`build/v3-uitest.log`、`device/recognize/r2` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-REC-007 原唱/翻唱(Live)/片段/版本 只认平台证据 | `RecognizeRulesTests`（`testBadgeMarksOrderingCoverFragmentLiveThenMark`、`testBadgeLiveFormsFromTitleAlbumMetadata`、`testLooksLiveVocabularyAndWordBoundaries`、`testMainBadgeNeverSaysOriginalForUnknownMark`、`testOtherVersionsRowBadgesFromPlatformEvidenceOnly`、`testOtherVersionsUnknownMarkWithLongStudioHasNoBadge`）；UI `testMainPlayQueuesMainPlusOtherVersions`（原唱徽标）、`testCoverFallsBackToPlatformOriginal`；G24 R6；r1（实际结果徽标 + 无证据不标核对） | `swift-test.txt`、`gates.txt`、`build/v3-uitest.log`、`device/recognize/r1` | **有判据**（本机 + UI + 真机 D-REC PASS；搜索行平台原唱继承=缺口见下） |
| FR-REC-008 其它版本去重合并/上限 10/点行队列=其它版本列 | `RecognizeRulesTests`（`testOtherVersionsKeepsSameSongExcludesMainAndDedupes`、`testOtherVersionsExcludesMainRecordingInBothDirections`、`testOtherVersionsDedupeUsesBidirectionalVerdict`、`testOtherVersionsSortOrder`、`testOtherVersionsCapsAtTen`）；UI `testMainPlayQueuesMainPlusOtherVersions`（其它版本 3 行）、`testOtherVersionRowQueuesOtherVersions`；r2 | `swift-test.txt`、`build/v3-uitest.log`、`device/recognize/r2` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-REC-009 错误文案（无权限/没采到/几乎没声/没听出来/通道失败可看原因）/不一直转圈 | `RecognizeEngineTests`（`testPermissionDeniedFailsWithoutPausingOrStartingCapture`、`testCaptureStartFailureFailsWithCaptureUnavailable`、`testTooQuietFailsAndThresholdBoundaryPasses`、`testBothChannelsFailProducesChannelFailedWithReadableReason`、`testBothChannelsEmptyIsNoMatch`、`testSearchTimeoutReturnsResultWithoutHanging`、`testSingleClickDoesNotUnlockChannels`、`testQuietEarlySnapshotSkipsAskButAudibleFullStillQueriesBoth`、`testQuietRoomCalibrationProfileSkipsChannelsAndRecordsDistribution`）；`RecognizeSilenceTests`（窗 AC-RMS + 有效时长 13 条：静音/单次瞬态/首尾瞬态/安静底噪/安静+0.02 瞬态/2s 小音量人声/持续可听/阈值边界/直流/过短/3s 有声/分布与多门槛/诊断字段；**阈值 0.010**、探针 0.004/0.010/0.020）；G15；UI `testNoMatchShowsRetry`、`testChannelFailureShowsReason`、`testNoPermissionShowsSettingsGuidance`（含可见「去设置」）、`testQuietEnvironmentShowsTooQuietCopy`；r3a/r3c/R4（真机 PASS）、r3b（旧线 0.004 红 → 二次标定 0.010 后待新 build 复测） | `swift-test.txt`、`gates.txt`、`build/v3-uitest.log`、`device/recognize/{r3a,r3c,r4,manual}` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-REC-010 识曲历史 50/点播/清空 | `RecognizeEngineTests`（`testHistoryReadWriteAndClearForwarding`、`testRestartFromResultStartsFreshAndWritesNewHistory`、`testCancelWhileResolvingDoesNotEmitLateResultOrWriteHistory`）；既有 `LibraryStoreTests.testRecognizeHistoryCapDedupeClearAndReload`；UI `testHistoryAppearsPlaysAndClears`（历史行点播 + 清空）；r6a/r6b | `swift-test.txt`、`build/v3-uitest.log`、`device/recognize/r6` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-REC-011 点主结果队列=主+其它版本（当前=主） | `RecognizeEngineTests`（result 组装 + `otherVersions`）；`PlaybackQueueTests` 回归；UI `testMainPlayQueuesMainPlusOtherVersions`（`sheet.queue.row.0..N`、当前项、`来自识曲`、末行、无 N+1 行）；G16 + G24 R2；r2；**UI 对齐片（2026-12-20）**：P6-A 识曲主结果/其他版本/历史点播也自动开播放页（**无例外**；旧 `RecognizeView.play` → `showPlayer=true`）；阶段 1 不自动开；阶段 2 实施 | `swift-test.txt`、`gates.txt`、`build/v3-uitest.log`、`device/recognize/r2` | **有判据**（本机 + UI + 真机 D-REC PASS）；**UI 对齐片：P6 阶段 1 不自动开页，阶段 2 实施（无例外）** |
| FR-SET-005 识曲聆听时长 12/15/20 立即生效 | `RecognizeRulesTests.testRecognizePoliciesNormalizeAndConstants`（归一化 12/15/20）；`RecognizeEngineTests.testDurationNormalizationDrivesCountdownAndTotal`；UI `testRecognizeStartsCountdownAndCancels`（改 20 秒→菜单/倒计时 20→恢复 12）；既有 `SettingsUITests` 持久化；r5 | `swift-test.txt`、`build/v3-uitest.log`、`device/recognize/r5` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-FAV-006 识曲历史 50/清空/可点播 | 同 FR-REC-010；`LibraryStore` 既有测试 + UI `testHistoryAppearsPlaysAndClears` | `swift-test.txt`、`build/v3-uitest.log` | **有判据**（本机 + UI + 真机 D-REC PASS） |
| FR-SET-007 数据清理（识曲历史） | 既有 `SettingsModel.clearRecognizeHistory`/`SettingsUITests`；UI `testHistoryAppearsPlaysAndClears`（设置清空→识曲页空态） | `build/v3-uitest.log` | **有判据**（UI + 真机 D-REC PASS） |
| NFR-PRIV-002 麦克风音频只在内存/不落盘 | G24 R3（采集/指纹/去设置使用点唯一）+ R4（禁文件/持久化/历史第二源）；`RecognizeEngineTests`（只经端口、无文件）；真机轮次全程 `audio_files` 扫描 pre/post 无新增 | `gates.txt`、`swift-test.txt`、`device/recognize/{pre,r1..r8,post}` | **有判据**（本机 + 真机 D-REC PASS；Info.plist「不上传」文案冲突=已登记缺口） |
| FR-PLAY-014 音频会话（不打断/起播才独占/识曲后回混音） | `RecognizeEngineTests.testPausePlaybackBeforeStartingCapture`；`AudioSessionLive.beginRecognitionCapture/endRecognitionCapture`（`.playAndRecord+mixWithOthers` → `.playback+mixWithOthers`）；r7（采集前暂停/结束后可再播/不掐其他 App 手测）；恢复暂停旧歌不重新独占=已登记缺口（S3 仲裁器收口） | `swift-test.txt`、`device/recognize/r7` | **有判据**（本机 + 真机 D-REC PASS） |
| E7 自动补搜不写搜索历史（识曲解析/宽搜） | `RecognizeEngineTests`（解析/宽搜请求 `recordHistory:false`；`testSearchTimeoutReturnsResultWithoutHanging` 等）；`SearchEngineTests` 既有；r1 快照 `search_history` 不增 | `swift-test.txt`、`device/recognize/{pre,r1}` | **有判据**（本机 + 真机 D-REC PASS） |

### M7 片 1 新增的可执行闸

| 闸 | 抓什么 | 证据 |
|---|---|---|
| **G24 识曲第二源/隐私**（新；20 闸 + 20 考试） | R1 免打分/官方序（禁打分/重排标识符）；R2 主结果同源/不重搜/整列队列（Features 禁 Search/Identity/RecognizeRules/QueueFactory/自造引擎采集指纹；Domain 禁 SearchEngine/RecognizeRules.pick/PlayQueue/DisplayedTrack；`SearchRequest` 必须 `recordHistory:false`；`IdentityEngine` 只许 `baseTitle`；`RecognizeRules` 必须用 `IdentityEngine`+`DurationTolerance.recognizePrimary`；禁单元素数组起播）；R3 采集/WebKit/去设置使用点唯一（JZAudio/JZPlatform）；R4 录音只内存/唯一历史（禁文件/UserDefaults/`Data/RecognizeHistory.json`）；R5 Features 禁 sleep/Timer/asyncClock，识曲 Domain/Adapter 禁 `try?`/空 catch；R6 原唱字面量只在 JZCore；R7 `DemoRecognize`/`JZ_RECOGNIZE_` 不渗进产品包；红 62 + 绿 12 + 环境 3 组考试 | `gates.txt`、`g24_recognize_second_source.py` + `_test.py`、`evidence/v3-M7/g24-recognize-drill.log` |
| G01/G02/G03/G06/G09/G15/G16/G19/G21 回归 | 新文件纳入既有闸：内联数字（Policies/`// gate-g01-ok`）、视图层 API、`try?`、行数（类型≤400/文件≤600）、身份第二源、错误文案（Features 只引 `FailureCopy`/`RecognizeCopy`）、队列入口、依赖方向、设置第二源 | `gates.txt` |

### M7 片 1 诚实缺口（真机前登记；真机后回填）

- **其它版本搜索行的跨平台原唱继承**：v3 搜索适配器无 `OriginalInfo`（网易 `song/detail.originCoverType` + `originSongSimpleData`、酷狗 `trans_param.is_original` 未接）；搜索补进来的其它版本行不标「原唱」（无证据不标）；主结果/兜底按酷狗候选 `is_original` 标注。FR-REC-007 的「无证据不标」满足；更全覆盖留 M2 搜索增强。
- **D-16 真机删资产演练**：本机单测（`testNeteaseFailureKugouSuccessUsesKugou` 等）+ UI `testNeteaseUnavailableDegradesToKugou` 覆盖「网易不可用→仅酷狗」；真机未删资产（需第二份无 wasm 包）；V1 前/M9 补。`afp.wasm` 无授权资产按 D-16/D-24 保留、默认开、老板知情。
- **`Info.plist`「不上传」文案 vs 协议事实**：FR-REC-002/Info.plist 写「不保存、也不上传」，但酷狗/网易通道必须发送 PCM/指纹；本轮未改文案（需老板/需求拍板；建议改为「不在本机保存，片段只发送给酷狗/网易识别服务」）。
- **恢复暂停的旧歌不重新独占音频会话**：`PlaybackEngine` 只在 `.load` 调 `activateForPlayback()`；识曲结束恢复 `.playback + mixWithOthers` 后恢复旧歌为混音；新结果起播走 `.load` 独占正常；S3 `AudioSessionArbiter` 收口。
- **识别成功率不做统计门**：需求 A2「真机 10 次成功率」未做；真机只做单次成功/失败场景样本（请求预算 ≤10 次识别）；A2 风险保留。
- **真机端到端（2026-12-17）**：`efc6607c` 真机 12 轮全 PASS（含 r3b 遮麦 20/20、r3c/r4 机主录屏、r5 双通道、r6 历史、r7 暂停/离开、r8 回归）；`probe`/`dark`/`d16` skipped；首次麦克风权限弹窗未观测；r1/r3a 首跑因 PC 系统音量被降误判（已归档重试）；旧 build 真机证据只作发现记录；详见 checklist §8.7 与 `S1-EVIDENCE-INDEX.md` §6。
- **App Intents「听歌识曲」自动开录**：M8/FR-SYS-004；本片不做。
- **心动（S2）/助眠（S3）未开始**：设置页「不感兴趣计数/恢复」、侧栏入口/助眠均未做；`AudioSessionArbiter` 三 owner 仲裁未落（S1 只有 music↔recognize 的暂停+采集会话切换）。
- **`Track.OriginalInfo.mark` 与 `RecognizeOriginalMark` 两套 mark**：本轮识曲独立枚举（不碰旧 `Track.OriginalInfo`）；长期统一登记技术债。
- **证据包/独立裁判（已完成，2026-12-17）**：`manifest.json`（`22:37:56` 生成，7 criteria + ci 全绿、`device/recognize` 37 checks 全 true、`issues=[]`）→ 独立裁判 `judge-s1.md` **VERDICT: PASS**（无阻断项；7 条非阻断文档/口径建议已在判决后回填；`manifest.json` 冻结后未动）；`m7_evidence_selftest.py` 全 PASS。

## M7 识曲 + 心动 + 助眠 · 片 2（心动，2026-12-17 开工 · 2026-12-18 真机段完成）

> 范围：`docs/dev/v3-M7-plan.md` §0.2（T1–T11 全 A）、§1.1 S2-1~S2-14、§8（契约/归属/G25/缺口/停止线）；交付心动全链（五路信号画像/打分/理由/惩罚/MMR/冷启动 + `HeartbeatEngine` 引擎/预取接续/回退 + `PlaybackEvent.heartbeatAdvance`/provider + 播放页理由条/更多菜单/队列即将播放/设置计数恢复 + G25 + 单测/UI/CI/真机清单/证据工具）。
> **状态（真机段完成，2026-12-18）**：被验代码 `0ce2b1c2`（CI #71 四 job 绿；本机 21 闸 + 21 考试 + `swift test` 1093/0；UI 95/0/0）；真机 **22 runs** 全 PASS、`evidence/v3-M7/manifest.json` 8 criteria 全 ok、`device/heartbeat` **53 checks 全 true**（`unverified` 4 条；device/heartbeat 截图 864 张，manifest 顶层 3031 张另含旧证据/attempt；录屏 `manual/H6.mov` 15,447,245 B sha256 `a4b6f66b…`）；独立裁判第一轮 `judge-s2-attempt1-FAIL.md` FAIL（3 阻断：h4b/h7 状态重置未登记、先写裁判 PASS）→ 已按 MUST_FIX 修正（checklist §8.3 #14–#16、§8.4）→ 第二轮 FAIL（仅文档一致性）→ 修正 → **第三轮 PASS（`judge-s2.md`，MUST_FIX 无）**；真机口径变更 16 条与缺口见 `docs/dev/v3-M7-S2-device-checklist.md` §8。**h7 冷启动窗口与 h4b 旧爱池 48h 均经老板批准的状态重置（13:59:44 / 14:48:05 选 A）→ 写入 `unverified`，不作干净窗口背书**。**h5 不录屏/无 diag（老板选 B/A）→ gap ≤2s、锁屏歌名 OCR、h5 诊断环登记为未验（manifest.unverified），不冒充已验**。
> 口径要点：T1 队列只追加+末尾不回+回退列表/单曲重播；T2 正常 ≤2s / 降级 ≤10s+提示；T3 冷启动热榜优先、阈值=无强信号且关闭播放事件 <3；T4 硬排除=本会话已播+队列+不感兴趣，最近 2 同歌手排除、1 首 ×0.30、窗口 20 ≥3 排除、seen7d ×0.15、标签断裂 ×0.55，全部通道统一（旧爱 48h / 热榜 7 天新鲜度沿用 C12）；T5 默认 oldShare=1/3=「约 3 首里 1 首旧」；T6 身份只用 IdentityEngine/TextFold；T7 播放事件由 `HeartbeatPlayRecorder` 近似记录（`Data/HeartbeatState.json`）；T8 图标 sparkles；T9 热榜理由=官方原序名次；T10 设置「不感兴趣 N 首」+恢复；T11 下一首统一经 `HeartbeatNextProviding` + `playNowUpcoming`。

| FR | 判据实现位置 | 本机/CI 证据 | 状态 |
|---|---|---|---|
| FR-HB-001 第 4 种模式 + 逐首理由 | `HeartbeatPoliciesTests.testModeOrderIconAndPersistenceValues`（sparkles/顺序/落盘值）、`PlaybackQueueTests.testHeartbeatModeUsesSparklesSymbol`、`PlaybackEngineTests.testModePersistsWithoutQueue`（R13 无队列也落盘）+ `testModePersistsAcrossRestart`；`HeartbeatEngineTests.testEveryPickCarriesReasonAndReasonReflectsSignals`；`HeartbeatCopyTests.testPickAndSnapshotReasonText`；UI `testSwitchToHeartbeatShowsReasonAndMode`；真机 h1/h3_restart | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h1 连听 6 首+逐首理由+重启保持；h1/relaunch；UI 95/0/0） |
| FR-HB-002 五路信号/时间衰减/滑杆 | `HeartbeatProfileTests`（12：权重顺序/饱和/五通道/半衰期/quality/搜索转化与关键词命中/seen7d/特征/归一化/top/staleness）、`HeartbeatMixTests.testWantsOldPattern`/`testOldShareScheduleMatchesFamiliarityText`、`HeartbeatEngineTests.testSixPicksAtSliderEndsMatchShare`/`testRecallQueriesFollowContract`/`testRecallSearchDoesNotWriteHistoryAndKeepsQueryOrder`、`HeartbeatSignalStoreTests`（收集五路：`testCollectsFiveRoutesWithTimestamps`/`testImportedPlaylistReader*`/`testOpenEventStaysInMemory…`）、`LibraryStoreTests`（搜索日期兼容/回填/清空）；UI `testHeartbeatFamiliaritySliderAndDislikeCount`；真机 h4a/h4b | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h4b 0.6→oldLove 3/6、h4a 0→oldLove 0；prep 五路数据；**导入通道真机缺口**） |
| FR-HB-003 理由取最强证据/文案一致 | `HeartbeatRankTests.testScoreSevenTermsFormula`/`testReasonPriorityFollowsStrongestEvidence`/`testReasonThresholds`/`testReasonNeverClaimsAbsentEvidence`、`HeartbeatCopyTests.testReasonCopyTable`/`testEmptyDetailFallbacks`/`testHotReasonUsesOfficialChartRank`、`HeartbeatEngineTests.testEveryPickCarriesReasonAndReasonReflectsSignals`；G25 R3（文案只在 JZCore）；真机 h1 抽 10 首核对 | `swift-test.txt`、`gates.txt` | **已验（真机）**（h1 6 首理由 OCR；h4b oldLove 位置理由 6 条；G25 R3） |
| FR-HB-004 去重/惩罚/多样性（6 首不重复、不连 3 同歌手） | `HeartbeatRankTests`（硬排除/最近 1 首 ×0.30/最近 2 首排除/窗口 20 ≥3 排除/seen7d/不感兴趣歌手/标签断裂/组合/MMR 22/稳定排序/poolFilter/hotPool）、`HeartbeatEngineTests.testSixPicksNeverRepeatAndNeverThreeConsecutiveSameArtist`/`testPenaltyAppliesToOldLovePlaylistHotLibraryChannels`/`testQueuedTracksAreExcluded`/`testDislikedArtistDemotedAndTwoDislikesReduceArtistInNextPicks`；真机 h1/h3 | `swift-test.txt` | **已验（真机）**（h1/h4a/h4b 6 首不重复、不连 3 同歌手；×0.15 由单测覆盖） |
| FR-HB-005 不感兴趣/降权歌手/计数恢复 | `HeartbeatSignalStoreTests`（`testDislikeCountCountsSongsNotArtists`/`testStateFilePathAndPersistReloadDislikeRestore`/坏文件/上限）、`HeartbeatEngineTests.testDislikeCurrentRecordsAndAdvancesToNextRecommendation`/`testDislikeCurrentOnSeedWithEmptyUpcomingStillRecordsAndAdvances`/`testDislikeUpcomingRemovesBackfillsAndPlayNowUpcoming`/`testRestoreNotInterestedClearsAndAllowsArtistAgain`、`HeartbeatPlaybackTests`（dislike 路径）、UI `testMoreMenuDislikeOnlyInHeartbeat`/`testQueueUpcomingDislikeRemovesRowWithoutInterruptingCurrent`/`testDislikeCountRestoreAndModePersistence`、`SettingsUITests`（count=0 首/restore disabled/滑杆）；真机 h3 | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h3 三入口/计数 3→3→0→0/重启保留；×0.15 由单测覆盖） |
| FR-HB-006 预取/接续/降级/不静默停/D-06 | `HeartbeatEngineTests`（`testPlanRunsAfterTrackStartAndResolvesShortlistCandidates`/`testRapidNextCallsConsumeTwoDistinctUpcomingPicks`/`testFallbackWaitBoundedThenLivePlanSucceeds`/`testFallbackWaitThenLivePlanFailureFallsBackToList`/`testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed`/`testFallbackAtEndPausesWithoutWrapping`/`testFallbackSingleTrackReplaysCurrentWithNotice`/`testFallbackNoSourceWithoutQueue`/`testColdStartOfflineWithoutHotShowsNoticeAndDoesNotFakeHot`/`testAllCandidatesFailPrefetchSkipsAndReportsFailure`）、`HeartbeatPlaybackTests`（8：ended 消费 pick/next 回退/末尾不回/手动点歌/退出重进/恢复激活/单曲重播）、`PlaybackEngineTests`（provider next/ended/锁屏/重叠/用户手点竞态/非心动不问/无 provider 旧行为）、`HeartbeatEngineTests.testColdStartOffline…`、`HeartbeatStreamResolver` 只调 `StreamServing.resolve(intent: .heartbeat)`（D-06 不升档）；UI `testPlanFailureShowsNoticeWithoutSpinning`；真机 h5（锁屏连听状态证据；gap/歌名/诊断未验）/h6（断网降级） | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h6 断网降级 fallback:end+末尾不回+提示+gap；h5 锁屏 6 首状态证据；**h5 gap/歌名/诊断未验**） |
| FR-HB-007 队列只追加/上一首/即将播放/末尾不回/手动点歌 | `PlaybackReducerTests`（`testHeartbeatAdvanceAppendsAndPlaysWithHeartbeatIntent`/`…JumpsToExistingIndexWithoutDuplicateAppend`/`…RepeatedTrackAppendsOnlyOnce`/`…CreatesHeartbeatQueueWhenNoQueue`/`testItemEndedAtTailAfterHeartbeatAdvanceStillStops`/`testHeartbeatPreviousMovesBack`/`testHeartbeatStopsAtEndInsteadOfWrapping` 回归）、`HeartbeatPlaybackTests`（`testEndedConsumesReadyPickAndOnlyAppends`/`testCommandNextAsksProviderAndPlayNowUpcomingAppends`/`testManualTapAdoptsSeedAndSkipsListTail`/`testLeaveHeartbeatKeepsQueueAndReenterSeedsCurrent`/`testRestoreInHeartbeatActivatesAndNextConsumesPick`/`testFallbackAtEndPausesWithNoticeNoWrap`）、UI `testNextConsumesUpcomingAndReasonChanges`（旧前缀 0..2 不变+3/4 追加+prev）/`testQueueShowsUpcomingAndPlayNow`；真机 h2 | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h2 只追加/点播/上一首；h6 末尾不回） |
| FR-HB-008 冷启动热榜优先/画像接管 | `HeartbeatMixTests.testColdStartThresholdAndSignals`、`HeartbeatRankTests.testColdStartHotPoolScoreRanksTopFirst`/`testHotPoolUsesOfficialChartRank`、`HeartbeatEngineTests.testColdStartPicksFromHotChartWithOfficialRankAfterFiltering`/`testColdStartDoesNotUseSeedSingerBeforeHot`/`testColdStartThresholdTakesOverAfterThreeClosedPlays`、UI `testColdStartShowsHotReason`；真机 h7 | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h7 冷启动热榜 p1/p2 → p5 接管；coldstart on 3/off 4） |
| FR-PLAY-002 四模式持久化 | `PlaybackQueueTests.testModeCycleFollowsFixedOrder`、`HeartbeatPoliciesTests`、`PlaybackEngineTests.testModePersistsWithoutQueue`/`testModePersistsAcrossRestart`；UI 既有 `PlayerUITests` + `HeartbeatUITests` | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h1/h2/h3/h8 模式切换与持久化 + 单测/UI） |
| FR-PLAY-005 自动推进/心动末尾不回 | `PlaybackReducerTests.testHeartbeatStopsAtEndInsteadOfWrapping` 保持绿 + `testItemEndedAtTailAfterHeartbeatAdvanceStillStops`、`HeartbeatEngineTests.testFallbackAtEndPausesWithoutWrapping`、`HeartbeatPlaybackTests.testFallbackAtEndPausesWithNoticeNoWrap`；真机 h2 | `swift-test.txt` | **已验（真机）**（h2/h6 末尾不回 + fallbackAtEnd 提示） |
| FR-PLAY-007 预取仅列表/随机 | `PrefetchRulesTests`（`testPrefetchOnlyRepeatAllAndShuffle`/`testPrefetchSkippedInHeartbeatAndRepeatOne`/`testPrefetchTriggersInRepeatAllAndShuffle`/`testPrefetchWindowIsTwentyToThirtySecondsInclusive`）、`PlaybackReducerTests` 回归；G25 R7（心动不造队列/只经 heartbeatAdvance） | `swift-test.txt`、`gates.txt` | **已验（真机）**（h4b/h4a/h1 无预取串流；单测钉窗口/模式） |
| FR-PLAY-017 播放页可达（不感兴趣仅心动） | UI `testMoreMenuDislikeOnlyInHeartbeat`（列表循环无/心动有/切回无）、`PlayerUITests.testEveryPanelOpens` 回归；`HeartbeatStrip` 仅 `mode==.heartbeat` 显示 | `simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h1/h2/h8 不感兴趣仅心动出现；单测/UI） |
| FR-SET-008 熟悉度滑杆 + 不感兴趣计数/恢复 | `SettingsPoliciesTests` 回归、`HeartbeatPoliciesTests.testTimingStandardAndDemo`、UI `testHeartbeatFamiliaritySliderAndDislikeCount`、`SettingsUITests.testSettingsShowsElevenGroupsAndNoRetiredEntries`（占位断言按 M7 口径更新：count=0 首/restore disabled/五通道 note）、真机 h3/h4 | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **已验（真机）**（h3 计数/恢复、h4a/h4b 滑杆两端、cleanup 回 0.35） |
| NFR-ARCH-001/002/005（心动第二源/唯一存储/视图不读信号） | G25 R1–R8（21 闸 + 21 考试）+ `g25_heartbeat_second_source_test.py`（56 红 + 29 绿 + 3 环境）；`g25-heartbeat-drill.log`（M1–M4 预期红）；`HeartbeatSignalStore` 唯一写者 `Data/HeartbeatState.json`；G21/G17/G18/G22/G23/G24 回归 | `gates.txt`、G25 验证日志 | **通过（自动）**（G25 + 考试；drill 见下） |
| NFR-TEST-002 断言只增不减 | `test_baseline.txt` 933 → **1093**（实测 1093；S2 增量 159：JZCore 纯逻辑 45 + Domain 心动 74 + 播放契约 40；CI #69 logic macOS 暴露 `HeartbeatPlayRecorder` stop/在途更新竞态 → 修 started 守卫 + 确定性回归 1 条）；0 skip | `build/verify-logic.log`、`swift-test.txt` | **通过（自动）**（1093/0；CI #71） |
| D-05 参数唯一表 / 默认 1:3 | `HeartbeatPolicies` 全部数字；`HeartbeatPoliciesTests.testPolicyConstants`/`testContractDefaults`；`SettingsPolicies.heartbeatOldShareDefault=1/3` 未改；`HeartbeatMixTests.testOldShareScheduleMatchesFamiliarityText` | `swift-test.txt` | **已验（真机）**（默认 1/3 真机不硬判；两端 h4a/h4b + 单测） |
| D-06 不升档 | `HeartbeatStreamResolver` 只调 `StreamServing.resolve(intent: .heartbeat)`；G25 R5（禁 `QualityStreamServing`/`resolve(quality:`/`MediaCache`/`cache.store`）；`HeartbeatEngineTests` 只经 `HeartbeatStreamResolving`；真机 h5 音源/码率观察 | `swift-test.txt`、`gates.txt` | **有判据**（本机单测 + G25 R5；h5/h6 未单独做音源/码率观察——登记缺口） |

### M7 片 2 新增的可执行闸

| 闸 | 抓什么 | 证据 |
|---|---|---|
| **G25 心动第二源**（新；21 闸 + 21 考试） | R1 第二引擎/第二存储（`HeartbeatEngine(`/`HeartbeatSignalStore(`/`HeartbeatSignalCollector(`/`HeartbeatPlayRecorder(`/`HeartbeatStreamResolver(`/`HeartbeatProfileRules.buildProfile(`/`HeartbeatRanker.`/`HeartbeatMix.`/`HeartbeatColdStart.` 只许 JZCore Heartbeat*/Policies/Heartbeat*/JZDomain/Heartbeat/**/Stream 桥/App 组合根）；R2 `JZFeatures/Player|Settings/**` 禁信号源/取流/下一首端口/自算规则；R3 理由/降级/设置/队列 18 个文案关键词只在 JZCore（`HeartbeatCopy`/`FailureCopy`）；R4 无第二存储/缓存（`UserDefaults`/`@AppStorage`/`heartbeat_disliked`/`heartbeat_events`/`Caches/Heartbeat`/`hb_`；`Data/HeartbeatState.json` 只在策略表+SignalStore）；R5 取流/落盘/升档（Heartbeat Domain+桥禁 `URLSession`/`FileManager`/`MediaCache`/`cache.store`/`QualityStreamServing`/`resolve(quality`/`DownloadEngine`/`DownloadResolver`/`AVAudio`）；R6 纯逻辑/不睡（JZCore Heartbeat* 禁无参 `Date()`/`Date.now`/`Task.sleep`/IO；Heartbeat Domain 禁 `Task.sleep`/`try?`/空 catch）；R7 队列入口（Heartbeat Domain 禁 `.startQueue(`/`QueueFactory.`/`PlayQueue(`/`QueueStarter`；Features 禁 `heartbeatAdvance`）；R8 Demo 隔离（产品包 Sources 禁 `DemoHeartbeat`/`JZ_HEARTBEAT_`）；红 56 组 + 绿 29 组 + 环境 3 | `gates.txt`、`g25_heartbeat_second_source.py` + `_test.py`、`evidence/v3-M7/g25-heartbeat-drill.log` |
| G01/G02/G03/G06/G09/G12/G15/G16/G17/G18/G19/G21/G22/G23/G24 回归 | 新文件纳入既有闸：全部数字进 `HeartbeatPolicies`/`HeartbeatTiming`、视图层 API、禁吞错、规模（`HeartbeatProfileRules` 373 行、`HeartbeatEngine` 拆 4 文件、`AppContainer` 类体 398/400、`PlayerModel` 363/400）、身份第二源、设计令牌、错误文案、队列入口、收藏/下载/设置/发现第二源、依赖方向、B 站身份、识曲第二源 | `gates.txt` |

### M7 片 2 诚实缺口（真机前登记；真机后回填）

- **导入歌单通道真机**：IMP 未落地；生产只读 `Data/ImportedPlaylists.json`（迁移才写）。第五通道由单测 fixture + UI demo 证明；真机核对导入理由登记缺口（M9/IMP 后补）。
- **旧心动数据迁移**：旧 `heartbeat_events.json`/`UserDefaults` dislikes/`favorite_dates`/`search_dates` 不在 `LegacyLayout`；M9 对齐（不写第二份旧文件读取）；旧用户升级后口味/搜索日期从零开始。
- **搜索历史日期回填**：旧 `[String]` 按列表序回填（最新=now，每旧一项 -1.5 天，封顶 30 天）；不是真实日期，旧数据衰减为近似。
- **播放事件近似**：`completed` 由 position/duration 近似（≥98% 或距尾 ≤0.5s），非系统精确 ended（T7）。
- **首曲理由**：手点/种子曲（非推荐）不造假理由；strip 显示规划中/模式名；推荐曲才有理由。
- **曲终接续 gap**：`StreamEngine` 整首缓存是 fire-and-forget；正常路径 ≤2s 需真机 h5 录屏量；若缓存未落盘则重解析可能 >2s（按 T2 记降级/登记）。
- **锁屏副标题「心动模式」未实现**（2026-12-17 发现）：`NowPlayingItem` 无副标题/模式字段，`NowPlayingSystem` 不写；FR-HB-001/FR-PLAY-009 未要求。本轮不改 M3 共享契约；真机 h5 改验锁屏歌名/歌手切换 + gap + 事件 + 重开顶栏心动 + `Settings.playMode=heartbeat`。
- **进入心动不改队列 `origin`**：已有队列沿用原来源（`QueueSheet` 可能显示「来自搜索/发现」而非「来自心动」）；契约无改 origin 事件，T1 未要求；登记为已知行为。
- **`JZ_HEARTBEAT_RESET`/`JZ_HEARTBEAT_*` 仅 DEBUG+demo**：UI 用例复位用；真机不设、不依赖；Release 不认。
- **`Info.plist` 识曲文案冲突、r6a `\u0026` 转义**：S1 遗留，不属 S2。
- **真机轮次/证据包/独立裁判**：已完成（2026-12-18）：22 runs 全 PASS；`manifest.json` 8 criteria 全 ok；三轮裁判：第一轮 FAIL（3 阻断）→ 第二轮 FAIL（仅文档一致性）→ **第三轮 PASS（`judge-s2.md`，MUST_FIX 无）**。**h7 窗口/h4b 48h 被老板批准的重置覆盖（13:59:44 / 14:48:05 选 A）→ 写入 `unverified`（不作干净窗口背书）**；**h5 gap ≤2s / 锁屏歌名 OCR / h5 诊断环未验**（iPhone 锁屏停录 + 锁屏 ~47 分钟后进程重启诊断环清空；老板选 B/A；manifest.unverified）；**H6 临时删《演员》下载（3→2，h8 前补回）**；**h4b/h4a/h1 的 picks_total 6–8（多出为未播预取）**；**probe/dark 跳过**；其余口径见 checklist §8.3/§8.4。

## M7 识曲 + 心动 + 助眠 · 片 3（助眠，2026-12-18 开工 · 2026-12-19 真机段完成）

> 范围：`docs/dev/v3-M7-plan.md` §0.3 D1–D12、§1.2 S3-1~S3-13、§9（契约/文件归属/标识/诊断/G26·G27/缺口/停止线）；交付助眠全链（Sleep 纯规则/目录/引擎/组合/资产/混音/调度/源适配/三 owner 仲裁/锁屏路由/侧栏/月亮/助眠页/新闸/真机前清单与取证工具）。
> **状态（2026-12-19 03:10；被验 commit `08b03f32`）**：本机 `bash tools/dev/verify.sh` 全绿 = **23 闸 + 23 考试**（177.9s）、`swift test` **1375 / 0 failures / 0 skip**（S3 增量 282；基线 1093→1375）、pbxproj **120 对象 / 3 target**；G26/G27 真实仓库 0 命中 + 变异演练 M1–M4 预期红（01:19 在 `08b03f32` 复跑，12,603 B / sha256 `CFF3CD4F…` / 23.4s）；`SleepUITests` 12 条 + 既有 95 = 107 条；真机前就绪：`docs/dev/v3-M7-S3-device-checklist.md` v1.0、21 个 `M7_SLEEP_*.json`（**334** 唯一 check id）、`device_sleep_evidence.py`（43 PASS）、`evidence_v3.py` `device/sleep`（61 checks）、`m7_s3_evidence_selftest.py`（**97 PASS**）、`judge-v3.md` S3 段、`judge-s3-request.md`、`S3-EVIDENCE-INDEX.md`。**CI run #76（`50347047445`，run_attempt 3）四 job 全绿**：gates ✅、logic ✅（macOS 1375/0）、simulator ✅（**UI 107/0/0**、4452.5s、SleepUITests 12/12、TEST SUCCEEDED）、ipa ✅（`JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B / sha256 `565e973a…`）；预设备 `manifest-pre-device-08b03f32.json` 7/7 全 ok；CI 过程：run #75 UI 105/107（2 条菜单 AX 滚动红）→ 测试侧 `08b03f32` 修复；run #76 ipa 前两次排队 15min 被取消 → attempt 3 成功。**真机轮次（D-S01..D-S11）/证据包 manifest/独立裁判 `judge-s3.md` 在下一段；U13 许可与 84 条可达性未核**。
> **真机段完成（2026-12-19 15:20 +0800；被验 commit `08b03f32` 未改）**：`device/sleep` 21 runs 全 PASS、61 checks 全 true、`evidence/v3-M7/manifest.json` 9 criteria 全 ok；D-S01..D-S11 + cleanup/post 完成；`optional_rounds.skipped=["d_s09"]`、`unverified` 19 条；真机发现/校正（含锁屏“定时中”显示差异、D-S11 首次失败未归档、D-S06 两会话合并、旧助眠下载清理）见 `docs/dev/v3-M7-S3-device-checklist.md` §8.3/§8.4；独立裁判第 1 轮 FAIL（仅口径/冻结问题，已归档 judge-s3-attempt1-FAIL.md 并修正）→ 第 2 轮复审 PASS（judge-s3.md，MUST_FIX 无）；判据全过 + 裁判 PASS，交付完毕。
> 口径：老板 2026-12-18 拍板按 `work/m7-sleep-context.md` 推荐 A 全部（§0.3）：沿用旧 `SleepSounds` 目录、锁屏路由纳入三 owner、侧栏+月亮、保留旧 6 套内置与旧交互边界、U13 本轮不联网不真机、缓存 200MB、单文件上限 200MB、删全部不二次确认、源失效 L/U 假件、不改设置页、G26/G27、不迁移旧自定义组合、先双 `AVAudioFile` 循环。

| FR | 判据落点（L / G / U / D） | 证据 | 状态 |
|---|---|---|---|
| FR-SLEEP-001 侧栏入口/无占位 | `SleepCatalogTests`；G26 R4；UI `testSidebarAndMoonEntryOpenSleepWithoutPlaceholder`；真机 D-S01 | `swift-test.txt`、`gates.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0）、`device/sleep/d_s01`（真机 PASS） | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| FR-SLEEP-002 双层/多层混音/单层音量/分类 | `SleepCatalogTests`（84/8、12/8/16/16/16/6/7/3、81 mp3+3 wav、6 内置）；`SleepRulesTests`/`SleepPoliciesTests`（0.7、clamp、1/√n、包络）；`SleepEngineTests`（三开/单层/关层/全关/准备失败/热层/中断）；UI `testThreeLayersMixBarAndPerLayerVolume`；真机 D-S02 | 同上 + `device/sleep/d_s02`（真机 PASS，含录屏/耳听） | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| FR-SLEEP-003 搭配组合（内置/存/覆盖/删/持久化） | `SleepPresetRulesTests`（11）、`SleepPresetStoreTests`（14）、`SleepEngineTests`（apply/save/delete/timer 后同层恢复）；UI `testBuiltInPresetApplyCustomSaveDelete`、`testCustomPresetPersistsAcrossRelaunch`；G21/G03/G26 R5；真机 D-S03 | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0）、`device/sleep/d_s03*`（真机 PASS） | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| FR-SLEEP-004 定时 15/30/60/90/自定义 1–720 + 30s 淡出 | `SleepRulesTests`（FadePlanner 线性 0/15/30s、clamp、remaining）；`SleepEngineTests`（到点淡出/暂停/取消/替换/重置保留/retained/后台 reconcile/淡出中用户动作）；UI `testTimerDialogChoicesCustomValidationAndCancel`；G01；真机 D-S04（含锁屏） | 同上 + `device/sleep/d_s04*`（真机 PASS，含锁屏/录屏/耳听） | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| FR-SLEEP-005 整类/单条下载、清缓存、删全部、占用、离线 | `SleepAssetRulesTests`（35）、`SleepAssetStoreTests`（41：优先序/校验/LRU/离线/整类/并发）、`SleepEngineTests`（通知/提示/投影）；UI `testDownloadCategoryCacheUsageAndRemoveAll`、`testSingleDownloadDeleteInSheet`；G26 R3/R6；真机 D-S05 | 同上 + `device/sleep/d_s05*`（真机 PASS；飞行模式见 D-S08） | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| FR-SLEEP-006 与音乐互斥/三 owner/锁屏路由 | `AudioSessionArbiterTests`（22）、`NowPlayingRoutingTests`（10）、`PlaybackEngineTests`（+8）、`SleepEngineTests`（yield/中断/owner）；UI `testSleepPausesMusicAndMusicStopsSleep`；G27；真机 D-S06（含锁屏/远程键） | `swift-test.txt`、`gates.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0）、`device/sleep/d_s06*` | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| FR-SLEEP-007 状态保留/离页/暂停/后台 | `SleepEngineTests`（pause/resume/retained/reset/no page events/reconcile）；UI `testLeaveReturnRetainsMixAndPauseResume`、`testMiniPlayerHiddenOnSleepAndRestored`；真机 D-S07 | 同上 + `device/sleep/d_s07` | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| FR-SLEEP-008 断网/源不可达/下载失败明确提示、不静默 | `FailureCopyTests`（助眠新增 10）、`SleepCopyTests`（12）、`SleepEngineTests`（offline/source/load/start/download/partial/notice 持久/重试清除）、`SleepAssetStoreTests`；G15；UI `testOfflineUndownloadedNoticeAndDownloadedStillPlays`、`testSourceFailureAndDownloadFailureNotice`；真机 D-S08（离线；源失效 L/U 假件） | 同上 + `device/sleep/d_s08*` | **本机+CI+真机通过（D-S08 离线；源失效真机未构造，见 checklist §8.4）** |
| FR-PLAY-009 / FR-PLAY-014 / FR-REC-002 相邻面 | `PlaybackEngineTests`（load/play acquire、stop release、pause 不 release、sleep acquire 暂停解析中音乐、睡眠 owner 下远程 next/prev/seek 不切歌、stop 为 stale 不撤助眠）；`RecognizeEngineTests`/`RecognizeUITests` 回归；`AudioSessionArbiterTests` 识别↔music/sleep 切换；真机 D-S06/S11 | `swift-test.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| FR-APP-010 无占位入口 | G26 R4；`SidebarOverlay` 仅 `sidebar.sleep.entry`；UI `testSidebarAndMoonEntryOpenSleepWithoutPlaceholder`（无占位文案/仅 1 入口） | `gates.txt`、`simulator/build/v3-uitest.log`（CI #76：107/0/0） | **本机+CI 通过** |
| 附录 A.2 助眠 16 条能力 | 入口/组合调出/存组合/删组合/分类/开关层/单层滑杆/名字进 sheet/下载整类/清缓存/删下载/定时/自定义定时/关定时/播放暂停/重置：`SleepCatalogTests`、`SleepPresetRulesTests`、`SleepPresetStoreTests`、`SleepEngineTests`、`SleepAssetStoreTests`、UI 12 条；详见 checklist §1/§5 | 同上 + `device/sleep/*`（真机 PASS） | **本机+CI+真机通过（2026-12-19，见 checklist §8.1）** |
| NFR-ARCH-001/002/005 第二源/唯一存储/视图不读实现 | G26 R1–R9（77红+32绿+3环境）+ G27 R1–R4（38红+20绿+3环境）+ 真实仓库 0 命中 + 演练 M1–M4；`SleepEngine`/`SleepAssetStore`/`SleepPresetStore`/`AudioSessionArbiter` 唯一实现；Features 只读 `SleepServing` 快照 | `gates.txt`、`g26-g27-sleep-drill.log` | **通过（自动）** |
| NFR-TEST-002 断言只增不减 | `test_baseline.txt` 1093 → **1375**（实测 1375；S3 增量 282：JZCore 99 + Domain 102 + Assets 41 + Arbiter/Routing/Playback 40）；0 skip | `build/verify-logic.log`、`swift-test.txt` | **通过（自动）**（1375/0） |
| D-20 / U13 源许可与可达性 | 源域名只在 `SleepSourceAdapter`；目录只相对 path；本轮不联网/不真机；U13 登记未验，真机 D-S09（需老板批预算） | checklist §6、`manifest.unverified`（D-S09 skipped；19 条） | **未验（如实登记，不冒充）** |
| D-05/D-06 等不适用范围 | 心动参数/不升档不在 S3；S2 回归由全量 1375 + 既有 UI 95 守 | `swift-test.txt` | **通过（自动）** |

### M7 片 3 新增的可执行闸

| 闸 | 抓什么 | 证据 |
|---|---|---|
| **G26 助眠第二源**（新；23 闸 + 23 考试） | R1 目录唯一（`SleepSound(` 只在 Catalog；`SleepCatalog` 只许 Domain/Sleep + App，Features/其它层读红）；R2 源地址唯一（`moodist.mvze.net` 只在 `SleepSourceAdapter`、`/sounds/` 只在 Catalog/Adapter、Domain/Features 禁 `URL(string:`）；R3 混音/调度落点（`AVAudioEngine/AVAudioPlayerNode/AVAudioFile` 只许 JZAudio；Domain/Features Sleep 禁 `Task.sleep/Timer/ContinuousClock/AVFoundation/FileManager/URLSession/UserDefaults`）；R4 侧栏占位/唯一入口（`sidebar.sleep.entry` 唯一；禁「更多入口陆续搬进来/敬请期待/即将上线」；`SidebarOverlay` 必须存在）；R5 组合/路径唯一（禁旧 `sleep.customPresets.v1`；`Data/SleepPresets.json` 只在 Policies/Store；`SleepPresetStore(` 只在 App/Store）；R6 资产存储唯一（Sleep Domain/Feature 禁 FileManager/URLSession/DownloadEngine/MediaCacheLive；`SleepAssetStore(` 只在 App/Store；不写音乐下载目录/记录）；R7 运行时不打包音频；R8 文案唯一（Features/Sidebar/Sleep Domain/Audio 关键文案不得散落，引用 `SleepCopy`/`FailureCopy`）；R9 Demo 隔离（产品 Sources 禁 `DemoSleep`/`JZ_SLEEP_`）；红 77 组 + 绿 32 组 + 环境 3 | `gates.txt`、`g26_sleep_second_source.py` + `_test.py`、`g26-g27-sleep-drill.log` |
| **G27 音频 owner / NowPlaying 第二源**（新） | R1 唯一仲裁（`AudioOwnerArbitrating`/`AudioSessionPort` conformance 只在 `AudioSessionArbiter`/`AudioSessionLive`；`AudioSessionArbiter(`/`AudioSessionLive(` 构造只在 App/自身；`registerYielder(` 只在 App/arbiter）；R2 会话配置唯一（`AVAudioSession` 只在 `AudioSessionLive` 与 `AudioSessionObserver`；`setCategory/setActive` 只在 `AudioSessionLive`）；R3 NowPlaying 唯一写/路由（`NowPlayingCenter(` 只在 App/自身；`MP*` 只在 `NowPlayingSystem`；Features 禁 `NowPlayingPort/NowPlayingCenter`；禁 `isSleeping/sleepPageVisible/onWillStart/yieldToMusic(releaseSession/SleepAudioEngine.shared`）；R4 owner 错误用点（Features 禁 `AudioOwner`；capture 调用只在采集/arbiter/AudioSessionLive；SleepEngine/Features 禁 `AudioSessionPort`）；红 38 组 + 绿 20 组 + 环境 3 | 同上 |
| G01–G25 回归 | 新文件纳入既有闸：数字进 `SleepPolicies`/`TimeBudget`、视图 API（G02）、禁吞错（G03）、规模（G06）、令牌（G12）、错误文案（G15）、设置/发现/识曲/心动第二源（G17–G25）等；G24 R3a 现状已允许 JZAudio/** 的 `AVAudioEngine`，`SleepMixerLive` 不误红、G24 未改 | `gates.txt` |

### M7 片 3 诚实缺口（真机前登记；真机后回填）

- **U13 音源许可与 84 条可达性未核**：本轮不联网、不真机；`moodist.mvze.net` 是否可达/Content-Type/大小/许可/归属全部未验；真机 D-S09（需老板另批预算）；换源只改 `SleepSourceAdapter`。
- **真机听感/锁屏/离线/文件未验**：三层同时可闻、单层响度、30s 线性淡出耳听、跨循环接缝、无爆音、锁屏/后台定时与远程键、双向互斥不叠声、真实文件落盘/飞行模式、接缝长播 → D-S02/S04/S05/S06/S07/S10；L/U 只验状态/文案/数学，不冒充。
- **源不可达真机**：按 D8 用 L/U 假件 + 真机离线；真机「源不可达」提示登记未验；`application/octet-stream` 依赖嗅探，若源给不可嗅探的音频体可能误杀（D-S09 顺带核 Content-Type）。
- **中断恢复与 sleep owner**：音乐播放中来电（暂停、owner 仍 music）→ 中断期间用户开助眠（owner sleep）→ 通话结束 `interruption(false)` → PlaybackEngine 走 `.play` effect → `activateForPlayback` 会 acquire(.music)，音乐自动恢复并让助眠让位（不叠声，但音乐会盖过刚开的助眠）。本片按「只改 `.play`/`.stopAudio` 两处、不动 reducer」保留；D-S06 真机观察并登记，若产品要求「中断恢复不抢 sleep」另开小改。
- **旧自定义组合不迁移**（D11）：旧 `UserDefaults[sleep.customPresets.v1]` 不读；升级旧组合丢失。
- **旧版 `SleepView` Haptics/视觉**：v3 无 Haptics、不继承；色彩用 `Palette`；iPad 多列留 M8。
- **循环方案**：先双 `AVAudioFile` 交替（D12）；MP3/AAC padding 接缝 D-S10 耳听，明显再升 `scheduleBuffer(.loops)`。
- **Demo 定时不加速**：U 只验定时菜单/自定义校验/倒计时/取消；30s 淡出与 retained 由 L（假时钟）+ D-S04（真机 1 分钟）验；`JZ_SLEEP_*` 仅 DEBUG+demo，真机 Release 不认。
- **旧版遗留缓存放 D-S05 清理**：`Library/Caches/SleepSounds` 若存在旧缓存，D-S05 清缓存会清掉（pre 记录、post 0，预期）；旧下载目录若已有文件，pre 会红，需先与老板确认保留口径（D2 沿用旧目录）。
- **真机轮次/证据包/独立裁判**：下一段（机主接手机）。

## M8 系统面收尾 + 多人 · 片 1（系统面 + 多人，2026-12-19 开工）

> 范围：`docs/dev/v3-M8-plan.md` §0.1 K1–K17、**§0.2 K6-r2/K8-r2（2026-12-20 变更）**、§1 S1-1~S1-14、§2（契约）、§4（G28/G29）、§6（缺口）、§7（真机前停止线）；交付 Widget / 3 个 App Intents + `IntentInbox` / 深链与 `AppLinkPolicy` / 车载自动播放与当前曲记忆 / 通知开关收口 / 分享收口 / 一键导出诊断 / 关于页四项 / 错误文案审计 20 条 / `FR-SRCH-014` 程序化搜索 / G28·G29 / 真机清单与取证工具。**片 2（iPad，FR-IPAD-001~009）不在本段**（下一轮施工；方案 `work/m8-ipad-recon.md`）。
> **r2 变更（2026-12-20；老板已批准）**：需求 `docs/requirements/2026-12-20-M8-S1r2-播放记忆与通知开关变更.md`；① 播放记忆/车载：起播即记住、**重开恢复为暂停态不自动播**、任意进度（<3s/近尾/自然播完）都记住、自然播完/末尾归 0、连蓝牙有当前曲续播当前/无当前有记忆恢复续播/**仅无有效记忆放热门**；退役 3s/8s 门槛；K7 r2 启动混音路由观察（不占 owner/不自动播/不打断其他 App）；② 通知：设置页「下载完成通知」开关默认关、首次下载/完成不自动请求权限、仅打开开关才请求允许/拒绝、拒绝回关+提示、关闭不撤授权；`DownloadNotificationCenter` 为唯一真源；K9 摘要 11 键不变。G28 R6 改守 `PlaybackMemoryRules.isRestorable`；检查表 r2：人工 36 项（`sys.notify.default_off` 替代 `first_enqueue`；`sys.car.resume_gate`/`bt_resume`/`bt_hot` 改义；条件项 `multi.devices`/`multi.overwrite_keep`/`car.bt_hot`/`intent.fav_empty`；正常 `checks=45`）；旧包 `ab0d0f40` 真机证据归档 `work/superseded-ab0d0f40/`，过渡包 `f20846c4` 证据归档 `work/superseded-f20846c4/`。
> **状态（2026-12-20 r2 自动段完成、人工段待机主；被验 commit `cdc5bcfc`）**：本机 `bash tools/dev/verify.sh` 全绿 = **25 闸 + 25 考试** + `swift test` **1514 / 0 failures / 0 skip**（基线 1495→1514）+ pbxproj **124 对象 / 3 target**；G28/G29 真实仓库 0 命中 + 演练 HEAD=cdc5bcfc（17.3s）；CI run **#83**（id `50519953341`，head `cdc5bcfc`）**四 job 全绿**，UI **115 / 0 failed / 0 skipped**；IPA `JZ-Music-v2.5.0-cdc5bcf-r83-ios-unsigned.ipa`（5,201,958 bytes；`ipa-audit.json` 16/16；已签名覆盖安装真机）；预设备 `manifest-pre-device-cdc5bcfc.json` **8/8**；**r2 真机自动段已在新包完成**：PRE 2/2、ABOUT 26/26（校准 retention/feedback 滚动，attempt1–3 归档）、EXPORT 11/11 + pull/scan（files=1 favorites=1 issues=0）+ Files 截图、SHARE 6/6、DEEPLINK 自动 4/4（Safari 未知 URL → 提示）；D-W 4/5 与 Files 由 Agent 实测；**人工段 D-W next_day、D-I、D-C、D-N、D-E 剩余人工、D-M 与 cleanup/post/assemble/独立裁判待机主接手机**（不写 PASS）。r1 旧状态（被验 commit `ab0d0f40`，CI run #81 四绿，1495/0，UI 115/0/0）保留为历史；旧真机证据作废归档。**CI 过程**：run #80（`863abb7a`）simulator 既有 Banner 轮播竞态失败 → `ab0d0f40` 改单张模式 → run #81 四绿；r2 run #82（`f20846c4`）gates/logic 绿，因补 K7 r2 被 run #83 取代（并发取消）；run #83 simulator 约 91min（UI 步骤 5087s）。
> 口径：`docs/dev/v3-M8-plan.md` §0.1 K1–K17、§0.2 K6-r2/K8-r2；需求 §5.15–5.18 的 M8 口径补记与 2026-12-20 补记；架构 §4.17 口径修订（Widget 落发现页 + r2 记忆/路由观察/通知开关）。

| FR | 判据落点（L / G / U / D） | 证据 | 状态 |
|---|---|---|---|
| FR-SYS-003 主屏 Widget（静态池按本地日轮换 3 首、点击进 App 合理落点） | `WidgetPoliciesTests`（13：4 组×6 首、本地日、相邻日不同组、8 天一轮、本地零点/负日/DST、次刷本地 00:00）；G28 R3/R4；`check_pbxproj_v3.py`（Widget 只依赖 JZCore、bundle id `.widgets`、scheme、无 App Group）；CI ipa（Widget 嵌入/版本/构建号/id；`ipa-audit.json` 16/16）；D：添加小/中组件、3 首、跨日、点击落发现页（checklist D-W，**未验**） | `swift-test.txt`、`gates.txt`、`ipa/*.ipa`、`ipa-audit.json`、`device/system`（待真机） | **本机 + CI 通过（真机未验）** |
| FR-SYS-004 3 个快捷指令（播放收藏 / 听歌识曲 / 搜索）+ 回前台执行 | `IntentInboxTests`（10：FIFO/取空/clear/并发/先 post 后订阅/wakeup）；`LaunchGateTests`（5：冷启动执行闸——先 mark/先 wait/多等待者/幂等/并发；K17）；G28 R1/R2（Intent 只 post、Inbox 唯一、`openAppWhenRun=true`）；`SystemSurfaceUITests`（8：`search:晴天` 已填词出结果、`startRecognition` 自动聆听、`playFavorites` 落收藏页整列起播、`openDownloads` 落下载页、深链发现/未知、分享入口、歌手搜索）；D：Shortcuts App 可见 + 冷启动/前台/播放中三态（D-I，**未验**） | `swift-test.txt`、`gates.txt`、`simulator/build/v3-uitest.log`（run #81）、`device/system`（待真机） | **本机 + CI（模拟器注入）通过（真机未验）** |
| FR-APP-012 深链入口（Widget/快捷指令/通知）落点正确、不白屏 | `AppLinkPolicyTests`（15：各路由构造/解析/`?q=`/空 q/坏编码/未知兜底/非本 scheme/`/player` 语义）；G28 R5（scheme 单一源、`onOpenURL` 唯一、`jzmusic://` 只在 AppLink）；`SystemSurfaceUITests` 深链发现/未知提示；D：Widget 点击/外部 URL/通知点击（D-W/D-I/D-N，**未验**） | 同上 | **本机 + CI（模拟器注入）通过（真机未验）** |
| FR-APP-008 进程被杀重开恢复（**r2：暂停态、不自动播、点播放/连车机续播**） | `PlaybackEngineTests.testSnapshotIsRestoredAsPausedWithoutAutoPlay`/`testCompletedSnapshotRestoresPausedAtZero`；`CarAudioRulesTests.testAnyProgressMemoryRestores`/`testCompletedNaturallyStillRestoresFromZero`；`CarAudioCoordinatorTests.testRememberedSnapshotRestoresThenPlays`；K7 r2 启动混音观察（`AudioSessionArbiterTests.testActivateForRouteObservationForwardsWithoutOwnerOrNowPlaying`）；真机 D-C（`sys.car.resume_gate`/`bt_resume`，**人工未验**） | `swift-test.txt`（1514）、`device/system`（D-C 待人工） | **本机通过（r2）；真机人工未验** |
| FR-SYS-005 车载自动播放（**r2：任意进度记忆→续播当前、无当前有记忆→restore+play、仅无历史→热门；K7 启动混音观察**） | `CarAudioRulesTests`（车机/蓝牙、USB/外放/耳机/AirPlay/unknown、开关关、active 不动、暂停/失败/重开恢复→当前、任意进度/近尾/自然播完→restore、仅空/越界→热门、自然播完归 0）；`CarAudioCoordinatorTests`（restore 后补 `.command(.play)`、热门空/失败只诊断、防重入、开关即改）；`PlaybackReducerTests`/`PlaybackEngineTests`；G27/G28 R6/G16/G01；D：D-C（**人工未验**；`bt_hot` 条件项） | `swift-test.txt`、`gates.txt`、`device/system`（D-C 待人工） | **本机通过（r2）；真机人工未验** |
| FR-SYS-006 下载完成通知（**r2：设置开关默认关、仅打开时请求权限、拒绝回关+仍完成**） | `DownloadNotificationCenterTests`（11：默认关不请求/打开才请求/允许保持开/拒绝回关不再请求/系统已拒不再请求/请求未通过 denied/`deliveringEnabled` 双条件/关开关不请求不撤授权/未决定关开关不请求/reconcile 撤权回关/下载不受影响）；`DownloadEngineTests`（入队不碰权限、完成只通知一次、重试仅最终完成通知一次）；`DownloadNotificationCopyTests`；`SettingsPoliciesTests`（新键默认关/legacy 唯一）；`DownloadNotifierLive` 只经 `deliveringEnabled` add；`SettingsUITests`（5 开关/默认关/打开重启保留/收尾关/无系统窗）；`AppDelegate` 前台横幅+点击；D：D-N（**人工未验**） | `swift-test.txt`（1514）、`simulator/build/v3-uitest.log`（run #83 待回填）、`device/system`（D-N 待人工） | **本机通过（r2）；真机人工未验** |
| FR-SYS-007 不做 CarPlay / Live Activity | G28 R4（无 entitlements / App Group）；`check_pbxproj_v3.py` 无 entitlements / 无 group 字样；CI ipa 出包闸（包内无 `.entitlements` / 无 App Group 字样） | `gates.txt`、`ipa/*.ipa` | **通过（自动）** |
| FR-SYS-008 / FR-PLAY-016 分享（系统面板、文案不含链接/签名） | `ShareTextTests`（全平台无 `http`/`://`/`sign=`/`token=`）；`SystemSurfaceUITests.testShareEntryExistsInMoreMenu`（`sheet.more.share` 存在可点）；D：系统分享面板文案（D-E，**未验**） | `swift-test.txt`、`simulator/build/v3-uitest.log` | **本机 + CI（入口）通过（真机未验）** |
| FR-MULTI-004 / FR-DATA-007 一键导出诊断（版本/构建/设备/iOS/200 日志/设置摘要/下载未解决/收藏与最近摘要，<5MB，Files 可见） | `DiagnosticsExportBuilderTests`（13：字段/JSON/ISO/截断/裁剪/确定性/白名单/超限抛错）；`DiagnosticsExporterTests`（7：写 `诊断/diagnostics-*.json`、字节=builder、不读收藏源/不写 Data/不覆盖、失败上抛、读诊断一次）；G29 R1–R4 + G10；`SettingsUITests.testAbout...`（点导出 → `about.exportDiagnostics.result` 成功文案）；D：Files App 可见/可打开/<5MB/与 favorites 不混（D-E，**未验**） | `swift-test.txt`、`gates.txt`、`simulator/build/v3-uitest.log`、`device/system`（待真机） | **本机 + CI（模拟器）通过（真机未验）** |
| FR-MULTI-006 / FR-MULTI-002 / FR-SET-011 关于页四项 + 数据保留三句 + 导出 CTA + 版权 | `AboutCopyTests`（8：四项关键句/留存三句/到期/不写不上传/无禁用词）；`SettingsUITests.testAboutShowsVersionCopyrightRetentionAndDiagnostics`（扩展：数据/续签/反馈/导出 CTA+结果；旧断言全保留）；`SettingsModel` 导出状态；D：截图/文案核对（D-E，**未验**） | `swift-test.txt`、`simulator/build/v3-uitest.log`、`device/system`（待真机） | **本机 + CI（模拟器）通过（真机未验）** |
| FR-MULTI-007 错误文案面向普通人（20 条审计） | `ErrorCopyAuditTests`（9：20 条代表文案黑名单 + 下一步词）；`docs/dev/v3-M8-error-copy-audit.md`（20 条表）；`FailureCopy` 去术语（平台显示名/HTTP 码/识曲原因/无源/权限/文件丢失等）；G15；D：20 条评审抽看（**未验**） | `swift-test.txt`、`docs/dev/v3-M8-error-copy-audit.md`、`gates.txt` | **本机通过（人工评审待真机段）** |
| FR-MULTI-001 / 004 / 005 多人数据规则（本机独立、无账号/云/同步、无首次引导） | 无账号/云/同步/App Group/统计 SDK（G28 R4 + 出包闸）；关于页「数据只在本机」；无引导页（走查）；D：G-12 两设备独立/覆盖升级保留/第二台旧数据（D-M，**未验**；条件项） | `gates.txt`、`ipa/*.ipa`、`device/system`（待真机） | **通过（自动）+ 真机未验** |
| FR-MULTI-003 任意 v2.4.x 旧设备迁移 | 迁移器通用端口（M1 既有）；本片只做静态核对；第二台设备旧数据实跑属 M9/G-12（**未验**，登记） | `docs/dev/v3-M8-S1-device-checklist.md` §9 | **未验（如实登记）** |
| FR-SRCH-014 播放页点未收录歌手 → 歌手档搜索并出结果 | `RootShellView.openArtist` → `openSearch(.artist)`；`SearchModel.submit(keyword:scope:)`；`SystemSurfaceUITests.testOpenArtistOpensSearchWithResults`（填词=周杰伦、出结果、`search.scope` 选「歌手」、播放页关闭）；既有 `DiscoverUITests`/`PlayerUITests` 回归 | `swift-test.txt`、`simulator/build/v3-uitest.log`（run #81） | **本机（逻辑）+ CI（模拟器）通过** |
| FR-APP-004 / FR-APP-010 / FR-APP-011 相邻面 | 播放条/五 Tab 不回归（107 条 UI）；`SettingsUITests` 11 组/**r2：5 开关**/收藏导出旧入口保留；`AppVersionTests` 版本单一源；**UI 对齐片（2026-12-20）**：MiniPlayer 浮卡 4 键 + 播放页深色重做 + TabBar 重做，阶段 1 已落码；`PlayerUITests`/`FavoritesUITests`/`JZMusicHelperUITests` 在模拟器回归中 | `simulator/build/v3-uitest.log`（run #83 待回填；r1 run #81：115/0/0）+ [S1 证据索引](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md) | **本机（逻辑）+ CI（r1 通过；r2 待回填）**；**UI 对齐片：阶段 1 已落码，模拟器 UI 回归进行中；真机未验** |
| FR-SET-009 车载开关消费 / FR-SET-010 收藏导出旧入口 / FR-SET-011 关于 | 车载开关消费：`CarAudioCoordinator` 每次读 `SettingsStore`（`CarAutoPlayReading`），关闭不触发 + 测试；`SettingsUITests` 设置 11 组/**r2：5 开关**（新增 `settings.downloadNotifications`/`.note`）/`settings.exportFavorites`/`settings.exportNote` 保持；关于版本/版权/留存旧断言保留；D-N 开关/权限待人工 | `swift-test.txt`、`simulator/build/v3-uitest.log`（run #83 待回填） | **本机通过（r2）；CI 模拟器待回填** |
| NFR-ARCH-001/002/005 第二源/唯一入口/诊断只写 | 新闸 **G28**（R1–R6：Intent 只经 Inbox/Inbox 唯一/Widget 单池只依赖 JZCore/无 App Group/scheme 单一源/Car 规则复用；考试 101 红 + 10 绿 + 环境；真实仓库 0 命中）+ **G29**（R1–R4：诊断读只点/builder 纯/上限目录前缀单一源/不混收藏不冒充备份；考试 60 红 + 8 绿 + 环境；真实仓库 0 命中）；G10 保留；演练 M1–M4 预期红 + 交叉闸绿 + 还原 sha 一致 | `gates.txt`、`g28-g29-system-drill.log`、`tools/gates/README.md` | **通过（自动）** |
| NFR-TEST-002 断言只增不减 | `test_baseline.txt` 1375 → 1495（r1）→ **1514**（r2 实测 1514；r2 净增 +19：播放记忆/车载/记忆路由观察 +6，通知中心 11 + 文案 2 + 策略 1 − 旧 prepare 3 + 引擎改写 +2；旧 1495 保留）；0 skip；UI 107 + 8 = 115（run #83：0 failed / 0 skipped / TEST SUCCEEDED；`SettingsUITests` 仍 11 条方法） | `build/verify-logic.log`、`swift-test.txt`、`simulator/build/v3-uitest.log` | **通过（自动）**（1514/0；UI 115/0/0） |
| 真机前停止线（S1-14） | `v3-M8-S1-device-checklist.md`（r2：50 checks / 6 自动场景 / 36 人工项 / 24 unverified / 正常 checks=45）、6 个 `M8_SYS_*.json`、`device_system_evidence.py`（**45 PASS**）、`evidence_m8.py`+`m8_s1_evidence_selftest.py`（**63 PASS**）、`judge-v3.md` M8-S1、`judge-s1-request.md`、`S1-EVIDENCE-INDEX.md`、`manifest-pre-device-cdc5bcfc.json`（**8/8**）、`ipa-audit.json`（**16/16**）；`device/system` 自动段已跑、人工段待机主 | 同左 | **r2 自动段完成；CI run #83 四绿（UI 115/0/0）；人工/裁判待下一段** |

### M8 片 1 新增的可执行闸

| 闸 | 抓什么 | 证据 |
|---|---|---|
| **G28 系统面单一源**（新；25 闸 + 25 考试） | R1 Intent 文件只 import `AppIntents/Foundation/JZCore`、只 `IntentInbox.shared.post`、禁播放器/模型/网络/文件/UIKit、`openAppWhenRun=true`、只许 3 个 Intent 类型；R2 `IntentInbox` 只 5 文件、声明只在 `JZCore/IntentInbox.swift`、`shared` 同行 `singleton-ok` 理由含「唯一持有者」、`post(` 只 JZIntents/AppDelegate/JZMusicApp、禁第二 inbox/构造；R3 Widget 只 import `SwiftUI/WidgetKit/JZCore`、必须引 `WidgetPolicies`/`AppLinkPolicy`、禁网络/文件/UserDefaults/App Group/旧 `DiscoverCatalog`、池只在 `WidgetPolicies.swift`、Widget target 只依赖 JZCore；R4 无 `*.entitlements`、plist/pbxproj/Swift 无 App Group 词根、`UserDefaults(suiteName:` 禁；R5 `Info.plist` scheme == `["jzmusic"]` 且与 `AppLinkPolicy.scheme` 一致、`jzmusic://` 只在 `AppLink.swift`、`onOpenURL` 只 `RootShellView` 一处；R6 `CarAudioRules`/`CarAudioAction` 只在 `CarAudioPolicies.swift` 且复用 `PlaybackRestoreRules.shouldResume`、`CarAudioCoordinator` 调规则、`CarAudioRouteMonitorLive` 只在 `AudioSessionObserver.swift`；红 101 + 绿 10 + 环境 | `tools/gates/g28_system_single_source.py` + `_test.py`、`gates.txt`、`g28-g29-system-drill.log` |
| **G29 导出诊断约束**（新） | R1 `// diagnostics-read-ok` 只许 `PlaybackDiagnosticsModel.swift`/`DiagnosticsExporter.swift`、须同行注释开头 + 有读调用 + 含用途词；R2 Builder 纯（禁 IO/`Date()`/`try?` 等 10 token）；R3 上限/目录/前缀引用 `ExportPolicies`（禁硬编码 `5_000_000`/`"诊断"`/`diagnostics-` 文件名）；R4 `exportDiagnostics(`/`about.exportDiagnostics` 落点、旧 `settings.exportFavorites` 保留、`DiagnosticsExport*` 不碰 `FavoritesExporter`/`favorites-`/`Data/`、禁「诊断备份」误导；红 60 + 绿 8 + 环境 | `tools/gates/g29_diagnostics_export.py` + `_test.py`、`gates.txt`、`g28-g29-system-drill.log` |
| G01–G27 回归 | 新文件纳入既有闸：数字进 Policies（G01）、视图 API（G02）、禁吞错（G03）、单例白名单（G05：`IntentInbox.shared` 同行 `singleton-ok`）、规模（G06）、令牌（G12）、错误文案（G15）、队列入口（G16）、设置/收藏/下载/发现/识曲/心动/助眠/音频 owner（G17–G27）；`run_all.py` 25 闸 + 25 考试全绿 | `gates.txt` |

### M8 片 1 诚实缺口（真机前登记，与 checklist §9 / index §4 / request §5 / `evidence_m8` 同序）

1. **Widget 真机**：添加小/中组件、3 首、跨本地零点换日、点击进 App 落发现页、无 App Group 正常——未验；`ipa` 只证嵌入/版本/构建号/id、G28 只证单池与依赖。
2. **快捷指令真机**：Shortcuts App 里能否看到 3 个动作、冷启动/前台/锁屏后实跑、回前台执行——未验；模拟器只证 `JZ_DEMO_INTENT` 走同一 Inbox/路由。
3. **冷启动 Intent 同进程信箱**：`openAppWhenRun` 冷启动时 `perform` 与 App 启动是否同进程保留 `IntentInbox.shared`——推断成立、真机核；若丢需 `NSUserActivity` 兜底（另立）。
4. **车载/记忆真机（r2）**：蓝牙音箱/车机连接触发、USB/外放/耳机反向、正在播不动、任意进度记忆重开暂停+蓝牙续播当前（<3s/近尾/自然播完）、断开暂停、开关关闭——未验；**无历史→热门**在本机不可构造（已有历史且不卸载）→ 条件项 unverified，L 覆盖；K7 r2 启动混音观察会话（不占 owner/不播声音）保证重开暂停后能收事件，**App 完全未运行/未打开**时仍可能收不到（需先打开一次）；启动时已连接不主动触发——真机核。
5. **通知真机（r2）**：默认关首次下载不弹窗/无通知/下载完成；设置页打开开关才请求系统允许/拒绝（仅系统未询问时可观察弹窗；pre 已允许/已拒绝无法重置）；允许后前台/后台完成通知；拒绝回关+去系统设置提示且下载仍完成；点击落下载页——未验；权限已确定无法重置/勿扰/低电量/通知摘要/重启与撤权对账见 checklist §9-9。
6. **导出诊断真机**：Files App「JZ 音乐 › 诊断」可见/可打开、与 `favorites-*.json` 不混、单份 <5MB、无日志也可导——未验；模拟器只证单测 + UI 提示。
7. **关于页/分享/G-12**：关于页四项真机截图；分享面板真机文案；两台设备独立/覆盖升级保留/第二台旧数据升级（FR-MULTI-001/002/003）——未验；G-12 不可在真机前判 PASS。
8. **`诊断` 目录与 iCloud 备份**：当前不在 `BackupPolicies.excludedDirectories`（未改动 M5 已验 FR-SET-010）——登记缺口/后续决策。
9. **通知点击以外的深链**：FR-APP-012 的「通知」分支本轮只做下载完成通知点击 → 下载页；其它通知类型无。
10. **iPad（片 2）**：FR-IPAD-001~009 与 G-11 未开始；`RootShellView` 仍为 iPhone 壳；方案见 `work/m8-ipad-recon.md`，下一轮施工。
11. **`FR-MULTI-003` 任意 v2.4.x 设备旧数据**：本片只做通用性静态核对；真机第二台旧数据留 M9/G-12。
12. **真机段 / 成品 manifest / 独立裁判**：下一段（机主接手机）；真机前不写 PASS。

---

## UI 对齐片（2026-12-20 拍板 P1–P14；阶段1 已落码/阶段2 待做）

> **拍板（2026-12-20）**：老板回复 **P1–P14 全部按推荐**、接受 U 表 **16 条非 A 默认**、目标确认「保留 v3 现有功能与 5 Tab，只把观感/动效/手感/交互对齐旧版」。
> **依据**：[`docs/dev/v3-UI-ALIGN-INVENTORY.md`](../dev/v3-UI-ALIGN-INVENTORY.md)（P1–P14 / U01–U71 / K01–K12 / N01–N09 / 6 门建议）；[`docs/dev/v3-UI-plan.md`](../dev/v3-UI-plan.md)（阶段 1 判据 C1–C12、落点与偏差、调参数据流）；[`docs/dev/v3-UI-test-guide.md`](../dev/v3-UI-test-guide.md)；[`evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md`](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md)；[`docs/dev/v3-UI-phase2-plan.md`](../dev/v3-UI-phase2-plan.md)（阶段 2 草案）。
> **状态口径（诚实，不虚报）**：
> - **阶段 1 已落码**：基础令牌（纸墨朱砂/单一主色源）、图标、LaunchScreen、三拍开屏、TabBar、MiniPlayer、按压/亮带/触觉、播放页封面+歌词、行补封面、大标题、UI 调参；测试包 **v2.5.1 build 3**（修正包；commit `89759f93`，CI run **#86**；build 2/run #85 的 118 条 / 8 败已归因并修，见 S1 索引 §1.3）。run #85：gates/logic/ipa 绿（run #85 时静态闸 25 + 考试 25；logic 1530/0）；**其后 `3682208e` 已新增 G30–G32 三闸，本机 `run_all.py` 28 闸 + 28 考试全绿**；**build 2 全量 UI：118 条 / 8 败**（全部为布局/测试假设/已知探针问题，非底层回归；通过 110 条含 Settings/Sleep/Recognize/SystemSurface/Player/Favorites/Heartbeat 全过）；**build 3 探针 run4 13/13 全过；build 3 全量 119 条 UI = 117 过 / 2 败（run #86；见 S1 索引 §1.3.1）**；**真机未验**（图标/开屏录屏/触觉/亮带/双击/下滑/调参 JSON/新旧对照截图均待做）。**独立裁判（19:07）：有条件可交付**——条件=run86 119 条 0/0 + 回填 + Tuning 三张截图（`launch/splash.png`+`tuning/{cover,lyrics,chrome}.png` 已产出；0/0 未达成）：阶段 1 不单独重跑，以阶段 2 并入后的全量 0/0 收口；R2–R12 见 `evidence/v3-UI-S1/judge-stage1.md`（R8 文档已修；R4/R5/R6 列阶段 2；R2/R7 正式包前）。

> - **阶段 2**：首批 **P6 点行/播放全部自动开页（随机不自动开；识曲无例外）已落码（待全量回归）**；同批已落 **R4 下载行整行命中区 / R5 跨行连点只留最后一次 / R6 调参恢复默认按当前块**，**收藏页 96 渐变头图（U51，`fd08dc15`）与下载页 96 头图 + 曲数·时长·体积摘要 + 歌手胶囊条（U55，`d6db7314`）**，B 站第 5 行用例改小步拖动（`d7fe07aa`）；其余屏视觉（发现/详情、搜索、识曲、助眠、设置/关于、弹层）、Tab 保活、搜索定位、收藏滚动记忆/定位高亮、全局 Toast、危险色/系统确认、无障碍全量走查等**待做**；等老板调参定稿后开工。
> - **「已落码」≠「已验收」**：本文不写「阶段 1 全验通过」；自动验/模拟器/真机分别写清。
> - **阶段 1 期间额外收口（2026-12-20，晚于 run #85 IPA；进下一包）**：`JZRowButton` 0.30s 只延迟点歌/开页（编辑态选中/失败重试/重下立即；`delaysAction`）；**下载行收窄为总高约 72**（主行 52 + 状态行 20；原 92 把编辑多选/左滑目标行顶出视野 → `DownloadsUITests` 3 条 + `ImportMetadataUITests` 1 条失败）；调参面板 `.accessibilityElement(children: .contain)`（`tuning.panel` 不折叠子节点，`tuning.mode.*` 可命中）；**开屏 AX 折叠**（XCUITest 对 SwiftUI 容器 `accessibilityHidden` 不可靠 → 开屏期间 `accessibilityElement(children: .ignore)` + hidden，`tab.*` 真正从 AX 树消失；`SplashUITests` 通过）；`DownloadModel.activeCount` 改 `status.isActive`（与「进行中」分组同口径）；默认值校正（歌手 20 / 进度轨 4pt；原 18/3 误值）；Player `panelSwap`/下滑回弹/快捷心跳/模式播放键 replace 与 `FavoriteButton` symbolEffect 补齐 Reduce Motion；**冷启动 Intent/深链等开屏结束才放行**（`noteLaunchTasksFinished`+`noteSplashFinished`；旧版 waitForSplash 同款；`SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash` → UI 共 119 条）；**`TuningUITests` 正式包隔离**（无 `JZ_UI_TUNING` 时自动转为「无入口/面板/保存/导出」正向断言，不 skip）；**`Palette.splashPaper` 从 `AppearanceTheme.light.background` 派生**（纸色少一份手抄；G30 仍校 LaunchPaper/storyboard）；**P7 双击歌词区/黑底回封面 → 阶段 2**（本轮只有封面双击 + 顶栏/快捷/meta 回封面）。
> - **探针 run2（36 条，33 过 / 3 败；`probe/ui-stage1` 0b5d4641）**：已过——`TuningUITests`（面板 `.contain` 修好）、`ImportMetadataUITests` 编辑写回、`DownloadsUITests` 编辑多选删除、`SplashUITests` 冷启动 `/player` 深链等开屏；剩 2 条左滑（`testRetryFailedRowLeavesFailedGroup`/`testSwipeDeleteCompletedRow`）+ 1 条开屏「不可读」。左滑根因：`DownloadsUITests.revealRow` 只等 `exists`，SwiftUI `List` 预取屏外行 → `swipeLeft()` 落在屏外/半遮挡行上（**不是左滑功能坏**）；修为滚到可点/可左滑可见带（`isHittable`+`midY` 带）。开屏：XCUITest 对 SwiftUI `accessibilityHidden`/`.ignore` 隐藏树不敏感（已知限制）→ 测试改验 `tab.discover.isHittable == false`（不可点），不可读由代码 `allowsHitTesting(false)`+`accessibilityHidden`+整树 AX 折叠保证，**真机 VoiceOver 待走查**；不把模拟器写成「已验不可读」。
> - **探针 run3（17 条，15 过 / 2 败）**：Splash 3/3、Tuning、Import 5/5 过；剩 2 条左滑。根因改判为根层 `.buttonStyle(.jzPress)` 传进 `swipeActions`（旧版 `DownloadsTabView` 的 swipe 按钮逐个显式 `.automatic`）；修：`DownloadRow.swipeActions` 三按钮 `.buttonStyle(.automatic)`。
> - **探针 run4（Downloads + ImportMetadata 共 13 条）：13/13 全过（`probe/ui-stage1` 390a4685，conclusion=success）**——左滑重试/删除、导入菜单 `isHittable`、导入关闭、批量写回、编辑多选全过。→ 合并进 build 3（run #86）。run85 的 Discover B 站第 5 行（行高 72 后首屏外）已在测试里先 `reveal` 再点（`5e1611f5`）。
> **边界**：只动 UI 层（`JZUI` 令牌/组件、`JZFeatures` 展示层、`App` 资源/壳、JZCore 仅 `AppearancePolicies` + 新增 `VisualPolicies`/`SplashTimeline`）；**不动底层**（搜索/取流/播放队列/下载/本地库/迁移/存储/系统路由）；旧 `ios/` 只读；不丢 v3 新增 K01–K12；iPad 留 M8-S2。

### P1–P14 拍板 → 落点 → 证据 → 状态

| 口径 | 拍板结果（2026-12-20，全按推荐） | 阶段 1 落点 | 证据 | 状态 |
|---|---|---|---|---|
| P1 浅色主题 | A 切回旧版纸墨朱砂：纸 `#FAF8F3` / 浮纸 `#FFFDF8` / 朱砂 `#B03A2E` / 墨 `#2E2A24` / 弱字 `#746C60`；暗色 `#0E0D0B` / `#1B1916` / `#FF8A76` | `AppearancePolicies`（JZCore）+ `DesignTokens` + `AccentColor` 明暗两值 + 根 `.tint(Palette.accent)`（RootShellView） | `AppearanceThemeTests`（含「不是青绿」+ 对比度）；[S1 索引](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md) C1 | **阶段 1 已落码**（自动验绿；真机明暗观感待做） |
| P2 播放页方向 | A 旧版深色沉浸：黑底 + 封面模糊 46/0.85 + 三停黑渐变；白字；22 圆角+阴影；白 64 圆播放键；4 快捷；**4pt 白进度带**（旧版实际；旧稿 2pt 已作废） | `Player/{PlayerScreen,PlayerBackdrop,CoverPane,ProgressPane,ControlPane,QuickActionsRow,PlayerTopBar}` | `PlayerUITests`；S1 索引 C7 | **阶段 1 已落码**（模拟器 UI 回归进行中；真机手势/录屏未验） |
| P3 开屏 | A 恢复三拍动画约 1.5s（`SplashTimeline` 合计 1.58s）；固定浅色纸底；点即跳过；Reduce Motion 0.65s 静态；冷启动一次、回前台不重播；LaunchScreen 与首帧同图=纯纸底；**开屏期间首页不可点（`allowsHitTesting(false)`）；不可读靠 `accessibilityHidden`+整树 AX 折叠（XCUITest 对 SwiftUI 隐藏树不敏感 → 模拟器只验不可点；真机 VoiceOver 待验）** | `SplashTimeline` + `SplashView`/`SplashMarkPath` + `LaunchScreen.storyboard`（纯纸底）+ `Info.plist` + `JZMusicApp` 开屏覆盖层 | `SplashTimelineTests`（7）、`SplashUITests`（2）；S1 索引 C2/C3 | **阶段 1 已落码**（包内核验过；`SplashUITests` 在跑；**真机 0–2s 录屏未验**） |
| P4 App 图标 | A 旧版「纸底黑耳机」1024 单图（无三变体、无 alpha） | `App/Resources/Assets.xcassets/AppIcon.appiconset`（1024 PNG） | IPA 包内核验（`AppIcon60x60@2x.png` 等在包内）；S1 索引 §2 | **阶段 1 已落码**（包内核验过；真机桌面图标未验） |
| P5 字体与字号 | A 系统字体 + 旧版语义字号 + 支持动态字体；字号/位置先用调参界面定稿 | `DesignTokens` 语义字号（大标题 34 / 区块 20 / 歌名 17 / 副行 15 / 元信息 13）；`TuningFont` 走 `UIFontMetrics`；调参入口（仅测试包 `JZ_UI_TUNING`） | `TuningFont.swift`、`TuningUITests`；S1 索引 C1/C10 | **阶段 1 打底 + 调参入口已落码；字号/位置待老板调参定稿后阶段 2 落定** |
| P6 点歌行行为 | A 高亮 → 0.30s → 起播并自动进播放页；**旧版实测（2026-12-20 核实）**：**点行 + 播放全部**都 `showPlayer=true`（搜索/收藏/最近/下载/发现各列表/榜单/歌单/歌手/识曲结果与历史）；**随机不自动开**（只 `replaceQueue`）；**识曲也自动开（无例外）** | 阶段 1 已落：`JZRowButton` 亮带 + 0.30s 延迟（`SongRow`/`DownloadRow`）；**P6 已落码（阶段 2 首批，2026-12-20）**：`PlayerModel.play` 起播成功→`openPlayer()`、`playAll`→`openPlayer()`、`shuffleAll` 不开；识曲 `RecognizeModel.playMain/playOther/playHistory` 返回是否起播 + `RecognizeScreen.onOpenPlayer`；新增/改动用例：Discover 严格 helper（点行/播放全部必须自动开）+ 随机不自动开、Downloads/Favorites 点行、搜索行、识曲 5 处 | 旧版实测：`LibraryView:232/235`、`DownloadsTabView:1352/1356`、`DiscoverView:725/1082`、`RecognizeView:441`、`SearchTabView:425`、`BiliChartView:518`；`RowButton.swift`、`PlayerModel.swift`、`RecognizeModel.swift`、`RecognizeScreen.swift`、`RootShellView.swift`；本文件 FR-SRCH-009/FR-HOME-007/FR-PLAY-004/FR-REC-011/FR-FAV-004/FR-DL-010；`v3-UI-phase2-plan.md` §3 第 3 条 | **P6 已落码（阶段 2 首批；待全量回归）**（点行 + 播放全部自动开；随机不自动开；识曲主结果/其他版本/历史也自动开，无例外） |
| P7 封面↔歌词手势 | A 双击封面进歌词（提示「双击封面看歌词」）；**双击歌词/黑底回封面**；保留「歌词/封面」键与顶栏「封面」 | 阶段 1：`CoverPane` 双击+提示；`LyricsPane` **meta 行**双击回封面；`PlayerTopBar` 歌词/封面键；`QuickActionsRow` 歌词快捷；**阶段 2（本地已落，待全量回归）：歌词空白背景/加载空态 + `PlayerBackdrop` 黑底双击回封面（旧版 `NowPlayingView.lyricsStage/canvas` 同款）** | `PlayerUITests`（双击进歌词；**新增 `testDoubleTapLyricsHeaderReturnsToCover`**）；S1 索引 C7 | **P7 已落码（待全量回归）**：封面双击进歌词 + 顶栏/快捷/meta/歌词空白/黑底双击回封面；模拟器回归中；真机未验 |
| P8 反馈/动效/触觉范围 | A 全按旧版实际：按压 0.95/0.78/最短 0.16s；行亮带 18% 主文字色（旧版实际 `Color.primary`；非朱砂）0.16s + 0.17s 淡出 + 0.30s 延迟（**仅点歌/开页**；编辑选中/重试不延迟）；11 种触觉；7 类关键动效；不恢复长按慢铺 | `.jzPress`/`.jzPressSubtle`、`JZRowButton`（`delaysAction`）、`Haptics`、`VisualPolicies`、`FavoriteButton`、Tab/播放页/歌词/开屏动效；已接 Tab/收藏/播放暂停/切歌/模式/歌词跳句/迷你条/拖动刻度（**6/11 种**；刷新/识曲/助眠/下载开始等阶段 2） | `VisualPoliciesTests`（8）；`PlayerUITests`/`FavoritesUITests`；S1 索引 C5/C6 | **阶段 1 部分**：核心组件已落；仍有约 **112 处 `.buttonStyle(.plain)`** 未替换（阶段 2 逐屏）；识曲/助眠/刷新/下载触觉与 Toast 未接（阶段 2） |
| P9 尺寸/间距/圆角 | A 旧版实际（行 72 / 封面 52 / 圆角 8；播放页封面 22、按屏宽高算；**歌名 28 粗 / 歌手 20 中 / 进度轨 4pt / 圆点 12pt（2026-12-20 按旧版代码校正；原 18/3 是误值）**；Tab 58 / Mini 56 / 播放键 64；间距 4/8/12/16/24/28/32） | `DesignTokens` + `PlayerStyle`/`PlayerVisualTuning` + `MiniPlayerMetrics`/`JZTabBarMetrics`；行 72/封面 52/圆角 8 落地 | `VisualPoliciesTests.testTuningDefaultsMatchOldAppLayout`；S1 索引 C1/C9 | **阶段 1 部分**：播放页/行/底栏/Mini 已落（播放页封面实测约 287，非旧公式 337，见计划 §6）；其余屏/详情/弹层/骨架封面（44→52）阶段 2 |
| P10 歌词排版 | C（推荐）：旧版居中 + 当前行粗体白（22/28/34，逐字 30fps）+ 其他行 17pt/白 55% + 行距 3 + 上下渐隐 + 顶栏/meta + 偏移 ±200/夹 ±2000 + 4s 自动回位 + 保留字号三档 | `LyricsPane`/`LyricsList`/`LyricLineRow`；`MotionPolicies`（30fps/140ms/4s/±200/±2000）；`PlayerModel` 偏移夹 ±2000ms | `PlayerUITests`（点行/回到当前/偏移/字号）；`VisualPoliciesTests`；S1 索引 C8 | **阶段 1 已落码**（模拟器回归中；真机逐字/4s 自动回位未验） |
| P11 功能型缺口 | A 本轮只做 UI 对齐 + 纯前端小项；功能型（我的歌单/导入歌单、疑似重复、无源置灰）另开片/M9 | 已落纯前端：MiniPlayer 上一首、解析中状态、歌词 30fps/4s 回位/偏移 ±200、行亮带 0.30s；未落：点行/播放全部自动开页、搜索定位、Tab 保活、定位高亮（阶段 2）；功能型不纳入（N01–N03） | 见本文件 FR 表与 U 组表；计划 §1「不做」 | **阶段 1 部分；阶段 2 余项**；N01–N03 不纳入本轮 |
| P12 旧版交互恢复 | 推荐全部恢复（下滑收起播放页；4 快捷；收藏滚动位置记忆；歌词 4s 自动回当前；偏移 ±200/±2000；全局 Toast；收藏定位高亮/滑行；解析中状态）；多歌手选择卡默认保持 v3 简化（U49 B） | 已落（阶段 1）：双击封面进歌词 + 顶栏/快捷/meta 双击回封面、下滑关闭（≥56/预测 ≥170）、4 快捷、4s 自动回位、偏移 ±200/±2000、解析中状态；**阶段 2 本地已落（待全量）：双击歌词空白/加载空态/黑底回封面（`c6d88bbb`）、Toast 组件 + 定位失败 Toast 1.8s + 收藏/发现列表定位高亮 1.6s/7 行预备跳/0.38s 滑行/VoiceOver（`437baec0`）**；未落：收藏滚动记忆、其它列表定位/Toast 来源（阶段 2） | `PlayerUITests`（含新增双击歌词头部回封面）；S1 索引 C7/C8；计划 §6 | **阶段 1 部分；阶段 2 余项（P7 已落，待全量）** |
| P13 原型/旧设计稿地位 | A 原型 v1 只作参考、不追认；旧设计稿已作废项不抄；v3 新增保留（K01–K12） | 旧稿顶部标注（`IOS-UI-DESIGN.md`/`UI设计文档.md`/原型 README）；架构「已评审原型」更正；本文件 UI 对齐片回填；需求 D-10/D-12/FR/NFR 回填 | 旧稿、架构、需求、本文件 diff | **阶段 1/2 持续执行**（文档回填已完成；阶段 2 继续按此口径） |
| P14 排期与验收 | A 新增独立「UI 对齐片」（手机先；iPad 留 M8-S2；M8-S1 人工段并入新包整批重跑）+ 6 道 UI 验收门 + 调参包先行 | 计划 + 阶段 1 测试包 v2.5.1 **build 3** + 调参入口 + 6 门定义（见下）；阶段 2 草案 `v3-UI-phase2-plan.md` | `docs/dev/v3-UI-plan.md`、`v3-UI-phase2-plan.md`、`v3-UI-test-guide.md`、S1 索引 | **阶段 1 已落：测试包 + 调参包先行 + 6 门定义；6 门最终通过/全量回归/裁判留阶段 2** |

### 重点 U 组（U01–U71）→ 阶段 1 / 阶段 2 / 保持 / 不纳入

| U 组 | 范围 | 阶段 1 已做 | 阶段 2 待做 | 保持 / 不纳入（拍板） |
|---|---|---|---|---|
| U01–U12 | 品牌与启动 / 全局视觉身份（图标、启动屏、开屏、色板、字体、尺寸、材质、图标、无障碍） | U01 纸底黑耳机 1024 图标；U02 LaunchScreen 纯纸底（与开屏首帧同图；按 P3-A 调整）；U03/U04 三拍 1.58s、固定浅色、点跳过、Reduce Motion 0.65s、不重播；U05/U06 纸墨朱砂 + 暗色 + 单一主色源；U07 系统字体；U08 语义字号角色 + `TuningFont` 动态字体；U09 行 72/封面 52/圆角 8、播放页 22/≈287、Tab 58/Mini 56/播放键 64；U10 播放页模糊/阴影、Mini 浮卡；U11 发现 `house`、Tab 选中实心；U12 封面可进歌词 action、Tab 选中 trait + 完整标签、关键 44pt | U08 全屏字号/极端 AX 档/调参落定；U09 其余屏/详情/弹层/骨架封面统一；U10 96 渐变头图等；U11 其余图标按表核对；U12 全量 VoiceOver/AX5/44pt/对比度走查；U01 真机桌面图标、U02/U03/U04 真机录屏 | 保持 K01–K12；不纳入 N04–N07（长按慢铺/全局长按左滑/已作废设计/旧开屏多套时长） |
| U13–U19 | 全局点击反馈与动效（按压、亮带、触觉、动效令牌、收藏心跳、Reduce Motion、Toast） | U13 `.jzPress`（0.95/0.78/最短 0.16s，Tab 0.93/0.70）落于 Player/Tab/收藏/Mini/Shell 等 22 处；U14 行亮带（18% 主文字色 52%→100%/0.16s + 0.17s 淡出 + 0.30s 延迟；旧版 `Color.primary`，非朱砂）落于 `SongRow`/`DownloadRow`，无长按慢铺；U15 触觉已接 Tab/收藏/播放暂停/切歌/模式/歌词跳句/Mini/拖动刻度（阶段 2 首批加：识曲四拍/下载开始 `4905f2fc`；剩 `refresh` 随 Toast）；U16 `MotionPolicies` + Tab 胶囊/面板/收藏/Mini/识曲三拍等；U17 收藏心跳（bouncy 0.26 + symbolEffect + 触觉、4 快捷心跳）；U18 开屏/Tab/按压/亮带/收藏/歌词/Mini/侧栏/识曲舞台已 gate；U19 阶段 2 已落（`437baec0`，待全量）：`JZToast` 组件 + 定位失败 Toast 1.8s（收藏/发现列表） | U13 其余约 112 处 `.plain` 逐屏按压；U14 `ScrollTouchPolicy`（关滚动触摸延迟）+ 其余行/卡片；U15 助眠约 15 处/刷新（随 Toast）；U16 交叉淡变/首访淡入/歌单 pageSwap/搜索联想/下载批量等；U19 其余来源 Toast（收藏 2.4s/发现 flash 1.4s）；U18 阶段 1 已 gate（含 Player `panelSwap`/下滑回弹/快捷心跳/模式播放键/Favorite）；阶段 2 新接动效 gate + 全量走查 | 行/卡片不给触觉（旧版口径）；不纳入 N04 长按慢铺 0.55s/22%/0.22s、N05 全局长按/左滑 |
| U20–U24 | 导航 / 外壳（TabBar、Tab 保活、MiniPlayer、侧栏、发现顶栏） | U20 TabBar 重做（58pt 纸底+顶线+底部安全区、朱砂 10% 胶囊滑动、仅选中出字、实心图标+bounce、下载角标、触觉、`isSelected`+完整标签、`tab.<id>` 保留）；U22 MiniPlayer 浮卡（圆角 12/高 56/左右 8/封面 40/4 键含上一首/底部 2pt 进度/按压/触觉/进出动画/解析中 spinner/助眠隐藏）；U24 部分：大标题 34、保留月亮入口 | U21 Tab 保活 + 0.26 交叉淡变/首访 0.22 淡入；U23 侧栏圆角 20/阴影/纸浮；U24 发现顶栏与搜索胶囊视觉（保留月亮）；U20 真机观感/触觉/角标回归 | 保持 U24-C 月亮入口、5 Tab 目的地/顺序（D-11/K01）；不纳入全局长按/左滑、iPad（M8-S2） |
| U25–U38 | 发现 / 详情 / 搜索 | 行补封面/行高 72/平台胶囊（`SongRow` → 收藏/最近/搜索/发现/下载主行）；搜索行封面来自既有 `coverURL`（不新增请求）；发现/最近/收藏大标题 34；**阶段 2 本地已落（待全量）：发现列表/收藏/搜索定位（同一 `ListLocate`）+ Toast 1.8s（`437baec0`）；搜索页胶囊框 + 4 范围胶囊（`search.scope.<raw>`/`isSelected`）+ 联想浮层 ≤8·≤330 + 5 行骨架 + 结果态定位 + 到底「共 N 首」（`bb8da068`）；P6 点行/播放全部自动开页、随机不自动开（待全量）；U29 最近播放行心形常显（`2507a1a7`，待全量）** | U25 发现模块视觉（Banner/歌手/最近/最新/热歌与 B 站 3 行分页/品牌标 96/骨架）；U26–U28 详情骨架/定位/状态视觉；U33 徽章（数据缺，本轮先不做）；U37 历史流式胶囊/空态视觉细化 | 保持 U31 模块顺序、U36 自动加载（C：只改样式/到底文案）、v3 失败/骨架/刷新逻辑、K02；不纳入 U30 我的歌单/导入歌单（N01/IMP 另片）、U35 无源置灰/已隐藏 N 首（N03/FR-SRCH-012 未开始） |
| U39–U50 | 播放页 / 歌词 | U39 深色沉浸（黑底 + 封面模糊 46/0.85 + 三停渐变）；U40 顶栏/大封面/双击提示/歌名 28/歌手 20 可点/事实胶囊/心动条/4 快捷/进度/模式队列带文字/错误行（音源经更多→`SourceSheet`）；U41 封面 ≈287/22/描边/阴影；U42 白 64 圆播放键、4pt 进度带/12pt 圆点、拖动只预览松手 seek、已播/-剩余、可调 ±5s；U43 双击封面/顶栏·快捷·meta 回封面/歌词·封面键/panelSwap spring 0.34/0.90；U44 下滑关闭（≥56/预测 ≥170）；U45 歌词居中/当前粗白/其他 17pt/55%/行距 3/上下渐隐/顶栏/meta/偏移三粒/字号三档/回到当前；U46 30fps 逐字 140ms/4s 自动回位/±200/夹 ±2000/按歌记忆；U48 解析中 spinner+状态行/失败+重试；U50 心动条深色/按压/触觉（保留 v3 逻辑） | U44 换歌旧图清空→新图 0.24s 淡入、无图渐变+音符、真机手势；U47 弹层形态（队列 medium/large + 纸底、更多系统 Menu 或小 detent、下载 sheet 5 阶段/1.8s 自动关）→ 2.8；U49 保持 v3 简化（B）；U50 真机/其余视觉核对；U40 音源行等逐项对账 | U49-B 歌手点击保持 v3 简化；保留 v3 播放页标识/弹层流程；不纳入 N04/N05 长按相关 |
| U51–U54 | 收藏 | U51 阶段 1：行补封面（52/72）+ 标题改大字号；**阶段 2 首批已落（`fd08dc15`，待全量）：大标题「我的收藏」+ 96 渐变头图内「我喜欢的音乐」+ 首数 + 用例**；U52 部分：行封面/平台胶囊/行高 72/亮带 + 0.30s + 点行/播放全部自动开页（P6，待全量）；**U53 已落（`437baec0`，待全量）：定位唯一引擎 ListLocate（JZCore）+ 高亮 1.6s/7 行预备跳/0.38s 滑行/VoiceOver 播报/失败 Toast 1.8s，范围=当前可见列（被搜索挡住 → Toast，不清空搜索）** | U52 滚动位置记忆；其它列表（搜索/下载）定位接入同一引擎 | 保持 v3 收藏页固定 header/本页搜索/定位/空态/播放全部/随机与收藏域逻辑；U54 疑似重复不纳入（FR-FAV-003 未开始，登记 M9/后续） |
| U55–U60 | 下载 / 本地库 / 编辑 / 导入 | U56 部分：`DownloadRow` 补 48 封面 + 行高 72 + 亮带/0.30s（不加平台胶囊；5 态文件点未做，保留「文件丢失」+ 重下）；下载页大标题 34；**阶段 2 首批已落（`d6db7314`，待全量）：U55 96 渐变头图「我的下载」+ 摘要（曲数·时长·体积，`completedSeconds` 单测）+ 歌手胶囊条**；P6 点行/播放全部自动开页 | U56 质量行/状态点真值（先在 `DownloadModel`/`Item` 暴露，不造第二套）；U56 质量行/状态点真值（先在 `DownloadModel`/`Item` 暴露，不造第二套）；U57 工具栏/多选条/未对齐明细视觉；U58/U59/U60 编辑/写回/自检/导入/保存位置/下载音质弹层视觉与过渡；P6 点行/播放全部自动开页、随机不自动开；2.4/2.8 | 保持 K11 下载/编辑/写回/自检/导入已验流程、长按菜单、下载页左滑、保存位置；功能型差异（整理重复/只重跑明细）另议不硬做；旧版 5 态文件点无真值源，登记缺口 |
| U61–U62 | 识曲 | U61 部分：大标题 34 + 浅色主色改朱砂；识曲三拍舞台/Reduce Motion 保留（K10）；**U62 阶段 2 首批已落（`4905f2fc`，待全量）：四拍触觉/结果卡 spring 0.42/0.86 入场/舞台图标 replace** | U61 舞台/结果卡行式（64 封面/徽章/依据）/其他版本/历史/「第一次用？」视觉 | 保持 K10 三拍舞台/已验逻辑/测试标识；P6：识曲主结果/其他版本/历史点播也自动开播放页（无例外；阶段 2） |
| U63–U64 | 助眠 | 阶段 1 未做（仅主色/大标题随全局令牌生效）；**阶段 2 本地已落（待全量）：U64 触觉按旧版补齐（`f40f2c1c`）+ 按压统一 `jzPress` 14 处 + 分类切换 `stateChange`（Reduce Motion 直切；`da988431`）** | U63 视觉核对（预设卡 148×78/2 列瓦片 74/52 色块/音量 sheet 高度 300 已注明高于旧 220 的原因/错误胶囊） | 保持 v3 助眠流程/已验逻辑/三 owner/资产；不改 `SleepEngine`/仲裁 |
| U65–U71 | 设置 / 关于 / 弹层 / 状态 / 文案 | U65 部分：大标题 34 + 主色朱砂；U66 部分：关于页大标题（结构保持）；U67 保持「导入歌单 · 歌单导入功能上线后可用」说明行；U71 保持 v3 文案（未退回旧口吻）；**阶段 2 本地已落（待全量）：`Palette.danger`（系统红）+ `JZDangerButton`；设置清空/确认与下载批量删确认改红；遮罩统一 0.45（设置/下载确认/下载面板；`af2a665b`）；队列弹层 medium/large + 拖动条 + 纸底（`84fa575f`）；**清空二次确认改系统 `.alert`**（确认键 `role: .destructive` 自动红字；删自绘 `SettingsConfirmOverlay`；`57be08a4`，Settings/Recognize 用例已按 alert 重写）** | U65 卡片/开关视觉（C：不强制 Form；危险红与系统确认已落）；U66 关于/诊断套旧版视觉（大标题/纸底/等宽数字/卡片）；U68 弹层统一 detent/纸底/圆角（遮罩 0.45 已落）；U69 空/加载/失败/骨架/重试视觉统一；U70 危险色统一红 + 系统确认 | 保持 K03 独立关于页+导出诊断、K04 下载完成通知开关、K05 深链提示、K06 3 处长按菜单、K09 v3 错误文案、U67 说明行、设置 11 组结构；不纳入 N04–N06 |

### FR / NFR 追溯（UI 对齐片；其余 FR 已在上文原行追加）

> 上文已追加「UI 对齐片」注的行：**FR-SRCH-009**（P6 自动开页：已落码，待全量回归）、**FR-SRCH-013**（搜索定位：阶段 2）、**FR-LYR-004**（P10 当前行/55%/4s 回位：阶段 1 已落码）、**FR-LYR-011**（三档只放大当前行：阶段 1 已落码）、**FR-FAV-002**（大标题/96 头图：阶段 1 部分 → 阶段 2）、**FR-APP-004**（相邻面：阶段 1 已落码）；**P6 相关行**：**FR-HOME-007**、**FR-PLAY-004**、**FR-REC-011**、**FR-FAV-004**、**FR-DL-010**（均为阶段 1 不自动开页、阶段 2 实施）。

| FR / NFR | 判据落点 | 证据 | 状态（阶段 1 / 阶段 2） |
|---|---|---|---|
| FR-APP-001 开屏 | `SplashTimelineTests`（7：三拍 1.50s + startDelay 0.08s、Reduce Motion 0.65s、首帧空白纸）；`SplashUITests`（3：HOLD+点击+不可点、冷启动 `/player` 深链等开屏、SKIP 直进）；`JZMusicApp` 开屏覆盖层 / `JZ_SKIP_SPLASH` 测试缝；LaunchScreen 纯纸底包内核验；**不可读**：`accessibilityHidden`+整树 AX 折叠（XCUITest 对 SwiftUI 隐藏树不敏感 → 只验不可点；真机 VoiceOver 待验） | [S1 索引](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md) C2/C3、`ci/run.json`（#85）、`ci/jobs.json` | **阶段 1 已落码**（自动验 + 包内核验）；`SplashUITests` 在模拟器跑；**真机 0–2s 录屏/桌面图标未验** |
| FR-APP-002 5 Tab / TabBar | `JZTabBar`（胶囊/仅选中出字/实心/角标/触觉/`isSelected`/`tab.<id>`）；`JZMusicHelperUITests` 五 Tab；`AppearanceThemeTests`；`TuningUITests` | S1 索引 C1/C4/C10 | **阶段 1 已落码**；模拟器回归进行中；真机观感/触觉/角标未验 |
| FR-APP-003 Tab 保活 | 无（v3 未保活；`RootShellView` 按 `selectedTab` switch 重建）；计划 `v3-UI-phase2-plan.md` §3.4 | [阶段 2 计划](../v3-UI-phase2-plan.md) §3.4；[U 表](../v3-UI-ALIGN-INVENTORY.md) U21 | **阶段 1 未做；阶段 2 待做（未开始）** |
| FR-APP-005 MiniPlayer | `MiniPlayerBar`（4 键含 `player.mini.prev`、底部 2pt 进度、解析中 spinner、浮卡）；`FavoritesUITests`（迷你收藏同步）、`DownloadsUITests`/`RecognizeUITests`/`SleepUITests`（打开播放页/播放键） | S1 索引 C6 | **阶段 1 已落码**；模拟器回归进行中；真机手势/触觉未验 |
| FR-APP-006 不遮挡列表 | 保持 `MiniPlayerClearance`；行高 72 变化后全量 UI 回归（收藏/搜索/下载等长列表滚动） | S1 索引 C5/C9；[阶段 1 计划](../v3-UI-plan.md) §6 | **阶段 1 已落码（行高变化）**；**回归进行中，尚不能写通过**；真机未验 |
| FR-APP-007 下载角标 | `DownloadModel.activeCount`（纯计算投影）；`RootShellView` `badgeCount: downloads.activeCount`；`AppContainer.startDownloadTasks` `await downloads.start()`（幂等）；**无专门 badge UI 用例** | S1 索引 §3「小改登记」、C4；`DownloadModel.swift` / `RootShellView.swift` | **阶段 1 已落码（代码 + 启动订阅）**；**真机「同时下 2 首→2→完成消失」未验**；补 UI 用例留阶段 2 |
| FR-APP-009 Tab 首访/淡变 | 阶段 1：`JZTabBar` 选中胶囊/图标动效 + `JZMusicHelperUITests`；首访淡入 0.22s/交叉淡变 0.26s 未做 | S1 索引 C4；阶段 2 计划 §3.4 | **阶段 1 部分（仅 TabBar 选中动效）；首访淡入/交叉淡变 阶段 2 待做** |
| NFR-UI-001 VoiceOver | 阶段 1：封面 `isButton` + 自定义动作「看歌词」；Tab `isSelected` + 完整「我的收藏」；关键控件 44pt；全量 5 主页面走查未做 | S1 索引 C1/C7；`CoverPane.swift`、`JZTabBar.swift` | **阶段 1 部分；全量 VoiceOver 走查阶段 2（未验）** |
| NFR-UI-002 Dynamic Type | 阶段 1：语义字号角色 + `TuningFont` 走 `UIFontMetrics`；AX5 极端档未走查 | `TuningFont.swift`；S1 索引 C1/C8 | **阶段 1 部分；AX5 走查/极端档阶段 2（未验）** |
| NFR-UI-003 命中区/对比度 | 阶段 1：`AppearanceThemeTests` 明/暗对比度（正文 ≥4.5 / 控件 ≥3）；关键控件 44pt；全控件测量未做 | `AppearanceThemeTests`；S1 索引 C1 | **阶段 1 部分（令牌对比度自动验）；全控件走查阶段 2（未验）** |
| NFR-UI-004 Reduce Motion | 阶段 1：开屏 0.65s 静态、Tab 胶囊/图标、按压、亮带、收藏、歌词逐字/滚动、Mini、侧栏、识曲舞台；**Player `panelSwap`/下滑回弹/快捷图标心跳/模式与播放键 replace 已 gate（2026-12-20 补）** | `SplashView`/`JZTabBar`/`RowButton`/`FavoriteButton`/`LyricsList`/`MiniPlayerBar`/`PlayerScreen`/`ControlPane`/`QuickActionsRow`；S1 索引 C3 | **阶段 1 部分**：已落动效均 gate；**其余屏未接动效 + 全量 5 主流程走查阶段 2（未验）** |
| NFR-UI-005 单一纸墨朱砂 | `AppearanceThemeTests`（浅色=纸墨朱砂、非青绿、对比度）；`AccentColor` 明暗两值；根 `.tint(Palette.accent)` | `AppearancePolicies.swift`、`AccentColor.colorset`、`RootShellView.swift`；S1 索引 C1 | **阶段 1 已落码（自动验）；真机明暗观感待做** |
| NFR-UI-006 iPad | 留 M8-S2；本轮只手机（P14-A）；iPad 复用同一套令牌 | `docs/dev/v3-UI-ALIGN-INVENTORY.md` N08；阶段 2 计划「不做」 | **留 M8-S2（未开始）** |

### 6 道 UI 验收门（P14，2026-12-20 拍板）

| 门 | 判据 | 验证方式 | 当前状态（阶段 1） |
|---|---|---|---|
| UI-1 设计令牌门 | 明/暗 7 令牌值 = 拍板值；主色单源；对比度（正文 4.5、控件 3）达标 | `AppearanceThemeTests`（含「不是青绿」+ 对比度）；`AccentColor` 明暗两值；根 `.tint`；闸 G12 | **阶段 1 部分**：令牌/对比度/主色单源自动验绿；真机明暗观感/全控件对比度走查留阶段 2 |
| UI-2 图标/开屏门 | 1024 图标无 alpha；LaunchScreen 与首帧同图同纸底；冷启动录屏无纯黑/白闪；开屏可跳过、不重播、Reduce Motion 静态 | IPA 包内核验（图标/LaunchScreen/Info）；`SplashTimelineTests`/`SplashUITests`；真机 0–2s 录屏 | **阶段 1 部分**：包内核验过、单测过；`SplashUITests` 在跑；**真机录屏/桌面图标未验** |
| UI-3 动效/反馈门 | Tab 胶囊、按压/行亮带/点歌延迟、收藏心跳、播放页转场/封面↔歌词、定位、识曲、开屏；Reduce Motion 降级 | 代码 + `VisualPoliciesTests` + `PlayerUITests`/`FavoritesUITests`/`TuningUITests` + 真机录屏 | **阶段 1 部分**：Tab/按压/亮带/收藏/开屏/面板转场已落且 Reduce Motion 已 gate（含 2026-12-20 补的 `panelSwap`/下滑回弹/快捷心跳/模式与播放键）；定位/识曲触觉/助眠/Toast 未落（阶段 2）；真机录屏未验 |
| UI-4 无障碍门 | VoiceOver 关键控件、AX5 不截断、44pt、封面可进歌词、Tab 选中 trait | VoiceOver/AX5 走查 + UI 用例 + 截图 | **阶段 1 部分**：封面 action / Tab trait + 完整标签 / 关键 44pt 已落；**全量走查/AX5 极端档阶段 2** |
| UI-5 视觉走查门 | 明/暗 × 发现/搜索/播放页(封面+歌词)/收藏/下载/识曲/助眠/设置 + 弹层，与旧版并排；旧版有而新包缺的逐条对账 | 真机截图 + 旧/新并排；对照 `docs/dev/ui-align-research/shots/` 与 `evidence/v3-UI-S1/old/` | **阶段 1 部分**：播放页/歌词/开屏/底栏/行/大标题已改；其余屏阶段 2；**真机新旧并排截图/录屏未做** |
| UI-6 出包资源门 | AppIcon/Launch 资产清单进 G-6（空图标直接红） | CI ipa / `ipa-audit` / 静态检查；**G30 资源门** | **阶段 1 自动验**：IPA 包内核验图标/LaunchScreen 在包内；**G30 资源门已先行落码并通过**（`3682208e`，2026-12-20 16:47；28 闸 + 28 考全绿）；G-6 资产清单项阶段 2 正式化 |

**新增 UI 闸（G30–G32：原 P14/阶段 2 建议 → 2026-12-20 16:47 已先行落码；G33 仍为按需建议未落码）**
- **G30 资源门**（已落码）：`AppIcon.appiconset` 必须含 1024 PNG 且 `Contents.json` 指向、无 alpha；`LaunchScreen.storyboard` 存在、`launchScreen="YES"`、引用 `LaunchPaper`、纯纸底无 imageView；Info 有 `UILaunchStoryboardName`、无空 `UILaunchScreen`；LaunchPaper 固定浅色纸 `#FAF8F3`；pbxproj Resources 登记；缺则红。
- **G31 调参隔离门**（已落码）：`JZ_UI_TUNING` 只在 `ios-v3/Packages/JZMusicUI/Package.swift` 的 JZUI/JZFeatures 两个 target（正式态 0 个 / 测试包态 2 个）；入口/面板/读写盘全部在 `#if JZ_UI_TUNING` 内；正式包前删 define 即关闭（不读 `ui-tuning.json`、不显入口）。
- **G32 主色单源门**（已落码）：`AppearancePolicies` 浅色 accent = 朱砂、暗色 = 珊瑚朱，`accent == accentFill`；`AccentColor` 明暗两值与 `AppearanceTheme` 一致；`DesignTokens` 从 `AppearanceTheme.palette` 动态取色（禁旧青绿）；`RootShellView` 根 `.tint(Palette.accent)` 在位。
- （按需）**G33 动效/触觉门**（未落码）：关键组件必须走 `PressTiming`/`MotionPolicies`/`Haptics`，不得散落魔法时长（评审后补）。
- **当前验证**：`python tools/gates/run_all.py` → **28 道闸 + 28 场考试全绿**（本机 2026-12-20 16:47 后实测，124.8s）；G30/G31/G32 各自带考试。**注意**：run #85 的 `gates` 是 G30–G32 落码前的 25 闸（历史）；**run #86（build3）gates = 28 闸 + 28 考 + pbxproj + 旧线冻结 success**；本地 `run_all.py`（`3682208e` 起）），CI 重跑留阶段 2。

### 诚实缺口 / 未验（阶段 1 收尾前必须知道）

1. **run #85（build2）全量 118 条 / 8 败**（已归因并修，见 S1 索引 §1.3）；**run #86（build3）全量 119 条 = 117 过 / 2 败（B 站第 5 行测试辅助 + 网易子行查询超时，见 S1 索引 §1.3.1）**；独立裁判（`judge-stage1.md`）当前「有条件可交付」——条件=run86 119 条 0 failed / 0 skipped + 回填日志/截图 + 证明 `TuningUITests` 走调参测试分支（`tuning/{cover,lyrics,chrome}.png`）；**回填前不写「通过/已交付」**。
2. **真机全未验**：桌面图标、开屏 0–2s 逐帧、触觉（Tab/收藏/播放/切歌/模式/歌词跳句）、按压缩放/压暗、行亮带/0.30s 延迟、Tab 胶囊滑动、MiniPlayer 4 键、播放页双击/下滑/拖动、歌词逐字/4s 回位、调参面板真实手势与 `ui-tuning.json` 落盘/重开/导出、明暗观感、新旧并排截图/录屏。
3. **收藏页大标题文案未改**：拍板为大标题「我的收藏」+ 头图内「我喜欢的音乐」；阶段 1 实际 `FavoritesScreen` 标题仍是「我喜欢的音乐」（仅字号改大），**与 FR-FAV-002 不一致** → 阶段 2 与 96 头图一并改；见 FR-FAV-002 行。
4. **按压覆盖仍不全**：阶段 1 只有 22 处 `.jzPress`/`.jzPressSubtle`；扫描 `JZFeatures`+`JZUI` 仍有约 **112 处 `.buttonStyle(.plain)`**（含 MoreMenu/QueueSheet/下载/编辑/发现/设置/助眠/识曲等）→ 阶段 2 逐屏替换；`ScrollTouchPolicy` 未做。
5. **Reduce Motion**：阶段 1 已落动效均已 gate（含 2026-12-20 补的 `PlayerScreen.panelSwap`/下滑回弹、`QuickActionsRow` 收藏/下载/歌词心跳、`ControlPane` 模式/播放键 replace 与 `.snappy`）；**阶段 2 新接的定位/识曲/助眠/Toast/弹层动效**需同样 gate，并做全量 5 主流程走查（未验）。
6. **播放页细节未落**：换歌旧图清空→0.24s 淡入（`MotionPolicies.coverFadeSeconds` 已定义但封面未用）、无图渐变+音符；音源行未单列（走更多→`SourceSheet`）；弹层 detent/系统 Menu/纸底统一未做（阶段 2 2.8）。
7. **识曲/助眠/刷新/下载开始触觉未接**：`Haptics` 已定义 `listeningStart/success/warning/error/refresh` 等，当前使用点只在 Player/Tab/收藏；阶段 2 随 2.5/2.6/2.8 接。
8. **骨架封面 44 vs 真行 52**、旧版 5 态文件点未做（v3 无真值源，保留「文件丢失」+ 重下）——见计划 §6；阶段 2 统一。下载行已收窄为总高约 72（主行 52 + 状态行 20，对齐旧版；原 92 偏高导致编辑/左滑用例目标行被顶出视野）。
9. **P6 自动开页已落码（阶段 2 首批，待全量回归）**：点行 + 播放全部自动开播放页；随机不自动开；识曲主结果/其他版本/历史也自动开（无例外）；`PlayerModel.play/playAll` 与 `RecognizeScreen.onOpenPlayer` 落地；**Tab 保活/搜索定位/收藏定位高亮/滚动记忆/Toast/危险色/系统确认仍阶段 2**。
10. **旧稿/原型**：原型 v1 从未评审（P13-A：只作参考、不追认）；旧设计稿已作废项见 `docs/ios/IOS-UI-DESIGN.md` 顶部标注；不再作为验收依据。
11. **iPad**：留 M8-S2；本轮只手机。
12. **阶段 2 收尾**：老板调参 JSON 落码 → `JZ_UI_TUNING` 移除/正式包不编译调参入口 → 其余屏/P6/Tab 保活 → 全量回归 + 6 门 + 证据包 `evidence/v3-UI-S2/` + 独立裁判 PASS；到那时才写「阶段 2 完成/已验」。

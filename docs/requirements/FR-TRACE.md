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
| FR-SET-001 设置分组/键集合（M1 只落存储层，页面在 M5） | `SettingsStoreTests.testDefaultsBeforeAnySave`（16 个类型化 key 的默认值） | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **有判据**（页面未做） |
| FR-SET-002 外观三档切换立即生效、重启保留 | `testSetPersistsAndReloads`（写入→重载仍是新值）、`testClampingOnSet`（非法值回默认） | [swift-test.txt](../../evidence/v3-M1/swift-test.txt) | **通过（自动）**（UI 生效在 M5） |
| FR-SET-013 设置唯一实例（禁止第二份 SettingsStore） | `testTwoConsumersSeeSameValueAndChanges`（同一实例两个消费者都收到变更）+ 闸 G05（禁止 `static let shared`，含考试） | [gates.txt](../../evidence/v3-M1/gates.txt) | **通过（自动）** |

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
| FR-SRCH-009 点行 = 当前结果列整列队列 | — | — | **未开始**（播放引擎 M3） |
| FR-SRCH-010 结果行收藏 | — | — | **未开始**（LibraryStore 收藏在 M5） |
| FR-SRCH-011 分页（每页 20 / 上限 400 / 到底提示） | `testHasMoreFalseWhenResultsBelowLimit`、`testHasMoreTrueOnFirstPageAndFalseOnLastPage`；「已经到底了」在 `SearchScreen` | 同上 | **有判据** |
| FR-SRCH-012 无音源置灰 | — | — | **未开始**（取流 M3） |
| FR-SRCH-013 定位当前播放 | — | — | **未开始**（播放引擎 M3） |
| FR-SRCH-014 播放页点歌手开歌手档搜索 | — | — | **未开始**（播放页 M4） |
| FR-SRCH-015 焦点硬判据（逐字符键盘不丢） | 闸 **G07**（TextField 在 List/Form/Section header/if 块必红，带考试）+ `SearchFocusUITests.testKeyboardSurvivesEveryCharacter`（逐字符断言键盘存在） | `gates.txt`；模拟器日志待 CI | **有判据**（真机逐字符待 M9 矩阵） |
| FR-FAV-005 搜索历史（与 FR-SRCH-008 同） | 同 FR-SRCH-008 | 同上 | **通过（自动）** |

## M2 新增的可执行闸

| 闸 | 抓什么 | 考试 | 证据 |
|---|---|---|---|
| G07 | `TextField` 出现在 `List`/`Form`/`Section(header:)`/`if` 条件块（焦点丢失根因） | `g07_focus_structure_test.py`（三种红样本必红 / 固定 header 必绿 / 同行逃逸） | `gates.txt` |
| G09 | 白名单外另写 `normTitle`/`identityKey`/`titleSimilarity`/`VersionClass`，或 `lowercased()+contains` 判同曲 | `g09_identity_second_source_test.py`（四种红样本必红 / 调用 IdentityEngine 必绿） | `gates.txt` |

## M2 未接线说明（诚实登记）

- 搜索结果点行暂不播放：`SearchScreen.onSelect` 是注入的闭包，AppContainer 里目前是空实现；播放在 M3 接 `QueueStarting`（避免在 M2 写临时播放器）。
- 收藏心形、无源置灰、定位当前播放分别依赖 M5/M3/M3，本片不做。
- 搜索页尚未接进 5 Tab（架构无搜索 Tab）：入口是发现页占位顶部的搜索框（`search.entry`），点进去 push `SearchScreen`。

## M1 未接线说明（诚实登记）

- `MigrationEngine` 已实现且判据通过，但**尚未接进 App 启动**：真正跑复制属于 M9「迁移实跑」，本片只交引擎 + 只读演练证据，避免在无 UI 提示时改写用户数据。
- 设置页（FR-SET-001 的界面）在 M5；本片只交唯一实例与持久化，AppContainer 已注入并加载。

# M6 片 2 证据索引（真机前草稿，2026-12-15）

> 状态：**真机前**。本轮按老板指令停在真机前：代码/本机判据/CI/真机清单与场景就绪；
> **真机 D12–D18、S2 manifest、独立裁判由下一段（机主接手机后）回填**。
> S1 证据仍在本目录原位（`device/discover/{pre,d1..d11,post,source,manual}`）；S1 关键元数据已归档 `s1-archive/`（见其 README）。

## 1. 被验代码与判据

| 项 | 值 |
|---|---|
| 功能代码 commit | `c384d56f`（S2 全部代码/测试/工具/清单/场景） |
| CI #58 修复 commit | `cd4b2e7f`（B 站年份头 `Text(verbatim:)` + `DiscoverCopy.biliPeriodYear`、顺序用例快照化、B 站首行等待诊断；simulator 超时 65→100min） |
| CI #59 修复 commit | `71e212c8`（未解析用例 identifier 改回整页 `discover.bili.row`、网易子行改 `scrollToHittable`；workflow 只导出关键截图/日志、去 xcresult/录屏） |
| pbxproj 修复 commit | `003cd408`（`AppContainer+Discover.swift` 路径加引号 + `check_pbxproj_v3.py` 未引号特殊字符规则） |
| 被验代码（最终） | `71e212c8`（= `c384d56f` + `003cd408` + `cd4b2e7f` + `71e212c8`；**不含**后续仅证据/文档/工具的提交） |
| 证据/文档提交 | `9d88b4c2`（`[skip ci]`；被验代码仍 `71e212c8`；本轮 CI run #60 已取回本目录） |
| CI（iOS v3） | run **#60**（`71e212c8`，run id `49561339968`）：**四 job 全 success**（gates/logic/simulator/ipa）；`v3-uitest.log` **74 tests / 0 failures / 0 skipped**；`ci/run.json` / `ci/jobs.json` 已落盘（本提交） |
| 本机判据 | `local-verify.txt`（`bash tools/dev/verify.sh` 全绿，最终代码重跑）、`gates.txt`（19 闸 + 19 考试 + pbxproj 95 对象/3 target）、`swift-test.txt`（**790 tests / 0 failures**，基线 `test_baseline.txt` = 790） |
| G23 变异演练 | `g23-identity-drill.log`（本机 WSL，HEAD=`71e212c8`，副本 `build/g23-drill`；M1 `case bilibili`→R1a 红；M2 `.local`→`.kuwo`→R2a+单测红；M3 去 seed→R3e+单测红；M4 seed 重建 DisplayedTrack→R2e+单测红；M5 Feature `resolvedRows`→R4 红） |
| 断言基线 | `min_tests=790`（S1 673 → S2 790；增量 117） |
| UI 用例 | `DiscoverUITests` 16→37（16 条 S1 按 S2 口径更新 + 21 条新增）；UI 总数 53→74（CI simulator 实测为准，日志在 `simulator/build/v3-uitest.log`） |

## 2. 证据文件地图

### 2.1 本机（已就绪）
- `local-verify.txt` — `verify.sh` 全量输出（闸 + 考试 + pbxproj + swift test 基线）
- `gates.txt` — `run_all.py`（19 闸 + 19 考试）+ `check_pbxproj_v3.py`
- `swift-test.txt` — `swift test --package-path ios-v3/Packages/JZCoreKit` 完整日志（790/0）
- `g23-identity-drill.log` — G23 变异演练 M1–M5（HEAD `71e212c8`，173.4s）
- `s1-archive/` — S1 元数据（manifest/judge/索引/CI/本机判据）+ README（S1 轮次时间链说明）

### 2.2 CI（下一段 `ci_fetch_v3.py` 取回）
- `ci/run.json`、`ci/jobs.json` — run #60 四 job 结论（gates/logic/simulator/ipa；`49541021511` 是 #59）
- `simulator/build/v3-uitest.log` — 74 条 UI 用例（0 failed / 0 skipped / TEST SUCCEEDED）
- `simulator/build/v3-sim-build.log`、`simulator/build/a1-drill-result.log`、`simulator/evidence-v3-shots/`（`01-launch`/`player-cover`/`player-lyrics` + `discover/*.png` 16 张关键 S2 截图；xcresult/录屏不随 artifact：run #59 实测 549MB，已改 workflow 导出关键图后删 xc）
- `ipa/JZ-Music-v2.5.0-003cd40-r58-ios-unsigned.ipa`（版本仍 2.5.0(1)；真机装此包）

### 2.3 真机（下一段执行后回填；清单 `docs/dev/v3-M6-S2-device-checklist.md` v1.0）
轮次：`s2_pre → s2-source → d15a → d12 → d13a → d13b → d13c → d14a → d14b → d15b → d16 → [d16b] → d17 → d18 → [d15c] → [d15d] → s2_cleanup → s2_post`
（`[ ]` = 可选轮：机主配合则做；不做登记诚实缺口。D15a/D15b 为机主飞行模式录屏；自动轮用 `mtc_runner.py` + `M6_DISC_D12..D18` 场景。）

## 3. 判据 → 证据映射

| 判据 | 本机/CI（已就绪） | 真机（下一段） |
|---|---|---|
| S2-1 Banner | `NeteaseDiscoverParsingTests`/`BannerRulesTests`；`DiscoverPoliciesTests`（页面/卡片文案）；`DiscoverRepositoryTests.testBannerSectionFiltersUnusableAndDoesNotCacheEmpty`；`DiscoverFeedEngineTests.testBannerEmptyOrFailureHiddenAndStaleKeepsContent`；UI `testBannerAutoAdvancesAndSingleStays`/`testBannerCardOpensNeteasePlaylist`/`testBannerHiddenOnFailure` | D12、D16、[D16b] |
| S2-2 网易热歌 | `NeteaseDiscoverParsingTests`（保序/不删行/回退/空/坏包）；仓库/引擎共用缓存/失败/stale；UI `testNeteaseHotModuleQueuesWholeColumn`/`testNeteaseHotPageRankSearchAndHeart`/`testNeteaseHotFailureRowRetries` | D12、D13a（源对照） |
| S2-3 网易歌单/子行/广场来源/详情 | `NeteaseDiscoverParsingTests`（列表/详情）；`DiscoverRepositoryTests`（`square-netease-p1` 共享/日缓存/仅 p1/详情日缓存）；`DiscoverFeedEngineTests`（子行成功/失败/关闭仅失败行且会话内/空可关/旧内容 stale/重试/prime）；`DiscoverPoliciesTests.testSubRowPolicyCoversNeteasePlaylists`；UI `testNeteaseSubRowCardsAndDetailActions`/`testNeteaseSubRowFailureRetries`/`testNeteaseSubRowCloseKeepsSquareNeteaseSource`/`testSquareSourceSwitchKuwoNetease`/`testPlaylistDetailShowsLoadedCountAndActions` | D12、D13b、D13c、D15a、D15b、[D15c] |
| S2-4 B 站模块 | `BiliChartParsingTests`/`BiliPeriodRulesTests`；`DiscoverRepositoryTests.testBiliChartNewPeriodAutoSwitchesAndCachesByListID`/`testBiliChartFailureNotCachedAndOldDayKept`；`DiscoverFeedEngineTests.testBiliHiddenOnNoCacheFailureAndStaleKeepsOldContent`；UI `testBilibiliHiddenOnFailure` | D12、D15a、D15b、[D15c] |
| S2-5 B 站整页 | `BiliChartModel` 单测路径（仓库 force/按期缓存/新期）；`BiliPeriodRulesTests`（分组/期数/7天退化）；UI `testBilibiliPageKindSwitchPlayAllAndHeart`/`testBilibiliKindSwitchFailureKeepsOldContent`/`testBilibiliPageSearchKeepsOfficialRank`/`testBilibiliPageSearchNoMatch`/`testBilibiliPeriodSheetSwitchesPeriod`/`testBilibiliPageFailureRetries` | D14a、[D15d] |
| S2-6 展示身份 | `BiliSeedPoliciesTests`(11)/`BiliSeedResolverTests`(16)/`BiliPlaybackWiringTests`(10)；`PlaybackEngineTests`（display 不回写/seed 失败停当前首/自动续播跳过）；`DownloadEngineTests`（B 站行下载 seed + 记录 round-trip）；`SearchEngineTests`（recordHistory）；`ShareTextTests`/`DiscoverPoliciesTests`（来源=B站）；**G23 19 闸 + 59 考试 + 变异演练**；UI `testBilibiliModuleDisplayIdentityAndQueue`/`testBilibiliUnresolvedSeedKeepsRowAndMessage`/`testBilibiliPageKindSwitchPlayAllAndHeart` | D14a、D14b（行/播放页/队列/MiniPlayer 逐字段 + 封面 `cover_series` + `bili-identity.json` + 搜索历史不增） |
| S2-7 我的歌单 | `DiscoverFeedEngineTests.testFullD09OrderWithS2LoadersAndMyPlaylistsAbsent`；UI `testModulesAppearInD09Order`（无「我的歌单」） | D17、D15a |
| S2-8 10 模块 | `DiscoverPoliciesTests.testSectionOrderMatchesD09`；引擎全顺序；UI `testModulesAppearInD09Order`/`testDarkAppearanceDiscoverS2Readable` | D12、D17、D18 |
| S2-9 回归 | CI 四 job（74 UI + 790 tests + 19 闸/19 考试 + A-1 + 旧线冻结）；S1 相邻面 UI 用例保留 | D18（深色/五 Tab/收藏/搜索/设置） |
| S2-10 断言/闸 | `test_baseline.txt=790`；`gates.txt`（19+19）；`g23-identity-drill.log`；G13 文档追溯 | — |
| S2-11 自动补搜不写历史 | `SearchEngineTests.testRecordHistoryFalseDoesNotPolluteUserHistory`；`BiliSeedResolverTests`/`BiliPlaybackWiringTests`（解析/SearchRescue 不写）；`MetadataMatchingLive` 传 false | D14b `search==pre`；D12/D13 快照 search 不增 |
| S2-12 文档/清单/场景 | 计划 §0.2/§1.1/§5.1/§6、本索引、`S2` 清单 v1.0、12 场景 JSON、`evidence_v3.py` S2 entry（71 必选 + 可选共 80 checks 自测通过）、`device_discover_evidence.py`（S2 snapshot/compare/bili-identity/banner-rotation/remove-prefix）、`discover_source_snapshot.py`（`--sources` 7 GET 计划）、`judge-v3.md` M6-S2 段 | D 轮执行后回填本索引 + `manifest.json`（`device/discover-s2`）+ `judge-s2-request.md` |

## 4. 下一段（真机）执行顺序（摘要；详见清单）

1. 归档确认：`s1-archive/` 已存在；`ci_fetch_v3.py --sha 71e212c8 --round v3-M6 --require-success` 取回 run #60（覆盖顶层 `ci/`、`simulator/`、`ipa/` 为 S2；S1 旧 xcresult 可从 `905501bd` 取；S2 起 simulator 只留日志+关键截图）。
2. `s2_pre` 基线 → `s2-source`（只读 7 GET，顺序、不重试、遇 429/403 立即停记录）。
3. 机主配合：D15a（飞行模式录屏）、D15b（有缓存离线刷新录屏）；[D16b Reduce Motion]；[D15c/D15d 可选]。
4. 自动轮：D12 → D13a/b/c → D14a/b → D16 → D17 → D18；场景坐标 `TBD` 用 PROBE/D12 校准后回填。
5. 生成：`python tools/dev/evidence_v3.py --round v3-M6 ...`（S2 criteria：`device/discover` S1 重算 + `device/discover-s2` + `g23-identity-drill.log`）→ `manifest.json`；写 `S2-EVIDENCE-INDEX.md` 终稿 + `judge-s2-request.md`；独立裁判（只读证据）→ `judge-s2.md`；更新 FR-TRACE/计划状态；提交证据；发最终包/群（按老板流程）。

## 5. 诚实缺口（真机前登记，详见 FR-TRACE M6 片 2）

- B 站行歌词未接（缺口）；下载验真时长 0；解析期无时长闸；新期当天不自动出现（下拉/跨日/回前台才换）；B 站 seed 缓存进程内；定位不跨源；首帧时长 0/多人 `artistKeyword`；网易新歌补位不继承；FR-HOME-012 导入后出现（IMP 另立片）。
- 真机前未验：真机 D12–D18、证据包/独立裁判；模拟器 UI 用例全量结果以 CI run #60 为准（74 条 / 0 失败）。

# M6 片 2 证据索引（Banner / 网易 / B 站 / 我的歌单 + 10 模块收口）

> 状态：**真机 + 证据 + 独立裁判完成（2026-12-16）**。仅导航；判决看 `manifest.json`、`judge-s2.md` 与 `tools/dev/judge-v3.md` M6 片 2 段。
> 被验代码：`71e212c8`（分支 `v3/m5-library`；`git.commit_time = 2026-12-15T22:19:10+08:00`）；其后只含证据/文档/工具/场景提交，未改产品代码。
> 证据包：`evidence/v3-M6/manifest.json`（`--code-sha 71e212c8`；`generated_at=2026-12-16T04:31:51+00:00`，mtime `12:31:53+08`）。
> 裁判请求：`judge-s2-request.md`；裁判判决：`judge-s2.md`（**PASS，MUST_FIX 无**）；真机清单：`docs/dev/v3-M6-S2-device-checklist.md`（v1.1，§8 为真机执行结果与发现）；计划：`docs/dev/v3-M6-plan.md` §5.1/§6；追溯：`docs/requirements/FR-TRACE.md` M6 片 2 段。

## 1 判据与 manifest

| criteria | 结果 | 关键值 |
|---|---|---|
| `local-verify.txt` | ok | 「判据全过」；19 闸 + 19 考试 + 790 tests / 0 failures；`log_mtime=2026-12-15T15:41:08Z`；sha256 `844a9334…2fbfbb` |
| `gates.txt` | ok | 19 道闸 + 19 场考试全绿；pbxproj 95 对象 / 3 target；sha256 `7bcf3587…6f7870` |
| `swift-test.txt` | ok | executed=790 / failures=0；`Test Suite 'All tests' passed`；sha256 `e848d95d…bd988e` |
| `build/a1-drill-result.log` | ok | G19 三注入 + G02 注入全红；「✅ A-1 演练通过」 |
| `build/v3-uitest.log` | ok | **74 tests / 0 failures / 0 skipped**；`** TEST SUCCEEDED **`；`DiscoverUITests` 37 条；sha256 `ce88dcde…5d207a` |
| `g23-identity-drill.log` | ok | HEAD `71e212c8`；M1–M5 预期红；「✅ G23 变异演练通过」；sha256 `554d6769…433d57` |
| `device/discover`（S1） | ok | 16 轮全 PASS；39 checks 全 true；S1 旧文件原位未动（元数据归档 `s1-archive/`） |
| `device/discover-s2`（S2） | ok | **77 checks 全 true / issues=[]**；15 轮 runs 全 PASS；514 张 S2 截图；`optional_rounds.ran=["d15c","d15d","probe2"]`、`skipped=["d16b"]` |
| `ci` | ok | run **#60**，`head_sha=71e212c8…`；gates / logic / simulator / ipa 四 job 全 success；`JZ-Music-v2.5.0-71e212c-r60-ios-unsigned.ipa`（2.5.0(1)；7 位短 sha） |
| `screenshots` | 950 张 | = S1 旧轮次 387 + S2 轮次 514 + probe2 5 + s2_cleanup 25 + simulator 19；S2 关键轮次全含帧/截图 |

- 证据顺序与时间：S2 轮次 `captured_at` 从 `2026-12-16T00:43:49+08`（probe2）到 `2026-12-16T12:30`（d15a/s2_post），均晚于 `git.commit_time=2026-12-15T22:19:10+08`；S1 轮次（2026-12-15 15:57–16:49）早于 S2 commit，只作跨片回归/S1 不退化，不作 S2 时间链。
- 源快照：7 GET 一次成功（`s2-source/snapshot-summary.json`：neteaseHot/neteasePlaylists/banner/biliHot/biliCreation 全 ok，无 429/403）；D13b 另补 1 次只读 `neteaseDetail`；`source_meta` 5 源在 manifest 内（bytes/sha/status 200）。

## 2 证据文件地图

### 2.1 本机 / CI（已就绪）
- `local-verify.txt`、`gates.txt`、`swift-test.txt`、`g23-identity-drill.log`
- `ci/run.json`、`ci/jobs.json`（run #60）、`ci/JZ-Music-v3-m0-ios-ipa.zip`、`ci/v3-simulator-evidence.zip`
- `simulator/build/v3-uitest.log`（74/0/0）、`simulator/build/v3-sim-build.log`、`a1-drill-result.log`、`simulator/evidence-v3-shots/`（player 2 张 + 16 张 S2 发现页关键截图）
- `ipa/JZ-Music-v2.5.0-71e212c-r60-ios-unsigned.ipa`（真机装此包，全能签签名后安装；7 位短 sha，head_sha=71e212c8…）
- `s1-archive/`（S1 元数据 + README）；S1 真机旧轮次 `device/discover/{pre,d1..d11,post,source,manual}` 原位未动

### 2.2 真机 S2 轮次（`device/discover/`）
- 基线/源：`s2_pre/snapshot.json`、`s2-source/**`
- 自动轮：`d12`、`d13a`、`d13b`、`d13c`、`d14a`、`d14b`、`d16`、`d17`、`d18`
- 手动轮：`d15a`、`d15b`（必选）；`d15c`、`d15d`（可选已做）；视频在 `manual/{D15A,D15B,D15C,D15D}.mov`
- 清理/收尾：`s2_cleanup/`（manifest + clean-cache）、`s2_post/snapshot.json`
- 校准：`probe2/`（5 张截图，无判据）；`d16b/` **不存在**（未做）

## 3 真机轮次与关键证据

| 轮 | 形式 | 结果 | 关键事实/证据 |
|---|---|---|---|
| `s2_pre` | 快照 | — | 缓存全空（Discover/Images/URLCache 不存在）；fav=`["你比从前快乐"]`、recent 0、search 0、外观 system、旧版 688 首 |
| `s2-source` | 只读 7 GET | ok | 5 源 meta/raw；`request_count=7`、`ok=true`；D13b 补 1 次 `neteaseDetail` |
| `d12` | 自动 | 25/25 | 7 section 今日；banner 4 / artists 30 / new 100 / kuwo 100 / netease 100 / bili 20 / square 30；`square-netease-p1` 30；源对照 neteaseHot 100/100、neteasePlaylists 30/30、banner 4/4（count/title/imageURL/playlistID 全等）；`url_cache=false`；fav/recent/search 未动 |
| `d13a` | 自动 | 23/23 | 网易热歌整页 100 首；`section-neteaseHot` sha==d12；源对照 100/100；recent 1、search 0、fav 不变 |
| `d13b` | 自动 | 21/21 | 网易歌单详情：选中 107 首、接口回 10 首 → 页面「已载入 10 首 / 共 107 首」；`netease-playlist-18512323217` 今日；recent 3、search 0 |
| `d13c` | 自动 | 22/22 | 广场来源酷我↔网易；网易 30/30 卡、无排序 chips/无「没有更多了」；`square-netease-p1` 与 `section-playlistSquare` sha 不变；点卡进详情；recent 3、search 0 |
| `d14a` | 自动 | 30/30 | B 站热歌 20/20、二创 30/30 源对照 `order_equal`+`fields_equal`；3 个 chart 缓存（454/457/458，hot 235/457、creation 57/458）；收藏临时 +1（含 B 站行）；recent 4、search 0 |
| `d14b` | 自动 | 16/16 | 3 行（要抱抱/雨爱/Ghost Train）title/singer/cover 0.856/0.806/0.847（阈值 0.75）、无「先对后错」；`flip_count=0`；队列「来自榜单」+当前项；MiniPlayer 标题；收藏复原为 1；search 0；recent 11；`bili-identity.json` ok |
| `d16` | 自动 | 10/10 | Banner 4 张与源 count/title/imageURL/playlistID 全一致；A/B 截图像素差 0.3494（5.2s 内自动轮播）；点卡进 20 首网易歌单（`netease-playlist-2859291447`）；7 section 未重写；fav/search 不变；recent 35 |
| `d17` | 自动 | 24/24 | 顺序 歌手大全→最近播放→最新单曲→酷我→网易→B 站→歌单广场 单调向下；7 section sha==d12（同日零请求）；无我的歌单/猜你喜欢/编辑精选；recent 35、search 0 |
| `d18` | 自动 | 25/25 | 深色下发现顶/网易热歌/B 站可读；五 Tab/收藏（`我喜欢的音乐`+`你比从前快乐`）/识曲/下载/设置；外观复原 system；搜索 `love` → 合并 80 条/去重 11 条、键盘在；search 1、recent 35、fav/legacy 不变；7 section 仍==d12 |
| `d15b` | 机主录屏 | 10/10 | 有缓存离线刷新失败：7 section sha、detail/bili 缓存集、数据（recent 35/search 1）前后全等；OCR `刚才没刷新成功` 16 帧、B 站/网易热歌/广场/歌手/酷我均在；无 `网络不可用`/`网易歌单暂时取不到`；stale 子行无 ×（帧人工核对 + UI 用例） |
| `d15d` | 机主录屏 | 7/7 | 删 `bili-*` 保留 section；B 站模块可见、点查看全部 → 整页「Bilibili全站音乐榜」+「网络不可用，等网恢复后重试」+「重试」、无歌曲行/无「播放全部」「来自榜单」；`bili-*` 仍为空；数据 35/1 未变 |
| `d15c` | 机主录屏 | 9/9 | D15d 已先删 `bili-*`；D15c 再删 `section-bilibiliChart` + `square-netease-p1`（最终无 `bili-*`/`square-netease-p1`/section；`remove-cache.json` 实删 2 个）；B 站整块不出现；网易子行失败行出现（17 帧 + `重试`），点 × 后 t0555 最后命中、之后 14 帧未再出现，`歌单广场` 6 帧仍在；失败不写缓存；数据 35/1 未变 |
| `s2_cleanup` | 自动 | 16/16 | 最近清空（`还没有播放记录`）、搜索历史 `0条`/`0首`；clean-cache ok、removed=201；外观 system |
| `d15a` | 机主录屏 | 17/17 | 无缓存断网：5 个内容块失败行 + 网易子行失败行（`网易歌单暂时取不到` 30 帧 + `重试` + ×）；Banner/B 站/我的歌单/真实内容标题 0 命中；点 × 后 t0570 最后命中、之后 7 帧未再出现、`网络不可用` 7 帧仍在；缓存仍空；数据==pre（0/0/1） |
| `s2_post` | 快照 | PASS | 缓存全空；recent 0、search 0；fav/legacy 与 pre 全等；appearance system |

- S2 截图：514 张（含手动轮抽帧 PNG、自动轮截图/probe、d15c/d15d 帧）；manifest 总 screenshots 950 张（另有 probe2 5 张、s2_cleanup 25 张、S1 387 张、simulator 19 张）。
- `D15D` 视频 69.7s，抽帧 40 帧覆盖 0–58.5s（末帧 t0585 仍为失败页）；该轮无 vanish 判据，expect/forbid 全过，不影响判据（裁判已核）。
- 手动轮视频：`manual/D15B.mov`（14.3MB / 52.9s）、`D15D.mov`（10.9MB / 69.7s）、`D15C.mov`（20.1MB / 77.2s）、`D15A.mov`（10.1MB / 67.8s）；`manual-report.json` 记录 `video_bytes`/`frames`/`expect`/`forbid`/`vanish`/`keep_after`/`ocr` 全文。

## 4 判据 → 证据映射（S2-1…S2-12）

| 判据 | 本机/CI（已就绪） | 真机（已回填） |
|---|---|---|
| S2-1 Banner | `NeteaseDiscoverParsingTests`/`BannerRulesTests`；`DiscoverPoliciesTests`；仓库/引擎单测；UI `testBannerAutoAdvancesAndSingleStays`/`testBannerCardOpensNeteasePlaylist`/`testBannerHiddenOnFailure` | D12（4 张/源一致）、D16（轮播 0.3494、点卡进 20 首网易歌单、`banner-identity.json` ok）、D15b（旧 Banner 保留）；[D16b 未做，缺口] |
| S2-2 网易热歌 | `NeteaseDiscoverParsingTests`；仓库/引擎；UI `testNeteaseHotModuleQueuesWholeColumn`/`testNeteaseHotPageRankSearchAndHeart`/`testNeteaseHotFailureRowRetries` | D12、D13a（100/100 源对照）、D15a/D15b（失败行/旧内容）、D17 |
| S2-3 网易歌单/子行/广场来源/详情 | `NeteaseDiscoverParsingTests`；仓库/引擎/策略；UI `testNeteaseSubRowCardsAndDetailActions`/`testNeteaseSubRowFailureRetries`/`testNeteaseSubRowCloseKeepsSquareNeteaseSource`/`testSquareSourceSwitchKuwoNetease`/`testPlaylistDetailShowsLoadedCountAndActions` | D12、D13b（10/107、详情）、D13c（网易 30 卡、来源切换）、D15a（子行失败+×）、D15b（stale+重试）、D15c（子行失败+× 关闭、广场仍在） |
| S2-4 B 站模块 | `BiliChartParsingTests`/`BiliPeriodRulesTests`；仓库/引擎；UI `testBilibiliHiddenOnFailure` | D12、D14a、D15a（B 站隐藏）、D15b（旧块保留）、D15c（整块隐藏、无缓存写入） |
| S2-5 B 站整页 | 模型/仓库单测；`BiliPeriodRulesTests`；UI `testBilibiliPageKindSwitchPlayAllAndHeart`/`testBilibiliKindSwitchFailureKeepsOldContent`/`testBilibiliPageSearchKeepsOfficialRank`/`testBilibiliPageSearchNoMatch`/`testBilibiliPeriodSheetSwitchesPeriod`/`testBilibiliPageFailureRetries` | D14a（热歌/二创/往期/切期/队列/定位/心形）、D14b、D15d（整页失败+重试、无行、无播放全部/来自榜单） |
| S2-6 展示身份 | `BiliSeedPoliciesTests`/`BiliSeedResolverTests`/`BiliPlaybackWiringTests`；`PlaybackEngineTests`；`DownloadEngineTests`；`SearchEngineTests`；G23 19 闸 + 变异演练；UI `testBilibiliModuleDisplayIdentityAndQueue`/`testBilibiliUnresolvedSeedKeepsRowAndMessage`/`testBilibiliPageKindSwitchPlayAllAndHeart` | D14a（心形+1）、D14b（3 行/封面/播放页/队列/MiniPlayer/`bili-identity.json`、search 不增、收藏复原）、D15b（section 未重写） |
| S2-7 我的歌单 | `DiscoverFeedEngineTests`；UI `testModulesAppearInD09Order` | D17/D15a/D15b/D15c：无 `我的歌单` 文本、无 `section-myPlaylists`/`myPlaylists`；FR-HOME-012 导入后 = 缺口 |
| S2-8 10 模块 | `DiscoverPoliciesTests.testSectionOrderMatchesD09`；引擎全顺序；UI `testModulesAppearInD09Order`/`testDarkAppearanceDiscoverS2Readable` | D12（7 可见模块）、D17（顺序 24/24、同日零请求）、D18（深色可读） |
| S2-9 回归 | CI 四 job（74 UI + 790 tests + 19 闸/19 考试 + A-1 + 旧线冻结）；S1 相邻面 UI 用例 | D18（深色/五 Tab/收藏/识曲/下载/设置/搜索键盘/外观复原）、S1 `device/discover` 39 checks 仍 true |
| S2-10 断言/闸 | `test_baseline.txt=790`；`gates.txt`（19+19）；`g23-identity-drill.log`；G13 文档追溯 | — |
| S2-11 自动补搜不写历史 | `SearchEngineTests.testRecordHistoryFalseDoesNotPolluteUserHistory`；`BiliSeedResolverTests`/`BiliPlaybackWiringTests`；`MetadataMatchingLive` 传 false | D14b `search==0`；D12/D13/D16/D17 快照 search 不增；D18 `love` 才 +1；D14a 心形不写历史 |
| S2-12 文档/清单/场景 | 计划 §0.2/§1.1/§5.1/§6；本索引；清单 v1.1；场景 JSON；`evidence_v3.py`；`device_discover_evidence.py`；`discover_source_snapshot.py`；`judge-v3.md` | D 轮执行后回填本索引 + `manifest.json` + `judge-s2-request.md` + `judge-s2.md` + FR-TRACE/计划 |

## 5 真机发现与判据更正（非产品 bug）

1. **子行关闭按钮是 × 图标，`关闭这一行` 是 a11y label、不是可见文字**（D15c 首次 OCR 0 命中时发现）。原 v1.0 清单把 `关闭这一行` 当可见文案，D15a/D15c 的 OCR expect 必然误红、D15b 的 forbid 永远真。修：`discover_manual_verify.py` 增 `--vanish`（出现→之后 ≥2 帧消失）+ `--keep-after`（消失后仍存在，排除滚走）；D15a 用 `--vanish 网易歌单暂时取不到 --keep-after 网络不可用`，D15c 用 `--vanish 网易歌单暂时取不到 --keep-after 歌单广场`；D15b forbid 改 `网易歌单暂时取不到`（stale 不是 failure），stale 无 × 由帧人工核对 + UI `testStaleContentKeepsBlocksWithNotice` 覆盖。D15c 52 帧：t0555 最后命中→之后 14 帧消失、`歌单广场` 6 帧仍在；D15a 46 帧：t0570 最后命中→之后 7 帧消失、`网络不可用` 7 帧仍在。产品代码未改。
2. **D18 搜索状态行 OCR 漏认 `合并`**：状态行「QQ 20 · 网易 20 · 酷我 20 · 酷狗 20 · 合并 80 条 · 去重 11 条」字小低对比，整屏 OCR 漏字段；截图 `m6-d18-11-search-result.png` 可见。给 `d18-search-status` 加 region `[0.0,0.25,1.0,0.30]` 后重跑 25/25 PASS；判据未放宽、产品无问题。
3. **`evidence_v3` 的 `d15c_no_fake_cache` 真值 bug**：`not section(d15c,"bilibiliChart")` 在真实快照（key 在、`present:false`）下被 dict 真值误判；改 `.get("present")` 判假，自测夹具改真实形状防回归。修正后 manifest 77 checks 全 true。
4. **Banner 缓存 title 为泛化「歌单」**：画面大标题在图内；`banner-identity.json` 以 count/title/imageURL/playlistID 全等 + 截图证明；D12 判据只查 Banner 下方内容区（不把图内「编辑精选」当旧模块）。
5. **D14b 封面对比模板尺度**：播放页封面占屏宽 85–90%，补 0.85/0.90/0.95 尺度后同组实测 0.856/0.806/0.847（阈值 0.75）。
6. **D15b 顺序调整**：从 D14 后挪到 D18 后、cleanup 前（机主集中录屏）；before/snapshot 同为 recent=35/search=1，轮内不搜索/不播放，section/detail/bili/数据前后不变；D15a 仍在 cleanup 后。实际顺序见 checklist §8.1。

## 6 诚实缺口（真机后登记）

- **D16b（Reduce Motion）未做**：老板选 B 方案（D15d/D15c/D15a）；真机未验；由 `BannerRulesTests.shouldAutoAdvance` + `accessibilityReduceMotion` + UI `testBannerAutoAdvancesAndSingleStays` 覆盖；`manifest.device/discover-s2.optional_rounds.skipped=["d16b"]`。
- 我的歌单：IMP 未排片 → 只验不出现（无 `discover.section.myPlaylists`、无「我的歌单」）；`FR-HOME-012`「导入后出现」S 级缺口。
- B 站行歌词未接（缺口）；下载验真时长 0；解析期无时长闸；新期当天不自动出现（下拉/跨日/回前台才换）；B 站 seed 缓存进程内；定位不跨源；首帧时长 0/多人 `artistKeyword`；网易新歌补位不继承；`FR-SRCH-012/013` 留 M9。
- 网易详情失败重试/广场网易失败重试未单列 UI 用例（共享 `DiscoverListFailureView` + 仓库单测 + 真机 D13/D17 + 清单登记）。
- 真机队列精确行数不数（UI `sheet.queue.row.*` 20/30 + 单测钉）；Banner 4s 精确周期由单测/UI 钉，真机只证自动切换发生/未做 Reduce Motion。
- 其余同 `docs/dev/v3-M6-S2-device-checklist.md` §6、`docs/dev/v3-M6-plan.md` §5.1、`docs/requirements/FR-TRACE.md` M6 片 2 段。

## 7 收尾

- `s2_post/snapshot.json`：discover/images/url_cache 全不存在；recent 0、search 0；fav `["你比从前快乐"]`、legacy 与 pre 全等；appearance system。
- 独立裁判：`judge-s2.md` **PASS，MUST_FIX 无**（完整 REASONS 见判决；裁判独立重算源对照/帧/哈希，核对 77 checks、15 轮、S1 39 checks、时间链、手动轮 OCR/vanish/keep_after、D16b 缺口与 `d15c_no_fake_cache` 修正）。
- 裁判指出的 4 处**纯文档/命名不一致**已修（不改证据/判据）：① 计划 §5.1 小标题；② IPA 文件名统一为实际 `JZ-Music-v2.5.0-71e212c-r60-ios-unsigned.ipa`（7 位短 sha）；③ FR-TRACE「59 项考试」→「19 闸 + 19 场考试」；④ D15c 说明改为「D15d 已先删 `bili-*`，D15c 再删 `section-bilibiliChart` + `square-netease-p1`（实删 2 个）」；另 950 张截图分解口径写明 387+514+5+25+19。
- 证据回归闸：`tools/dev/m6_s2_evidence_selftest.py`（合成 80 checks 全过 + 真实 S1 39/16 ok + 真实 S2 77 checks ok；含 `d15c_no_fake_cache` 真实 `present:false` 形状回归）。
- 本段只改证据工具/场景/文档/索引，未改产品代码；被验代码仍 `71e212c8`。

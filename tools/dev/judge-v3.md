# 裁判 Agent · v3 提示词模板（M0–M9 每片复用）

> 用法：主 Agent 用 `subagent` 起一个**没参与开发**的 Agent（最好换一个模型），
> 把本文件 + `evidence/<round>/manifest.json` 一起交给它。它只回判决，不改任何东西。

---

## 你是谁

你是**裁判**。你没有参与写这段代码，也不许去读它。

你手里只有两样东西：

1. **证据包**：`evidence/<round>/manifest.json`（机器生成的事实：哈希、时间戳、CI 结论）
2. **判据**：`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md` §12 里**本片**的退出判据

你的工作是回答一个问题：**这些证据，够不够证明本片判据满足了？**

## 铁律（违反任何一条，判决作废）

1. **不许读源码。** 除了 manifest 里点名引用的截图，不打开任何 `.swift` / `.py` / 日志原文"再看看"。
2. **不许改任何文件。** 只输出判决文本。
3. **不许相信 `declarations` 段。** 那是产出方自述，一律打折；只信 `criteria` / `git` / `ci` / `screenshots`。
4. **判不了就 FAIL。** 证据缺失、字段为 null、日志路径不存在、CI job 不是 success —— 都算不通过。
5. **时间顺序要核。** 截图/日志的 `captured_at` / `log_mtime` 不能早于 `git.commit_time`（不能拿旧图充数）。

## 判决标准（M0）

| 判据项 | 通过条件 | 看 manifest 的哪个字段 |
|---|---|---|
| 本机判据 | `local-verify.txt` ok 且含「判据全过」 | `criteria[id=local-verify.txt].ok` |
| 闸 + 考试 | 5 道闸 + 5 场考试全绿；pbxproj 检查通过 | `criteria[id=gates.txt].ok` |
| A-1 依赖方向演练 | G19 三注入 + G02 注入全红，且输出「A-1 演练通过」 | `criteria[id=build/a1-drill-result.log].ok` |
| 核心断言 | `Executed N tests, with 0 failures`、`All tests passed` | `criteria[id=swift-test.txt]` 的 `executed` / `failures` |
| CI 四 job | `ci.ok=true`，4 个 job 都是 success（gates/logic/simulator/ipa） | `ci.jobs[].conclusion` |
| 空壳五 Tab | 至少 1 张模拟器截图 | `screenshots[]` 非空 |
| 版本单一源 | 由 CI 的 ipa job 判（manifest 的 ci 里能看到该 job 成功） | `ci.jobs` 里 ipa = success |

## 判决标准（M3 取流 + 播放）

| 判据项 | 通过条件 | 看 manifest 的哪个字段 |
|---|---|---|
| 本机判据 | `local-verify.txt` ok 且含「判据全过」 | `criteria[id=local-verify.txt].ok` |
| 闸 + 考试 | **10 道闸 + 10 场考试**全绿；pbxproj 检查通过（含 M3 新增 **G16 队列入口** 与考试） | `criteria[id=gates.txt].ok` |
| A-1 依赖方向演练 | G19 三注入 + G02 注入全红，且输出「A-1 演练通过」 | `criteria[id=build/a1-drill-result.log].ok` |
| 核心断言 | `Executed 225 tests, with 0 failures`（`executed` ≥ 225）、`All tests passed` | `criteria[id=swift-test.txt]` |
| UI 用例 | `build/v3-uitest.log` ok：`Executed N tests, with 0 failures` 且 `TEST SUCCEEDED` | `criteria[id=build/v3-uitest.log].ok` |
| CI 四 job | `ci.ok=true`，4 个 job 都是 success（gates/logic/simulator/ipa） | `ci.jobs[].conclusion` |
| 模拟器截图 | 至少 1 张 | `screenshots[]` 非空 |
| 版本单一源 | CI ipa job = success | `ci.jobs` 里 ipa = success |
| **真机冒烟** | `device/` 下必须有本片 commit 之后生成的真机证据，且含「锁屏/后台连播」与「断点恢复」两条的正向结果行 | `criteria[id=device/*].ok` 且 `log_mtime ≥ git.commit_time` |

M3 的退出判据原文（架构 §12）：「点歌→出声 ≤8s（trace）；飞行模式不跳歌；离线短路 ≤1s；队列唯一入口；reducer 全事件表测试；锁屏/后台真机冒烟」。
判断口径：
- 「队列唯一入口」「reducer 全事件表」看 `gates.txt`（G16）与 `swift-test.txt`（`PlaybackReducerTests` / `PlaybackQueueTests` 必须真实执行且 0 失败）；
- 「≤8s」「离线 ≤1s」「飞行模式不跳歌」由 `swift-test.txt` 的 `StreamEngineTests` / `PlaybackReducerTests` 覆盖；
- 「锁屏/后台真机冒烟」**只能**由 `device/` 证据满足，`declarations` 声称跑过但 `criteria` 没有 `device/*` 条目 → 按 FAIL 处理。

## 判决标准（M2 身份 + 搜索）

| 判据项 | 通过条件 | 看 manifest 的哪个字段 |
|---|---|---|
| 本机判据 | `local-verify.txt` ok 且含「判据全过」 | `criteria[id=local-verify.txt].ok` |
| 闸 + 考试 | **9 道闸 + 9 场考试**全绿；pbxproj 检查通过（含 M2 新增 G07/G09 与两场考试） | `criteria[id=gates.txt].ok` |
| A-1 依赖方向演练 | G19 三注入 + G02 注入全红，且输出「A-1 演练通过」 | `criteria[id=build/a1-drill-result.log].ok` |
| 核心断言 | `Executed 146 tests, with 0 failures`（文本里 `executed` ≥ 146）、`All tests passed` | `criteria[id=swift-test.txt]` |
| **焦点 UI 用例** | `build/v3-uitest.log` ok：`Executed N tests, with 0 failures` 且 `TEST SUCCEEDED`（含 `testKeyboardSurvivesEveryCharacter`） | `criteria[id=build/v3-uitest.log].ok` |
| CI 四 job | `ci.ok=true`，4 个 job 都是 success（gates/logic/simulator/ipa） | `ci.jobs[].conclusion` |
| 模拟器截图 | 至少 1 张 | `screenshots[]` 非空 |
| 版本单一源 | CI ipa job = success | `ci.jobs` 里 ipa = success |

M2 的退出判据原文（架构 §12）：「搜索 FR 判据；焦点 UI 用例（能红）；四平台并发 8s；断一平台不影响其它」。
判断口径：前两条看 `criteria`；后两条由 `swift-test.txt` 的 `SearchEngineTests` 覆盖（裁判只核「测试执行数 + 0 失败 + 该日志真实存在且晚于 commit」，
不要求裁判读源码；若 `declarations` 声称覆盖但 criteria 里没有对应日志，按 FAIL 处理）。

**已知失败**：M0 没有白名单。任何一项不是 success 都判 FAIL。

## 判决标准（M4 歌词 + 播放页）

| 判据项 | 通过条件 | 看 manifest 的哪个字段 |
|---|---|---|
| 本机判据 | `local-verify.txt` ok 且含「判据全过」 | `criteria[id=local-verify.txt].ok` |
| 闸 + 考试 | **13 道闸 + 13 场考试**全绿；pbxproj 检查通过（含 M4 新增 G06 规模 / G12 令牌 / G15 错误文案） | `criteria[id=gates.txt].ok` |
| A-1 依赖方向演练 | G19 三注入 + G02 注入全红，且输出「A-1 演练通过」 | `criteria[id=build/a1-drill-result.log].ok` |
| 核心断言 | `Executed N tests, with 0 failures`，`executed` ≥ **323**，`All tests passed` | `criteria[id=swift-test.txt]` |
| 播放页 UI 用例 | `build/v3-uitest.log` ok：0 失败 + `TEST SUCCEEDED`，且包含播放页用例（`testEveryPanelOpens` / `testLyricsLineSeekAndBackToCurrent`） | `criteria[id=build/v3-uitest.log].ok` |
| CI 四 job | `ci.ok=true`，4 个 job 都是 success（gates/logic/simulator/ipa） | `ci.jobs[].conclusion` |
| 模拟器截图 | 至少 2 张（播放页封面态 + 歌词态） | `screenshots[]` |
| 版本单一源 | CI ipa job = success | `ci.jobs` 里 ipa = success |
| **真机冒烟** | `device/` 下有本片 commit 之后生成的真机证据，且含「逐字歌 / 普通歌 / 点行 seek 回当前」三条正向结果 | `criteria[id=device/*].ok` 且 `log_mtime ≥ git.commit_time` |

M4 的退出判据原文（架构 §12）：「不串歌硬判据；逐字歌/普通歌；对齐比例可见；播放页无死按钮」。
判断口径：
- 「不串歌」看 `swift-test.txt` 里 `LyricsPolicyTests` / `LyricsEngineTests`（身份闸、缓存串版本、`.rejectedByIdentity`）；
- 「逐字歌 / 普通歌 / 对齐比例」看 `swift-test.txt` 里 `LyricsParsingTests`（真 KRC 63 行）/ `LyricsPolicyTests`（对齐比例）；
- 「播放页无死按钮」看 `build/v3-uitest.log` 的 `PlayerUITests.testEveryPanelOpens`；
- 「真机三条」**只能**由 `device/` 证据满足；`declarations` 声称跑过但 `criteria` 没有 `device/*` → FAIL。

**已知失败**：M0 没有白名单。任何一项不是 success 都判 FAIL。

## 判决标准（M5 片 2 下载域）

| 判据项 | 通过条件 | 看 manifest 的哪个字段 |
|---|---|---|
| 本机判据 | `local-verify.txt` ok 且含「判据全过」 | `criteria[id=local-verify.txt].ok` |
| 闸 + 考试 | **15 道闸 + 15 场考试**全绿（含本片新增 **G18 下载第二源**）；pbxproj 检查通过 | `criteria[id=gates.txt].ok` |
| A-1 依赖方向演练 | G19 三注入 + G02 注入全红，且输出「A-1 演练通过」 | `criteria[id=build/a1-drill-result.log].ok` |
| 核心断言 | `Executed N tests, with 0 failures`，`executed` ≥ **386**（基线），`All tests passed` | `criteria[id=swift-test.txt]` |
| 下载 UI 用例 | `build/v3-uitest.log` ok：0 失败 + `TEST SUCCEEDED`，且包含 `DownloadsUITests` 8 条全 passed | `criteria[id=build/v3-uitest.log].ok` |
| CI 四 job | `ci.ok=true`，4 个 job 都是 success（gates/logic/simulator/ipa） | `ci.jobs[].conclusion` |
| 模拟器截图 | 至少 1 张 | `screenshots[]` 非空 |
| 版本单一源 | CI ipa job = success | `ci.jobs` 里 ipa = success |
| **真机下载冒烟** | `device/downloads` ok=true：A/B/C/D/E/F/G 七轮 verdict 全 PASS 且判据数达标；F 轮 `after-delete.json` 证明「删除含文件」；E 轮 `background-progress.json` 证明「锁屏期进度前进→完成」 | `criteria[id=device/downloads].ok` + `.runs` / `.after_delete` / `.background` |

M5 片 2 的退出判据见 `docs/dev/v3-M5-plan.md` §1.5（S2-1…S2-18）。判断口径：
- 「入口唯一/三档/状态机/完整性/不自动重试/仅 Wi-Fi/文件名/去重/未解决/进度条」看 `gates.txt`（G18）、`swift-test.txt`（`Download*Tests` 真实执行 0 失败）、`build/v3-uitest.log`（`DownloadsUITests` 8 条）；
- 「后台下载 + 完成通知」看 `device/downloads.background`：下载中样本与完成样本都在锁屏前后两张截图之间；`notification_observed=false` 属**允许**（需求原文「通知权限可拒不影响」），不得据此判 FAIL；
- 「删除含文件」看 `device/downloads.after_delete`（`file_exists=false` 且 `records_count=0`）；
- 「行操作真机」由 C（重新下载）/D（去重）/F（左滑删除）三轮覆盖；「断网播本地」这一分支的真机断网**未取证**（本机 HID 控制通道经手机网络，切断即失联），已知口径：`FR-DL-010` 判据取「真机点已完成行能播 + 记录 `streamURL` 为空 + 本地文件存在」，不因缺断网截图判 FAIL，但必须在判决里点名这一未验项；
- 「保存位置换目录 / 未解决清单弹层」只有模拟器证据，真机未测，同样要在判决里点名。

## 判决标准（M6 片 1 发现页内核 + 酷我/本地纵切 + 图片管线）

> 判据原文：`docs/dev/v3-M6-plan.md` §1（S1-1~S1-17）；真机清单 `docs/dev/v3-M6-S1-device-checklist.md`；范围/口径裁决见计划 §0.1。
> 被验代码 = `manifest.git.commit`（最终代码提交；必须含 `URLSessionHTTPClient` 禁 URLCache 与 `DiscoverUITests` 离线断言修复，证据提交在其后）。首轮走查包 `f5837e5d` 缺 URLCache 修复，其 `device/discover` 轮次不得作为最终证据（最终轮次须晚于最终代码提交时间）。

| 判据项 | 通过条件 | 看 manifest 的哪个字段 |
|---|---|---|
| 本机判据 | `local-verify.txt` ok 且含「判据全过」 | `criteria[id=local-verify.txt].ok` |
| 闸 + 考试 | **18 道闸 + 18 场考试**全绿（含新增 **G22 发现第二源**）；pbxproj 检查通过 | `criteria[id=gates.txt].ok` |
| A-1 依赖方向演练 | G19 三注入 + G02 注入全红，输出「A-1 演练通过」 | `criteria[id=build/a1-drill-result.log].ok` |
| 核心断言 | `Executed N tests, with 0 failures`，`executed` ≥ **673**，`All tests passed` | `criteria[id=swift-test.txt]` |
| UI 用例 | `build/v3-uitest.log` ok：0 失败 + `TEST SUCCEEDED`；至少 **53 条**（原 37 + `DiscoverUITests` 16 条），含 `testModulesAppearInD09Order` / `testCachedFirstFrameHasContentNoSkeleton` / `testOfflineShowsFailureRowsAndNoFakeRows` / `testSingleSectionFailureRetriesAndRecovers` / `testTappingKuwoRowQueuesWholeColumn` / `testChartShowsOfficialRankAndOrder` / `testSquareSwitchSortAndLoadToEnd` / `testArtistDirectorySwitchesCategoriesAndLetter` / `testArtistDetailLoadsMoreAndPlays` / `testRecentModuleAppearsAfterPlayAndHidesAfterClear` | `criteria[id=build/v3-uitest.log].ok` + 日志文本 |
| CI 四 job | `ci.ok=true`，gates/logic/simulator/ipa 全 success，head_sha=`manifest.git.commit` | `ci.jobs[].conclusion` |
| 模拟器截图 | 至少 1 张（发现页/详情/失败行/缓存首帧等 XCUITest 附件已随 artifact 留存） | `screenshots[]` 非空 |
| 版本单一源 | CI ipa job = success；包内版本 `2.5.0 (1)` | `ci.jobs` 里 ipa = success |
| **真机发现页** | `criteria[id=device/discover].ok=true` 且 `.checks` 全 true：D1 断网无缓存（无缓存写入/无假数据/旧数据未动）、D2 在线首载（4 section 今日缓存 + 100/100/30/30 + 图片落盘 + **`url_cache` 不存在**）、D3 同日第二启（section sha 与 D2 逐项相等=零请求重写）、D3B 离线第二启仍用缓存、D4 刷新四块 savedAt 均变、D4B 离线刷新失败不重写缓存、D5 跨天（昨日 day 保留→在线回今日）、D6/D7 源顺序对照 `order_equal=true`、D8 详情缓存、D9 歌手缓存（含 `artists-all-Z-p1` 与 ≥5 分类）、D10 最近清空+搜索历史+收藏未动、D11 外观复原、cleanup/post 缓存已清/收藏与旧数据未动 | `criteria[id=device/discover].ok` + `.checks` / `.runs` / `.source_compare` / `.cache` / `.pre` / `.post` |
| 诚实缺口（必须在判决里点名，不据此单独判红） | ① S2 未做：Banner/网易热歌/网易歌单/B 站榜/我的歌单（FR-HOME-009/010 网易/012 导入后/001 完整 10 模块）；② FR-SRCH-012/013 未做（留 M9）；③ 搜索歌手未做；④ 播放页/MiniPlayer 封面仍占位；⑤ 浅色 accent 与旧朱砂漂移未改；⑥ FR-HOME-004 模拟器下拉手势未单写 UI 用例（由引擎单测+真机 D4/D4B）；⑦ 旧版能力不继承（网易新歌补位/Junk 过滤/种子兜底/pub 探测/CoverResolver/猜你喜欢/编辑精选）；⑧ 真机队列 21 行精确数由模拟器+解析单测钉住，真机验证第 5 行当前项+来源+截图；⑨ 跨天用改缓存 day 注入（未改系统日期）；⑩ 歌单广场「没有更多了」真机不可达（酷我最新 9095 张≈304 页），真机 D8 只验「滚动后出新行」，到底文案由模拟器夹具 total=75 用例+分页单测覆盖；⑪ 「已载入 100 首 / 共 N 首」真机现场歌单总曲数 ≤100 只显示「共 N 首」，>100 文案由模拟器夹具 total=120 用例+单测覆盖；⑫ 无匹配态「清除搜索」按钮真机不专门取证（不在 FR-HOME-010 判据内）；⑬ 歌手页酷我接口实际每页返回 20 首（请求 `rn=50`；进度 20→40），需求 FR-HOME-011 只要求分页加载；⑭ A–Z 字母胶囊 OCR 不可读，D9 用坐标点选 `Z`，判据以 Z 高亮截图 + `artists-all-Z-p1.json` 30 个名字（全为拼音 Z 首字母 / Zyboy忠宇）为准 | `declarations` + `criteria[id=device/discover]` |

判断口径（本片）：
- **不造假**：`G22`（R4/R5）+ `testOfflineShowsFailureRowsAndNoFakeRows` + D1（无假数据/无缓存写入）+ D2（来源 meta 真实）三处同时成立才可判过；不能只看 `declarations`。
- **缓存首帧/同日零请求**：`DiscoverFeedEngineTests`（同日跳过/旧日重取/跨日/前景）+ UI `testCachedFirstFrameHasContentNoSkeleton` + D3（缓存 sha/savedAt 与 D2 逐项相等）+ D3B（离线仍显示）；D5 证明跨天重取。
- **榜单名次/最新排序**：`DiscoverParsingTests`（保序/不删行/稳定排序）+ D6/D7 `source-compare-*.json` `order_equal=true` + 真机整页截图；`source_meta_ok` 证明源快照真的取到。
- **点行整列**：UI 队列行数（21/12/70/最近 N/筛选 1）+ D6 真机第 5 行当前项/来源/截图 + G16 回归。
- **缓存唯一源**：`URLSessionHTTPClient` 默认 ephemeral + `urlCache=nil` + 请求 `reloadIgnoringLocalCacheData`；evidence checks 的 `pre_no_url_cache` / `d1_no_url_cache` / `d2_no_url_cache` 全 true 证明新包不再写 `Cache.db`（首轮包 `f5837e5d` 无此修复，其轮次不得作最终证据）。
- **严格边界**：真机证据必须晚于 `git.commit_time`（`device/discover` 各轮 manifest/snapshot 的 `captured_at` 与 `first_captured_at`；最终代码提交必须含 URLCache 修复）；D4B/D5 的「缓存未重写/已重取」看 sha/savedAt/day 实测，不信自述。
- **FAIL 边界**：`device/discover` 缺轮/verdict!=PASS/任一 check false；D6/D7 `order_equal!=true`；G22 不在 `gates.txt`；`executed<673`；UI 日志缺 `DiscoverUITests`；CI 非四 job success → FAIL。

## 判决标准（M6 片 2 B 站/网易/Banner/我的歌单 + 10 模块收口）

> 判据原文：`docs/dev/v3-M6-plan.md` §0.2 E1–E8、§1.1 S2-1~S2-12；真机清单 `docs/dev/v3-M6-S2-device-checklist.md`（**v1.1 真机执行完成 2026-12-16**；实际顺序/新增发现见 §8）；设计/验收口径 `work/m6-design-criteria.md` §4/§6；阶段停止线 `docs/dev/v3-M6-plan.md` §6（已解除）。
> 被验代码 = `manifest.git.commit`（S2 最终代码提交；证据提交在其后）。证据目录沿用 `evidence/v3-M6/`：S1 轮次（`pre/d1..d11/post/source`）保持不动，S2 新增 `device/discover/{s2_pre,s2-source,d12,d13a/b/c,d14a/b,d15a/b,[d15c/d15d],d16,[d16b],d17,d18,s2_cleanup,s2_post}`；S1 关键文件归档 `evidence/v3-M6/s1-archive/`。
> **时间链口径**：S1 旧轮次早于 S2 commit，只作跨片回归/S1 不退化证据，**不作 S2 时间链判据**；S2 时间链 = S2 日志/CI/S2 轮次的 `captured_at` 与文件 mtime ≥ `git.commit_time`（S2 轮次）；S1 `device/discover` 检查只要求旧文件仍在、39 项 checks 仍 true。
> 本段口径已定稿；**基线与 UI 条数已填**（`test_baseline.txt` = **790**；UI 实测 **74** = 37 既有 + 37 `DiscoverUITests`，CI run #60 日志 74/0/0）；**真机轮次数据/结论已回填**：D12–D18 + D15a/D15b + 可选 D15c/D15d + cleanup/post 全 PASS；`manifest.json` 的 `device/discover-s2` **77 checks 全 true**（71 必选 + D15c 3 + D15d 3；D16b 未做，`optional_rounds.skipped=["d16b"]`）；S1 `device/discover` 39 checks 仍 true；`g23-identity-drill.log` ok。

| 判据项 | 通过条件 | 看 manifest 的哪个字段 |
|---|---|---|
| 本机判据 | `local-verify.txt` ok 且含「判据全过」 | `criteria[id=local-verify.txt].ok` |
| 闸 + 考试 | **19 道闸 + 19 场考试**全绿（S2 新增 **G23 B站展示身份**）；pbxproj 检查通过 | `criteria[id=gates.txt].ok` |
| G23 / 变异演练 | `gates.txt` 含 G23 与 G23 考试 PASS；`g23-identity-drill.log` criteria ok：`✔ M1`…`✔ M4`（M5 若落地）与「G23 变异演练通过」（M2/M3/M4 含目标单测红；M1 无单测；M5 只验 G23） | `criteria[id=g23-identity-drill.log].ok` |
| A-1 依赖方向演练 | G19 三注入 + G02 注入全红，输出「A-1 演练通过」 | `criteria[id=build/a1-drill-result.log].ok` |
| 核心断言 | `Executed N tests, with 0 failures`，`executed` ≥ **790**（`tools/dev/test_baseline.txt` 已写 `min_tests=790`），`All tests passed`；0 skip | `criteria[id=swift-test.txt]` |
| UI 用例 | `build/v3-uitest.log` ok：0 失败/0 skipped + `TEST SUCCEEDED`；条数 **≥ 74**（37 条既有 + 37 条 `DiscoverUITests`：S1 16 条更新 + S2 新增 21 条）；点名 S2 新增 21 条：`testBannerAutoAdvancesAndSingleStays`、`testBannerCardOpensNeteasePlaylist`、`testBannerHiddenOnFailure`、`testNeteaseHotModuleQueuesWholeColumn`、`testNeteaseHotPageRankSearchAndHeart`、`testNeteaseHotFailureRowRetries`、`testBilibiliModuleDisplayIdentityAndQueue`、`testBilibiliHiddenOnFailure`、`testStaleContentKeepsBlocksWithNotice`、`testBilibiliUnresolvedSeedKeepsRowAndMessage`、`testBilibiliPageKindSwitchPlayAllAndHeart`、`testBilibiliKindSwitchFailureKeepsOldContent`、`testBilibiliPageSearchKeepsOfficialRank`、`testBilibiliPageSearchNoMatch`、`testBilibiliPeriodSheetSwitchesPeriod`、`testBilibiliPageFailureRetries`、`testNeteaseSubRowCardsAndDetailActions`、`testNeteaseSubRowFailureRetries`、`testNeteaseSubRowCloseKeepsSquareNeteaseSource`、`testSquareSourceSwitchKuwoNetease`、`testDarkAppearanceDiscoverS2Readable`；S1 16 条更新后仍通过（`testModulesAppearInD09Order`/`testCachedFirstFrameHasContentNoSkeleton`/`testOfflineShowsFailureRowsAndNoFakeRows` 等） | `criteria[id=build/v3-uitest.log].ok` + 日志文本 |
| CI 四 job | `ci.ok=true`，gates/logic/simulator/ipa 全 success，head_sha=`manifest.git.commit`（S2 最终 commit）；版本仍 `2.5.0 (1)`（不改版本号，新 IPA 按 head sha 命名） | `ci.jobs[].conclusion` |
| 模拟器截图 | 至少 1 张；S2 关键 16 张在 `simulator/evidence-v3-shots/discover/`（`banner-rotation`/`banner-netease-detail`/`netease-hot-search`/`netease-hot-retry`/`netease-playlist-detail`/`netease-subrow-retry`/`square-netease-source`/`bilibili-identity-queue`/`bilibili-unresolved-seed`/`bilibili-creation`/`bilibili-period-185`/`stale-content`/`offline-failure-rows`/`dark-s2`/`modules-order`/`cached-first-frame`）；xcresult/录屏体积大（run #59 实测 549MB）不随 artifact/仓库上传，S1 旧 xcresult 留 `905501bd` | `screenshots[]` 非空 + 文件名 |
| **真机：S1 不退化** | `device/discover` ok=true：S1 16 轮 verdict 全 PASS、39 项 checks 全 true（S1 旧文件仍在、未被覆盖） | `criteria[id=device/discover]` |
| **真机：S2 发现页** | `device/discover-s2` ok=true 且 `.checks` 全 true（`issues=[]`；**77 checks** = 71 必选 + D15c/D15d 各 3；D16b 未做不计）：**D12** 7 section 今日 + 计数（banner≥1/artists30/new100/kuwo100/netease100/bili≥20/square30）+ `square-netease-p1` 30 + `bili-periods-hot`/`bili-chart-<id>` 与 `section-bilibiliChart` 对齐 + images>0 + **url_cache 不存在** + 源对照（neteaseHot 100 / neteasePlaylists 30 / banner 可用项）全 `order_equal`/`ok`；**D13a** 网易热歌整页（`section-neteaseHot` sha 不变、源对照、recent+、search 不变、fav 不变）；**D13b** 网易歌单详情（`netease-playlist-*` 今日、1–100 首）；**D13c** 广场来源切换（`square-netease-p1`/`section-playlistSquare` sha 不变）；**D14a** B 站整页（`bili-periods-creation` + `bili-chart-<creation>` ≥20、hot/creation 源对照 `order_equal`+`fields_equal`、心形 round-trip）；**D14b** 展示身份（`bili-identity.json`：rows_checked≥3、cover_scored_rows≥2、title/singer/cover 匹配、flip_count=0、queue 来自榜单+当前项、mini 标题、**search_history 不增长**；section 未重写）；**D15a** 离线无缓存（缓存仍空、数据未动）；**D15b** 离线刷新失败（7 section sha 前后相等、detail/bili 缓存不变、数据未动）；**D16** Banner（轮播判定 ok、banner 缓存 vs 源对照 ok、点卡后 `netease-playlist-*` 今日、section 未重写）；**D17** 10 模块顺序（`d17-order-*` 全部 ok、`d17-recent-module` ok、我的歌单/猜你喜欢/编辑精选 0 命中、无 myPlaylists 缓存、7 section sha==D12、search 不变）；**D18**（appearance=system、fav 不变、search≥1、recent≥1、legacy 不变）；**s2_cleanup/post**（缓存/URL 缓存空、recent 0、search 0、fav/legacy==pre、appearance system） | `criteria[id=device/discover-s2].ok` + `.checks` / `.runs` / `.source_compare` / `.bili_identity` / `.banner` / `.pre` / `.post` |
| 可选轮 | **D15c、D15d 已做**：`d15c` manifest 9/9 PASS，checks `d15c_no_fake_cache`（B 站 section 无缓存且隐藏、`square-netease-p1` 不存在、`section-playlistSquare` 仍在、无 `bili-*`）/`d15c_subrow_close`（`酷我热歌榜`+`网易歌单暂时取不到`+`重试`+vanish 网易子行失败行+keep-after `歌单广场`+forbid `Bilibili`/`我的歌单`/`猜你喜欢`；关闭可见为 ×，用消失验证）/`d15c_data_unchanged`（recent/search==D18、fav/legacy==pre）；`d15d` manifest 7/7 PASS，checks `d15d_no_fake_cache`（`bili-*` 不存在、section 仍在）/`d15d_page_failure`（`Bilibili全站音乐榜`+`网络不可用`+`重试`+forbid `我的歌单`/`来自榜单`/`播放全部`）/`d15d_data_unchanged`；**D16b 未做**：`optional_rounds.ran=["d15c","d15d","probe2"]`、`skipped=["d16b"]`，真机未验（由 `BannerRulesTests` + `accessibilityReduceMotion` + UI `testBannerAutoAdvancesAndSingleStays` 覆盖），判决须点名 | `criteria[id=device/discover-s2].optional_rounds` + `.checks` |
| 真机手动轮 | D15a/D15b/D15c/D15d 机主录屏（D15a/D15b 必选；D15c/D15d 可选已做）：`manual-report.json` 的 `expect`/`forbid`/`vanish`/`keep_after` 全过；D15a 期望 `发现`/`搜索歌曲`/`网络不可用`/`重试`/`网易歌单暂时取不到`，forbid `Bilibili`/`我的歌单`/`猜你喜欢`/`编辑精选`/`酷我热歌榜`/`最新单曲`/`歌手大全`/`歌单广场`/`网易热歌`，`vanish 网易歌单暂时取不到` + `keep_after 网络不可用`（点 × 后子行消失、其他失败行仍在）；D15a 缓存不写、数据==pre；D15b 旧块+`刚才没刷新成功`、forbid `网络不可用`/`网易歌单暂时取不到`（stale 不是失败行；无 × 由帧人工核对 + UI `testStaleContentKeepsBlocksWithNotice` 覆盖）、before/snapshot section+detail/bili 缓存+数据不变；D15c `vanish 网易歌单暂时取不到` + `keep_after 歌单广场`（关闭生效、广场仍在）；**`关闭这一行` 是 × 的 a11y 文案、不是可见文字，OCR 判据不得再要求它**；check：`d15a_subrow_failure_row`、`d15b_stale_notice`、`d15c_subrow_close` | `runs[d15a/b/c/d]` + `manual-report.json` + `.checks` |
| 诚实缺口（必须在判决里点名，不据此单独判红） | ① 我的歌单：IMP 未排片 → 只验不出现（无 `discover.section.myPlaylists`、无「我的歌单」文本）；`FR-HOME-012`「导入后出现」S 级缺口；② B 站行歌词：不做（`PlayerModel` 不接 seed；`CoverPane`/`MiniPlayerBar` 封面已接 `RemoteImage`，`player.cover`/`player.mini.cover` 保留）→ 登记缺口；③ 解析失败行/提示真机不可控 → UI `testBilibiliUnresolvedSeedKeepsRowAndMessage`（`JZ_DISCOVER_BILI_UNRESOLVED=1`，文案「没搜到这首歌的原曲，稍后再试」）+ 单测覆盖；若现场触发则记录；④ B 站队列精确行数真机不数 → UI `sheet.queue.row.*`（20/30）+ 单测钉；⑤「雨爱」当前期是否在场按现场记录；⑥ Banner 4s 精确周期由 `BannerRulesTests` + UI `testBannerAutoAdvancesAndSingleStays`（真机只验自动切换发生/Reduce Motion 不发生；单张不可观测）；⑦ **D16b 未做** → 真机未验（`optional_rounds.skipped=["d16b"]`），由 `BannerRulesTests.shouldAutoAdvance` + `accessibilityReduceMotion` + UI `testBannerAutoAdvancesAndSingleStays` 覆盖；D15c/D15d 已做（9/9、7/7）；⑧ 网易歌单无分页/无 total（接口约束）；⑨ `S1` 旧轮次时间为 S1 证据；⑩ 源快照 7 GET 一次只读、失败不重试（失败如实记录；D13b 另补 1 次 `neteaseDetail` 只读，记录在 `s2-source/neteaseDetail/`）；⑪ 网易详情失败重试/广场网易失败重试未单列 UI 用例（共享 `DiscoverListFailureView`/仓库单测 + 真机 D13/D17 + 清单登记）；⑫ **子行关闭可见为 ×、a11y 文案「关闭这一行」不是可见文字**：判据改为 `vanish`（失败行出现→至少 2 帧消失）+ `keep_after`（广场/其他失败行仍在）；stale 无 × 由帧人工核对 + UI `testStaleContentKeepsBlocksWithNotice` 覆盖；⑬ **D15b 实际在 D18 后、cleanup 前做**（机主集中录屏）：before/snapshot 同为 recent=35/search=1，轮内不搜索/不播放，section/detail/bili/数据前后不变；D15a 仍在 cleanup 后（缓存空/最近 0/搜索 0）；⑭ D18 搜索状态行低对比小字：`d18-search-status` 加 region `[0.0,0.25,1.0,0.30]` 后重跑通过（截图可人工核对）；⑮ 其他按 `S2-EVIDENCE-INDEX.md`/S2 请求登记 | `declarations` + `criteria[id=device/discover-s2]` + 清单 §3 |

判断口径（本片）：
- **展示身份（FR-HOME-009）**：`gates.txt`（G23 + G23 考试）+ `g23-identity-drill.log`（M2/M3/M4 单测红）+ `BiliPeriodRulesTests.testRowMappingFromHotFirstRow`/`BiliChartParsingTests.testParserIgnoresCanListenAndCreationDuration`/`PlaybackEngineTests.testBiliRowSeedResolvedWithoutRewritingDisplayIdentity`/`DownloadEngineTests`（B 站行 seed）+ `DiscoverUITests`（`testBilibiliModuleDisplayIdentityAndQueue`/`testBilibiliUnresolvedSeedKeepsRowAndMessage`）+ 真机 D14b（`bili-identity.json` + 行/播放页/队列/MiniPlayer 截图/封面序列）。**缺任何一环不得判过**。行唯一映射 = `BiliRowRules.track(from:)`（`BiliChartItem.displayedTrack`）；resolver = `BilibiliSeedResolver`（G23 兼容 `BiliSeedResolver`）。
- **整列队列**：UI `sheet.queue.row.*` 数量（21/20/30/100…）+ `PlaybackEngineTests`（失败停当前首/自动续播跳过/队列保留）+ D14b 队列 `来自榜单`/当前项/截图；不与 G16 重复。
- **缓存/不造假**：D12 7 section 今日 + 源对照 + D11 的 `url_cache` 仍适用（D12 无播放须 false）；D15a/D15b/D15c/D15d 的快照字节证据；D17 sha==D12（同日零请求）；G22 回归（19 闸里）。
- **Banner/网易/歌单**：Banner 过滤/标题/4s/Reduce Motion 由 `BannerRulesTests` + `NeteaseDiscoverParsingTests` + D12/D16；网易热歌 21/100 官方序由解析/仓库单测 + D12/D13a 源对照 + 截图；网易歌单 30 卡/无排序 chips/无分页 + 详情 ≤100 由单测 + D13b/D13c。
- **时间链**：S2 日志/CI/S2 轮次 `captured_at` ≥ S2 `git.commit_time`；S1 轮次不作 S2 时间链；`--code-sha` 对齐 CI `head_sha`；S2 证据提交在其后。
- **FAIL 边界**：`device/discover-s2` 缺必选轮/verdict!=PASS/任一 check false；`gates.txt` 无 G23 或不足 19+19；`g23-identity-drill.log` 缺或有 ❌；`executed < 新基线`；UI 日志缺 S2 新用例或失败；CI 非四 job success；源对照 `order_equal!=true`/`fields_equal!=true`；`bili-identity.json` not ok / flip_count>0 / 行↔播放页不一致；D14b `search_history` 增长；D15b 缓存被重写；D17 section 被重写或我的歌单出现；D15a/D15c 缺 `manual.vanish:网易歌单暂时取不到` 或 `manual.keep_after:*`、或把 `关闭这一行` 当 OCR 可见文案；D15c/D15d 已做但 manifest 缺失/非 PASS；证据时间早于 S2 commit（S2 轮次）→ FAIL。

## 判决标准（M7 片 1 识曲：单按钮 / 双通道 / 结果卡 / 其它版本 / 历史 / 权限 / 离线）

> 判据原文：`docs/dev/v3-M7-plan.md` §1（S1-1~S1-14）+ §0.1 R1–R16（双通道时序/时长档/采集前暂停/权限与失败文案/结果闸/主结果同源/标签证据/其它版本/队列/历史/E7/隐私/音频会话/D-16/UI/去设置）；真机清单 `docs/dev/v3-M7-S1-device-checklist.md`（v1.0 真机前定稿；真机后 §8 回填）；范围与缺口见计划 §2.3/§3/§5。
> 被验代码 = `manifest.git.commit`（S1 最终代码提交；证据提交在其后）。证据目录 `evidence/v3-M7/`：`ci/`（run.json/jobs.json/simulator/ipa）、`device/recognize/{pre,probe,r1,r2,r3a_nomatch,r3b_silent,r3c_offline,r4,r5,r6a_history,r6b_clear,r7,r8,cleanup,post,[dark],[d16]}`、`g24-recognize-drill.log`（若做）。
> **时间链口径**：所有轮次/快照/手动报告/diff 的 `captured_at` ≥ `git.commit_time`；`device_recognize_entry` 把全部 `captured_at` 的最早值挂 `log_mtime`，`evidence_v3.main()` 的时间顺序铁律会强制（早于 commit → 整条红）；`manifest.criteria[id=device/recognize]` 同时输出 `first_captured_at` / `last_captured_at` 供核对。
> 本段口径已定稿；**本机实测数字已回填（二次标定 build `efc6607c`）**（`swift test` = **933 / 0 failures**、`min_tests=933`；20 闸 + 20 考试，G24 考试 62 红 + 12 绿 + 3 环境；pbxproj **108 对象 / 3 target**；G24 变异演练 M1–M4 预期红 + 「G24 变异演练通过」，HEAD=`efc6607c`、116.6s）；**CI（run #68，四 job 全 success；UI 86 / 0；IPA `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`；6 张识曲截图）已回填**；**真机数据** 仍用 `【实测后回填】` 标出（见本段末尾「待回填项」）。真机 `checks` 下限：**38 项**（20 必选 + 17 附加 + probe；未做 probe 为 37；做可选 dark/d16 各 +1 → 40）。
> `device/recognize` 的 `checks` 名称与清单 §5 一一对应；**`declarations` 自述不算数**，裁判逐项看 `checks`/`runs`/快照/`manual-report.json`/`ui-diff json`。

| 判据项 | 通过条件 | 看 manifest 的哪个字段 |
|---|---|---|
| 本机判据 | `local-verify.txt` ok 且含「判据全过」 | `criteria[id=local-verify.txt].ok` |
| 闸 + 考试 | **20 道闸 + 20 场考试**全绿（新增 **G24 识曲第二源/隐私** + **G24 考试**；G24 考试 62 红 + 12 绿 + 3 环境）；pbxproj 检查通过（**108 对象 / 3 target**，`check_pbxproj_v3.py`） | `criteria[id=gates.txt].ok` + `matched_result_lines` |
| G24 / 变异演练 | `gates.txt` 含 G24 与 G24 考试 PASS；`g24-recognize-drill.log` criteria ok：**M1–M4 预期红**（M1：G24 R2e 红 + `RecognizeRulesTests` 红；M2：G24 R2 红；M3：G24 R4 红；M4：G24 R7 红）且含「✅ G24 变异演练通过」；`main()` 在 G23 后按文件存在追加该可选 criteria（注：该 criterion 的 `executed=64/failures=6` 是 M1 演练内部 `RecognizeRulesTests` 的**预期红**，不是最终失败；`ok=True` 看 `✔ M1`…`✔ M4` + 「G24 变异演练通过」） | `criteria[id=g24-recognize-drill.log].ok` |
| A-1 依赖方向演练 | G19 三注入 + G02 注入全红，输出「A-1 演练通过」 | `criteria[id=build/a1-drill-result.log].ok` |
| 核心断言 | `Executed N tests, with 0 failures`，`executed` ≥ **933**（`tools/dev/test_baseline.txt` → `min_tests=933`；本机实测 **933 / 0 failures**），`All tests passed`；0 skip；点名识曲套件真实执行：`RecognizeRulesTests`（JZCoreTests 56：结果闸/标签/其它版本；JZDomainTests 8：解析/规则）、`RecognizeMotionTests` 10、`RecognizeSilenceTests` 13（窗 AC-RMS + 有效时长；阈值 0.010、探针 0.004/0.010/0.020）、`RecognizeEngineTests` 32（含 `testQuietRoomCalibrationProfileSkipsChannelsAndRecordsDistribution`）、`RecognizeProtocolTests` 19（CI logic #68 success；`swift-test.txt`/`local-verify.txt` 实测 **933 / 0 failures**；识曲相关套件在本机 933 中真实执行 138 条） | `criteria[id=swift-test.txt]` + 日志文本 |
| UI 用例 | `build/v3-uitest.log` ok：0 失败 / 0 skipped + `TEST SUCCEEDED`；条数 **≥ 86**（既有 74 + `RecognizeUITests` 12；CI 实测 **86 条 / 0 失败 / 0 skipped**）；点名 12 条：`testRecognizeStartsCountdownAndCancels`、`testMainPlayQueuesMainPlusOtherVersions`、`testOtherVersionRowQueuesOtherVersions`、`testClipIsNotChosenAsMain`、`testCoverFallsBackToPlatformOriginal`、`testSameNameOtherSingerDoesNotAutoplay`、`testNoMatchShowsRetry`、`testChannelFailureShowsReason`、`testNoPermissionShowsSettingsGuidance`、`testQuietEnvironmentShowsTooQuietCopy`、`testNeteaseUnavailableDegradesToKugou`、`testHistoryAppearsPlaysAndClears`；既有 74 条仍全过（含 `testAllFiveTabsAreReachable` 断言 `screen.recognize`） | `criteria[id=build/v3-uitest.log].ok` + 日志文本 |
| CI 四 job | `ci.ok=true`，gates/logic/simulator/ipa 全 success，head_sha=`manifest.git.commit`（S1 最终 commit）；版本仍 `2.5.0 (1)`（新 IPA 按 head sha 命名）；run **#68**（head=`efc6607c`）；IPA `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`（2.5.0(1)；三资产在包已预检） | `ci.jobs[].conclusion`、`ci.head_sha` |
| 模拟器截图 | 至少 1 张；识曲关键图在 `simulator/evidence-v3-shots/recognize/`：`listening.png`（识曲-聆听）、`result.png`（识曲-结果卡）、`versions.png`（识曲-其他版本）、`no-match.png`（识曲-无匹配）、`no-permission.png`（识曲-无权限）、`history.png`（识曲-历史）实际 6 张：`recognize/{listening,result,versions,no-match,no-permission,history}.png`（另既有 player-cover/player-lyrics 与 discover/**）；xcresult/录屏不随 artifact/仓库上传 | `screenshots[]` 非空 + 文件名 |
| **真机：识曲** | `criteria[id=device/recognize].ok=true` 且 `.checks` **全 true**、`issues=[]`；必选轮 `r1`/`r2`/`r3a_nomatch`/`r3b_silent`/`r3c_offline`/`r4`/`r5`/`r6a_history`/`r6b_clear`/`r7`/`r8`/`cleanup` 全 `verdict=PASS`、无 `ok=false`、条数 ≥ 下限（r1 24 / r2 24 / r3a 10 / r3b 10 / r3c 8 / r4 9 / r5 21 / r6a 16 / r6b 12 / r7 22 / r8 32 / cleanup 20）；**20 个必选 checks 名逐项为 true**：`pre_baseline`、`pre_no_audio_files`、`r1_history_added`、`r1_no_audio_files`、`r1_search_history_unchanged`、`r1_data_unchanged`、`r2_queue_origin`、`r2_current_is_primary`、`r2_alternatives_queue`、`r3_no_match_no_play`、`r3_silent_copy`、`r3_no_fake_result`、`r4_permission_guidance`、`r5_countdown_20`、`r6_history_tap_play`、`r6_history_cleared`、`r7_paused`、`r7_leave_stops`、`r8_data_unchanged`、`cleanup_post_equal_pre`；附加 checks 亦逐项为 true：`r1_result_card`、`r1_playback_consistent`、`r1_early_hit`、`r1_diag_kugou`、`r2_history_sane`、`r2_data_unchanged`、`r3_offline_failure_copy`、`r3_data_unchanged`、`r4_manual_recovered`、`r4_data_unchanged`、`r5_dual_channels`、`r5_duration_restored`、`r5_data_unchanged`、`r7_resumed`、`r8_regression`、`cleanup_actions`、`recognize_shots_present`（`screenshots_count` ≥ 50；`shots[]` 真在盘）；`pre`/`post` 快照与 `audio_scan` 在 manifest 内可核；`first_captured_at`/`last_captured_at` ≥ `git.commit_time` | `criteria[id=device/recognize].ok` + `.checks` / `.runs` / `.optional_rounds` / `.pre` / `.post` / `.audio_scan` / `.r7_diffs` / `.reports` / `.cleanup` / `.first_captured_at` |
| 真机：早命中 / 双通道口径 | `r1_early_hit`（结果证据含 `早命中` + `recognize.early.kugou`）且 `r1_diag_kugou`（`recognize.channel.kugou` + 无 `recognize.channel.netease`）= 早命中轮只酷狗；`r5_dual_channels`（`r5-no-early` 无 `早命中` + `recognize.early.kugou` + `recognize.channel.kugou` + `recognize.channel.netease`）= 满 20s 轮两通道都请求；`r5_countdown_20`（`听 20 秒` + `正在聆听`）+ `r5_duration_restored`（恢复 12 秒） | `criteria[id=device/recognize].checks`（`r1_early_hit`/`r1_diag_kugou`/`r5_dual_channels`/`r5_countdown_20`/`r5_duration_restored`）+ 诊断页截图 `m7-r1-10/11-*.png`、`m7-r5-09/10-*.png` |
| 真机：手动轮（机主录屏） | **r3c 离线**：`r3c_offline/manual-report.json` `ok=true`、`manifest.json` PASS（10 条）且 `manual.expect:识别没成功`/`酷狗通道`/`网易通道`/`检查网络`/`再试一次` 命中、`manual.forbid:听出来了`/`识别依据`/`其他版本`/`播放这首歌` 0 命中；`r3c_offline/snapshot.json` 历史==r2、数据不变、无录音。**r4 权限**：`r4/manual-report.json` `ok=true`、expect `需要麦克风权限`/`去设置`/`麦克风`/`听出来了`/`识别依据` 命中、forbid `识别没成功`/`这次没听出来`/`几乎没听到声音` 0 命中；自动 `r4/manifest.json` 10 条（`r4-permission-title`/`r4-open-settings-visible`/`r4-tap-open-settings`/`r4-system-settings-mic` 等）；首次弹窗记录（`m7-r1-02-permission-or-listening.png` / §8） | `runs[r3c_offline]`、`runs[r4]` + `.checks`（`r3_offline_failure_copy`/`r3_no_fake_result`/`r4_permission_guidance`/`r4_manual_recovered`）+ `.reports` + 清单 §2/§8 |
| 真机：暂停 / 离开 / 恢复 | `r7_paused`：`r7/mini-toggle-pause.json` `ok=true`、`changed=true`（MiniPlayer 播放/暂停图标区变化）+ `r7-mini-before`/`r7-listening-1`/`r7-mini-listening`；`r7_leave_stops`：取消/切 Tab/开播放页三路均回 idle、无 `正在聆听`/`正在辨认`/`听出来了`、历史==r6b（0）；`r7_resumed`：`r7/mini-toggle-resume.json` `ok=true`、`changed=true` + `r7-mini-again`；截图 `m7-r7-02/04/05/07/09/10-*.png` 人工核对图标态 | `.checks`（`r7_paused`/`r7_leave_stops`/`r7_resumed`）+ `.r7_diffs.pause/.resume` + `.runs[r7]` |
| 真机：录音不落盘 / 搜索不增 / 数据不动 | `pre_no_audio_files` 且 `r1_no_audio_files`、`r3_data_unchanged`、`r5_data_unchanged`、`r7_leave_stops`、`r8_data_unchanged`、`cleanup_post_equal_pre` 的音频段全 true（`audio_files.present=false`、`unexpected=[]`、`recording_only_in_known=[]`、`scan_errors=[]`）；`r1_search_history_unchanged`（搜索历史不增）；`r1_data_unchanged`/`r2_data_unchanged`/`r8_data_unchanged`（收藏/旧版不动） | `.checks` + `.audio_scan`（pre/r1/r2/r3a/b/c/r4/r5/r6a/r6b/r7/r8/post 逐轮 `present/unexpected_count/scan_errors`）+ `.pre`/`.post` |
| 真机：历史语义 | `r1_history_added`（成功写历史、最新在前；probe 先写过则允许同曲去重）；`r2_history_sane`（同曲去重=count 不变或异曲 +1）；`r6_history_tap_play`（换第 2 首 → `count==before+1` 且 ≥2、`titles[0]`=新结果、点第 2 条→队列=历史整列 `来自识曲`+首行=最新+当前=所点）；`r6_history_cleared`（设置清空→`0 首`+`第一次用`+3 条提示、快照 count==0）；`cleanup_post_equal_pre`（post 历史 0） | `.checks` + `.runs[r6a_history/r6b_clear]` + 快照 `r6a_history/before.json`/`snapshot.json`、`r6b_clear/snapshot.json` |
| 可选轮 | **probe**：默认为做（`optional_rounds.ran` 含 `probe`；`probe/manifest.json` PASS、7 条操作记录、`probe/snapshot.json` 有、`probe_no_audio_files=true`）；**dark / d16**：默认为 `skipped`（`optional_rounds.skipped` 含 `dark`/`d16`；做则 `ran` 含且 `dark_readable`/`d16_single_channel_degraded` 为 true）。`ran`/`skipped` 必须与目录/manifest 一致；未做项判决须点名（dark→深色结果卡仅模拟器/UI 覆盖；d16→UI `testNeteaseUnavailableDegradesToKugou`+单测覆盖，真机删资产登记缺口）【实测后回填：实际 ran/skipped】 | `criteria[id=device/recognize].optional_rounds` + `.checks` + `.runs` |
| FR-REC 映射 | FR-REC-001（时长/单按钮/取消）→ `r5_countdown_20`/`r5_duration_restored`/`r7_leave_stops` + UI `testRecognizeStartsCountdownAndCancels`；FR-REC-002（采集前暂停/离页停/只内存）→ `r7_paused`/`r7_leave_stops`/`r7_resumed` + `*_no_audio_files` + UI `testRecognizeStartsCountdownAndCancels`（取消/切离 Tab 自动停）+ 单测 `testPausePlaybackBeforeStartingCapture`；FR-REC-003（双通道/早命中/并行）→ `r1_early_hit`/`r1_diag_kugou`/`r5_dual_channels` + 单测 `RecognizeEngineTests`/`RecognizeProtocolTests`；FR-REC-004/005（结果闸/歌手硬闸/无播放键）→ `testClipIsNotChosenAsMain`/`testSameNameOtherSingerDoesNotAutoplay` + `RecognizeRulesTests` + `r1_result_card`；FR-REC-006（同源）→ `r1_playback_consistent`/`r2_current_is_primary` + UI；FR-REC-007（标签证据）→ UI `testCoverFallsBackToPlatformOriginal`/`testClipIsNotChosenAsMain` + 截图核对 + 缺口（搜索行原唱）；FR-REC-008/011（其它版本/队列）→ `r2_alternatives_queue`/`r2_queue_origin` + UI `testMainPlayQueuesMainPlusOtherVersions`/`testOtherVersionRowQueuesOtherVersions`；FR-REC-009（错误文案/去设置）→ `r3_no_match_no_play`/`r3_silent_copy`/`r3_offline_failure_copy`/`r4_permission_guidance`/`r4_manual_recovered` + UI `testNoMatchShowsRetry`/`testChannelFailureShowsReason`/`testNoPermissionShowsSettingsGuidance`/`testQuietEnvironmentShowsTooQuietCopy`；FR-REC-010（历史）→ `r1_history_added`/`r6_history_tap_play`/`r6_history_cleared` + UI `testHistoryAppearsPlaysAndClears`；E7（搜索不写历史）→ `r1_search_history_unchanged` + 单测；NFR-PRIV-002（不落盘）→ `pre_no_audio_files`/`r1_no_audio_files`/`r3_data_unchanged`/`r5_data_unchanged`/`r8_data_unchanged`/`cleanup_post_equal_pre` + G24 R4；FR-SET-005（时长消费）→ `r5_countdown_20`/`r5_duration_restored` + `SettingsUITests`/UI；FR-PLAY-014（music↔recognize）→ `r7_paused`/`r7_resumed` + UI/单测；D-16 → `testNeteaseUnavailableDegradesToKugou` + `d16` skipped（缺口） | 见上 + `judge-s1-request.md` / `S1-EVIDENCE-INDEX.md` |
| 诚实缺口（必须在判决里点名，不据此单独判红） | ① 识别成功率不做统计门（真机为若干场景样本，非「10 次成功率」；A2 统计留 M9）；② 早命中/双通道精确秒数由单测钉，真机只验现象；网易 12s 窗同理；③ 离线整机失败可验；**单通道定向失败**真机难触发 → UI `testChannelFailureShowsReason` 仅双通道失败、`single` 场景 `testNeteaseUnavailableDegradesToKugou` 覆盖降级；④ **D-16 真机删资产未做**（`d16` skipped；需另包）→ UI/单测 + 缺口；`afp.wasm` 无授权保留风险按 D-16；⑤ **其它版本搜索行无平台原唱证据**（v3 搜索未接 `originCoverType`/`trans_param.is_original`）→ 搜索补入行不标「原唱」，登记缺口（FR-REC-007）；⑥ 队列行数=1+其他版本数/当前项高亮/首末行：OCR 不数行、认不出高亮 → 截图人工核对 + UI/单测钉；⑦ `r7` 播放/暂停图标态 → 像素差分 + 截图人工核对（图标非文字）；⑧ 深色：r8 仅 idle/空态；结果卡/其他版本/历史深色依赖可选 `dark` 轮（skipped 时仅模拟器/UI 覆盖）；AX/VoiceOver 全量留 M9；⑨ App Intents「听歌识曲自动开录」= M8（FR-SYS-004）；⑩ 心动/助眠（S2/S3）与三 owner `AudioSessionArbiter` 不在片 1；⑪ r3a 用非音乐声（纯安静会落 r3b 文案）；r1/r2 早命中/其他版本失败时换歌重试 ≤1 次（§8 记实际次数）；⑫ `probe` 可选；不做时 r1 用保守坐标、r1 后再校准；⑬ 首次弹窗若装包前已授权 → 如实记未观测；⑭ 真实原因文案（离线）以截图/报告为准；⑮ 其他按 `S1-EVIDENCE-INDEX.md`/`judge-s1-request.md` 登记 | `declarations` + `criteria[id=device/recognize]` + 清单 §6/§8 + `judge-s1-request.md` |

判断口径（本片）：
- **识曲链路正确（不是「识别成功率」）**：`r1`（早命中成功链：卡片/依据/徽标核对/其他版本/播放同源/历史+1/无录音/搜索不增/诊断仅酷狗）+ `r5`（20s 档：`听 20 秒`→晚 3s 起播→早问未中→酷狗+网易都请求→结果→恢复 12 秒）+ `r2`（主结果队列=主+其它版本、当前=主；点第 2 个其它版本→队列=其它版本整列、当前=所点）+ `r6`（历史 +1/首条最新/点第 2 条=历史整列/设置清空→0 首+空态）+ `r3`（非音乐声→没听出来+再听一次+无播放键；遮麦→几乎没听到声音；离线→识别没成功+两通道原因+重试、无假结果）+ `r4`（无权限文案+可见去设置+跳系统设置+开启后回 App 可识别）+ `r7`（进识曲自动暂停播放/取消·切 Tab·开播放页自动停/可再播）+ `r8`（深色可读/五 Tab/收藏·播放页·设置冒烟/四模式/无旧占位）。**`device/recognize` 的 checks 必须全 true 且 `issues=[]`；缺任何一环或任一 check false 不得判过。**
- **不造假 / 失败态可解释**：`r3_no_fake_result` + `r3_no_match_no_play` + `r3_silent_copy` + `r3_offline_failure_copy`（无「听出来了/识别依据/其他版本/播放这首歌」；失败/无匹配有标题+提示+重试；无卡死/无转圈残留）+ `r4` 无权限不进入聆听/无结果。
- **主结果同源**：`r1_playback_consistent`（卡片标题/歌手 → MiniPlayer → 播放页 `expect_var` 同一个 `remember_var` 变量）+ `r2_current_is_primary`（播放页=卡片=队列首行）+ `testMainPlayQueuesMainPlusOtherVersions`/`testOtherVersionRowQueuesOtherVersions`（`sheet.queue.row.*` 精确 + 当前项 + `来自识曲`）；缺任一方不得判过。
- **历史唯一源/去重**：`r1_history_added`（probe 已写则允许同曲去重，r6a 前拍 `before.json` 并要求 `count==before+1`）+ `testHistoryAppearsPlaysAndClears` + `LibraryStore` 既有 `testRecognizeHistoryCapDedupeClearAndReload`。
- **隐私（录音不落盘）**：`pre_no_audio_files` + `r1_no_audio_files` + `r3_data_unchanged` + `r5_data_unchanged` + `r7_leave_stops` + `r8_data_unchanged` + `cleanup_post_equal_pre` 的 `audio_files`（显式 `present:false`、`unexpected=[]`、`recording_only_in_known=[]`、`scan_errors=[]`）+ G24 R4 + G24 R4 + `RecognizeEngineTests`（只经端口、无文件）；只看 `Documents/Data` 不算数。
- **时長/设置同源**：`r5_countdown_20`（设置 20→`听 20 秒`）+ `r5_duration_restored`（恢复 12）+ UI `testRecognizeStartsCountdownAndCancels` + `RecognizeRulesTests.testRecognizePoliciesNormalizeAndConstants`/`SettingsPoliciesTests`。
- **时间链**：`first_captured_at`/`last_captured_at` ≥ `git.commit_time`；`device/recognize.log_mtime` 被 main 时间闸强制；`--code-sha` 对齐 CI `head_sha`；证据提交在其后；送判期间证据冻结（manifest 生成后不再动文件；核对路径/sha/bytes 存在）。
- **FAIL 边界**：`device/recognize` 缺任一必选轮/`verdict!=PASS`/任一 `ok=false`/条数<下限/任一 check false/`issues` 非空；`pre_no_audio_files` 或 `r1_no_audio_files` false、出现**新增意外音频**（`.pcm/.wav/.caf/.m4a/...` 落盘）或 `scan_errors` 非空；`r1_search_history_unchanged` false（E7 破）；`r1_history_added`/`r6_history_tap_play` false（成功却未写历史/首条非最新/不增）；`r6_history_cleared` false；`r2_queue_origin`/`r2_current_is_primary`/`r2_alternatives_queue` false（单曲队列/队列≠主+其他版本/点其它版本行没换整列）；`r3_no_fake_result`/`r3_no_match_no_play`/`r3_silent_copy`/`r3_offline_failure_copy` false（假结果/无播放键却可播/失败无文案或卡死）；`r4_permission_guidance`/`r4_manual_recovered` false（无可见去设置/未跳系统设置/开启后不可识别）；`r5_countdown_20`/`r5_dual_channels`/`r5_duration_restored` false；`r1_early_hit` false 或早命中轮出现 `recognize.channel.netease`；满时长轮缺任一通道；`r7_paused`/`r7_leave_stops`/`r7_resumed` false（未暂停/离开仍出结果或转圈/不能再播）；`r8_regression`/`r8_data_unchanged` false（深色不可读/四模式不全/旧占位/数据被改）；`cleanup_post_equal_pre` false；`gates.txt` 无 G24 或不足 20+20；`g24-recognize-drill.log` 缺/有 ❌/无「G24 变异演练通过」；`executed < 917` 或有 skip；UI 日志缺 `RecognizeUITests` 任一用例或失败/跳过、或条数 <86；CI 非四 job success / `head_sha != git.commit`；`first_captured_at` 早于 `commit_time`（时间链红）→ **FAIL**。

**待回填项（主 Agent 在 CI/真机后填，裁判按实际值核对）**：
1. ~~CI run / 四 job / IPA 名 / UI 实测条数~~ **已回填（`efc6607c`/CI #68）**：run **#68**（run id 49975067562）；gates/logic/ipa success；simulator success；IPA `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`；UI **86 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（识曲 12 条全过、既有 74 条全过）；logic success（本机/`swift-test.txt` 实测 933 / 0 failures）；pbxproj 108 对象/3 target；G24 演练 HEAD=`efc6607c` 116.6s。
2. ~~模拟器识曲截图~~ **已回填**：6 张 `recognize/{listening,result,versions,no-match,no-permission,history}.png`（+ 既有 player/discover）。
3. ~~真机~~ **已回填（2026-12-17，`efc6607c`）**：`device/recognize` ok、**37 checks** 全 true（20 必选 + 17 附加；`optional_rounds={"ran":[],"skipped":["d16","dark","probe"]}`）；12 轮 runs 全 PASS（r1 28/28、r2 29/29、r3a 11/11、r3b 20/20、r3c 10/10、r4 10/10、r5 25/25、r6a 19/19、r6b 15/15、r7 27/27、r8 38/38、cleanup 25/25）；完整识别 **10/12**、通道请求尝试约 15（含 r3c 离线失败 3）；r1 早命中「晴天/周杰伦」仅酷狗 ok=5、无 netease；r2 主+其它版本队列（otherrow=加速挑战版）；r3b 遮麦 `几乎没听到声音`、诊断 `rms=0.0036,wmed=0.0037,wmax=0.0044,act0.004=2.54,act0.010=0.00`（旧线 0.004 会误判）、`recognize.early.kugou:skip-silent`、0 通道请求；r3c 实际原因「网络不可用，等网恢复后重试」（49.4s/33 帧）；r4 系统设置 JZ 音乐页「麦克风」+录屏（53.0s/36 帧）；r7 diff 均 changed=true ratio=0.182292（region 0.756,0.846,0.79,0.874）；首弹窗未观测；pre/post 全等（0/0/0/12 秒/system/收藏 你比从前快乐/旧版未变/音频干净/缓存空）；环境波折 5 次（PC 音量 22%/26% 误判 ×2、USB 瞬断 ×1、OCR 折行 ×1、系统设置偶发落 App 列表 ×1）均归档重跑，详见 checklist §8.7；**独立裁判 `judge-s1.md`：PASS（无阻断项）**。

## 输出格式（只输出这一段，不要解释过程）

```
VERDICT: PASS | FAIL
REASONS:
- [本机判据] local-verify.txt ok=true，含「判据全过」，sha256=…
- [闸+考试] gates.txt ok=true，4 闸 + 4 考试全绿
- [核心断言] executed=15，failures=0
- [CI 四 job] run #N：gates/logic/simulator/ipa 全 success
- [截图] 1 张，captured_at=… ≥ commit_time=…
MUST_FIX:
- （只写要补什么证据或修什么，不写代码建议）
```

**REASONS 的每条必须引用 manifest 里的具体字段和值**，不许写"看起来没问题"。

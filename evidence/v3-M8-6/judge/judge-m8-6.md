# v3-M8-6 独立裁判报告（judge-m8-6）

- 裁判：独立裁判（未参与 M8-6 实现；只读审查 + 本机只读复核，未改源码/测试/数据；未操作手机）
- 审查历史：
  - **r103 首轮**（2026-12-21 17:11–17:27）：commit `78c41ae9`；结论 **FAIL**（M1–M9）；旧 CI run `50755964353`（simulator 未完成，后已取消，不作证据）。
  - **r104 复审**（2026-12-21 18:14–18:35）：commit `d7e1fb37`（含 r103 全部 + N1/N2 + 裁判 M1–M6 修复 + G33 R9）；CI run `50773385577` 的 gates/ipa 绿、logic 1658/0 真实但**适配器 14 条 macOS 失败+假绿**；结论 **FAIL**（R1/R2）。
  - **r105 复审**（2026-12-21 18:42–19:22）：commit `97b2c690`（R1 adapter CI runner/macOS 平台修复 + R2 `NowPlayingArtworkPolicy` URL 归一 + 测试/自检/文档回填）；CI run `50782777355`。**R1/R2 的 CI logic 证据闭合**；gates ✅、logic ✅、ipa ✅（6,594,702 B / `03EB970A…` / audit 16/16）。**r105 复审结论后被新证据推翻**：simulator `50782777355` **完成但失败**（`Executed 149 tests, with 2 failures`，147 通过，2 条均为测试代码问题），且真机复验发现 **r105 新回归**（播放页顶栏 chevron/更多、快捷行收藏/音源出屏）；r105 作废，不作最终证据。
  - **r106 复审**（2026-12-21 21:27–00:12）：commit `7526070c`（修 r105 真机布局回归 + UI 用例环境隔离/缓存格式 + G33 R9 41 红）；CI run `50810913269`。gates/logic/ipa 绿（IPA 6,594,301 B / `55F6DE9D…` / audit 16/16）；**simulator 失败**（`Executed 149 tests, with 3 failures`，146 通过、0 skipped）：Sleep 第三处 25.0 MB、offline 全局「我的歌单」误命中最近播放、bilibili `isHittable`/invalid frame；r106 不 PASS。
  - **r107 复审**（2026-12-22 00:45–02:31）：commit `8e8070b4`（只改 UITests + phone_tool + 文档，产品代码与 r106 相同）；CI run `50844060960`。gates/logic/ipa 绿（IPA 6,594,348 B / `D64E5680…` / audit 16/16；可执行文件 `D78A8ADD…` 同 r106）；**simulator 失败**（`Executed 149 tests, with 2 failures`，147 通过、0 skipped）：r107 修的 Sleep 146/offline/BilibiliPeriod 三条均通过；失败换成同类底部懒加载辅助竞态的另两点：`testBilibiliPageSearchNoMatch`（`isHittableSafely` 读 frame 时元素已卸载）、`testShuffleDoesNotAutoOpenPlayer`（`revealAndTap` 直接 `exists && isHittable` → Activation point invalid）。r107 不 PASS。
  - **r108 复审**（2026-12-22 02:31–02:42）：commit `9a0584de`（只改 `DiscoverUITests` 辅助 + 文档）；CI run `50870036084`。**gates ✅、logic FAIL**（`Executed 1659 tests, with 1 failure`：`HeartbeatPlayRecorderTests.testOpenEventStaysInMemoryUntilTrackChangeThenClosesCompleted`，`新曲已开 open`；慢 runner 上 A 关闭事件落盘与 B 开 open 两段异步竞态），**simulator/ipa 被 logic 挡下未跑**；r108 的 149 未验证 r107 两条失败。
  - **r109 复审**（2026-12-22 02:41–05:20）：commit `01c4931f`（只改 UITests + `JZCoreKit/Tests` + 文档；产品 `Sources` 零改动）；CI run `50872021742`。gates/logic 绿（1659/0；Heartbeat passed）；ipa 被 GitHub 取消（runner_id=0、零 step、18:47:18→19:02:19）；simulator **失败 1 条**（`Executed 149 tests, with 1 failure`，148 通过、0 skipped）：`DownloadsUITests.testStatusLineAndSelectionCircleAreTappable`（`DownloadsUITests.swift:216`「没有温柔行」，97.8s；r106/r107 同用例通过）。r108/r109 的 Discover 辅助加固全部生效（BilibiliPageSearchNoMatch/Shuffle/BilibiliPeriod/offline/Sleep 均过）。
  - **r109 复审**（2026-12-22 02:41–05:20）：commit `01c4931f`（只改 UITests + `JZCoreKit/Tests` + 文档；产品 `Sources` 零改动）；CI run `50872021742`。gates/logic 绿（1659/0；Heartbeat passed）；ipa 被 GitHub 取消（runner_id=0、零 step、18:47:18→19:02:19）；simulator **失败 1 条**（`Executed 149 tests, with 1 failure`，148 通过、0 skipped）：`DownloadsUITests.testStatusLineAndSelectionCircleAreTappable`（`DownloadsUITests.swift:216`「没有温柔行」，97.8s；r106/r107 同用例通过）。r108/r109 的 Discover 辅助加固全部生效。
  - **r110 复审**（2026-12-22 05:24–05:35）：commit `2250941c`（只改 `DownloadsUITests.revealRow` + 文档）；run `50902684058`：gates ✅、**logic FAIL**（`HeartbeatEngineTests.testDiagnosticsCover...`，`plan:done` 等待竞态），ipa/simulator skipped；**静态审查另发现编译错误**：`revealRow` 删除了 `listBand`/`dragList` 定义却仍调用。r110 作废，已即时报 lead。
  - **r111 复审**（2026-12-22 05:37–07:52）：commit `6dce7c96`（恢复 `DownloadsUITests` listBand/dragList + `revealRow` 安全版、`HeartbeatEngineTests` 3 处 `waitForPlanningIdle`、文档；产品 `Sources` 零改动）；run `50905119592`：gates/logic/ipa 绿（1659/0；3 个 Heartbeat 用例 passed；IPA 6,594,369 B / `A081CD8F…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 15/16 同 r106）；**simulator 失败 2 条**（`Executed 149 tests, with 2 failures`，147 通过、0 skipped）：`DiscoverUITests.testNeteaseSubRowCloseKeepsSquareNeteaseSource`（:1753「子行失败不应影响酷我卡片」，scroll 返回后瞬态卸载）与 `DownloadsUITests.testSwipeDeleteCompletedRow`（:295「没有温柔行」，`revealRow` 210pt 窄带不收敛）。r111 不 PASS。
  - **r112 复审**（2026-12-22 07:52–10:20）：commit `4c80fa96`（只改 UITests + 文档，产品 `Sources` 零改动）；run `50929414136`：attempt 1 的 ipa/simulator 排队 15min 被 GitHub `cancelled`；attempt 2 重跑，gates/logic 沿用 success（1659/0；G33 29+29）、**ipa ✅**（6,594,301 B / `BFD504C7…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；**simulator 失败 2 条**（`Executed 149` 计数待 `v3-uitest.log` 核实；日志见 2 error）：① `DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue`（:2355 `stableFrame` 的 `target.frame` 抛 `Failed to get matching snapshot`；`discover.viewAll.bilibiliChart` 底部懒加载竞态，r106/r107 同类第三次）；② `DownloadsUITests.testRetryFailedRowLeavesFailedGroup`（:286「重试后行不见了」：r112 `revealRow` 删掉初始回顶，重试后行移到顶部、目标不在 AX，`stableFrame` nil 时一直 `dragList(up:true)` 越滚越远）。r112 不 PASS。
- 本报告为 **r113 待复审版**；r103–r112 审计轨迹保留在 §5。
- 审查时 CI：r112 run `50929414136` attempt 2：gates/logic/ipa success、simulator failure（10:14:05 结束）；r111 归档 `ci/r111/`；`ci/r112/` 待归档；r112 IPA 已核；r113 待推。
- 审查时工作树：HEAD `4c80fa96`；`evidence/v3-M8-6/` 未入库；r112 文档/manifest 待回填。
- **真机状态更新**：老板 20:44 重新接手机；r105 真机发现 N1 修法引入顶栏/快捷行回归；r106 已真机复验并已清理测试数据；手机 00:00 左右被取走；r107–r113 只改 UITests/测试/工具/文档，可执行文件均 `D78A8ADD…` → **r106 真机/清理证据直接复用**；18:11 豁免不再用于已重验项。

---

## §0 结论

**VERDICT: 最终 PASS（r116：CI run 51026584918 最终 run_attempt 6 四绿（gates/logic attempt 4、ipa attempt 5、simulator attempt 6）+ simulator 149/0/0（0 skipped、TEST SUCCEEDED）；IPA 6,594,293 B / cbcc9ae6… / audit 16/16 / 主程序 D78A8ADD… 同 r106；r113–r115 真机证据自洽；r116 只改 UITests/文档；§7 M1–M7 已闭合，§8 复核）**

> §7 为上一轮 FAIL 的审计历史（保留）；§8 为最终 PASS 复核结论。§0 以下及 §1–§6 为 r112 及更早轮次的历史审计轨迹。

一句话理由：r106 真机/清理/CI/IPA、r107 三条修法、r108/r109 Discover 加固、r109/r111 Heartbeat/Downloads 修、r112 的 squareCard 重扫与 `revealRow` 去窄带均成立；r112 的 gates/logic/ipa 已绿（IPA 6,594,301 B / `BFD504C7…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106），但 simulator 仍 2 条测试失败：
① `DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue`：`stableFrame` 里 `let f = target.frame` 在 `exists` 后元素瞬态卸载 → `Failed to get matching snapshot`；`discover.viewAll.bilibiliChart` 底部懒加载、滚动中逐帧读 frame/isHittable 是 r106/r107/r112 三次红的同一结构性竞态。
② `DownloadsUITests.testRetryFailedRowLeavesFailedGroup`：r112 `revealRow` 去掉初始回顶；重试后「七里香」移到顶部、目标不在 AX，`stableFrame` nil 时循环一直 `dragList(up:true)` 越滚越远 → 找不到行。**这是 r112 新引入的回归**。
两处均测试辅助、非产品；产品树仍同 r106。**r113 需（a）`revealRow` 恢复初始回顶并保留 `isHittable` 收敛；（b）Bilibili 两个调用点不再在滚动中逐帧读 frame/isHittable，改「固定滚到底→停稳→`waitForExistence`→tap」**（详见 §1A R5）。r113 四绿 + 149/0/0 + 文档收口后，才可最终 PASS。

- 最终 PASS 的闭合条件（详见 §4）：
  1. **C8 r113 四绿 + simulator 149/0/0**：gates/logic/ipa（r109/r112 先例：排队 15min 可能被 GitHub cancel，需 rerun；manifest 注明 attempt）与 simulator success；`Executed 149 tests, with 0 failures (0 unexpected)`、无 skipped、`TEST SUCCEEDED`；r112 两条（`testBilibiliModuleDisplayIdentityAndQueue`、`testRetryFailedRowLeavesFailedGroup`）及此前所有失败用例全过；归档 `v3-uitest.log`/`v3-simulator-evidence`；
  2. **C3 文档/manifest/证据**：r113 commit/IPA（可执行应仍 `D78A8ADD…`）/CI 四 job/149、r105–r112 失败/取消/编译错误如实保留、真机/清理复用说明、未验/豁免、裁判最终 PASS；`manifest`/verdict/README/FR/矩阵/plan/REPEAT/device 回填并重算 hash；`judge.verdict` 最终 PASS；证据 commit 与最终 head 对齐；
  3. 新证据交裁判复核后，更新 §0 为最终 PASS；任何一项失败则转 FAIL。
- **真机/产品已验证（r106 成立；r107–r113 可执行文件相同故复用）**：`shots_r106/` N1 整屏 + 顶栏/快捷行恢复（`02-player` y=100 `(76,62,88)`/y=2480 `(16,14,28)`）、N2 路径、M4 整行亮带含状态条（`26-row-flash-full`）、M1 QQ taoge 102、M2 雨夜 0.35s（首声未录音，如实）、M6 gcid 418/删除/替换、清理（旧 5 JSON sha=pre、Music 688、ImportedPlaylists 1/733、`50-clean-home`）。
- **r103–r112 处置**：M1/M2/M4/M5/R9 r104 修；M3/R2、M6/R1 r105 修；N1/N2 r105 真机通过但引入顶栏/快捷行回归（r106 修并真机验）；r105 2 失败、r106 3 失败、r107 2 失败、r108 logic 1 偶发、r109 1 失败、r110 logic 1 偶发 + 编译错误、r111 2 失败、r112 2 失败（均测试侧）；r113 修测试，待 149。

---

## §1A r105 → r106 复审发现（21:22–21:45）

### R5（r105）simulator 149 失败 2 条：均为测试代码问题，r106 已修，待 r106 149 复跑

- **r105 CI 事实**：`50782777355` simulator `completed/failure`；`build/v3-uitest.log`：`Executed 149 tests, with 2 failures (0 unexpected)`，无 skipped，147 通过，时长 7737s（18:59–21:11）。
- **失败 1**：`DiscoverUITests.testOfflineShowsFailureRowsAndNoFakeRows` — `DiscoverUITests.swift:223: XCTAssertFalse failed - 无 IMP 时不应出现「我的歌单」`。
  - 根因：**测试环境泄漏**。`DiscoverUITests.launch()` 在 `app` 上累加 `launchEnvironment`；前序 `testMyPlaylistsModule...`/`ViewAll...` 的 `JZ_DEMO_PLAYLIST_IMPORT=1` 被带进离线用例，导致 demo 歌单在离线启动时仍出现（真机/单跑不会）。r106 在 `launch()` 开头重置为 `["JZ_DEMO":"1","JZ_SKIP_SPLASH":"1"]` + extras。
  - 证据：失败时间线在 `testNeteaseSubRowFailureRetries` 之后、`testPlaylistDetailSearch...` 之前；离线用例前 24.8s 才检查 `label CONTAINS "我的歌单"`；当时 `discover.section.myPlaylists` 并未被断言（continueAfterFailure=false 提前终止）；MyPlaylists 4 个用例按 C/D/M/V 顺序遗留 demo 注入环境。**判为测试 bug，非产品回归**（r103/r104 无此问题；离线断言与产品“无 IMP 隐藏”口径一致）。
- **失败 2**：`SleepUITests.testPrefetchOnEntryAndCategorySwitchWarmsCacheWithoutDownloads` — `SleepUITests.swift:127: XCTAssertTrue failed - 进页预热后应缓存 21.0 MB，实际：已下载 0 个 · 本地 0.0 MB · 缓存 21 MB`。
  - 根因：`ByteText.megabytes` 对 `>=10 MB` 用 `%.0f MB`（整数无小数；`<10` 才 `%.1f`），产品实际「缓存 21 MB」（真机 r103 亦「缓存 35 MB」）；测试误写 `21.0 MB`/`25.0 MB`。r106 改断言为「缓存 21 MB」「缓存 25 MB」。**判为测试 bug，非产品缺陷**（`ByteText` 为既有单源格式，其他标签如 `本地 8.0 MB`/`0.0 MB` 仍符合其规则）。
- **闭合条件**：r106 simulator 149/0/0、无 skipped，且上述两条在 r106 通过；`v3-uitest.log`/artifact 归档。**r105 149 失败记录保留，r105 不作最终证据。**

**r106 simulator 实测（已取回 `v3-uitest.log`，`Executed 149 tests, with 3 failures`，146 通过、0 skipped）**：
- **Sleep 仍失败**：`SleepUITests.swift:146`（点已预热层后）仍是 `"缓存 25.0 MB"`，实际「缓存 25 MB」——r106 只改了 127/136 两处，**第三处漏改**；测试代码问题，改 146 行即可。
- **Discover offline 仍失败**：`testOfflineShowsFailureRowsAndNoFakeRows` 在 `v3-uitest.log` 中确认 **terminate 旧进程+新 launch**、`JZ_DISCOVER_FAIL=all` 生效（各失败行都出现），t=29.23s `label CONTAINS "我的歌单"` 命中。说明 `launch()` 重置 env 后问题仍在；**r105 的“launchEnvironment 累加”解释不完整，根因未闭环**。可能：`launchEnvironment` 旧键仍残留（重置未真正清掉）、或模拟器容器存在非空 `Data/ImportedPlaylists.json`、或「我的歌单」来自另一处 AX 文本/离屏元素。r107 需：默认显式 `JZ_DEMO_PLAYLIST_IMPORT=empty`、`app.terminate()` 后再 launch、断言语义收窄/加 `discover.section.myPlaylists` 不存在检查，并查清来源；不能再盲改。
- **新失败**：`testBilibiliPeriodSheetSwitchesPeriod` — `DiscoverUITests.swift:2333`：`scrollFromTopToHittable` 中 `target.exists && target.isHittable` 对 `discover.viewAll.bilibiliChart`（懒加载滚动中 frame 无效）读 `isHittable` 触发 `Failed to determine hittability ... Activation point invalid`。r105 该用例通过；属测试辅助的滚动竞态，非产品。r107 建议在 `isHittable` 前 guard `frame` 有效（width/height>0、坐标有限），无效继续滚。
- **结论**：r106 不能 PASS；r107 修 UI 测试并重跑 149/0/0。r106 产品/真机/清理证据仍有效（若 r107 只改 UI 测试）。

**r107 修复复核（commit `8e8070b4`；只改 UITests + phone_tool + 文档）**：
- **Sleep**：`SleepUITests.swift:146` 改 `"缓存 25 MB"`（127/136 已改）；全文件再无 `21.0 MB`/`25.0 MB` 断言（`21 MB`/`25 MB` 与 `1.0 MB`/`8.0 MB`/`0.0 MB` 符合 `ByteText` <10 MB 带小数、≥10 MB 取整规则）。**修法成立。**
- **offline 根因**：r107 改为 `hasText(containing: "我的歌单", ignoringRecent: true)` + `XCTAssertFalse(discover.section.myPlaylists)` + `XCTAssertFalse(discover.myPlaylists.card)`（`testModulesAppearInD09Order` 同步加 ignoringRecent/section/card）。**根因复核成立**：r106 `v3-uitest.log` 中 offline 用例确实 `Terminate 3582` + 新 launch、`JZ_DISCOVER_FAIL=all` 生效、`discover.section.recentPlays` 存在；`assertNoFixtureFakeRows()` 以 `ignoringRecent` 通过；而前序 MyPlaylists 用例播放的 `Demo 我的歌单曲 NNN` 标题含「我的歌单」并落 RecentPlays，全局 `hasText` 误命中最近播放行。r107 排除最近播放区块 + 直接断言 section/card 不存在，语义与原意「无 IMP 时模块不出现」一致；不是放水，是纠正断言范围。**修法成立**（r107 149 验证）。
- **bilibili**：新增 `isHittableSafely`（`exists` + frame width/height>0 且 min/max/mid 坐标有限才读 `isHittable`）；`scrollFromTopToHittable` 三处改用它，frame 无效继续小步滚。**修法成立**（r107 149 验证）；非产品问题。
- **产品不变**：`git diff 7526070c..8e8070b4 -- ios-v3/App ios-v3/Packages` 空；r107 IPA 与 r106 可执行文件 sha256 相同 `D78A8ADD…`；r106 真机/清理证据可复用（环境已清理、手机取走）。

**r107 simulator 实测（`Executed 149 tests, with 2 failures`，147 通过、0 skipped）**：
- r107 修的 3 条均通过（Sleep 146、offline、BilibiliPeriod）；失败换成同类底部懒加载辅助竞态的另两点：
  - `testBilibiliPageSearchNoMatch`（`DiscoverUITests.swift:2344`）：`isHittableSafely` 中 `exists` 后读 `frame` 时元素已卸载 → `Failed to get matching snapshot: No matches found`；
  - `testShuffleDoesNotAutoOpenPlayer`（`:2416`）：`revealAndTap` 直接 `target.exists && target.isHittable` → `Failed to determine hittability ... Activation point invalid`。
- 根因：首页底部懒加载模块（B 站榜/酷我热歌）小步滚动中瞬态进出 AX 树，`exists`/`frame`/`isHittable` 是多次独立快照，中途卸载即抛 XCTest 异常；r106 的 BilibiliPeriod、r107 两条、r108 待验的同类，命中点不同。

**r108 修法复核（`9a0584de`；只改 `DiscoverUITests` 辅助 + 文档）**：
- `stableFrame`（`exists`→等 0.4s→再 `exists`→frame 宽高/坐标有限才返回）+ `isHittableSafely`；`scrollFromTopToHittable` 两遍扫描（下扫→回顶→再下扫）；`revealAndTap` 命中用 `isHittableSafely`、方向用 `stableFrame`、不再直接 `frame/isHittable`；`revealMyPlaylistsCard` 最终断言/`tapArtistsChip` 循环/`assertNoForbiddenModules` 同步安全版。**方向正确**；0.4s 稳定 + 双 exists 能显著压小瞬态卸载窗口（但两次 exists→frame、stableFrame→isHittable 仍是独立快照，理论上仍有极窄窗口；XCTest 对 snapshot 消失无 try/catch）。两遍扫描 + 0.4s/步 + 26 次 swipeDown 可能使单次 helper 最坏 ~50–60s，需盯 r108 总时长（r107 UI 6467s，160min 上限尚有余量）。
- **残留同类风险（非阻断，建议后续）**：`revealMyPlaylistsCard` 的 `while !(card.exists && card.isHittable)`（:2813）与 `hittableElement`（:2211/:2216/:2234）仍直接 `exists && isHittable`；`revealBySmallDrag`（:2383）与 `reveal`（:2410）仍 `exists` 后直接读 `target.frame`；`tapArtistsChip` 锚点（:2895-2896）与收尾（:2910）仍直接 `isHittable`/`frame`；大量 `XCTAssertTrue(exists && isHittable)` 为页面内可见内容断言、风险低。若 r108 149 绿，这些可作为后续硬化项；若 r108 仍红，优先看是否命中这些残留点。

**r108 logic 失败（`Executed 1659 tests, with 1 failure`；simulator/ipa skipped）**：
- `HeartbeatPlayRecorderTests.testOpenEventStaysInMemoryUntilTrackChangeThenClosesCompleted`（`HeartbeatSignalStoreTests.swift:410`）`XCTAssertTrue failed - 新曲已开 open`。
- 根因：`await waitEvents(store, 1)` 等到 A 关闭事件落盘；B 开 open 是另一段异步推进；随后直接 `await recorder.hasOpenEvent` 在慢 runner 上抢在 B open 之前 → false。本机/常规 runner 通过；**测试等待竞态，非产品 bug**。
- r109 修：`stillOpen` 改 `await hasOpen(recorder)`（`hasOpen` = `waitUntil { await recorder.hasOpenEvent }`，3s/5ms 轮询；同文件其它用例已用）。**修法成立**；r108 的 149 未跑，r107 两条失败仍待 r109 验证。

**r109 辅助安全化复核（`01c4931f`）**：
- `hittableElement`/`hasHittableElement`/`scrollToHittable` 的过滤改 `isHittableSafely`；`revealBySmallDrag`/`reveal` 改 `stableFrame`（nil 继续拖/滑）；`revealMyPlaylistsCard` 循环改 `!isHittableSafely(card)`。覆盖我上条列的 4 处残留的 3 处；`tapArtistsChip` 锚点（:2895-2896）与收尾（:2910）仍直接 `isHittable/frame`（歌手页 chip 稳定，属低风险残留）；`assertNoForbiddenModules` 已 ignoringRecent。
- 性能注意：`isHittableSafely` 含 0.4s 稳定等待，`hittableElement`/`scrollToHittable` 对每个候选、`revealBySmallDrag`/`reveal` 每步都会等；r107 UI 总 6467s、r106 曾 7407s（160min 上限 9600s），r109 需盯总时长；若接近上限，优先减少候选上的重复 0.4s 等待而非盲目加大 timeout。
- 产品不变：`git diff 7526070c..01c4931f -- ios-v3/App ios-v3/Packages/Sources` 空；只改 UITests/`JZCoreKit/Tests`/文档。

**r109 simulator 实测（`Executed 149 tests, with 1 failure`，148 通过、0 skipped，7545s=125.8min）**：
- 唯一失败：`DownloadsUITests.testStatusLineAndSelectionCircleAreTappable`（`DownloadsUITests.swift:216`「没有温柔行」，97.8s；r106 69.6s、r107 65.5s 同用例通过）。`revealRow` 在页面未完全布局时读 `listBand`、直接 `isHittable`/`frame`，滚动方向依赖单次快照；慢 runner 下滚不到目标 → 返回不存在的行。**测试滚动辅助竞态，非产品缺行**。
- **r106/r107 的 Discover 五条与 Sleep 146 全部通过**：`testBilibiliPageSearchNoMatch`、`testShuffleDoesNotAutoOpenPlayer`、`testBilibiliPeriodSheetSwitchesPeriod`、`testOfflineShowsFailureRowsAndNoFakeRows`、`testPrefetch...` 均过；r108/r109 的 `stableFrame`/`isHittableSafely`/`revealAndTap` 修法被验证有效。
- r109 `ipa` job 从未分到 runner（`runner_id=0`、零 step、18:47:18→19:02:19）被 GitHub 标 `cancelled`；非 concurrency（无新 run、simulator 继续跑）；原因不可见；r109 IPA 未产出。

**r110 修法复核与编译错误（`2250941c`）**：
- 修法方向正确：`revealRow` 先等 `downloads.search`（10s）+ 至少一行（12s）+ 0.4s，再 `stableFrame`（exists→0.35s→再 exists→有限 frame）+ `isHittableSafely`；回顶 8 步（240pt）、扫描 `swipes+6`；不依赖单次快照。
- **编译错误**：r110 删除了 `listBand()`（原 :429）与 `dragList(up:distance:)`（原 :452）定义，但 `revealRow` 仍调用 `listBand()`（:413）与 `dragList(...)`（:420/:427/:429）。整个 `ios-v3/UITests` 仅 `ImportMetadataUITests.swift:245/252` 有这两个 `private` 函数（另一类，跨文件不可见）→ `DownloadsUITests` 无法编译：`cannot find 'listBand' in scope` / `cannot find 'dragList' in scope`。r110 的 gates/logic 会绿（不编译 UITests），ipa 可能绿（只编译 App），simulator 会编译失败；**r110 不能作为 149 候选**；已即时报 lead，待 r111 恢复 `listBand`/`dragList`（或内联/共享）。
- 另：`revealRow` 循环内 `:425` 仍直接 `target.isHittable`（在 `stableFrame` 有效 frame 之后读，风险低）；可顺手换 `isHittableSafely`。

**r111 修法复核（`6dce7c96`，run `50905119592` 05:37:44 起）**：
- `DownloadsUITests`：`listBand()`/`dragList(up:distance:)` 已原样恢复（:404/:412）；`revealRow` 保留等待+`stableFrame`/`isHittableSafely`（等 `downloads.search`+任一行+0.4s，回顶 8×240pt，扫描 `swipes+6`，循环内也换 `isHittableSafely`）；编译错误消除。**修法成立**。
- `HeartbeatEngineTests`：`-w` 实质只加 3 处 `waitForPlanningIdle()`：`:193`（testPlanRuns，prefetch 计数 2/`plan:done` 前）、`:1338`（testFallbackWait…，诊断前）、`:1463`（r110 失败的 diagnostics 用例，`waitForUpcoming(1)` 后）；`waitForPlanningIdle` 等 `snapshot.isPlanning == false`（`endPlan` 在 `plan:done` 写入之后），`shortlist/pool` 未加 idle（prefetch 计数保持），**修法成立**。
- 备注：`HeartbeatEngineTests.swift` 在 r111 由 LF 归一为 CRLF，`git diff` 显示全文件 1527 行变动，`git diff -w` 仅 3 处实质改动；与 repo 其它文件 CRLF 一致，无功能影响，仅 diff 噪音。
- 产品 `Sources` 零改动；r106 真机/清理证据继续复用。r111 四绿 + 149/0/0 前不写最终 PASS。

**r111 simulator 实测（`Executed 149 tests, with 2 failures`，147 通过、0 skipped，6424s=107.1min）**：
- 失败 1：`DiscoverUITests.testNeteaseSubRowCloseKeepsSquareNeteaseSource`（:1753「子行失败不应影响酷我卡片」）——`scrollToHomeElement("discover.square.card")` 返回后立即 `element(...).exists`，懒加载/慢 runner 下瞬态 false；r106/r107/r109 同用例过。
- 失败 2：`DownloadsUITests.testSwipeDeleteCompletedRow`（:295「没有温柔行」）——r109 是 `testStatusLine...` 同句；两用例都 `revealRow("温柔")`，一次红一个。根因：`revealRow` 要求行落在 210pt `listBand` 窄带内；慢 runner 一步拖过整条带（从带下到带上），循环在带两侧来回跳永不返回，而 `isHittable` 其实已可见。**测试辅助窄带不收敛，非产品**。
- r111 修的 `testStatusLine...`、Heartbeat 用例、Discover 之前失败均通过；r111 ipa 已核。

**r112 修法复核（`4c80fa96`；只改 UITests + 文档）**：
- `revealRow`：去掉窄带；`isHittableSafely(target)` 命中即返回；方向按 `stableFrame.midY` 相对 `app.frame.midY`（上→下拖、下→上拖、不存在→上拖）；保留等搜索框/任一行/0.4s 与 `stableFrame`；扫描 `swipes+10`（24 步）；不再初始回顶。**收敛性成立**（单调朝屏心 + 可点即停）；最坏 ~24×(0.35+0.25+0.2)≈19s/次。
- Discover 两处：`squareCard` 先 `waitForExistence(6)`（页顶通常 false）→ 未到再 `scrollToHomeElement(...,36)` → `waitForExistence(10)`；覆盖 scroll 后瞬态卸载（代价 +6s×2）。**修法成立**；残留同类直接 `.exists` 断言：:1346/:1648/:1775/:1780（r111 未红，若 r112 仍红优先看）。
- `listBand`/`dragList` 保留、`revealRow` 仍调用 `dragList`；无编译风险；产品零改动。

**r112 simulator 实测（attempt 2；`ci/r112/v3-uitest.log`：`Executed 149 tests, with 2 failures (0 unexpected)`、147 通过、0 skipped、6079.754s=101.3min）**：
- 失败 1：`DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue`（`:2355`）：`stableFrame` 的 `let f = target.frame` 抛 `Failed to get matching snapshot`（`exists` 后元素瞬态卸载）。`scrollFromTopToHittable` 每步滚动中读 `frame/isHittable`，是 r106 BilibiliPeriod、r107 BilibiliPageSearch、r112 BilibiliModule **三次同一类**；仅两个调用点，均 `discover.viewAll.bilibiliChart`。**结构性修法**：不再滚动中逐帧读 frame/isHittable；固定小步滚到底（滚动中只读 `exists`，安全）→停 1.0s→`waitForExistence(8)`→停稳后只读一次/直接 tap；`testBilibiliModuleDisplayIdentityAndQueue`（:1243）与 `testBilibiliPeriodSheetSwitchesPeriod`（:2970）改用它。继续加 0.4s/guard 只会换用例红。
- 失败 2：`DownloadsUITests.testRetryFailedRowLeavesFailedGroup`（`:286`「重试后行不见了」，145.6s）：重试后行移到顶部；r112 `revealRow` 删了初始回顶，目标不在 AX 时 `stableFrame` nil → 一直 `dragList(up:true)` 越滚越远。**r112 新回归**；修法：恢复初始回顶 8 步（`dragList(up:false,240)`），保留去窄带 + `isHittableSafely` 命中即停 + 方向屏心。
- 已通过：`testNeteaseSubRowClose...`（squareCard 修有效）、`testSwipeDeleteCompletedRow`、`testStatusLine...`、`testShuffle...`、`testBilibiliPageSearchNoMatch`、`testBilibiliPeriod...`；r112 ipa/gates/logic 绿；r112 IPA 6,594,301 B / `BFD504C7…` / audit 16/16 / 可执行 `D78A8ADD…` / payload 14/16 同 r106 已核。
- 结论：r112 FAIL；r113 修两处测试辅助（产品零改动）后重跑四绿 + 149。

### R6（r105 真机）N1 修法引入新回归：顶栏/快捷行出屏；r106 修，必须真机复验

- **真机证据（`evidence/v3-M8-6/device/shots_r105/`）**：
  - `02-player.png`（r105）：只看到居中标题「正在播放」、封面/歌名/平台、下载与歌词两个快捷图标、上一首/播放/下一首；**顶栏 chevron 与更多、快捷行收藏与音源、底栏列表循环与播放列表均不可见**。按图标间距推算页面内容宽约 2× 屏宽、居中元素可见、两侧元素被挤出屏。
  - `18-r103-player.png`（r103 对照）：chevron、更多、4 个快捷图标（收藏/下载/歌词/音源）、随机播放/列表循环与播放列表全部正常。
  - 同批 `02-player.png` 顶部 y=100 采样 `(53,82,115)`、底 y=2480 `(20,27,35)`，`18-r103-player.png` 两处 `(0,0,0)` → **r105 N1 整屏成立**（与 lead 采样一致，我本地 PIL 复核）；N2 `14-downloads.png` 显示「保存位置 › JZ 音乐 › Download/Music」完整、导入/编辑同排 → **r105 N2 成立**。
  - **根因**：r105 把 `PlayerBackdrop` 放成 `root` 的 `ZStack` 兄弟；真机封面加载后 `RemoteImage` 参与 ZStack 尺寸，`GeometryReader` 宽度被撑到约 2× 屏宽（模拟器 r105 `player-cover.png` 背景黑、封面未参与布局，4 个快捷按钮与顶栏都在 → **模拟器未暴露该回归**；只有真机+真实封面复现）。
  - **r106 修**：`root` 改回 `GeometryReader { page(...) }` + 根层 `.background(PlayerBackdrop(...).ignoresSafeArea())`（背景不参与布局、仍可铺到状态栏/Home Indicator）；保留歌词态双击回封面；G33 R9 扩为禁「page 内/根层 ZStack 兄弟」并加 2 条红样本（41 红+1 绿+1 skip）。
- **为什么必须真机复核**：r105 的模拟器 149 条中 player 用例全部通过，但真机顶栏/快捷行消失；r106 的布局修法能否在**真机+真实封面**下同时满足「整屏」+「不撑宽」只有真机截图能证明。必须 r106 真机 `02-player` 型截图：chevron/更多/4 快捷/底栏全在 + 状态栏/底部非纯黑；N1/N2 重验；随后 M1/M2/M4/M6 真机项。
- **r106 真机复核（我已看图+采样，`device/shots_r106/`，21:42–21:44 抓取）**：
  - `02-player.png`：顶栏 chevron/更多、快捷行 4 个（收藏/下载/歌词/音源）、底栏随机/列表循环+播放列表全部可见；y=100 `(76,62,88)`、y=2480 `(16,14,28)`（非纯黑）→ **顶栏/快捷行回归已修、N1 整屏仍成立**。
  - `04-downloads.png`：`保存位置 › JZ 音乐 › Download/Music` 完整 + 导入/编辑同排 → **N2 成立**。
  - `05-row-flash-a.png` 抓到亮带**展开中**（只覆盖主行局部）；`07-status-flash-b.png` 显示点状态条后进入「无损测试一」播放页 → M4 状态条命中/延迟动作成立；**整行+状态条最终态亮带无定格帧**，按代码+G33+命中证据接受，建议补一张展开后/Reduce Motion 截图（非阻断）。
  - M1/M2/M6 真机结果待 lead 归档（截至 21:46 未见）。

### R7（r106）代码/闸/测试审查（静态部分）

- **PlayerScreen**：`GeometryReader` 直接作 root；`.background(PlayerBackdrop(...).ignoresSafeArea())` 不参与布局宽度；与 r103 的 `page.background` 区别是 `.ignoresSafeArea()` 与挂点（root GeometryReader 而非 page）；r105 真机 N1 的整屏效果需在 r106 真机重验（因为 `.background` 挂点变了）。双击回封面手势仍在 backdrop 上；r106 真机/模拟器 Player 用例需确认可用。
- **G33 R9**：新增 `private func page(` 后禁 `PlayerBackdrop`、禁 `ZStack { PlayerBackdrop(`；41 红+1 绿+1 skip；本机 `g33_alignment_contracts.py`/`_test.py` 通过（562 文件）；CI gates 通过。**残余（非阻断）**：`ZStack { Color.black; PlayerBackdrop }` 这类非紧邻写法正则抓不到；`.background { PlayerBackdrop` 旧写法若在 `private func page` 之前也不会被抓；当前实现与考卷覆盖 r104/r105 两种实际回归，建议后续加结构/锚点更强的检查。
- **UI 测试修**：`DiscoverUITests.launch` 重置 env（每次 `setUp` 新 app + 重置，双重保险）；`SleepUITests` 21/25 MB 断言；两处均为测试代码，未改产品行为。**r106 simulator 必须 149/0/0 验证**。
- **r106 CI 已核**：run `50810913269`（head `7526070c`）：`gates` ✅（29+29，G33 41 红）；`logic` ✅（`Executed 1659 tests, with 0 failures`；`执行 14 条适配器测试（基线 14），0 失败`；runner 自检 ✔；`✅ 判据全过`）；`ipa` ✅（`JZ-Music-v2.5.3-7526070-r106-ios-unsigned.ipa`，**6,594,301 B**，sha256 `55F6DE9D21688187B7537B9FAABE1A6C42C6E6E94AFDC98FE3F0B4E25C424388`，audit 16/16；artifact 解包实核一致）；`simulator` **失败**（21:43:48–23:50:34；`Executed 149 tests, with 3 failures`；见 §1A R5）。
- **r106 真机已核（`shots_r106/`，21:42–22:00）**：
  - N1/回归：`02-player.png` 顶栏/4 快捷/底栏齐全 + 上下非纯黑（见 R6）。
  - N2：`04-downloads.png` 路径完整。
  - M4：`26-row-flash-full.png` 亮带**罩住主行+状态条「下载完成」**（整行）；`27-row-flash-expanding.png` 展开中；`05`/`07` 状态条命中进播放；`rowflash.mp4`/`statusflash.mp4` 录屏。
  - M1：`14-qq-result.png`/`18-taoge-result.png` 显示「已导入《2001-2010》102 首」（QQ taoge 分享链真机成功；`17-taoge-importing` 过程）。
  - M2：`30-preset-035.png` 点「雨夜」0.35s 已「正在播放（3）大雨+雷声+雨打窗」，`31`–`34` 与 `preset.mp4` 录屏；组合首层即播肉眼/录屏证据（音频本身由 lead 核听，我未听音）。
  - M6：`19`–`22-gcid-result.png` 酷狗 gcid 粘贴→导入 418 首「2026伤感情歌大全」；`23`/`24` 删除确认。
  - 清理：`41`–`48`（歌单删至空、下载清空、`48-downloads-empty.png`）。
  - **未验/待补**：`device/README.md` §8 尚未落盘（截至 22:03）；r106 simulator 149 待出。
- **r107 CI/IPA 已核（00:46）**：run `50844060960`（head `8e8070b4`）：`gates` ✅（29+29，G33 41 红）；`logic` ✅（`Executed 1659/0`；`执行 14 条适配器测试（基线 14），0 失败`；自检 ✔；`判据全过`）；`ipa` ✅（`JZ-Music-v2.5.3-8e8070b-r107-ios-unsigned.ipa`，**6,594,348 B**，sha256 `D64E56808709769016CB7A831E6EECE559B0C72620ECC0A6DD7B7D7DFECEFE24`，audit 16/16；artifact 解包实核一致）；`simulator` UI 运行中（00:33:50 起）。
- **r107 与 r106 同代码实核**：解包两版 IPA，`Payload/JZMusicHelper.app/JZMusicHelper` sha256 均 `D78A8ADDF877752D6DF7590C49594122A2E55454597B9A5DD92EFCB9D953CE9C`（21,774,264 B）；16 个 payload 文件 13 个 sha 相同，仅 `Assets.car`、`Metadata.appintents/extract.actionsdata`、`version.json` 因构建差异不同。r106 真机/清理证据对 r107 可执行文件有效。
- **r108（`9a0584de`）**：只改 `DiscoverUITests` 辅助 + 文档；`git diff 7526070c..9a0584de -- ios-v3/App ios-v3/Packages` 空；run `50870036084`：gates ✅、**logic FAIL**（`Executed 1659, 1 failure`，Heartbeat 测试竞态）、simulator/ipa skipped；r108 149 未跑。
- **r109（`01c4931f`）**：只改 UITests + `JZCoreKit/Tests` + 文档；`git diff 7526070c..01c4931f -- ios-v3/App ios-v3/Packages/Sources` 空；run `50872021742`：gates/logic 绿（1659/0，Heartbeat passed）、ipa 被 GitHub 取消（零 step/无 runner）、simulator 149/1 failure（148 通过；`DownloadsUITests.testStatusLineAndSelectionCircleAreTappable`「没有温柔行」）；r109 不 PASS。
- **r110（`2250941c`）**：只改 `DownloadsUITests.revealRow` + 文档；产品零改动；run `50902684058`：gates ✅、logic FAIL（`HeartbeatEngineTests` `plan:done` 等待竞态，1 failure）、ipa/simulator skipped；**静态审查另发现编译错误**（`listBand`/`dragList` 定义被删仍被调用）；r110 作废。
- **r111（`6dce7c96`）**：只改 `DownloadsUITests`（恢复 listBand/dragList + `revealRow` 安全版）、`HeartbeatEngineTests`（3 处 `waitForPlanningIdle`）、文档；产品 `Sources` 零改动；run `50905119592`：gates/logic/ipa 绿（1659/0；3 Heartbeat 用例 passed；IPA 6,594,369 B / `A081CD8F…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 15/16 同 r106）；simulator **149/2 failures**（147 通过；`testNeteaseSubRowCloseKeepsSquareNeteaseSource` :1753 + `testSwipeDeleteCompletedRow` :295）；r111 不 PASS。
- **r112（`4c80fa96`）**：只改 `DiscoverUITests`（两处 squareCard 等待/重扫）+ `DownloadsUITests`（`revealRow` 去窄带、isHittable 收敛）+ 文档；产品 `Sources` 零改动；run `50929414136`：attempt 1 ipa/simulator 排队 15min 被 GitHub `cancelled`；**attempt 2** 重跑；gates/logic 沿用 success；**ipa ✅**（6,594,301 B / `BFD504C7…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；**simulator FAIL 2 条**（`testBilibiliModuleDisplayIdentityAndQueue` :2355 `stableFrame` frame 竞态；`testRetryFailedRowLeavesFailedGroup` :286 `revealRow` 去回顶回归）；r112 不 PASS。
- **r113（`8e182e94`）**：只改 `DownloadsUITests`（`revealRow` 恢复初始回顶 8 步）+ `DiscoverUITests`（退役 `scrollFromTopToHittable`；新增 `scrollToBilibiliBottom`：滚动中只读 `exists`→停 1.2s→`waitForExistence`，两调用点改用它）+ 文档；产品 `Sources` 零改动；run `50953641121` 10:24:31 起；**gates ✅、logic ✅**（`Executed 1659, with 0 failures`；`执行 14 条适配器测试（基线 14），0 失败`；runner 自检 ✔；`判据全过`；逻辑 checkout 较慢 12min 但成功）；**ipa ✅**（`JZ-Music-v2.5.3-8e182e9-r113-ios-unsigned.ipa`，**6,594,321 B**，sha256 `EE31E165CDFE6E89833F218A23B6A72A73E33ADC5DB92798CB4D6CA927C6063A`，audit 16/16；`JZMusicHelper` 可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106，仅 `Assets.car` + appintents actionsdata 不同）；simulator 10:41:10 起、编译 10:45:43 起，**UI 10:50:45 起**，预计 ~13:00–13:10；r113 四绿 + 149/0/0 前不写最终 PASS。

---

## §1 r105 复核（R1/R2 已闭合；R3 文档基本收口；R4 已被 r105 失败/ r106 取代）

### ✅ R1（原 M6）已闭合：适配器 14 条在 macOS CI 真通过，假绿路径已封死

- **CI 证据（run `50782777355` logic，checkout `97b2c690`；`evidence/v3-M8-6/ci/r105/…`）**
  - `2026-12-21T10:47:34.622Z`：`Executed 1659 tests, with 0 failures (0 unexpected)`；`10:47:34.664Z`：`执行 1659 条测试（基线 1659），0 失败`。
  - `10:48:24.409Z`：**`执行 14 条适配器测试（基线 14），0 失败；日志 …/build/adapter-tests.log`**。
  - `10:49:12.712Z`：**`✔ 适配器 runner 自检：基线不满足时必红（exit 1）`** → `✅ 判据全过`。
  - 全日志无 `unbound variable`/`line 60` 错误；`NowPlayingArtworkPolicyTests` 4 条（含 `testLocalSidecarWithSpacesAndCJKMatchesAfterURLNormalization`）逐条 passed；gates 29+29（G33 R9）通过。
  - `build/adapter-tests.log` 在 success 时未单独上传，但脚本成功汇总只在 `EXIT==0` + 日志含 `Executed N tests, with 0 failures` + 无 skipped + `N>=14` 时才打印；`verify.sh` 又独立校验必须出现「执行 .* 条适配器测试」汇总；selftest 用 `MIN=999` 证明失败路径非 0 且原因正确。三者合起来足以证明 14 条真跑过；建议下一版顺手把成功的 `build/adapter-tests.log` 也上传（非阻断）。
- **修复核对**：`tools/dev/run_adapter_tests.sh` 已改 `${EXIT}`/`printf`、`cleanup(){ local status=$?; … exit "$status"; }`、生成包 `.macOS(.v14)`、失败打印日志尾 60 行；新增 `run_adapter_tests_selftest.sh` 并接入 `verify.sh --logic-only`；`verify.sh` 校验成功汇总行并 `bash -n` 预检；workflow paths 纳入两个 runner 脚本、失败 artifact 增 `adapter-tests.log`。**R1 关闭。**
- **r104 事实保留**：r104 run `50773385577` 的 logic 确实失败并假绿（`09:52:45.794 EXIT�: unbound`），文档已改为如实记录；不再把旧 run 当证据。

### ✅ R2（原 M3 本地旁车）已闭合：URL 归一比较 + 4 条测试通过

- **代码**：`NowPlayingArtworkPolicy.swift` 改为 `let expectedArtwork = current.coverURL.flatMap { URL(string: $0) }; guard item.artworkURL == expectedArtwork`；nil==nil 视为匹配；远程/本地均按 URL 相等比较。
- **测试**：`NowPlayingArtworkPolicyTests` 4 条（音乐命中、助眠不串、元数据/封面不符拒绝、本地旁车空格/CJK + `file://`）；CI logic 逐条 passed（1659 总测试含这 4 条）；本机与 CI 一致。
- **残余**：`NowPlayingCenter` 的 MediaPlayer 集成未做（JZAudio 含 UIKit，未进 logic 宿主），锁屏真机老板 18:11 豁免；按「未验（老板豁免 + 集成测试缺口）」登记，不要求补手机。**R2 关闭。**

### R3（残余，P2 文档/manifest 收口；不阻断 CI 149，但阻断最终 PASS）

- **19:19 复核：C3 主体已闭合。** `manifest.json` 已重生成：`product_commit=97b2c690`、r105 CI run `50782777355`（gates/logic/ipa 绿、simulator in_progress）、IPA 6,594,702 B / `03EB970A…` / audit 16/16、`device.core_verified` 改「r102 占位 vs r103 本包全有图」、`residuals` 删 R2 旧缺陷改「NowPlayingCenter 未做 MediaPlayer 集成测试（策略单测 4 条）」、`ci-simulator` detail 指 `ci/r105/v3-uitest.log`、`judge=CONDITIONAL_PASS`、r103/r104 退役记录；`verdict.md`/`README.md`/`FR-TRACE`/`SIMULATOR-VERIFY-MATRIX`/`plan`/`REPEAT`/`ci/README` 已按 r105 回填；N1/N2 口径（无 `player-backdrop-fill.png`/`downloads-path-full.png`、N2 无视觉图）已写明；r105 `ci/r105/` 含 run/jobs/logs/audit，r104 目录保留假绿失败日志。
- **仍余小项（最终证据 commit 前收）**：
  - `FR-TRACE.md:749` `NowPlayingArtworkPolicyTests 3`→4；`:749/:750` `vidence`→`evidence`；`:749`「CI 149/14 待 r105」→「r105 logic 14/0 已证、simulator 待出」；`:750` 裁判行→r105 条件 PASS；`:761` r104「logic 仅 1659/0 真实」→`1658/0`；`:756` 的「待 r105 CI 证」已由后文改为已证，可统一。
  - `SIMULATOR-VERIFY-MATRIX.md` `M-E16` 与 §六.四 item 6 仍「CI 14 条待 r105 run」→已证；`M-E14` 写 simulator「19:18 起」。
  - `evidence/v3-M8-6/ci/README.md` r105 段仍「待回填/ipa 待回填」→补 r105 ipa 已绿与 simulator 待出；`README.md` `judge/` 行仍「r104 复审后更新」→补 r105 条件 PASS。
  - `manifest.files` 中 `README.md` sha 与当前文件不匹配（19:09 生成后 README 又改，其余 23 项匹配）；149 后回填 `ci-simulator`/`judge`/`ci_r105_local`/`ci.updated_at`，**重算全部 hash（含最终裁判报告）**。
  - `REPEAT-OFFENSES.md` 行号 38→40（39 缺号），建议 40/41/42 顺延 39/40/41 或注明跳号。
  - simulator 起跑时间口径：`verdict` 18:58、README/plan/矩阵 19:18、API 实测 step 7 UI `10:59:11Z`（18:59:11）；建议统一为「18:59 起」或「~19:00 起」。
- **为什么仍是闭合项**：这些不改变产品/CI 结论，但交付口径要求证据与文档一致；manifest 需与最终裁判报告/最终 head 对齐，否则无法作为交付清单。

### R4（已由 r105 失败/r106 取代；原 r105 simulator 闭合项）

- **r105 结果（已作废）**：run `50782777355` 的 `gates`/`logic`/`ipa` 绿（checkout `97b2c690`；IPA 6,594,702 B / `03EB970A…` / audit 16/16）；`simulator` 完成但**失败**：`Executed 149 tests, with 2 failures`（147 通过；两失败均为测试代码问题，见 §1A R5）。r105 的真机复验又暴露 **N1 修法导致顶栏/快捷行出屏**（见 §1A R6）。**r105 不作最终证据。**
- **r106 取代**：commit `7526070c`；run `50810913269`；gates/logic/ipa 已核通过（IPA 6,594,301 B / `55F6DE9D…` / audit 16/16）；simulator UI 运行中；真机复验待出。r106 的闭合要求见 §1A R5–R7 与 §4 C7/C8。
- **N1/N2**：r105 真机 N1 整屏成立（y=100 `(53,82,115)`、y=2480 `(20,27,35)` vs r103 `(0,0,0)`）、N2 路径完整（`14-downloads`）；但 r105 顶栏/快捷行回归；**r106 必须重验 N1/N2 + 顶栏/快捷行**。
- **老板 18:11 豁免状态更新**：老板 20:44 重新接手机，N1/N2/顶栏/快捷行/M1/M2/M4/M6 已进入实际真机复验；18:11 豁免不再适用于这些项；其余未验项（删除/清空/断网、App 认领、助眠离线/P50-P95、L4 录屏、锁屏真机、AX5/VoiceOver 等）仍如实登记。

---

## §1.2 r103/r104 项处置（r105 状态）

| 项 | r104/r105 处置 | 裁判复核（r105） |
|---|---|---|
| M1 QQ taoge 分享链 | `ImportRules.swift:175-178` 允许 `taoge.html`；`PlaylistImportRulesTests:17-25` 加 taoge 长链/分享文案/反例；`PlaylistImportEngineTests:454-469` 加短链落地 taoge | **CI 1659/0 已跑过**（属 JZCoreKit）；真机 taoge 未验（老板豁免）；**关闭** |
| M2 助眠组合首层先响 | `SleepEngine+Prepare.swift:78-82` 就绪即 `updateTicker()`；`SleepEngineTests:2440-2447` `advance(0.2)` 断言 mixer 音量 >0 | **CI 1659/0 通过**；真机组合录屏未验（豁免）；**关闭** |
| M3 锁屏助眠串图 | `NowPlayingArtworkPolicy` 四元组 + provider 过滤；r105 改 URL 归一比较 + 本地旁车空格/CJK/file URL 测试（4 条） | **CI 1659/0 4 条全过**；助眠串图/本地旁车误拒均修；`NowPlayingCenter` 集成/真机锁屏未验（豁免）；**关闭** |
| M4 下载行状态条亮带 | `JZRowShell`/`JZRowButton` footer（亮带罩主行+footer，footer 不进主 Button 朗读）；`DownloadRow` 状态条作 footer；G33 R9 守 | **代码/G33 成立**；UI 回归待 r105 simulator 149；真机亮带豁免 |
| M5 恰好 1000 误报截断 | Kuwo/Kugou 先判 `total <= maxSongs`；适配器测试 1000/1001 | **代码成立**；**r105 CI 14 条适配器测试真通过**（含 Kuwo/Kugou 1000/1001）；真机未验（豁免）；**关闭** |
| M6 适配器测试入 CI | 14 条正式入库 + `run_adapter_tests.sh`；r104 macOS 失败+假绿；r105 修脚本/平台/汇总校验/自检 | **r105 CI 真通过**：`14 条（基线 14），0 失败` + selftest + `判据全过`；**关闭** |
| M7 被验身份 | r104 `d7e1fb37` → r105 `97b2c690`；r105 CI run `50782777355`；r105 IPA 6,594,702 B / `03EB970A…` / audit 16/16（artifact 实核一致） | 产品树 = `97b2c690`；gates/logic/ipa 已绿；**仅 simulator 待闭合**；最终 head 与证据需对齐 |
| M8 证据/文档 | `verdict.md`/`cleanup.md`/README/矩阵/FR/REPEAT/plan 回填；假声明已改「r104 失败+假绿→r105 待证」；Cover 12+7、首声、M-G5、重号已修 | **大部分闭合**；manifest 缺、少量旧数字/旧 run 引用待收口（R3） |
| M9 CI 149 | r103/r104 run 均被取代；r105 simulator 18:51 起来 | **待闭合（R4）** |
| N1 播放页整屏 | `PlayerScreen.root` 根层 ZStack + `PlayerBackdrop(...).ignoresSafeArea()`；保留歌词双击；G33 R9；旧 86 黑边证据 | **代码/闸成立**；r105 `player-cover` 模拟器截图待 artifact；真机老板豁免 |
| N2 下载路径截断 | `DownloadHeader` 行距/内边距收紧 + `minimumScaleFactor(0.85)`+`layoutPriority(1)`；G33 R9 | **代码/闸成立**；无下载页视觉截图（CI 导出不含下载页），按「代码+G33、无视觉图、真机老板豁免」登记；**关闭（按豁免口径）** |

---

## §1.3 非 MUST_FIX 建议（延续 r103，不阻断）

1. **行 inset 单源**：计划 A-3 的 `SongListSurface` 仍未落地；`.listRowInsets`/`.listRowSeparator` 在 `SongRow`、`SearchScreen`、`DiscoverListScaffold`、`RecentPlaysScreen` 各写一遍。建议真正收口。
2. **播放页背景仍绕过 `TrackArtwork`**：`PlayerBackdrop` 仍消费原始 `model.current?.coverURL`；兜底补图时主封面有图、背景无图。建议消费同一 `CoverResolution`。
3. **封面预算口径**：`maxExternalLookups=2` 按腿计数，iTunes 腿内 tw→hk 可 2 次 HTTP，最坏单首 3 次 HTTP；建议明确或在预算内计数。
4. **本地导入写盘失败不可见**：`DownloadRecordStore.save` 吞错、`DownloadEngine.insertImported` 恒返回全部 ids，`ImportEngine.commit` 的回滚分支在 live 不可达；建议暴露保存失败。
5. **App 目录认领重复项**：同内容不同路径仍显示「待认领」，认领时被去重跳过；建议标「已在库中」/报告可见；真机 I-2 仍未闭环（豁免）。
6. **S1/S4/S5/原唱徽标**：已在计划下一轮入口登记；建议保持。
7. **适配器测试工程化**：r105 已修好 macOS 路径（`.macOS(.v14)`/bash 3.2/汇总校验/自检）；长期看仍应给 `JZMusicAdapters` 真正的 test target（或拆出可跨平台测试的 target），避免复制源码与平台漂移。
8. **CI 证据留存**：logic job 成功时不传 artifact；建议至少上传 `build/adapter-tests.log` 与 `verify-logic.log`（r105 成功汇总已在 job log，可核；归档原日志更稳）。

---

## §2 逐项核对表（r105 状态）

> 状态口径：**已验**=代码+匹配证据；**部分**=代码+局部证据/待 CI；**未验（豁免）**=老板 18:11 明确不补真机，按代码/单测/闸/模拟器证据；r103/r104 详细对照见 §5。

| # | 项 | r105 状态与证据 |
|---|---|---|
| 1 | 发现页去月亮、只留侧栏助眠入口 | **已验**（r103 真机 A/B 72↔90、05 侧栏；代码/G26 R10；r104/r105 未改；r105 模拟器回归待 149） |
| 2 | 助眠首点慢：并行/重入/加载态/预热 + 组合首层先响 | **部分**：r103 真机单层 UI 2.4s 进入播放/加载态/缓存 35MB；M2 ticker+音量断言已修（CI 1659/0）；组合/预热 P50/P95/真机组合未验（豁免）；**首声仍无录音** |
| 3 | 列表 80pt/短平台名/单行副行/B站去胶囊/队列/下载/识曲版本/首页模块 | **部分**：r103 真机抽样（113/85/93/84/03/87/111）；标准行 80/短名/槽位/队列/识曲历史测试在 149 待跑；歌手页/B站整页/最新整页未真机（豁免） |
| 4 | 点击反馈盖整行（含爱心/状态条） | **部分**：r103 心形不播行/不跳页已验（113→114）；M4 footer 亮带代码 + G33 R9 成立；**下载行亮带/整行亮带 60fps 未录屏**；r105 模拟器回归待 149；真机豁免 |
| 5 | 下载页导入/可见入口/空态 CTA | **已验（核心闭环）**：r103 一次打开导入 2 首（import.log/688→690/Data 2 条）；空态/非空入口/行右列已验（94/111）；App 认领/重名/批量/错误/取消未验（豁免）；路径截断 N2 代码+G33，无视觉图；真机豁免 |
| 6 | 收藏心形 16/16/20、命中 44 | **部分**：r103 观感（113/86）+ 代码/单测；命中 44 未实测；r104/r105 未改；模拟器 149 待 |
| 7 | 四平台歌单导入/短链/替换/截断/迁移/UI | **部分（核心已验）**：r103 真机 QQ 102/Kuwo 329/Kugou 83 + 旧网易 733 迁移；M1 taoge 代码/测试通过；M5 1000 边界代码 + r105 CI 适配器 14 条通过；网易新链/taoge/短链/gcid/删除清空真机未验（豁免）；旧网易迁移已验证 |
| 8 | 搜索联想/历史/收键盘/状态行 | **已验（核心）**：r103 真机 91/92/93；r104/r105 未改；失败/空态/范围/定位/翻页/清空历史未真机（豁免）；模拟器 149 待 |
| 9 | 封面兜底（固定槽/严格身份/缓存/下采样/锁屏同源） | **部分**：r103 真机最近/两难/播放/Mini/搜索抽样；Cover 28 测试（9+12+7）；M3 助眠串图 + r105 本地旁车 URL 归一（4 条 CI 通过）；离线/请求数/锁屏真机/本地内嵌封面未验（豁免）；播放页背景仍裸 URL（建议） |
| 10 | PM Top10（G1–G10）+ S2/S3/S6 | **基本覆盖**：r103 真机 G1/G2/G3/G4(去重)/G5/G7/G8/G10/S2/S3/S6；G4 截断 N2 代码+G33（无视觉图）；G6 歌手页/网易榜 UI 待 149；G9 待 149；r104/r105 未回退 |
| 11 | 拍板口径（范围/心形/封面/预热/迁移/PM/键盘/B站/入口/不自动播放/公开歌单/短链白名单/整次失败不落盘/>1000/gcid） | **主体**：旧数据 5 JSON 哈希不变、733 迁移、3/4 真机；>1000 边界 M5 代码+CI 14 条通过；四平台/短链/gcid 真机未验（豁免）；N1/N2/M4 代码+G33 |
| 12 | 旧数据 688/252/50 不迁移不删改 | **已验**：pre/post 5 个旧 JSON sha 不变、Download/Music 688→690、Staging 0、Data 2/4/0（r103 真机，r104/r105 未重装复验但产品未改数据路径） |
| 13 | 真机证据诚实性 | **基本诚实**：device/README 已改首声表述、登记老板豁免/N1/N2/cleanup；A/B/HID 63/81 证据成立；CI 假声明已在 r105 文档中改为如实记录；少量旧数字/引用待 R3 |
| 14 | 结构边界（一套行/短名/封面/导入/歌单；旧线冻结；App 3 文件；无 entitlements/App Group/CarPlay） | **主体成立**：G33 R1–R9 通过（562 文件）；旧线冻结+自检；r104 IPA audit 16/16；r104/r105 无新 App 文件；行 inset 重复/背景裸 URL/预算见建议 |
| 15 | 新问题 N1/N2/R9 | N1 代码+G33；N2 代码+G33；R9 闸+4 红样本；**N1 待 r105 `player-cover` 截图；N2 无视觉证据（已按豁免口径改文档）**；真机豁免 |
| 16 | 适配器测试/四平台真实链路 | **已闭合（CI）**：r105 logic `执行 14 条适配器测试（基线 14），0 失败` + runner 自检 + `判据全过`；Netease/taoge/短链/gcid 真机豁免，仅本地/夹具 + CI 适配器测试 |
| 17 | 交付物/CI 状态 | `97b2c690`；gates ✅、logic ✅（1659/0 + 14/0 + 自检）、ipa ✅（6,594,702 B / `03EB970A…` / audit 16/16）；simulator UI 运行中；manifest 初版已生成；文档少量残留待收口 |

---

## §3 数字/证据核对（r105）

### §3.1 Git / 版本 / 工作树

| 项 | 实测 |
|---|---|
| r105 commit | `97b2c6905b128b3e589eadd5d9b896bb2507723f`，`M8-6 r105: 修裁判 R1/R2…`（18:41:54）；父 `d7e1fb37`；基线 `812304d2` |
| 产品树 | 审查时 `ios-v3` 干净 = `97b2c690`；`git diff 78c41ae9..97b2c690 -- ios/` 空（旧线未动）；r105 无新 App 文件；`git diff --stat d7e1fb37..97b2c690` = 12 files（policy+tests、runner/selftest/verify/workflow/baseline、docs） |
| 版本 | 仍 `2.5.3 (5)`（`Version.xcconfig`）；以 run 号区分 r103/r104/r105 |
| 工作树 | tracked 干净；`evidence/v3-M8-6/` 未入库；`manifest.json` 初版已生成（18:58；待 149 后回填） |
| 旧线冻结 | `ios/` diff 空；r105 CI gates 旧线冻结+篡改自检通过 |

### §3.2 CI run `50782777355`（r105；截至 18:52）

- head = `97b2c690`；`gates` ✅、`logic` ✅、`ipa` ✅；`simulator` **UI 运行中**（18:58 起；无 UI 结果/artifact，截至 19:03）。
- `gates`（checkout `97b2c690`）：`29 道闸 + 29 场考试 = 58` 全绿（G33 R9 PASS）；pbxproj 138 objects/3 target；旧线冻结+自检通过；`✅ 判据全过`。
- `logic`（checkout `97b2c690`；`.tmp_m8_6/ci_r3/r50782777355-logic….log` / `evidence/v3-M8-6/ci/r105/`）：
  - `10:47:34.622Z` `Executed 1659 tests, with 0 failures (0 unexpected)`；`10:47:34.664Z` `执行 1659 条测试（基线 1659），0 失败`。
  - `10:48:24.409Z` **`执行 14 条适配器测试（基线 14），0 失败；日志 …/build/adapter-tests.log`**（22 秒级真实运行，非 2.6s 立即失败）。
  - `10:49:12.712Z` **`✔ 适配器 runner 自检：基线不满足时必红（exit 1）`** → `✅ 判据全过`；全日志无 `unbound`/`line 60`。
  - `NowPlayingArtworkPolicyTests` 4 条逐条 passed（含 `testLocalSidecarWithSpacesAndCJKMatchesAfterURLNormalization`）。
  - 成功时 `build/adapter-tests.log` 仍不单独上传；但成功汇总只会在 `EXIT==0` + `Executed N tests, with 0 failures` + 无 skipped + `N>=14` 时打印，且 `verify.sh` 独立校验汇总行；selftest 用 `MIN=999` 证失败非 0。证据链成立；建议后续成功也归档 adapter log（非阻断）。
- 本机 r105 `verify.sh`（`ci/local-verify-r3-20261221-1840.log`）：29+29、`1659/0`、`执行 14 条适配器测试（基线 14），0 失败`、`✔ 适配器 runner 自检…`、`✅ 判据全过`；本地 G33 闸/考试（562 文件）通过。
- `ipa` r105（checkout `97b2c690`）：版本/Widget/URL scheme/无 App Group 通过；audit 16/16；IPA `JZ-Music-v2.5.3-97b2c69-r105-ios-unsigned.ipa`，**6,594,702 B**，sha256 `03EB970A618FE61778F84F21AAC11897F8005F3D64C9FC90FBF47AD3005FC5FE`；**artifact 实核**：解包 IPA 哈希与 `evidence/v3-M8-6/ipa/` 一致，`ipa-audit-r105.json`/artifact audit/`ci/r105/ipa-audit.json` 同为 `B08C7366…`；audit 16/16。r104 IPA 6,595,771 B / `3A922AE0…` 仅作历史。
- 源码 UI 用例：149 个 `func test`（旧 136 + 净 13；14 新增/1 改名）；r105 结果待 simulator。
- 旧 run：r103 `50755964353` 已取消；r104 `50773385577` gates/ipa 绿、logic 1658/0 真实但适配器 14 条失败+假绿，simulator 被 r105 按 concurrency 取消；均不作最终全量证据。

### §3.3 真机证据（r103；r104 未补手机，老板 18:11 豁免）

- 5 个旧 JSON 前后 sha 全同：`downloads.json cd482791…`、`favorites 3ea294fd…`、`recent 30bbcca3…`、`my_playlists 72e8e9dd…`、`search_history 3f15545c…`；`Download/Music` 688→690；`ImportStaging` 0；Data/Downloads 2；Data/ImportedPlaylists 4（kugou 83 / kuwo 329 / qq 102 / netease 733）；旧 `my_playlists.json` 未改；raw 拉取文件哈希与快照一致（r103 已核）。
- r103 真机已验核心：发现无月亮/侧栏入口（72↔90/05）；搜索 `qing` 联想 4 条/历史紧凑/收键盘/状态行（91/92/93）；导入一次打开 2 首（96–110/import.log/111）；QQ 102/Kuwo 329/Kugou 83 导入（30/48/51）；旧网易 733 迁移（76/84/85）；我的歌单顺序/详情/点行整列/队列（84/85/86/87）；封面 A/B（72/90/03/86）；心形不播行（113/114）；设置主题（21c）；HID 丢字 `63/81` 证明非 App 拒链。
- 未验（老板豁免）：N1/N2 真机、QQ taoge/网易新链/短链/gcid、删除/清空/重导入/重启/断网、App 认领、重名/批量/错误/取消、助眠离线/组合/P50-P95、L4 亮带 60fps、锁屏、心形命中 44、歌手页行高、搜索失败/范围/定位/翻页/清空、AX5/VoiceOver/Reduce Motion、明暗全屏；测试数据未清（`device/post/cleanup.md` 已建）。
- 首声：`13/14` 仅证明 UI 2.4s 从「正在加载」进「正在播放」；**首声未录音**；`device/README.md:66` 已改正。

### §3.4 闭环/修复证据（r105）

- M1：`PlaylistImportRulesTests` taoge 长链/文案/反例；`PlaylistImportEngineTests` 短链落地 taoge → JZCoreKit 1659/0 CI 通过。
- M2：`prepareLayer` 就绪 `updateTicker()`；`SleepEngineTests` 首层 mixer 音量 >0 → CI 1659/0 通过。
- M3：`NowPlayingArtworkPolicyTests` 4 条（含本地旁车空格/CJK/file URL）→ CI 1659/0 通过；r105 URL 归一修复 R2；provider 接线在 r104 IPA 编译通过；`NowPlayingCenter` 集成/真机锁屏未验（豁免）。
- M4：`JZRowShell`/`JZRowButton` footer + `DownloadRow` footer；G33 R9 通过；UI 回归待 r105 149。
- M5：Kuwo/Kugou total 边界 + 1000/1001；**r105 CI 适配器 14/0**（含该边界）通过。
- M6/R1：r105 CI `执行 14 条适配器测试（基线 14），0 失败` + selftest + `判据全过`；r104 假绿已修并如实记录。
- N1/N2/R9：代码+G33 R9（4 红样本；40 红+1 绿+1 skip；锚点 46；562 文件）通过；N1 `player-cover` 待 r105 149；N2 无视觉证据（按豁免口径登记）。
- 老板 18:11 豁免：真机补验/清理不做，按「未验（老板明确不补）」登记；不要求补手机。

---

## §4 条件闭合记录（r106；供 lead 回填/复核）

> 本节所有项闭合后，裁判重新复核并更新 §0 为最终 PASS；未闭合前不得发群、不得在 `verdict` 写「可交付」。

### C1（P0）适配器 CI 真通过（R1）—— ✅ 已闭合（r105 证；r106 复证）

- [x] r105 runner 修复（`${EXIT}`/cleanup 保码/`.macOS(.v14)`/失败日志/verify 汇总校验/selftest/workflow paths）后，r105 logic `14/0 + 自检`；**r106 logic 再次实核** `执行 14 条适配器测试（基线 14），0 失败` + 自检 + `判据全过`；r106 `Executed 1659 tests, with 0 failures`。
- 非阻断建议保留：成功时也上传 `build/adapter-tests.log`。

### C2（P1）M3 本地旁车路径（R2）—— ✅ 已闭合（r105 证；r106 复证）

- [x] `NowPlayingArtworkPolicy` URL 归一；4 条测试在 r105/r106 CI logic 通过；1659/0。残余：`NowPlayingCenter` MediaPlayer 集成未做、锁屏真机未验（如实登记）。

### C3（P1）文档/证据回填（r107 → r116）—— ✅ 已闭合（§8 复核）

- [x] r107 commit `8e8070b4`、IPA 6,594,348 B / `D64E5680…` / audit 16/16、executable 同 r106 `D78A8ADD…`、CI run `50844060960` gates/logic/ipa、r106 失败/3 测试 bug 与 r107 修复、真机/清理复用说明、r105/r106 失败作废记录、未验/豁免已写入 manifest/verdict/README/FR/矩阵/plan/REPEAT/ci README；
- [x] `manifest` r107 已生成（product_commit=8e8070b4、IPA、executable_same_as_r106、193 张截图 sha、清理、declarations、ci_r106/r105/r104/r103 退役、judge 暂 FAIL(r106)）；`ci/r106` 失败日志/`v3-uitest.log`/zip、`ci/r107` logs/audit、`ipa-audit-r107.json` 已归档；
- [x] `manifest.files` 的 `README.md`/`verdict.md` hash 当前不匹配（r107 生成后文档又改），最终重算全部 hash（含最终裁判报告）；r116 manifest 已重算，§8 复核 88/88 哈希匹配（写入 §8 后 judge hash 由 lead 按约定后置更新）；
- [x] 149 后回填 `ci-simulator` success/ok、`ci.updated_at`、`judge` 最终 PASS、README/verdict/matrix 「149 运行中/待出」→ 实际结果；若最终 head 为 `a041e356`（dev 手机连接）注明其产品树与 `8e8070b4` 相同、CI run 仍对应 `8e8070b4`；r116 已回填 149/0/0 与 ci-simulator，`judge` 最终 PASS 由 lead 在 §8 PASS 后回填；
- [x] 残余小项：`verdict` 顶部仍写「r106 simulator 仍在运行/21:43:48」；README `ci/` 行 r106「artifact 待补」/缺 r107、`ipa/` 行仅 r106、`judge/` 行仍 r106；FR `:743` taoge/gcid/删除/替换真机已验（需确认已改）；FR `:749` R9 4→5 红样本；`REPEAT` 编号顺序；`evidence/v3-M8-6/` 入库与最终证据 commit。（r107 后经多轮更新；r116 README/verdict/FR/matrix/plan/REPEAT 已一致，§8 复核）

- [x] r116 文档/manifest 已按 r116 回填（README/verdict/ci README/device/FR/矩阵/plan/REPEAT）；manifest 77 个 `files` 哈希与 criteria 日志哈希当前全匹配（写入本报告前）。
- [x] 按 §7 M1–M7 修正 manifest/文档事实性残留（manifest.ipa.run_attempt、README 127s 与 local-verify 来源、FR/REPEAT 过时“待”、CI attempt 归属与归档日志、verdict 688 口径），manifest 已重算；写入本报告 §8 后 judge 文件哈希由 lead 按约定后置重算（§8 复核）。

### C4（P0）r116 四绿 + simulator 149/0/0 —— ✅ 已闭合（r116 证；r113–r115 均未过）

- [x] r106：3 failures（Sleep 146/offline/bilibili），归档 `ci/r106/`；
- [x] r107：149/2 failures（147 通过）；失败换为同类辅助竞态；归档 `ci/r107/`；
- [x] r108：gates ✅、logic FAIL（Heartbeat 测试竞态）、simulator/ipa skipped；
- [x] r109：gates/logic 绿；ipa 被 GitHub 取消；simulator 149/1（Downloads「没有温柔行」）；归档 `ci/r109/`；
- [x] r110：logic 1 偶发（Heartbeat `plan:done` 等待）+ **编译错误**（`listBand`/`dragList` 被删仍被调用）→ 作废；
- [x] r111：gates/logic/ipa 绿（1659/0；IPA 6,594,369 B / `A081CD8F…` / audit 16/16；可执行 `D78A8ADD…`）；simulator **149/2 failures**（`testNeteaseSubRowClose...` + `testSwipeDeleteCompletedRow`）；归档 `ci/r111/`；
- [x] r112：attempt 1 ipa/simulator 排队 15min 被 GitHub cancel；attempt 2：gates/logic 绿、**ipa ✅**（6,594,301 B / `BFD504C7…` / audit 16/16；可执行 `D78A8ADD…`；payload 14/16 同 r106）；**simulator FAIL 2 条**（`testBilibiliModuleDisplayIdentityAndQueue` :2355 + `testRetryFailedRowLeavesFailedGroup` :286）；r112 不 PASS；
- [x] **r113**：`revealRow` 恢复初始回顶 + isHittable 收敛；Bilibili 两调用点改 `scrollToBilibiliBottom`（滚动中只读 exists→停 1.2s→waitForExistence）；产品零改动；gates/logic 绿（1659/0；14/0+自检）；**ipa ✅**（6,594,321 B / `EE31E165…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；simulator 10:41:10 起、UI 10:50:45 起；
- [ ] **r113 simulator**：`Executed 149 tests, with 0 failures (0 unexpected)`、无 skipped、`TEST SUCCEEDED`；r112 两条及此前所有失败用例全过；归档 `v3-uitest.log`/`v3-simulator-evidence`；（r113 实际 1 failure 未闭合，已由 r114–r116 依次取代，见下）
- [ ] **不得用 r105–r112 的 147/149、146/149、147/149、148/149 充数**；r113 仍红则继续修，不得 PASS。
- [x] r113：`Executed 149 tests, with 1 failure`（`SleepUITests.testPreparingShowsLoadingCopyAndAccessibilityThenPlaying`，`SleepUITests.swift:109`）；gates/logic/ipa 绿；保留在 `ci/r113/`。
- [x] r114：`Executed 149 tests, with 1 failure`（`DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart`，`DiscoverUITests.swift:2357`）；gates/logic/ipa 绿；保留在 `ci/r114/`。
- [x] r115：`Executed 149 tests, with 2 failures`（`DiscoverUITests.testNeteaseSubRowFailureRetries`、`testPlaylistDetailShowsLoadedCountAndActions`；日志 1728/466 行）；gates/logic/ipa 绿；保留在 `ci/r115/`。
- [x] **r116**：`56e24528`（只改 UITests + plan/REPEAT 两个文档）；run `51026584918` 最终 `run_attempt=6` 状态四绿；gates 29+29+pbxproj+旧线冻结+自检；logic 1659/0 + 14 适配器/0 + 自检；ipa 6,594,293 B / `cbcc9ae6…` / audit 16/16 / 可执行 `D78A8ADD…`；simulator `Executed 149 tests, with 0 failures (0 unexpected)`、0 skipped、`TEST SUCCEEDED`；r115 两条、r114、r113、r112 等此前红用例均 passed；日志/zip 在 `ci/r116/`。
- [x] 注：r116 run 的 attempt 归属与归档 gates/logic 日志来源已于 §8 复核闭合（gates/logic attempt 4、ipa attempt 5、simulator attempt 6；attempts 1–6 原始 JSON 归档、日志取自贡献成功的 attempt 4/4/5/6；149 结果与 IPA 不变）。

### C5 真机/豁免/清理状态 —— ✅ 已核（r106；r107–r116 可执行文件相同故复用）

- [x] 老板 20:44 重新接手机；r106 真机已核 N1/N2/顶栏/快捷行/M4/M1/M2/M6（`shots_r106/`），并清理测试歌单/下载（41–48、`50-clean-home`）；手机 00:00 左右取走；
- [x] `device/README.md` §8 + 时点说明（§1–§7 为 r103/r104 历史）、`post/cleanup.md`、`post-cleanup-snapshot.json` 已落盘；pre/post 旧 5 JSON sha 全同、Music 688、ImportedPlaylists 1（733）；
- [x] r106/r107 IPA 可执行文件 sha256 相同 `D78A8ADD…`（16 payload 13 同），r106 真机/清理证据对 r107 有效；
- [x] 其余未验项（短链/网易新链/清空全部/App 认领/重名批量错误取消/助眠离线/组合慢层/P50-P95/首声录音/锁屏真机/L4 录屏/歌手页/心形命中/详情内搜索定位随机删除/心动第五路/AX5/VoiceOver/Reduce Motion/明暗全屏）如实保留；18:11 豁免不再用于已重验项。

- [x] r113 真机复验（11:44–11:55）：install.log 11:44:43 `Installation succeed.` + launched；pre→post-cleanup 旧 7 个 JSON 哈希全同、`Download/Music` 887 文件/35,035,237,569 B 同；Data 差异仅 `LaunchState.json` 与 `ImportedPlaylists.json`；after-netease 2 歌单（200+733）、after-cleanup 1 歌单 733 首且 733 首逐首相同（见 `device/r113/`）；
- [x] r114 安装确认（13:21:16 `Installation succeed.`）：pre→post-install/post-cleanup 仅 `LaunchState.json` 变；旧数据/Music 887 未动；补验心形命中区/详情内搜索空态（见 `device/r114/`）；
- [x] r115 安装确认（15:55:43 `Installation succeed.`）：pre→post-install 仅 `LaunchState.json` 变；旧数据/Music 887 未动（见 `device/r115/`）；
- [x] r116 未再装真机（手机已断开；见 `device/README.md` §12）；r116 主程序 sha256 与 r113/r114/r115/r106 同为 `D78A8ADD…`，r113/r114/r115/r106 真机证据可复用。

### C7 最终 PASS

- [ ] r113 四绿（含 IPA 落盘；注明 attempt/rerun）+ 149/0/0 + C3 收口 + 独立裁判复核更新 §0 为最终 PASS；此前 r105–r112 均未过，当前不得发群/改可交付。（已由 r116 的 CI/IPA 取代；C3 的 M1–M7 已在 §8 闭合）
- [ ] 若 r113 仍红/编译失败、或真机/IPA/manifest 与证据不一致，继续 FAIL 并重走修复循环。（r116 的首轮文档 FAIL 已在 §8 复核闭合为 PASS）
- [x] r116 CI/IPA 实核：run `51026584918` 最终 `run_attempt=6` 状态四绿（gates/logic/ipa/simulator 均 success）；simulator `Executed 149 tests, with 0 failures (0 unexpected)`、0 skipped、`TEST SUCCEEDED`；IPA 6,594,293 B / `cbcc9ae6…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；产品 `Sources` 自 r106 未变（`git diff 7526070c..56e24528 -- ios-v3/App ios-v3/Packages/Sources` 空）；旧 `ios/` 未动；r113/r114/r115 失败与真机证据保留。
- [x] §7 M1–M7（manifest/文档事实性残留）已于 §8 复核闭合；§0 已更新为最终 PASS（写入本报告 §8 后 manifest 的 judge hash/verdict 由 lead 按约定后置更新）。

---

## §5 r103 首轮审计轨迹（保留）

- r103（`78c41ae9`）审查时间 17:11–17:27；结论 **FAIL**；M1–M9 见原报告摘要：
  - M1 QQ taoge 被拒；M2 助眠组合首层不响且测试误绿；M3 锁屏 provider 忽略 item 串音乐封面；M4 下载状态条不在亮带；M5 恰好 1000 误报截断；M6 适配器测试只在未入库 `work/` + P-6 未验；M7 被验 commit 与 R9 工作树不一致；M8 证据包缺 manifest/verdict、状态文档旧、Cover 19 错、首声 2.4s 过强；M9 simulator 未完成。
- r103 CI run `50755964353`：gates/logic/ipa 曾绿（旧逻辑 1655/0；旧适配器测试不在 CI）；simulator 未完成，后取消；不作为最终证据（`ci/r103/` 保留）。
- 已归档：`evidence/v3-M8-6/`、`ci/r103/`、`ci/r104/`、IPA r103/r104、device 证据、`verdict.md`、`cleanup.md`。
- r104 处置见 §1.2：r103 中 M1/M2/M4/M5/N1/N2/R9 已于 r104 修复；r104 复审发现 R1（适配器 CI 失败+假绿）与 R2（本地旁车误拒），M8 部分（R3），M9 待（R4）。
- r105（`97b2c690`）修复 R1/R2：r105 CI logic 已证 1659/0 + 14/0 + selftest；gates 通过；`ipa`/`simulator` 仍在跑（截至 18:52）；C3 文档/manifest 与 C4 CI 为剩余闭合项（见 §4）。
- r105 最终：simulator `50782777355` **失败**（`Executed 149 tests, with 2 failures`；Sleep 格式/Discover 环境泄漏），真机 N1/N2 成立但暴露顶栏/快捷行回归；r105 作废。
- r106（`7526070c`）修 r105 布局回归 + 两处测试 + G33 R9 41 红；真机 N1/N2/顶栏/快捷行/M4/M1/M2/M6 + 清理全过；gates/logic/ipa 绿（IPA 6,594,301 B / `55F6DE9D…` / audit 16/16）；simulator `50810913269` **失败 3 条**（Sleep 第三处 25.0 MB、Discover offline 仍命中「我的歌单」、bilibili `isHittable` invalid frame）；r106 不 PASS，待 r107 只改 UI 测试重跑 149。

---

## §6 独立性 / 方法 / 引用

- 本裁判未参与实现；未修改源码/测试/数据；只写本文件；未操作手机；未对四家平台发真实网络请求。
- 本机只读复核：`git`、源码/文档/JSON/截图、CI 日志下载与 artifact 解包、哈希核对、G33 闸/考试实跑、本地 `swift -e` 验证 URL 编码（用于 R2）。
- 外部参考（仅用于说明 macOS bash 3.2 行为与 QQ 分享链接形态，不替代仓库证据）：
  - bash 3.2 unbound variable + EXIT trap 吞退出码：[forsgren issue #136](https://github.com/yveshanoulle/forsgren/issues/136)、[aibrix PR #3432](https://github.com/vllm-project/aibrix/pull/3432)；全角字符并入变量名：[AtomGit issue #1435](https://atomgit.com/agent-best-practices/eduSwarm/issues/1435)。
  - QQ 分享链接 `taoge.html?id=`：[Listen1 文档](https://listen1-docs.pages.dev/import-playlist-url#1)、[QQMusicDownload README](https://github.com/CRThu/QQMusicDownload/blob/master/README.md#1)。
- 本报告结论只认仓库/CI/真机证据；未闭合项不得写 PASS。

---

## §7 r116 最终复核（2026-12-22）

### §7.0 身份 / 范围 / 最终裁决

- 本轮为**新独立裁判**（未参与 M8-6 实现；前判随被停会话终止，不续用其结论；§0–§6 原样保留作审计轨迹）。只读审查仓库与本机证据；**未改源码/测试/数据/其它文档/manifest；未操作手机；未 commit/push；未联网抓取外部数据**；只写本文件。
- 复核对象：分支 `v3/m5-library`，HEAD `56e245283b56e121a0317bdd4ab217bf174a8733`（r116），父 `50493f64e939ab8c106a8361d8ad45bc65e51104`（r115）；CI run `51026584918`（最终 `run_attempt=6`）；IPA `JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa`。
- **最终裁决：FAIL**（与 §0 第一行一致）。**实质证据全部通过**：r116 CI 四绿 + 149/0/0、IPA 6,594,293 B / `cbcc9ae6…` / audit 16/16 / 主程序 `D78A8ADD…` 同 r106、r113–r115 真机与数据保留自洽、r116 只改 UITests/文档、产品 `Sources` 自 r106 未变、旧 `ios/` 未动。**FAIL 的唯一原因是 manifest/文档仍存事实性残留 M1–M7（§7.6）**；修正这些文档项、重算 manifest（含本报告 hash）后可基于同一 CI/IPA/真机证据复核 PASS，无需重跑 CI 或真机。

### §7.1 核验总表

| 维度 | 结论 | 独立核验要点 |
|---|---|---|
| 代码范围 / 产品不变 | ✅ PASS | r116 变更仅 `DiscoverUITests.swift` + 2 个文档；`git diff 7526070c..56e24528 -- ios-v3/App ios-v3/Packages/Sources` 空；旧 `ios/` diff 空 |
| r116 测试修法 | ✅ PASS（仍有非阻断残留） | `settleHomeTarget` + `homeElement`；两条 r115 红用例改 `homeElement`+`waitForExistence(10)`；断言未删/未跳过；149 条全跑；**残留见 §7.7** |
| CI r116 | ✅ PASS（run 最终状态四绿） | run/jobs JSON：四 job success；gates 29+29+pbxproj+旧线冻结+自检；logic 1659/0+14/0+自检；simulator 149/0/0、`TEST SUCCEEDED` |
| IPA | ✅ PASS | 6,594,293 B；sha256 `cbcc9ae6…`；md5 `444BFB62…`；audit 16/16；主程序 `D78A8ADD…` 同 r106；payload 14/16 同 r106 |
| r113/r114/r115 失败历史 | ✅ PASS（保留） | 各 `ci/r11x/v3-uitest.log` 实核失败条数与断言行；归档仍在 |
| 真机 r113/r114/r115；r116 未装 | ✅ PASS | install.log、pre/post 快照哈希与计数、ImportedPlaylists 200+733→733、r116 未再装 |
| 文档 / manifest 收口 | ❌ FAIL（M1–M7） | 事实性残留见 §7.6；post-fill 项（judge.verdict、「待新独立裁判复核」、发送记录）按请求约定不单独阻断 |

### §7.2 代码范围与 r116 修法（独立复核）

- `git show --stat 56e24528`：3 个文件、+57/−45 —— `docs/dev/v3-M8-6-plan.md`、`docs/ios/REPEAT-OFFENSES.md`、`ios-v3/UITests/DiscoverUITests.swift`。**r116 没有产品 `Sources` 改动**；`git diff 7526070c..56e24528 -- ios-v3/App ios-v3/Packages/Sources` 为空（r107–r116 只有 UITests/测试/工具/文档变化），`-- ios/` 为空。工作树未提交项仅规则/文档/`.gitignore`（无产品源码）。
- 测试改动（逐行看过 diff）：
  - `scrollToHomeElement` 向下扫描命中分支改为 `homeStableExists(target), settleHomeTarget(target)` 后才返回；`settleHomeTarget` = 再小滚 2 步 + 停 1.2s + 仍 `exists`；
  - 回顶重扫段同样在拖动后加 settle；
  - 新增 `homeElement`：目标已在树先 settle；不在树则 `scrollToHomeElement` 后 `waitForExistence(5)`，最多两轮回顶重扫；
  - 两条 r115 红用例（`testNeteaseSubRowFailureRetries`、`testPlaylistDetailShowsLoadedCountAndActions`）及同模式 `viewAll`/网易子行调用点共 7 个用例改用 `homeElement` + `waitForExistence(timeout: 10)`（`testNeteaseSubRowCardsAndDetailActions`、`testNeteaseSubRowCloseKeepsSquareNeteaseSource`、`testSquareSwitchSortAndLoadToEnd`、`testPlaylistDetailShowsLoadedCountAndActions`、`testPlaylistDetailSearchAndQueue`、`testNeteaseSubRowFailureRetries`、`testSquareSourceSwitchKuwoNetease`）。
- **没有放宽断言、没有跳过**：r116 diff 中 `XCTAssertTrue(viewAll.exists)` / `failure.exists` 仅换成 `waitForExistence(timeout: 10)`（仍断言存在，只是给重扫后的懒加载更多时间）；全 UITests 无 `XCTSkip`；`func test` 仍 149 个；改动限于辅助函数与调用方式（移除冗余的 `if !exists` 手动滚动，改由 `homeElement` 负责），没有删除测试或断言。
- r116 `ci/r116/v3-uitest.log` 实测：`Executed 149 tests, with 0 failures (0 unexpected) in 7646.893 (7647.011) seconds`、`** TEST SUCCEEDED **`、149 个 `passed` 用例、无 skipped 用例；r115 两条红、r114 的 Bilibili PageKindSwitch、r113 的 Sleep 准备窗口、r112 的两条（`testBilibiliModuleDisplayIdentityAndQueue` 255.201s、`testRetryFailedRowLeavesFailedGroup` 92.868s）均 passed。
- 结论：修法**成立**；两条红用例真通过，未隐藏失败。**残留隐患（非阻断，详见 §7.7）**：`scrollToHomeElement` 的首次已在树早退（:2293）与回顶重扫循环顶部的早退（:2305）仍是“exists 即返回”，未走 settle；`homeElement` 的 `waitForExistence(5)` 命中路径（:2330）也未 settle；同类底部懒加载调用点仍有部分用原始辅助。

### §7.3 CI、IPA 与归档（独立复算）

- `ci/r116/run51026584918.json`：`head_sha=56e245283b56e121a0317bdd4ab217bf174a8733`、`run_attempt=6`、`status=completed`、`conclusion=success`、`created_at=2026-12-22T09:50:00Z`、`run_started_at=2026-12-22T11:59:02Z`、`previous_attempt_url=.../attempts/5`。
- `jobs51026584918.json`：gates / logic / ipa / simulator 四 job 均 `completed/success`；时间（UTC）：gates 11:12:12–11:15:36、logic 11:22:08–11:26:29、ipa 11:43:22–11:47:54、simulator 11:59:07–14:22:24。**注意 attempt 问题见 M6**。
- 日志 head 核对：四份 job 日志的 checkout 均指向 `56e245283b56e121a0317bdd4ab217bf174a8733`。
- gates：`M0 静态闸（29 道闸 + 29 场考试…）` → `✅ 全绿：29 道闸 + 29 场考试，共 58 项`；`✅ pbxproj 检查通过：138 个对象，3 个 target`；旧线冻结自检；`✅ 判据全过`。
- logic：`Executed 1659 tests, with 0 failures (0 unexpected)`；`执行 1659 条测试（基线 1659），0 失败`；`执行 14 条适配器测试（基线 14），0 失败`；`✔ 适配器 runner 自检：基线不满足时必红（exit 1）`；`✅ 判据全过`。
- simulator：`Executed 149 tests, with 0 failures (0 unexpected)`、`TEST SUCCEEDED`；`v3-uitest.log` 149 passed、无 skip；证据 zip 内含 `build/v3-uitest.log` 与截图。**归档的 gates/logic 日志时间戳为 09:50–09:52Z / 10:11–10:17Z（更早 attempt）**，ipa/simulator 日志是 11:43–11:47Z / 11:59–14:22Z；相应说明见 M6。
- IPA（`evidence/v3-M8-6/ipa/...`，我本地重算）：**6,594,293 B**；sha256 `CBCC9AE68FAFF8F36C18E46504D7AC55A1A3140FF74B0C8FEE9E5B9E6CC2879B`；md5 `444BFB62CA5753BDAE2B557FBF305C47`；`ipa-audit-r116.json` 与 `ci/r116/ipa-audit.json` 均为 16/16、`ok:true`；zip 22 项、16 个 payload 条目；`JZMusicHelper` 21,774,264 B、sha256 `D78A8ADDF877752D6DF7590C49594122A2E55454597B9A5DD92EFCB9D953CE9C`（r113/r114/r115/r116/r106 全部相同）；payload 14/16 同 r106（仅 `Assets.car` 与 `Metadata.appintents/extract.actionsdata` 不同）。
- **CI attempt 事实**：最终 `run_attempt=6`；`run_started_at=11:59:02Z`，attempt 6 起点即 19:59（本地），只覆盖 simulator 的 19:59:07–22:22:24；gates/logic/ipa 的 19:12/19:22/19:43 运行早于 attempt 6 起点，属于更早的 attempt（按本轮事实，attempt 5 使 ipa 成功；simulator 在 attempt 5 仍排队被取消）。归档的 gates/logic 日志又是 09:50/10:11 的更早 attempt。**run 最终状态四绿、149 结果、IPA 均不受影响，但文档/manifest 的 attempt 归属需改正（M6）。** 本地归档只有最终 attempt 的 run/jobs JSON，没有 attempts 1–5 的逐 attempt JSON，故“排队约 15 分钟被 GitHub cancelled”的逐 attempt 记录无法在本机独立复算，只能以 lead 记录与时间线交叉支持。

### §7.4 历史失败与真机证据（独立核验）

- **r113**（run `50953641121`）：`Executed 149 tests, with 1 failure`；`ci/r113/v3-uitest.log`：`SleepUITests.swift:109` `preparing 期间绝不能显示「正在播放」：正在播放（1）`。gates/logic/ipa success、simulator failure。归档保留。
- **r114**（run `50977384329`）：`Executed 149 tests, with 1 failure`；`DiscoverUITests.swift:2357` `Failed to get matching snapshot ... discover.viewAll.bilibiliChart`；gates/logic/ipa success、simulator failure。归档保留。
- **r115**（run `50999616910`）：`Executed 149 tests, with 2 failures`；`DiscoverUITests.swift:1728`「子行失败不应影响酷我卡片」、`:466`「发现页没有歌单广场查看全部入口」；gates/logic/ipa success、simulator failure。归档保留。
- **r113 真机**（`device/r113/`）：`install.log` 11:44:43 `Installation succeed.` + launched；pre→post-cleanup 旧 7 个 JSON（downloads 688 / favorites 252 / recent 50 / my_playlists 1×733 / search_history 20 / favorite_fingerprints 240 / resolved_songs 3）哈希全同；`Download/Music` 887 文件 / 35,035,237,569 B 同；Data 只 `LaunchState.json`（hash 变化）与 `ImportedPlaylists.json`（94ebba0a→536781c4；savedAt 变）不同；`ImportedPlaylists-after-netease.json` = 2 歌单（热歌榜 200 + 我喜欢的音乐 733），`after-cleanup` = 1 歌单 733 首，733 首逐首相同（已用 JSON 负载比对）。
- **r114 真机**（`device/r114/`）：`install.log` 13:21:16 `Installation succeed.` + launched；pre→post-install 与 pre→post-cleanup 均只有 `LaunchState.json` 变化；旧 7 JSON 同、Music 887 同；心形命中区/详情内搜索截图文件在盘（`03-heart-hittest.png`、`08-detail-search.png` 等）；代码 `FavoriteButton` 使用 `RowLayoutPolicy.heartHitSide` 44×44 + `contentShape(Rectangle())` 与 README 口径一致。
- **r115 真机**（`device/r115/`）：`install.log` 15:55:43 `Installation succeed.` + launched；pre→post-install 只有 `LaunchState.json` 变化；旧 7 JSON 同、Music 887 同。
- **r116**：未再装真机（手机已断开）；`device/README.md` §12 如实说明；无 r116 设备目录；r116 主程序哈希同 r113–r106（上列），r113/r114/r115/r106 真机证据复用有代码等价依据。**说明**：本次核验了上述日志/哈希/计数/JSON 与关键证据文件的存在性；未逐帧重看 r113 录屏与全部截图内容（本轮重点是 r116 收口与一致性；r113/r114 的像素类结论不应被理解成本裁判重新逐帧复核）。

### §7.5 文档/manifest：已核与 post-fill

- 已核对 `evidence/v3-M8-6/README.md`、`verdict.md`、`ci/README.md`、`device/README.md`、`device/r113|r114|r115/README.md`、`docs/dev/v3-M8-6-plan.md`、`docs/ios/SIMULATOR-VERIFY-MATRIX.md`、`docs/requirements/FR-TRACE.md`、`docs/ios/REPEAT-OFFENSES.md`、`manifest.json`：r116 的 CI/IPA/149/真机/未再装等主体信息均已回填；`manifest.files` 77 项哈希与 criteria 日志哈希在写入本报告前**全匹配**；`manifest.ci` / `ci_r116` 主体正确。
- 按读者提示，以下属于许可的 post-fill、**不单独作为 FAIL 原因**：`manifest.judge.verdict` 仍是旧报告解析值；README/verdict 的「待新独立裁判复核 / 待裁判最终 PASS」；「发送记录」待发送后回填。注意：本报告写完后 judge 文件哈希变化，且 M1–M7 修完需重算 manifest 全部 hash；lead 在修正后应把 `judge.verdict` 更新为本报告的 FAIL/后续最终结论。
- 但除这些 post-fill 外，仍有下列**事实性/过时当前态**残留，构成 M1–M7。

### §7.6 MUST_FIX（闭合前不得最终 PASS）

| 编号 | 位置 | 问题与可复核证据 | 最小闭合方式 |
|---|---|---|---|
| **M1** | `manifest.json` 的 `ipa.run_attempt`（第 152 行） | 值为 **2**；但 `ci/r116/run51026584918.json` `run_attempt=6`、`jobs51026584918.json` ipa job `run_attempt=6`、manifest `ci.run_attempt=6`、`ci_r116.attempt=6`；r116 IPA 是 run 的最终 attempt 产物 | 改为 `6`（或删除该字段）；重算 manifest |
| **M2** | `evidence/v3-M8-6/README.md:30` | r116 CI 行写 simulator「**127s**」；实为 `v3-uitest.log` 的 `in 7646.893 (7647.011) seconds` ≈127.4 分钟；`ci/README.md:11`、`plan:409` 都写「约 127 分钟」，README 单位/数字与归档不一致 | 改为「约 127 分钟（7646.893s）」或等值 |
| **M3** | `evidence/v3-M8-6/README.md:28`；`manifest.json` `criteria` 的 local-gates / local-logic | 表内写 `ci/local-verify-r6-20261222-0420.log`（**r113–r116 树；仅 UITests/文档变更**）；该日志时间 2026-12-22 04:22:10，测试运行于 04:21:03，早于 r110 提交 05:24、r111 05:37、r112 07:51、r113 10:24、r114 13:02、r115 15:23、r116 17:49；它不可能是 r113–r116 树（实际对应 r110 之前的树，当时 HEAD 为 r109，日志为 1659/0）。最终树的逻辑/闸由 CI r116 证明，但“本机 r113–r116 树”表述失实 | 二选一：① 在当前 HEAD 重跑 `bash tools/dev/verify.sh` 并归档新日志；② 把该行改为「r109 树本机日志；最终树由 r116 CI gates/logic 验证」，并同步 manifest criteria 的说明 |
| **M4** | `docs/requirements/FR-TRACE.md:739,745` | M8-6-③（列表）与 M8-6-⑨（搜索）当前状态列仍写「**模拟器待 r104 CI**」；r104 早已被 r105–r116 取代，r116 已 149/0/0 | 改为「CI r116 149/0/0 通过（覆盖对应 UI 用例）」等当前事实 |
| **M5** | `docs/ios/REPEAT-OFFENSES.md` 第 49–50、54–64 行（#38、#39、#43–#53） | 状态列仍为「CI 待 r105 run 证」「CI 待证」「待 r106 simulator 149」「待 r107 simulator」「待 r108 149」「待 r109 CI」「待 r109 四绿」「待 r110 149」「待 r111 CI」「待 r111 simulator」。这些是过时的当前态；#54–#60 已改成「r112–r116…通过」，前后不一致 | 逐行改为最终验证结果（多数可写「r116 149/0/0 通过」；按各修复实际通过轮次）或明确标注“后由 XXX 验证” |
| **M6** | `README.md:9`、`verdict.md:11`、`ci/README.md:6–11`、`docs/dev/v3-M8-6-plan.md:409`、`manifest.json` `ci.attempt_note`（第 141 行）；以及 `ci/r116/` 的 gates/logic 日志来源 | 文档把 gates 19:12:12–19:15:36、logic 19:22:08–19:26:29、ipa 19:43:22–19:47:54 写成「**最终 attempt 6**」；但 run JSON 的 `run_started_at=2026-12-22T11:59:02Z`（19:59 本地）表明 attempt 6 从 19:59 才开始，只覆盖 simulator（19:59:07–22:22:24）；上述 gates/logic/ipa 属于更早 attempt（按本轮事实 attempt 5 让 ipa 成功）。另外归档 gates/logic 日志时间戳是 09:50–09:52Z、10:11–10:17Z（又是更早 attempt），并非 19:12/19:22 的运行。结论（run 最终状态四绿 + 149/0/0 + IPA）不变，但 attempt 归属与日志来源表述失实；attempts 1–5 的逐 attempt JSON 本地未归档，“排队约 15 分钟被 cancelled”只能作为 lead 记录 | 按 GitHub attempt 数据改正文案（例如「run 最终状态四绿：attempt 5 的 gates/logic/ipa 成功沿用；attempt 6 只重跑 simulator 成功」——具体以 GitHub 为准），并在归档文件名/文档标明 gates/logic 日志实际来自哪个 attempt；或重新下载对应 attempt 的日志/JSON 归档；同步 manifest 的 `attempt_note` |
| **M7** | `evidence/v3-M8-6/verdict.md:16` | 「未动」节写「旧 688 个音频文件（**Download/Music 清理后 688**）」；最终设备状态是 887 文件 / 35,035,237,569 B（旧 688 + 用户真实新增 199），r113/r114/r115 快照均如此。688 是 r106 清理时的数量，把它当当前总量是过时当前态 | 改为「旧 688 个音频文件（r106 清理后 688；r113 起 `Download/Music` 887 = 旧 688 + 用户新增 199，均未动）」 |

**为什么这些是 MUST_FIX**：本轮判定口径明确要求文档无事实错误/过时当前态；虽不影响产品/CI 结论，但 manifest 是交付清单（M1 的 attempt 号、M6 的 attempt/日志来源、M3 的本机验证树归属会误导审计），FR/REPEAT/verdict 的“待 r104/待 rXXX/simulator 清理后 688”会被读成交付时仍未闭合。修正均为文档/manifest 级，不需要改源码/测试或重跑 CI/真机。

### §7.7 非阻断建议

1. **测试辅助残留硬化**（不阻断 r116 149/0/0）：`scrollToHomeElement` 第 2293 行（进入即已在树）与第 2305 行（回顶重扫循环顶部）仍 `if homeStableExists(target) { return target }` 直接返回，未走 `settleHomeTarget`；`homeElement` 第 2330 行 `waitForExistence(5)` 命中后也直接返回。建议后续把这三处也统一走 settle（或让所有调用方只经 `homeElement`），可显著降低将来慢 runner 再次命中“预取即删除”这一类的概率。仍直接 `isHittable`/`frame` 的低风险点：`tapArtistsChip`（:2909/:2923/:2951）、`DownloadsUITests` 胶囊循环（:137/:152）；测试体内的行高/坐标 `.frame` 断言通常在页面稳定后，风险低。
2. **UI 总时长上升**：simulator 从 r115 6712s → r116 7647s（+约 15.6 分钟），仍在 160 分钟 timeout 内（余约 33 分钟）；新增 settle 的代价需在后续轮次关注，若接近上限优先减少重复 settle 而非加大 timeout。
3. **attempt 归档**：后续 run 建议把 attempts 1..N 的 run/jobs JSON（含结论、开始/结束、runner）一起归档，避免“多次 rerun”只能靠文案说明（本轮的 M6 即由此产生）。
4. **r113/r114/r115 安装版本证据**：README 写「装后版本 2.5.3 (5)（apps query）」，但归档的 `install.log` 只有 `Installation succeed.` + launched，未见 `apps query` 输出；IPA audit + 主程序/安装成功可交叉支持版本，但建议今后把 `apps query` 输出也落盘。
5. **独立裁判历史标注**：README 的独立裁判列写「r113 FAIL / r114 FAIL / r115 FAIL」，但此前 `judge-m8-6.md` 的结论只写到 r112（本轮开始前 §0 仍是 r112 FAIL），r113–r115 没有单独裁判报告落盘；若确无报告，建议改成「轮次失败（无独立裁判报告）」以免审计误读（本轮之后以本 §7 为准）。
6. **plan 历史段落的「待」**：`v3-M8-6-plan.md` r104 表（:290「UI 用例待 r104 CI」）与 r106 记录（:324「待 r106 149 验证」）是当轮历史文本；当前状态行已正确，可选加注“已由后续 r10x 验证”即可，不要求本轮改。
7. **manifest.files 中 judge 报告出现两次**（重复条目）；不影响结论，重算时可顺手去重。

### §7.8 限制与独立性

- 本裁判未参与实现；未修改源码/测试/数据/其它文档/manifest；未操作手机；未 commit/push；未联网抓取；只写本文件。未重跑 CI/模拟器/真机，核验基于归档日志、run/jobs JSON、IPA 内存解包哈希、本机 git 与设备快照 JSON；这足以复核本轮结果，但不替代后续运行。
- 本轮结论区分：**产品/CI/真机证据 PASS**；**文档/manifest 收口 FAIL（M1–M7）**。若 lead 只修 M1–M7 并重算 manifest/hash，下一轮复核可复用本轮的 CI/IPA/真机证据，无需重跑 149 或重新装机。
- 本报告 §0 第一行已按 manifest 解析器要求写成 `**VERDICT: FAIL（...）**`；§0 其余文字与 §1–§6 保留为历史轨迹——若后续 M1–M7 闭合，复核裁判应更新 §0 第一行并在此 §7 追加结论，不要删除历史。

---

## §8 r116 最终复核（§7 M1–M7 闭合；2026-12-22）

### §8.0 身份 / 范围 / 最终裁决

- 本轮仍为**独立裁判**（未参与 M8-6 实现）；只读复核仓库与本机证据；**未改源码/测试/数据/其它文档/manifest；未操作手机；未 commit/push；未联网取数**；只写本文件。§7 的 FAIL 结论与 M1–M7 原样保留为上一轮历史，§8 为最终复核。
- 复核对象不变：分支 `v3/m5-library`，HEAD `56e245283b56e121a0317bdd4ab217bf174a8733`（r116），CI run `51026584918`（最终 `run_attempt=6`），IPA `JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa`。产品/CI/IPA/真机证据未变。
- **最终裁决：PASS**（与 §0 第一行一致）—— §7 的 M1–M7 已逐项闭合；r116 实质证据仍全部通过：CI 四绿 + 149/0/0、IPA 6,594,293 B / `cbcc9ae6…` / audit 16/16 / 主程序 `D78A8ADD…` 同 r106、r113–r115 真机与数据保留自洽、r116 只改 UITests/文档、产品 `Sources` 自 r106 未变、旧 `ios/` 未动。
- 按 lead 约定，以下为 **post-fill（不因此判 FAIL）**：`manifest.judge.verdict`/`judge.notes` 仍是上一轮 FAIL/待复核值；README/verdict 的「待新独立裁判复核 / 待裁判最终 PASS」与「发送记录」；以及本报告写入 §8 后 judge 文件 hash 再次变化、由 lead 在最终裁决后重算 manifest。这些不影响本轮实质事实。

### §8.1 M1–M7 逐项闭合复核

| 编号 | 复核结果 | 证据（本轮独立核对） |
|---|---|---|
| **M1** | ✅ 已闭合 | `manifest.json` `ipa.run_attempt` 已为 **6**；`ci.run_attempt=6`、`ci_r116.attempt=6`、`attempt-6-jobs.json` ipa job `run_attempt=6`；run/jobs 与 attempts 原始记录一致 |
| **M2** | ✅ 已闭合 | `evidence/v3-M8-6/README.md:30` 已写「测试执行 **7646.893s ≈127 分钟**」；与 `ci/r116/v3-uitest.log`（7646.893s）及 `ci/README.md:11`、`plan:409` 一致；已无「127s」 |
| **M3** | ✅ 已闭合 | `README.md:28–29` 已标本地日志为「**r109 树本机日志，04:21；最终树由 r116 CI gates/logic 验证**」；`manifest.criteria` 的 `local-gates`/`local-logic` detail 同步注明 r109 树、最终树由 r116 CI 验证；采用上轮允许的方案②（未重跑本机 verify），最终树由 CI 证明。日志 04:22/测试 04:21 早于 r110 提交 05:24，标注与事实一致 |
| **M4** | ✅ 已闭合 | `docs/requirements/FR-TRACE.md:739,745` 已把「模拟器待 r104 CI」改为「**CI r116 149/0/0 通过**」；全文无「模拟器待 r104 CI」残留 |
| **M5** | ✅ 已闭合 | `docs/ios/REPEAT-OFFENSES.md` #38/#39/#43–#53 状态列已逐行改为最终结果（如「r116 CI logic 14 适配器/0 + 自检通过」「r116 CI 149/0/0 通过」「r116 CI logic 1659/0 通过」「r116 CI 四绿（149/0/0）」）；REPEAT 与 FR 全文已无「待 r…」残留 |
| **M6** | ✅ 已闭合 | 新增 `ci/r116/attempts/attempt-{1..6}-{run,jobs}.json`（12 个文件）；逐 attempt 记录核对：attempt 4 gates/logic = job `157594715855`/`157594716289`（11:12:12–11:15:36Z / 11:22:08–11:26:29Z）、attempt 5 ipa = job `157615180848`（11:43:22–11:47:54Z）、attempt 6 simulator = job `157625272717`（11:59:07–14:22:24Z）；attempts 1–5 中 cancelled 的 macOS job 均 runner_id=0、排队约 15 分钟、无测试失败（logic 在 attempt 1/3、ipa+simulator 在 2/4、simulator 在 5 被 cancelled）。归档四份 job 日志已替换为贡献成功的 attempt 4/4/5/6：时间戳 11:12–11:15Z、11:22–11:26Z、11:43–11:47Z、11:59–14:22Z，checkout 均 `56e24528`。README:9 / verdict:11 / ci README:6–11 / plan:409 / `manifest.ci.attempt_note` 已改正；ci README 已说明 GitHub 最终 jobs JSON 对沿用 job 仍标 run_attempt 6 的现象。`manifest.criteria` 四份 CI 日志 hash 已重算并匹配（见 §8.2）。注：原始 attempt 记录显示 attempt 2 也曾 gates/logic 成功；文档最终采用「贡献成功的 attempt 4」并归档其日志，表述与记录一致 |
| **M7** | ✅ 已闭合 | `verdict.md:16` 已改为「旧 688 个音频文件（**r106 清理后 688；r113 起 `Download/Music` 887 = 旧 688 + 用户新增 199，均未动**）」；与 r113/r114/r115 快照（887/35,035,237,569 B）一致 |

### §8.2 manifest / 归档 / 结果独立复核

- **manifest 自洽**：本轮复核时 `manifest.files` **88 项哈希 88/88 匹配**（含新增 attempts 12 项；judge 报告仅 1 项、重复项已删，其 hash 与 §7 报告一致）；`criteria` 日志哈希全部匹配：local-gates/local-logic `0306f18c…`，ci-gates `5dc45502…`，ci-logic `20590a93…`，ci-ipa `ecafee0d…`，ci-simulator `f6ea0740…`；`manifest.generated_at=2026-12-22 22:48:09`。写入 §8 后 judge 文件 hash 将变化，按约定由 lead 重算，不构成本轮新缺陷。
- **日志内容/时间**：gates 日志 11:12:13–11:15:33Z → 29 闸 + 29 考 58/58、pbxproj 138 对象/3 target、旧线冻结自检、`✅ 判据全过`；logic 11:22:09–11:26:26Z → `Executed 1659 tests, with 0 failures`、14 适配器/0、runner 自检、`✅ 判据全过`；ipa 11:43:23–11:47:52Z → checkout 56e24528、`✅ IPA 审计通过`；simulator 11:59:09–14:22:23Z → `** TEST SUCCEEDED **`。`v3-uitest.log` 仍为 `Executed 149 tests, with 0 failures (0 unexpected)`、149 passed、无 skipped，`TEST SUCCEEDED`。
- **IPA 未变**：本地重算 6,594,293 B / sha256 `CBCC9AE6…` / md5 `444BFB62…`；audit 16/16；主程序 `D78A8ADD…`（21,774,264 B）同 r106；payload 14/16 同 r106。
- **代码/真机未变**：HEAD 仍 `56e24528`；`git diff 7526070c..56e24528 -- ios-v3/App ios-v3/Packages/Sources` 与 `-- ios/` 均为空；r113–r115 设备快照/哈希/Music 887 结论不动；r116 未再装真机，`device/README.md` §12 仍如实说明。
- **文档收口**：README 独立裁判列与 `SIMULATOR-VERIFY-MATRIX.md` M-G5 已把 r113–r115 标为「轮次失败（无独立裁判报告）」；plan 历史两处「待 r104/r106」已改成最终结果；无新增事实性残留（全文检索无「127s」「模拟器待 r104 CI」「待 r…」「r113–r116 树」「清理后 688」旧口径；verdict 的 688 已按 r106/887 口径改写）。

### §8.3 后置项与非阻断残余（不影响 PASS）

- **post-fill（不属于事实错误）**：`manifest.judge.verdict`/`notes`、README/verdict 的「待新独立裁判复核 / 待裁判最终 PASS」、发送记录，以及 §8 写入后 manifest 的 judge hash；按约定由 lead 在 PASS 后回填。`manifest.ci_r116.note` 仍以「最终 attempt 6 四绿」概括最终状态（详细归属已在 `ci.attempt_note`、README、ci README 写明），属可接受的最终态简称，可选收紧措辞而非阻断。
- **测试辅助残留（上轮已记录，lead 决定本轮不改）**：`scrollToHomeElement` :2293/:2305 与 `homeElement` :2330 的「exists 即返回」未走 settle；`tapArtistsChip` 等低风险直接 `isHittable`/frame 点仍在；改测试会使已跑 CI 失效，作为下一轮风险记录。
- **时长**：simulator 7646.893s（约 127 分钟），在 workflow `timeout-minutes: 160` 内；余量约 33 分钟。
- **本机 verify**：未重跑（lead 选择方案②并在 README/manifest 如实标注 r109 树）；最终树由 r116 CI gates/logic 验证。
- **限制**：未重跑 CI/模拟器/真机，未联网；核验基于归档日志、attempts run/jobs JSON、IPA 内存解包哈希、本机 git 与设备快照 JSON；截图/录屏像素类结论沿用 §7.4 的说明（未逐帧重看）。§7 保留为 FAIL 历史，不应删除；§8 为最终 PASS 结论。

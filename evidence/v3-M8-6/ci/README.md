# M8-6 CI / 本机验证证据索引

> 产品 commit：r116（只改测试；应用代码与 r106 `7526070c` 相同）；历史：r115=`50493f64`、r114=`5f783a05`、r113=`8e182e94`、r112=`4c80fa96`、r111=`6dce7c96`、r110=`2250941c`、r109=`01c4931f`、r108=`9a0584de`、r107=`8e8070b4`、r106=`7526070c`。**最终被验 run：r116 `51026584918`（多次 rerun；最终 run_attempt 6 四绿：gates/logic attempt 4、ipa attempt 5、simulator attempt 6）+ simulator 149/0/0（0 skipped、TEST SUCCEEDED）；r115 gates/logic/ipa 绿、149 失败 2 条 Discover 懒加载测试；r114 149 失败 1 条 Bilibili PageKindSwitch；r113 149 失败 1 条 Sleep 准备窗口；r112 149 失败 2 条测试辅助；r111 失败 2 条；r110 logic 偶发+编译错误；r109 149 失败 1 条 + ipa 取消；r108 logic 偶发；r107 失败 2 条；r106 失败 3 条。**
> 所有 CI 日志均来自 GitHub Actions（仓库 `thewonderfulkey/JZ-private-music-`）。

## r116 — run `51026584918`（多次 rerun；最终 run_attempt 6；gates/logic attempt 4、ipa attempt 5、simulator attempt 6；四绿 + simulator 149/0/0）

- attempt 归属：最终 run_attempt 6 只重跑 simulator（19:59:07–22:22:24，UI 20:11:24–22:20:55）；gates/logic 在 attempt 4 成功（19:12:12–19:15:36 / 19:22:08–19:26:29），ipa 在 attempt 5 成功（19:43:22–19:47:54）。attempts 1–5 中多次 macOS job 排队约 15 分钟被 GitHub cancelled（无测试失败）。attempts 1–6 的 run/jobs 记录见 `attempts/`；归档日志取自贡献成功的 attempt：gates job 157594715855、logic job 157594716289（attempt 4），ipa job 157615180848（attempt 5），simulator job 157625272717（attempt 6）。注：GitHub 最终 jobs JSON 会把沿用的 gates/logic/ipa 标为 run_attempt 6 并保留其原 start 时间，原始逐 attempt 记录见 `attempts/`。
- 触发：r115 simulator 149 失败 2 条测试辅助（`DiscoverUITests.testNeteaseSubRowFailureRetries`、`DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions`：`scrollToHomeElement` 返回后懒加载 section 被回收）；commit `56e24528`。
- 修复（只改 UITests）：`scrollToHomeElement` 扫到目标后统一 `settleHomeTarget`（再滚 2 小步 + 停 1.2s，仍存在才返回）；新增 `homeElement`（回顶重扫最多两轮；已在树先 settle）；两条红用例与同模式 viewAll/子行调用点改用 `homeElement`。
- 结果：`gates` ✅（29 闸+29 考+pbxproj+旧线冻结+自检）、`logic` ✅（1659/0 + 14 适配器/0 + 自检）、`ipa` ✅（`JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa`，6,594,293 B，sha256 `cbcc9ae68faff8f36c18e46504d7ac55a1a3140ff74b0c8fee9e5b9e6cc2879b`，audit 16/16；可执行 `D78A8ADD…` 同 r106）、`simulator` ✅（`Executed 149 tests, with 0 failures (0 unexpected)`；0 skipped；`TEST SUCCEEDED`；测试执行 7646.893s（约 127 分钟）；日志 `r116/v3-uitest.log`、zip `r116/r51026584918-v3-simulator-evidence.zip`）。

## r115 — run `50999616910`（attempt 1；失败保留）

- 触发：r114 simulator 149 失败 1 条测试辅助（`DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart`：`openBilibiliPage` 停稳后仍读底部 `viewAll` 的 `isHittable`/`stableFrame`）；commit `50493f64`。
- 修复（只改 UITests）：`openBilibiliPage` 去掉 `isHittable`/`stableFrame` 循环；`scrollToBilibiliBottom()` 后固定多滚 2 小步 + 停 1.2s → 只读 `exists` → `waitForExistence` → `tap`；首次等待失败则回顶再只读 exists 扫一次。
- 结果：`gates`/`logic`/`ipa` ✅（r115 IPA 6,594,331 B / `4824ae19…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；15:55 最终包真机安装确认）；**`simulator` failed 2 条**（147 通过、0 skipped：`DiscoverUITests.testNeteaseSubRowFailureRetries`、`DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions`；r114 的 Bilibili 与 r113 的 Sleep 在该轮通过）→ r116 只改 `scrollToHomeElement` 辅助。失败日志/`v3-uitest.log`/zip 在 `r115/`。

## r114 — run `50977384329`（attempt 1；失败保留）

- 触发：r113 simulator 149 失败 1 条测试辅助（`SleepUITests.testPreparingShowsLoadingCopyAndAccessibilityThenPlaying`：`JZ_SLEEP_DELAY_MS=1200` 的 preparing 窗口在慢 runner 下不足以覆盖 3 次 XCUITest 查询，第 109 行断言时已合法转为「正在播放（1）」）；commit `5f783a05`。
- 修复（只改 UITests）：`SleepUITests` `JZ_SLEEP_DELAY_MS` 1200 → 6000（留足 preparing 三条断言窗口；等待「正在播放（1）」timeout 8s 仍够）。
- 结果：`gates`/`logic`/`ipa` ✅（r114 IPA 6,594,301 B / `c8800fca…` / audit 16/16；可执行 `D78A8ADD…` 同 r106）；**`simulator` failed 1 条**（148 通过、0 skipped：`DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart`，`openBilibiliPage` 停稳后仍读 `viewAll` 的 `isHittable`/`stableFrame`；r113 的 Sleep 准备窗口修复在该轮通过）→ r115 只改 `openBilibiliPage`。失败日志/`v3-uitest.log`/zip 在 `r114/`。

## r113 — run `50953641121`（attempt 1；失败保留）

- 触发：r112 simulator 149 失败 2 条测试辅助（`DownloadsUITests.testRetryFailedRowLeavesFailedGroup`：r112 `revealRow` 去窄带时误删初始回顶；`DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue`：底部 `discover.viewAll.bilibiliChart` 在 `stableFrame` 读 frame 抛快照异常）；commit `8e182e94`。
- 修复（只改 UITests）：`DownloadsUITests.revealRow` 恢复「先回顶 8 步」再进入 isHittable 收敛循环；`DiscoverUITests` 新增 `scrollToBilibiliBottom()`（滚动中只读 exists → 停 1.2s → `waitForExistence`；失败回顶再滚一次），两个调用点改用它，`scrollFromTopToHittable` 退役删除。
- 结果：`gates`/`logic`/`ipa` ✅（r113 IPA 6,594,321 B / `EE31E165…` / audit 16/16）；**`simulator` failed 1 条**（148 通过、0 skipped：`SleepUITests.testPreparingShowsLoadingCopyAndAccessibilityThenPlaying`，27.7s；r112 的两条均 passed）→ r114 只改 SleepUITests 延迟。失败日志/`v3-uitest.log`/zip 在 `r113/`。

## r112 — run `50929414136`（attempt 2；失败保留）

- 触发：r111 simulator 149 失败 2 条测试辅助（Discover `testNeteaseSubRowCloseKeepsSquareNeteaseSource` 的 square 断言瞬态 false；Downloads `testSwipeDeleteCompletedRow` 的 `revealRow("温柔")` 210pt 窄带不收敛）；commit `4c80fa96`。
- 修复：`DownloadsUITests.revealRow` 去掉窄带约束、只要求 `isHittableSafely`、方向按屏心中点；`DiscoverUITests` 两处 square 断言改 `waitForExistence(6)`+重扫+`waitForExistence(10)`。
- **attempt 1**：gates/logic ✅；ipa/simulator 自 08:03:21 排队 15min 被 GitHub cancelled（与 r109 同款）。**attempt 2**（08:19:25 rerun）：gates/logic 沿用；ipa ✅（08:31；r112 IPA 6,594,301 B，sha256 `BFD504C79AE6F341D9E01804B589D4E78DA605F088A958425B9FC6DED2C7FA90`，audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；**simulator failed 2 条**（147 通过、0 skipped）：`DownloadsUITests.testRetryFailedRowLeavesFailedGroup`、`DiscoverUITests.testBilibiliModuleDisplayIdentityAndQueue` → r113 修；失败日志/`v3-uitest.log`/zip 在 `r112/`。

## r111 — run `50905119592`（失败保留）

- 触发：r110 logic 偶发（HeartbeatEngineTests 读 plan:done 抢跑）+ r110 `DownloadsUITests` 改写误删 `listBand`/`dragList`（编译错误）；commit `6dce7c96`。
- 修复：`HeartbeatEngineTests` 3 处 `waitForPlanningIdle()`（`testDiagnosticsCover...`、`testPlanRuns...`、`testFallbackWait...`；shortlist/pool 不加，避免 prefetch 计数变化）；`DownloadsUITests` 恢复 `listBand`/`dragList` + `revealRow` 等布局/安全版；本机 `HeartbeatEngineTests` 38/38。
- 结果：gates/logic/ipa ✅（`JZ-Music-v2.5.3-6dce7c9-r111-ios-unsigned.ipa`，6,594,369 B，sha256 `A081CD8F…`，audit 16/16；可执行 `D78A8ADD…`）；**simulator failed 2 条**（149 中 147 通过：`testNeteaseSubRowCloseKeepsSquareNeteaseSource`、`testSwipeDeleteCompletedRow`）→ r112 修。失败日志/`v3-uitest.log`/zip 在 `r111/`。

## r110 — run `50902684058`（失败保留；未跑 149）

- `gates` ✅；**`logic` failed**：`Executed 1659 tests, with 1 failure`（`HeartbeatEngineTests.testDiagnosticsCover...` 读 `heartbeat.plan:done` 抢跑）；ipa/simulator skipped；另 r110 `revealRow` 改写误删 `listBand`/`dragList`（simulator 会编译失败，未跑到）→ r111 修。

## r109 — run `50872021742`（失败保留）

- 结果：gates ✅；logic ✅（1659/0 + 14/0 + 自检；Heartbeat 等待修复通过）；**simulator failed 1 条**（148/149：`DownloadsUITests.testStatusLineAndSelectionCircleAreTappable` 慢 runner「没有温柔行」）；**ipa job 被 GitHub 取消**（零 step、未分到 runner）→ r110 修 revealRow，r111 再修 logic/编译。
- 触发（r109）：r108 CI `50870036084` gates 绿但 **logic 偶发 1 failure**（`HeartbeatPlayRecorderTests.testOpenEventStaysInMemoryUntilTrackChangeThenClosesCompleted`：`waitEvents(1)` 后直接读 `hasOpenEvent` 抢在 B 开 open 前）→ simulator/ipa skipped；按裁判建议把 Discover 残留直接 `frame/isHittable` 换安全版。commit `01c4931f`。
- 修复：`HeartbeatSignalStoreTests.swift:409` 断言前改 `await hasOpen(recorder)`（waitUntil）；`hittableElement`/`hasHittableElement`/`scrollToHittable` 用 `isHittableSafely`，`revealBySmallDrag`/`reveal` 用 `stableFrame`，`revealMyPlaylistsCard` 循环用 `!isHittableSafely`。本机 `swift test --filter HeartbeatPlayRecorderTests` 11/11。
- 待回填：新 run gates/logic/ipa/simulator 149/0/0、`v3-uitest.log`、`v3-simulator-evidence`。

## r108 — run `50870036084`（失败保留；未跑 149）

- `gates` ✅；**`logic` failed**：`Executed 1659 tests, with 1 failure`（HeartbeatPlayRecorderTests 新曲 open 等待竞态）；`simulator`/`ipa` skipped。
- r108 内容（只改 `DiscoverUITests` 辅助：`stableFrame`/两遍扫描/`revealAndTap` 去直接 frame）随 r109 一起接受 149 验证。

## r107 — run `50844060960`（失败保留）

- 触发：r106 simulator 149 失败 3 条 **UI 测试代码问题**（Sleep 第三处格式、Discover 离线全局文案误命中 RecentPlays 的 `Demo 我的歌单曲`、B 站 helper 对无效 frame 读 isHittable）→ 只改 `ios-v3/UITests`（产品源码零改动）+ `tools/dev/phone_tool.py` 剪贴板修复 + 文档；commit 见 `manifest.json`。
- 已回填：run `50844060960`（head `8e8070b4`）：`gates` ✅（00:19）、`logic` ✅（00:23；1659/0 + 14 适配器/0 + 自检）、`ipa` ✅（00:44；`JZ-Music-v2.5.3-8e8070b-r107-ios-unsigned.ipa`，6,594,348 B，sha256 `D64E56808709769016CB7A831E6EECE559B0C72620ECC0A6DD7B7D7DFECEFE24`，audit 16/16）；`simulator` 00:33:50 起 UI 运行中。
- 同代码证明：r106/r107 IPA 内 `JZMusicHelper` 可执行文件 sha256 均 `D78A8ADDF877752D6DF7590C49594122A2E55454597B9A5DD92EFCB9D953CE9C`（16 个 payload 文件 13 同，仅 Assets.car/appintents 元数据差异）→ r106 真机/清理证据复用。
- 待回填：`simulator` 149/0/0、`v3-uitest.log`、`v3-simulator-evidence`。

## r106 — run `50810913269`（失败保留；不作最终证据）

- 触发：r105 真机暴露「播放页顶栏/快捷行出屏」回归 + r105 CI 149 失败 2 条测试 bug（Discover 环境泄漏 / Sleep 缓存格式）；commit `7526070c`。
- 修复：`PlayerScreen.root` 根层 `.background(PlayerBackdrop(...).ignoresSafeArea())`（不参与布局）；G33 R9 扩（禁进 page/禁根层 ZStack 兄弟）+ 考卷 41 红+1 绿+1 skip；`DiscoverUITests.launch()` 重置 `launchEnvironment`；`SleepUITests` 断言 21/25 MB。
- 已回填：`gates` ✅（21:29）；`logic` ✅（21:34；1659/0 + 14 适配器/0 + 自检）；`ipa` ✅（21:40；`JZ-Music-v2.5.3-7526070-r106-ios-unsigned.ipa`，6,594,301 B，sha256 `55F6DE9D21688187B7537B9FAABE1A6C42C6E6E94AFDC98FE3F0B4E25C424388`，audit 16/16）；日志/audit 在 `r106/`。
- **simulator `completed/failure`**（21:43:48–23:50:34，127min）：`Executed 149 tests, with 3 failures`、146 通过、0 skipped；失败：`SleepUITests` 第 146 行漏改 25.0 MB、`DiscoverUITests.testOffline...` 全局「我的歌单」误命中最近播放的 `Demo 我的歌单曲`、`testBilibiliPeriod...` 对无效 frame 读 isHittable → r107 修。失败日志/artifact 在 `r106/`。

## r105 — run `50782777355`（失败保留；不作最终证据）

- 结果：gates/logic/ipa 绿；**simulator `completed/failure`**（18:59–21:11，约 132min）：`Executed 149 tests, with 2 failures`、0 skipped、147 通过。
  - `SleepUITests.testPrefetchOnEntryAndCategorySwitchWarmsCacheWithoutDownloads`：期望「缓存 21.0 MB」，实际「缓存 21 MB」（`ByteText` 整数不带小数）→ r106 改断言。
  - `DiscoverUITests.testOfflineShowsFailureRowsAndNoFakeRows`：r105 时 `launch()` 在 `app` 上累加 `launchEnvironment`（前序 `JZ_DEMO_PLAYLIST_IMPORT=1` 泄漏）→ r106 重置 env 后**仍红**；r106 日志证明旧进程已 terminate、`JZ_DISCOVER_FAIL=all` 生效，真因是前序「我的歌单」demo 用例播放的 `Demo 我的歌单曲` 落库 `RecentPlays`，离线页最近播放合法显示它，全局 `hasText("我的歌单")` 误命中 → r107 排除最近播放区块 + 直接断言 section/卡不存在。
- 真机 r105：N1/N2 成立；暴露顶栏/快捷行出屏回归 → r106 修（见 `../device/README.md` §8）。
- 失败日志：`r105/v3-uitest-r105-failed.log`、`r105/r50782777355-simulator（…）.log`、`r105/r50782777355-v3-simulator-evidence.zip`。

## r104 — run `50773385577`（已退役）

- URL：<https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/50773385577>
- 目录：`r104/`
  - `run50773385577.json`、`jobs50773385577.json`：run/job 原始状态（含 steps 时间）。
  - `r50773385577-gates（…）.log`：29 闸 + 29 考 = 58/58；G33 R1–R9；pbxproj；旧线冻结+自检。最终行：`✅ 全绿：29 道闸 + 29 场考试，共 58 项`。
  - `r50773385577-logic（…）.log`：`Executed 1658 tests, with 0 failures`（基线 1658）**真实**；但 09:52:45 出现 `tools/dev/run_adapter_tests.sh: line 60: EXIT…: unbound variable`——适配器 14 条在 macOS 失败（生成包缺 `.macOS(.v14)`），被 bash 3.2 变量名/trap 吞成 0 假绿；job 里的 `Executed 14 tests` 是其他套件，不是适配器。**r105 已修 runner（见下），适配器 CI 证据待 r105。**
  - `r50773385577-ipa（…）.log`：IPA `JZ-Music-v2.5.3-d7e1fb3-r104-ios-unsigned.ipa`；audit 16/16；artifact `JZ-Music-v3-m0-ios-ipa`（6,534,598 B zip）。
  - `ipa-audit.json`：与 `../ipa/ipa-audit-r104.json` 相同；IPA 本体在 `../ipa/`（不入库），6,595,771 B，sha256 `3A922AE02FA079C39DB71BECD6C1DB34517C5AC32B10E287046BBD51E39E05A6`。
  - `r50773385577-simulator（…）.log`：simulator 被 r105 推送按 concurrency 取消（未完成）。
- 结果：`gates` ✅、`logic`（仅 1658/0 真实；适配器假绿）、`ipa` ✅、`simulator` 取消 → 退役。

## r103 — run `50755964353`（已取消；仅历史）

- 目录：`r103/`：`gates` / `logic`（1655/0，基线 1655）/ `ipa`（r103，6,592,498 B，sha256 `483FEF89…`）曾 green；`simulator` 自 16:13 起在 UI 步骤，18:00 左右仍未结束；为避免占用 runner 且已被 r104 取代，lead 于 18:10 通过 GitHub API 取消（`completed/cancelled`）。
- **不能当作最终全量证据**：r103 的 149 UI 未完成；r103 IPA 已装真机并用于核心闭环真机取证（见 `../device/`）。

## r105 修复内容（历史）

- 触发：裁判 r104 复审 R1（适配器 CI 失败+假绿）与 R2（M3 本地旁车误拒）；commit `97b2c690`。
- 修复：`tools/dev/run_adapter_tests.sh`（`${EXIT}`、EXIT trap 保码、`.macOS(.v14)`、失败打印 tail、成功汇总）；`tools/dev/run_adapter_tests_selftest.sh`（基线 999 必红）；`verify.sh` 校验成功汇总+自检；workflow paths + 失败上传 `build/adapter-tests.log`；`NowPlayingArtworkPolicy` URL 归一 + 本地旁车测试（1659）。
- 已回填：`gates` ✅（18:45）；`logic` ✅（18:49）：`执行 1659 条测试（基线 1659）`、`执行 14 条适配器测试（基线 14），0 失败`、`✔ 适配器 runner 自检：基线不满足时必红（exit 1）`、`✅ 判据全过`；`NowPlayingArtworkPolicyTests` 4 条在 CI 日志逐条 passed；`ipa` ✅（18:55）：`JZ-Music-v2.5.3-97b2c69-r105-ios-unsigned.ipa`，6,594,702 B，sha256 `03EB970A618FE61778F84F21AAC11897F8005F3D64C9FC90FBF47AD3005FC5FE`，audit 16/16；日志/audit 在 `r105/`。
- 结果见上「r105 — 失败保留」：149 失败 2 条测试 bug + 真机顶栏回归。

## 本机验证（WSL）

- `local-verify-r4-20261221-2115.log`（r106）：`bash tools/dev/verify.sh`，exit 0；29 闸+29 考（G33 41 红+1 绿+1 skip）；1659/0；14 适配器测试；runner 自检；`✅ 判据全过`。
- `local-verify-r3-20261221-1840.log`（r105）：`bash tools/dev/verify.sh`，exit 0；29 闸+29 考；1659/0；14 适配器测试；runner 假绿自检通过；`✅ 判据全过`。
- `local-verify-r2-20261221-1745.log`（r104）：exit 0；1658/0；14 适配器测试；`✅ 判据全过`（WSL bash 5 下 r104 runner 正常；macOS bash 3.2 才暴露 R1）。
- `local-verify-logic-r2-20261221-1745.log`：JZCoreKit 全量 swift test 日志。
- `adapter-tests-local-20261221.log`：`tools/dev/run_adapter_tests.sh` 日志（14 条 / 0）。
- `core-tests-local-r2-20261221.log`：r104 本地 swift test 原始输出（1658/0）。
- `local-verify-20261221-1710.log` / `local-verify-logic-20261221-1710.log`：r103 收口后、r104 修复前的旧日志（1655/0）；保留作时间线对照，**不用于 r104 判据**。

## 复跑命令

```bash
# WSL（本机）
wsl.exe bash -lc 'cd /mnt/d/Projects/Private_music && PATH=/home/zhou/swift/usr/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin bash tools/dev/verify.sh'
# 只跑适配器测试（CI logic 同款）
wsl.exe bash -lc 'cd /mnt/d/Projects/Private_music && PATH=/home/zhou/swift/usr/bin:/usr/local/bin:/usr/bin:/bin bash tools/dev/run_adapter_tests.sh'
# CI 取证
python .tmp_ci_fetch.py --run-id 50773385577 --outdir .tmp_m8_6/ci_r2 --logs --artifacts --name-glob ios-ipa
```

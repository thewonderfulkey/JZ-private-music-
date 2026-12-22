# v3-M8-6 证据包（2026-12-21，v2.5.3 build 5；r103 → r104 → r105 → r106 → r107 → r108 → r109 → r110 → r111 → r112 → r113 → r114 → r115 → r116 修复循环）

> 触发：12-21 发布群录屏 7 条反馈（助眠入口/首次加载、列表宽窄/词条、点击反馈、下载页导入、心形大小、歌单导入、无封面）+ 搜索无联想/历史大间距 + PM 未点名 Top 10。
> 判据：`docs/dev/v3-M8-6-plan.md`、`docs/requirements/FR-TRACE.md` M8-6 节、`docs/ios/SIMULATOR-VERIFY-MATRIX.md` 第六节、`docs/dev/v3-M8-6-device-checklist.md`。
> 需求：`docs/requirements/2026-12-21-歌单导入.md`（requirement-gate：A 做）。
> **产品 commit：r116**（只改 UITests：`scrollToHomeElement` 扫到首页懒加载目标后统一再滚 2 小步 + 停 1.2s 才返回（`settleHomeTarget`）、新增 `homeElement` 回顶重扫（修 r115 两条 Discover 瞬态消失）；产品源码与 r106 `7526070c` 相同；r115=`50493f64`（只改 UITests：`openBilibiliPage` 去掉底部 viewAll 的 `frame/isHittable` 读取）、r114=`5f783a05`（只改 UITests：`SleepUITests` `JZ_SLEEP_DELAY_MS` 1200→6000）、r113=`8e182e94`（只改 UITests：revealRow 恢复回顶 + Discover `scrollToBilibiliBottom`）、r112=`4c80fa96`、r111=`6dce7c96`、r110=`2250941c`、r109=`01c4931f`、r108=`9a0584de`、r107=`8e8070b4`、r105=`97b2c690`、r104=`d7e1fb37`、r103=`78c41ae9`）；分支 `v3/m5-library`。最终证据 commit 见 `manifest.json`。
> **老板 18:11 豁免已于 20:44 撤回**：老板重新接手机，r106 已完成真机复验（N1/N2/M1/M2/M4/M6）与清理；剩余未验项见 `verdict.md`。

> **提交对应**：CI run `51026584918` 对应 head `56e24528`（r116；该 run 多次 rerun，attempts 1–5 中多次 macOS job 排队约 15 分钟被 GitHub cancelled（无测试失败）；最终 run_attempt 6 四绿：gates/logic 于 attempt 4 成功（19:12:12–19:15:36 / 19:22:08–19:26:29）、ipa 于 attempt 5 成功（19:43:22–19:47:54）、simulator 于 attempt 6 成功（19:59:07 起，UI 20:11:24 起，22:20:55 通过）；attempts 1–6 记录见 `ci/r116/attempts/`）；`a041e356`（dev 手机连接）在 r107 之前、产品树相同；最终 evidence/docs commit 不改产品树；产品树与 `56e24528`/`50493f64`/`5f783a05`/`8e182e94`/r106 `7526070c` 相同。

## 目录

| 路径 | 内容 |
|---|---|
| `research/` | 6 份调研审计（list / sleep / import / playlist-import / cover / pm）+ 四平台只读探针；录屏来源 `.tmp_m8_6/feedback_1221.mp4`（不入库） |
| `ci/` | `r116/` = run `51026584918`（gates/logic/ipa/simulator 日志、`v3-uitest.log`、`v3-simulator-evidence.zip`、ipa-audit；四绿 149/0/0）；`r115/` = run `50999616910`（失败保留：gates/logic/ipa 绿、simulator 2 条 Discover 测试红：subrow retry / playlist detail；r115 最终包 15:55 真机安装确认）；`r114/` = run `50977384329`（失败保留：gates/logic/ipa 绿、simulator 1 条 Bilibili PageKindSwitch 测试红）；`r113/` = run `50953641121`（失败保留：gates/logic/ipa 绿、simulator 1 条 Sleep 准备窗口测试红）；`r112/`、`r111/`、`r110/`、`r109/`、`r108/`、`r107/`、`r106/`、`r105/`（失败保留）；`r104/`、`r103/`（历史）；本机 `local-verify-*` 日志 |
| `ipa/` | **r116**（`JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa`，6,594,293 B，sha256 `cbcc9ae68faff8f36c18e46504d7ac55a1a3140ff74b0c8fee9e5b9e6cc2879b`，audit 16/16；可执行文件 sha256 同 r106 `D78A8ADD…`；payload 14/16 同 r106）+ r115/r114/r113/r112/r111/r107 IPA 保留；r110/r109/r108 未产出/已清，仅留审计 JSON；IPA 本体按 `.gitignore` 不入库 |
| `device/` | 真机预设备份、截图（`shots/` r103、`shots_r105/`、`shots_r106/`）、导入日志、post 快照/清理清单、`install/`、`README.md`（逐项已验/未验 + 像素核对 + r105 回归 + r106 复验 + 清理） |
| `judge/` | `judge-request.md`、`judge-m8-6.md`（独立裁判；r103 FAIL → r104 FAIL → r105 条件 PASS → r106 FAIL → r107 FAIL → r108 FAIL → r109 FAIL → r110 FAIL → r111 FAIL → r112 FAIL → r113 轮次失败（1 条 Sleep 准备窗口测试红；无独立裁判报告）→ r114 轮次失败（1 条 Bilibili PageKindSwitch 测试红；无独立裁判报告）→ r115 轮次失败（2 条 Discover 懒加载测试红；无独立裁判报告）→ **r116 四绿 + 149/0/0 已核；新独立裁判最终 PASS**） |
| `manifest.json` | 本轮最终 manifest（commit/版本/判据/证据 sha/未验/清理/裁判结论） |
| `verdict.md` | 交付口径（允许改/未动/已验/未验/风险/清理/发送记录） |

## 当前状态（2026-12-22 22:20；r106 真机全项+清理完成；r113 真机复验完成；r114/r115 最终包真机安装确认；r116 只改 UITests、主程序与 r115/r114/r113/r106 相同、未再装真机（手机已断开）；r116 run `51026584918` 最终 run_attempt 6 四绿（gates/logic attempt 4、ipa attempt 5、simulator attempt 6）+ simulator 149/0/0；新独立裁判最终 PASS（judge-m8-6.md §0/§7））

| 项 | 结果 | 证据 |
|---|---|---|
| 产品 commit | **r116**（应用代码与 r106 `7526070c` 相同，只改 UITests：`scrollToHomeElement` 扫到后统一再滚 2 小步 + 停 1.2s（`settleHomeTarget`）、新增 `homeElement` 重扫；含 r115 openBilibiliPage 只读 exists、r114 Sleep 延迟 6s、r113 revealRow 恢复回顶 + Bilibili 底部停稳只读 exists、r112 及以前全部） | `git log`；`manifest.json` |
| 本机逻辑 | **1659 tests / 0 failures**（基线 1659）+ **14 条适配器测试 / 0 failures**（基线 14）+ runner 假绿自检通过 | `ci/local-verify-r6-20261222-0420.log`（r109 树本机日志，04:21；最终树由 r116 CI gates/logic 验证） |
| 静态闸 | **29 闸 + 29 考 = 58/58**；G33 R1–R9（**41 红 + 1 绿 + 1 skip**；锚点 46；真实仓库 562 文件）；pbxproj/旧线冻结+自检 | `ci/local-verify-r6-20261222-0420.log`（r109 树本机）、r116 CI gates 日志（最终树） |
| CI r116 `51026584918`（多次 rerun；最终 run_attempt 6） | 该 run 多次 rerun：attempts 1–5 中多次 macOS job 排队约 15 分钟被 GitHub cancelled（无测试失败）；最终四绿（gates/logic attempt 4、ipa attempt 5、simulator attempt 6）：`gates` ✅（29 闸+29 考+pbxproj+旧线冻结+自检）；`logic` ✅（1659/0 + 14 适配器/0 + 自检）；`ipa` ✅（`JZ-Music-v2.5.3-56e2452-r116-ios-unsigned.ipa`，**6,594,293 B**，sha256 `cbcc9ae6…`，audit 16/16；可执行文件 `D78A8ADD…` 同 r106）；`simulator` ✅（`Executed 149 tests, with 0 failures (0 unexpected)`；0 skipped；`TEST SUCCEEDED`；测试执行 7646.893s ≈127 分钟） | `ci/r116/`（含 `attempts/`）、`ipa/ipa-audit-r116.json` |
| CI r115 `50999616910`（attempt 1，head `50493f64`） | gates/logic/ipa ✅（r115 IPA 6,594,331 B / `4824ae19…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 13/16 同 r106）；**`simulator` failed 2 条**（147 通过、0 skipped：`DiscoverUITests.testNeteaseSubRowFailureRetries`、`DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions`：`scrollToHomeElement` 返回后懒加载 section 被回收；r114 的 Bilibili PageKindSwitch 与 r113 的 Sleep 准备窗口在该轮通过）→ r116 只改该辅助；r115 最终包 15:55 真机安装确认 | `ci/r115/`、`ipa/ipa-audit-r115.json` |
| CI r114 `50977384329`（attempt 1，head `5f783a05`） | gates/logic/ipa ✅（r114 IPA 6,594,301 B / `c8800fca…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；**`simulator` failed 1 条**（148 通过、0 skipped：`DiscoverUITests.testBilibiliPageKindSwitchPlayAllAndHeart`，`openBilibiliPage` 停稳后仍读 `discover.viewAll.bilibiliChart` 的 `isHittable`/`stableFrame` → `DiscoverUITests.swift:2357` frame 抛快照异常；r113 的 Sleep 准备窗口修复在该轮通过）→ r115 只改该辅助 | `ci/r114/`、`ipa/ipa-audit-r114.json` |
| CI r106 `50810913269` | `gates` ✅；`logic` ✅；`ipa` ✅（r106，6,594,301 B / `55F6DE9D…` / audit 16/16）；**`simulator` failed**（`Executed 149 tests, with 3 failures`，146 通过/0 skipped：Sleep 146 行、离线文案误命中最近播放 `Demo 我的歌单曲`、B 站 helper 无效 frame 读 isHittable）→ r107 只改 UITests | `ci/r106/`（失败日志/`v3-uitest.log`/artifact） |
| CI r107 `50844060960` | gates ✅；logic ✅；ipa ✅（r107，6,594,348 B / `D64E5680…` / audit 16/16；可执行文件同 r106 `D78A8ADD…`）；**simulator failed**：`Executed 149 tests, with 2 failures`（`testBilibiliPageSearchNoMatch`、`testShuffleDoesNotAutoOpenPlayer`，均为底部懒加载模块测试辅助竞态）→ r108 只改 DiscoverUITests 辅助 | `ci/r107/`（失败日志/`v3-uitest.log`/zip） |
| CI r108 `50870036084` | `gates` ✅；**`logic` failed**（1659 中 1 failure：`HeartbeatPlayRecorderTests` 新曲 open 等待竞态）；`simulator`/`ipa` skipped → r109 修等待 + Discover 残留辅助安全化 | `ci/r108/` |
| CI r109 `50872021742` | `gates` ✅、`logic` ✅（1659/0 + 14/0 + 自检；Heartbeat 通过）；**`simulator` failed 1 条**（148/149：`DownloadsUITests.testStatusLineAndSelectionCircleAreTappable` 慢 runner「没有温柔行」）；`ipa` job 被 GitHub 取消（零 step）→ r110 只改 `revealRow` | `ci/r109/` |
| CI r110 `50902684058` | `gates` ✅；**`logic` failed**（1659 中 1 failure：`HeartbeatEngineTests` 读 `plan:done` 抢跑）；ipa/simulator skipped；另 r110 改写 `revealRow` 时误删 `listBand`/`dragList`（编译错误，未跑到）→ r111 修 | `ci/r110/` |
| CI r111 `50905119592` | gates/logic/ipa ✅（r111 IPA 6,594,369 B / `A081CD8F…` / audit 16/16；可执行文件同 r106）；**`simulator` failed 2 条**（149 中 147 通过：`testNeteaseSubRowCloseKeepsSquareNeteaseSource`、`testSwipeDeleteCompletedRow`）→ r112 只改 UITests | `ci/r111/` |
| CI r112 `50929414136`（**attempt 2**） | attempt 1：ipa/simulator 排队 15min 被 GitHub cancelled；attempt 2（08:19:25 起）rerun：`gates` ✅、`logic` ✅（1659/0 + 14/0 + 自检）、`ipa` ✅（r112 IPA 6,594,301 B / `BFD504C7…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；**`simulator` failed 2 条**（147 通过、0 skipped：`testRetryFailedRowLeavesFailedGroup`、`testBilibiliModuleDisplayIdentityAndQueue`）→ r113 只改 UITests | `ci/r112/`、`ipa/ipa-audit-r112.json` |
| CI r113 `50953641121`（attempt 1） | gates/logic/ipa ✅（r113 IPA 6,594,321 B / `EE31E165…` / audit 16/16；可执行 `D78A8ADD…` 同 r106；payload 14/16 同 r106）；**`simulator` failed 1 条**（148 通过、0 skipped：`SleepUITests.testPreparingShowsLoadingCopyAndAccessibilityThenPlaying`，慢 runner 下 1.2s 准备窗口不足 → 第 109 行断言时已合法转为「正在播放（1）」；r112 的两条均通过）→ r114 只改 SleepUITests 延迟 | `ci/r113/`、`ipa/ipa-audit-r113.json` |

| CI r105 `50782777355` | gates/logic/ipa 绿；**simulator 失败 2 条测试代码问题**（Discover 环境泄漏 / Sleep 缓存格式）；真机暴露顶栏回归 → r106 修；**不作最终证据** | `ci/r105/`（失败日志+`v3-uitest.log`） |
| CI r104 `50773385577` | 已退役（适配器假绿；simulator 被取消） | `ci/r104/` |
| 模拟器 UI | 149 条（旧 136 + 新 13）；r106 146 → r107 147 → r108 未跑 → r109 148 → r110 未跑 → r111 147（2 条红）→ r112 147（2 条红）→ r113 148（1 条红）→ r114 148（1 条红）→ r115 147（2 条红）→ **r116 149/0/0（0 skipped）** | `ci/r106/`–`ci/r116/` |
| 真机 | **r106 全项通过**（N1 整屏、N2 路径、M1 QQ taoge 102、M2 雨夜预设、M4 亮带整行含状态条、M6 gcid 418/删除/替换 + 清理）；**r113 真机复验（2026-12-22 11:44–11:55）**：安装/版本 2.5.3 (5)/旧数据保留（旧 5 JSON 哈希同、Music 887 未动）、点行整行反馈、心形不播行、歌手页行高、最新单曲/B 站整页、搜索联想提交、网易新链接导入 200 首 + 删除恢复；**r114 最终包安装确认与补验**（心形命中区、详情内搜索空态、清理）；**r115 最终包安装/启动/数据保留确认**（见 `device/README.md` §10/§11、`device/r114/README.md`、`device/r115/README.md`）；r116 只改 UITests、主程序同 r115/r114/r113/r106（`D78A8ADD…`），手机已断开、未再装 | `device/shots_r106/`、`device/r113/`、`device/r114/`、`device/r115/` |
| 独立裁判 | r103 FAIL → r104 FAIL → r105 条件 PASS → r106 FAIL → r107 FAIL → r108 FAIL → r109 FAIL → r110 FAIL → r111 FAIL（2 条测试辅助）→ r112 FAIL（2 条测试辅助）→ r113 轮次失败（1 条 Sleep 准备窗口测试红；无独立裁判报告）→ r114 轮次失败（1 条 Bilibili PageKindSwitch 测试红；无独立裁判报告）→ r115 轮次失败（2 条 Discover 懒加载测试红；无独立裁判报告）→ **r116 四绿 + 149/0/0；新独立裁判最终 PASS** | `judge/` |
| 发群 | **已发**（2026-12-22 22:51:47 Asia/Shanghai；`om_x100b7d9ca6e34ca0c25b2d677673475`；6,594,293 B；sha256 `cbcc9ae6…`；见 `verdict.md` 发送记录） | 已 `lark_fetch` 复核 |

## 修复循环（r104，详见 `docs/dev/v3-M8-6-plan.md` §7、`docs/ios/REPEAT-OFFENSES.md` 33–38）

1. **真机回访 N1**：播放页背景只铺安全区（状态栏/Home Indicator 露黑底）→ `PlayerBackdrop` 移到 `PlayerScreen.root` 根层 + `.ignoresSafeArea()`；G33 R9。
2. **真机回访 N2**：下载页路径截成 `JZ 音乐 › Downloa…` → 行距/内边距收紧 + `minimumScaleFactor(0.85)`/`layoutPriority(1)`；G33 R9。
3. **裁判 M1**：QQ `taoge.html?id=` 分享链被拒 → 允许 `taoge.html`；taoge 长链/分享文案/短链落地测试。
4. **裁判 M2**：助眠组合首层就绪未启动 ticker（首声=最慢层；旧测试误绿）→ `prepareLayer` 就绪即 `updateTicker()`；测试断言首层 mixer 音量 >0。
5. **裁判 M3**：锁屏封面 provider 忽略 `NowPlayingItem` → `NowPlayingArtworkPolicy` 四元组身份闸（r105 改 URL 归一）+ 4 测试。
6. **裁判 M4**：下载状态条不在亮带 → `JZRowShell`/`JZRowButton` footer 亮带罩主行+状态条；G33 R9。
7. **裁判 M5**：恰好 1000 首误报截断 → Kuwo/Kugou total 边界；1000/1001 测试。
8. **裁判 M6**：适配器测试仅在临时文件 → 正式入库 `ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/`（14 条）+ `tools/dev/run_adapter_tests.sh`；r104 CI 实跑暴露 macOS 失败+假绿（bash 3.2 `$EXIT）` unbound + trap；生成包缺 `.macOS(.v14)`）→ r105 修 runner/平台/失败日志/verify 汇总校验 + 自检；**r105 CI logic 已证 14/0 + `✔ 适配器 runner 自检`**。
9. **裁判 M8**：补 `manifest.json`/`verdict.md`/`device/post/cleanup.md`；回填矩阵/FR/计划/README；Cover 拆分 12、首声表述、M-G5、REPEAT 重号/19 修正。
10. **裁判复审 R2（r105）**：`NowPlayingArtworkPolicy` 改用 `URL(string:)` 归一比较（本地旁车含空格/CJK/file URL 不误拒），补 1 条测试（1659）。
11. **r105 真机回归（r106）**：N1 把背景放根层 ZStack 撑大页面宽度 → 顶栏 chevron/更多、快捷行收藏/音源出屏；改根层 `.background(PlayerBackdrop(...).ignoresSafeArea())`；G33 R9 扩为禁进 page/禁根层 ZStack 兄弟；考卷 41 红+1 绿+1 skip；r106 真机恢复。
12. **r105 CI 2 条 UI 失败（r106）**：`SleepUITests` 缓存格式 21.0→21 MB；`DiscoverUITests.launch()` 每次重置 `launchEnvironment`（防 `JZ_DEMO_PLAYLIST_IMPORT` 泄漏）；r106 simulator 验证中。
13. **真机清理（22:00–22:03）**：测试歌单 5→1（网易 733 保留）、测试下载 2→0、`JZ-test.ipa`/`M86测试`/`诊断`/`Cache`/test Data 删除；旧 5 JSON 哈希与 pre 全同、`Download/Music` 688；重启无 mini player。
15. **r106 149 失败 3 条（r107，只改 UITests）**：Sleep 146 行第三处 25.0→25 MB；离线「我的歌单」真因是前序 demo 播放落库 RecentPlays（`Demo 我的歌单曲` 标题含「我的歌单」）→ 断言排除最近播放区块 + 直接查 section/卡；B 站 helper 对无效 frame 读 isHittable → `isHittableSafely`。
14. **真机工具修复（非产品）**：`tools/dev/phone_tool.py paste` 误把字符串当 `items` 传给 `PasteboardService.set` → 设备剪贴板为空；改 `set_text`（`text_item`）；r106 真机 taoge/gcid 粘贴导入即用此入口验证。

## 诚实说明（不写成已验）

1. 本机无 Xcode/模拟器：SwiftUI/App/UITests 类型检查与 149 条 UI 只由 CI 验证；最终以 **r116 run `51026584918`** 的 149/0/0 + `v3-simulator-evidence` 为准（r106–r115 失败/取消均为 UI 测试/helper/逻辑等待问题；r113 Sleep 准备窗口 1.2s 不足、r114 openBilibiliPage 残留 frame/isHittable 读取、r115 scrollToHomeElement 对懒加载预取区即返回；r105/r104 失败/取消不作证据）。
2. **真机已验**：r106 核心闭环 + N1 整屏 + N2 路径 + M1 QQ taoge 102 首 + M2 雨夜预设 + M4 亮带整行含状态条 + M6 gcid 418/删除/替换 + 清理；r113 真机复验（最终包安装/版本/数据保留、点行亮带覆盖整行→进播放、心形只切收藏、歌手页行高≈80pt、最新单曲/B 站整页、搜索联想→提交→收键盘、网易新链接导入《热歌榜》200 首后删除恢复）；r114 最终包安装确认/补验（心形命中区中心下 15/20pt 命中、30pt 越界；详情内搜索 `qing`→0 首+空态）；r115 最终包安装/启动/数据保留确认；r116 只改 UITests、主程序同 r115/r114/r113/r106、手机断开未再装；清理后旧 5 JSON 哈希同、Music 887 未动、Data 仅 `LaunchState.json`；**未验**：短链（无真实 token）、App 认领、重名/150 批/错误、助眠离线/组合慢层/P50-P95、首声录音、锁屏/离线封面、L4 0.30s 精确时延/60fps、心形命中区逐边未穷举、清空全部歌单/重复导入（保留 733 未按）、详情内搜索匹配行/定位/随机/删除、心动第五路、AX5/VoiceOver/Reduce Motion、明暗主题全屏。
3. M2 真机见 `30-preset-035.png`（~0.35s 进入正在播放（3））；**首声未录音**；慢层先响由 `SleepEngineTests` 首层 mixer 音量断言覆盖。
4. 导入只做公开歌单、不登录/不碰 cookie；外部单批 200（超出提示）、App 内认领 5000；ape/ogg 拒绝；读标失败保留+补全；`DownloadEntry` 保存位置仍是旧 `.fileImporter`（未动）。
5. 已知残留：原唱/翻唱徽标未做；行 inset 仍有 4 处重复（建议 `SongListSurface`）；播放页背景仍直接消费 `coverURL`（未消费 `CoverResolution`）；封面预算按「腿」计数而 iTunes 腿内可 2 次 HTTP。
6. 旧歌单迁移只迁 733 首；旧下载 688/收藏 252/最近 50 留 M9；旧文件哈希前后不变。**真机测试数据已清理**（`device/post/cleanup.md`），仅保留旧数据 + 旧歌单迁移 733。

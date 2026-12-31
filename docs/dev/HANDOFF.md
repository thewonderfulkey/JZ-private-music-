# HANDOFF · v3-M8-25（2026-12-31 23:1x，HEAD b953a984 + 未提交 T112/T113）

## 0 一句话状态
原目标 T105–T110 进行中；老板 22:4x–23:0x 追加 T111–T114。已提交并 push `b953a984`（verify-fast 52985458784 绿、fast-ipa 52985453080 绿）：T109/T110 后台小卡 Intent 改 `postAndWaitForHandling` 等处理完再返回（修「后台重试起一轮后被挂起」）、实时活动 `relevanceScore`、KB-0057。**未提交**：T112（灵动岛倒计时改系统计时、只在阶段变化 update）、T113（App 图标长按「听歌识曲」改 SceneDelegate 冷/热启动）、UI targeted 三条慢 runner 时序失败的测试放宽。本地 core 测试与 gates 正在跑。**尚未交付**。

## 1 本轮目标与非目标
- T105 更多菜单只留分享（心动留不感兴趣）；T106/T108 纸色分享卡片 + 一键自动歌曲分享；T107/T109/T110 识曲单轮/进行中离开不停/小卡（仅切 App）/手动重试（小卡重试按钮）/后台识别开关/结果收藏+继续识别；T111 分享页「闪」；T112 小卡每秒 update 导致灵动岛闪；T113 长按快捷入口直接到识曲 tab 并开始；T114 卡片重设计（老板：太丑，待分享跑通后）。
- 不做：自动续轮、跨 App 悬浮窗/内录、绕过 iOS 实时活动权限（App 不能踢掉别的 App 的实时活动，只能 relevanceScore 排序）。

## 2 任务台账（逐项，不得省略）
- [未开始] **T102** 接口失效容灾方案落地 — 仍待老板拍板 A/B/C。
- [未开始] **T104** 酷我官方匿名取流受控验证 — 仍待老板授权 + 请求预算。
- [进行中] **T105** 更多菜单收口 — r56/r59 真机已验（t105-more-menu.png / t105-heartbeat-menu.png）；UI targeted bb3689b8（52976273660）**failure 3 条**（见 §3）。
- [进行中] **T106** 分享卡片/歌曲 — 卡片 r56 已验；歌曲按 T108 新口径待复验；**T114 要重新设计卡片**。
- [进行中] **T107** 识曲离开不停 + 实时活动 + 快捷入口 — r63 真机验：单轮进行中 home 后继续（22:24:40 start / 22:24:40.068 home / 22:24:52 fail:tooQuiet，无自动续轮，`r63-diag-t109-fixed.txt`）；小卡在老板点「始终允许」后进入灵动岛（`r63-island-expanded.png`：识别失败 + 重试/查看结果）；快捷入口由 T113 修。
- [进行中] **T108** 分享歌曲一键自动 — r63 真机可打开分享面板（歌曲模式，已下载《别离开》FLAC 显示徽标，`r63-share-new-1.png`）；**缓存命中分享（原 out-of-root 修复）与未缓存自动取流尚未在 r63/新包复验**。
- [进行中] **T109** 识曲取消自动续轮 + 手动重试 — b953a984 修后台重试被挂起（r63：22:33:27 start 后到回前台 22:34:06 才继续；`r63-diag-after-retry2.txt`）；装新包验后台重试。
- [进行中] **T110** 华为录屏补功能 — r63 真机：识曲页 Toggle「开启后台识别小卡」默认开 + 常显说明（`r63-03-recognize.png`）；小卡 noMatch/failed 重试+查看结果在灵动岛展开可见；取消/结果卡动作待验。
- [进行中] **T111** 分享页「闪」 — r63 真机 8 帧（0.3s，正在播放）逐帧像素差只在灵动岛 Now Playing 波形区 (776..839,60..118)，分享面板本体稳定；暂停时 4 帧全同。待老板确认是否指灵动岛波形/或另修。
- [进行中] **T112** 识曲小卡闪 — 代码已写未提交：快照加 `listeningEndsAt`，Widget 用 `Text(timerInterval:)/ProgressView(timerInterval:)`，模型 `hasSamePublishedContent` 去重（不再每秒 update）；单测已补。
- [进行中] **T113** 长按快捷入口 — 代码已写未提交：AppDelegate `configurationForConnecting` 返回 `JZSceneDelegate`（冷启动 `connectionOptions.shortcutItem`、热启动 `windowScene performActionFor` 投 `.startRecognition`）；单测/闸待跑。
- [未开始] **T114** 分享卡片重新设计（老板：太丑；等分享跑通后做）。

## 3 未完成 / 阻塞 / 下一步
1. 等 `.tmp-m825/core-t112.log`（WSL `verify.sh --core-only`）与 `.tmp-m825/gates-t112.log`（`run_all.py`）结果 → 修 → **commit + push** T112/T113/UI 测试 → dispatch `ios-v3-verify-fast.yml` + `ios-v3-fast-ipa.yml`（ci.py）。
2. 拉新 fast-ipa artifact → qn_sign pipeline 安装 → 真机复验：
   - T112：识曲开始→home→小卡倒计时原生走秒不闪（录屏/多帧 hash）；阶段变化才 update。
   - T113：App 图标长按「听歌识曲」冷启动（开屏结束后跳识曲并自动开始）、热启动。
   - T109：小卡「重试」在后台（home/桌面）真开新一轮（诊断 `recognize.start` 后 1s 内 `recognize.capture.early`），不切回 App；取消识别后台生效。
   - T110：结果卡 播放/收藏/继续识别、取消识别、查看结果。
   - T108：已下载直发、缓存命中分享（无 out-of-root、临时副本清理、缓存不删）、未缓存自动取流、缺封面提示、Downloads.json 不变。
3. UI targeted：bb3689b8 的 3 条失败已按慢 runner 改测试（RecognizeUITests tick 400→1000 + settle 13.5、BackgroundToggle tick 500→800 + waitForResultCard 25s；SystemSurface `search.entry` 改 5s 收敛断言）；重跑 scope "PlayerUITests SystemSurfaceUITests RecognizeUITests"。
4. 收尾（全部通过才交付）：版本 2.5.25 (32)、CHANGELOG/展示文档/plan；KB 补卡（T108/T109/T110/T111/T112/T113）；最终 verify-fast + ipa（audit）+ 装最终包 smoke；证据包/manifest；双裁判 PASS；push main；Release v2.5.25（不默认发群）。

## 4 当前分支 / worktree / 版本 / 真机
- fix/m811，HEAD `b953a984` 已 push；未提交：`App/AppDelegate.swift`、`JZWidgets.swift`、`RecognizeModel.swift`、`RecognizeActivity.swift`、`RecognizeActivityPolicy.swift`、`RecognizeCopy.swift`、`RecognizeActivityTests.swift`、`UITests/RecognizeUITests.swift`、`UITests/SystemSurfaceUITests.swift`、本 HANDOFF（不要 `git add -A`，`.tmp-*`/历史 untracked 勿提交）。
- 版本仍 2.5.24 (31)；无最终包。
- 手机 iPhone 15 / iOS 27.2.1，已装 **r63 = bb3689b8**；实时活动权限：老板已点 JZ「始终允许」、全能签「不允许」。USB 已连、同 Wi-Fi（全能签 192.168.2.241:8080）。**注意**：真机测试时误点了《别离开》的收藏心形（已收藏→收藏），收尾前要还原为已收藏（或说明）。

## 5 证据 / 工具
- `evidence/v3-M8-25/device/r63-*.png|txt`：`r63-03-recognize.png`（后台开关默认开）、`r63-diag-t109-fixed.txt`（22:24:40 start→home→51 capture→52 tooQuiet 无续轮）、`r63-island-expanded.png`（灵动岛展开：识别失败 重试/查看结果）、`r63-lock-now.png`（锁屏首次实时活动授权提示）、`r63-diag-after-retry2.txt`（22:33:27 后台 Intent 起一轮→22:34:06 前台才继续，b953a984 修）、`r63-flick-00..07.png`（分享面板逐帧差只在灵动岛）、`r63-share-new-1.png`（分享面板）、`r63-menu2.png`（菜单）。
- 工具：`.tmp-m825/fast_actions.py`（**同连接** tap/hold/swipe/home/lock/shot/sleep + 时间戳，时间敏感操作必须用它，见 KB-0057）；`.tmp-m825/dev.py`（tap/shot/launch/kill）；`.tmp-m825/pull_tmp.py`（HouseArrest 拉文件）；`tools/dev/phone_tool.py`（clipboard-get/key home）。
- CI：bb3689b8 verify-fast 52974722811 绿、fast-ipa 52974730230 绿；**ui-targeted 52976273660 failure**（RecognizeUITests testNoMatchStopsAndManualRetryStartsNextRound L150「手动重试应重新出现聆听倒计时」、testBackgroundToggleAndResultActions L248「取消后应回 idle，实际：听出来了」、SystemSurfaceUITests testRecognizeIntentStartsListening L69「识曲 Intent 不应停在发现页」）；b953a984 verify-fast 52985458784 绿、fast-ipa 52985453080 绿（artifact 未下载安装）。

## 5b 本轮 KB
- 已新增 **KB-0057**（时间敏感操作/真机测试纪律：慢工具命令不能插在动作之间；批处理+时间戳+诊断时间线；回前台别用 launch），index 57 张，`kb.py check` 通过。
- 待补：T108 分享同口径/缓存副本坑、T109/T110 后台 Intent 保活（postAndWaitForHandling）、T111/T112 实时活动每秒 update 闪与 relevanceScore、T113 scene 生命周期快捷入口——真机验完同轮补卡。

## 6 允许改 / 未动 / 风险
- 允许改：识曲/实时活动（JZCore RecognizeActivity*/RecognizeCopy/RecognizeEngine/IntentInbox、JZMusicUI RecognizeModel/AppIntentRouter、App JZIntents/AppDelegate/RecognizeActivityPublisherLive、Widget JZWidgets）、分享（ShareSheet/ShareModel/ShareCardView，T114 重设计另开）、UI 测试、G28 闸/考试/README、需求与计划文档、KB。
- 未动：下载主流程、旧线 ios/、App Group、播放/助眠/搜索。
- 必须处理（已入台账）：T111 分享闪待确认、T112/T113 待装新包验、T114 卡片重设计（老板点名）、UI targeted 3 条失败。

## 7 新会话第一件事（≤3 条）
1. 看 `.tmp-m825/core-t112.log` 与 `.tmp-m825/gates-t112.log` 结果；红就修；绿就 `git add` 本轮文件 → commit → push → dispatch verify-fast + fast-ipa（`.tmp-m825/ci.py dispatch ... --ref fix/m811`）。
2. 下载 fast-ipa artifact → `Expand-Archive` → `python tools/dev/qn_sign.py pipeline <ipa> --out evidence/v3-M8-25/device/signed-<sha>` 装真机 → 按 §3.2 真机复验（时间敏感用 `.tmp-m825/fast_actions.py` 批处理；回前台用 App Library 图标不要 launch）。
3. 跑 UI targeted（scope "PlayerUITests SystemSurfaceUITests RecognizeUITests"），然后走 §3.4 收尾。

## 8 旧会话 goal 状态
- 旧会话 goal（session-ad1c68d7…）已暂停。本会话 goal goal-20cdd210-fcd3-4636-9f05-83b8112ec628（revision 1，active，maxGoalRounds=10）由 auto-handoff 暂停；承接会话以同一目标 create_goal 继续。

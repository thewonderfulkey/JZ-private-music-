# KB-0059 · 识曲实时活动小卡真机边界：每秒 update 会闪、后台 Intent 保活也起不了录音、快捷入口在 SceneDelegate、结果要 AlertConfiguration 才自动弹开

- **类型**：rule
- **领域**：识曲 / 实时活动 / App Intent / Scene 生命周期
- **关键词**：听歌识曲, 实时活动, 灵动岛, 灵动岛闪, 每秒 update, timerInterval, 后台重试, 没采到声音, AVAudioEngine, recognize.capture.live:engine, openAppWhenRun, SceneDelegate, 快捷入口, 听歌识曲长按, AlertConfiguration, 自动弹出, relevanceScore, 首次允许, 允许 JZ 音乐的实时活动, 后台录音被拒
- **状态**：active
- **首次发现**：2026-12-31（T107/T109/T110/T112/T113/T115，真机 r63/r65）
- **关联**：`ios-v3/App/JZIntents.swift`、`App/AppDelegate.swift`（JZSceneDelegate）、`App/RecognizeActivityPublisherLive.swift`、`Packages/JZCoreKit/Sources/JZCore/IntentInbox.swift`、`Policies/RecognizeActivityPolicy.swift`、`RecognizeActivity.swift`、`Packages/JZMusicUI/Sources/JZFeatures/Recognize/RecognizeModel.swift`、`Shell/AppIntentRouter.swift`、`Widget/JZWidgets.swift`、`tools/gates/g28_system_single_source.py`、`evidence/v3-M8-25/device/r65-*.png|txt`、`r63-*.png|txt`；T107/T109/T110/T112/T113/T115

## 现象（用户可观察）

- 老板 2026-12-31 真机/对话反馈：
  1. 识曲中退到桌面，**灵动岛麦克风/倒计时一直闪**（要停在那里或原生动画，不要每秒跳）。
  2. 桌面长按 App 图标点「听歌识曲」**不跳识曲 Tab**，只放开屏，开屏结束不动（要像华为：直接到识曲并开始）。
  3. 小卡「重试」点下去后台起一轮，结果**1 秒内就显示「没采到声音」**。
  4. 识别到歌曲时要**自动弹开灵动岛**显示歌名（长按才看得到不行——点灵动岛会回 App 打断别的 App 播放）。
  5. 别的 App 的静态实时活动会占着灵动岛（iOS 不允许 App 踢掉别的 App 的实时活动；新装 App 首次实时活动需用户在锁屏点「允许/始终允许」）。

## 取证（怎么确认为真）

- **每秒 update 闪**：r63 诊断 22:24:40 start 后 `recognize.activity:update` 每秒一条（22:24:41/42/…/52）；修后 r65 诊断 23:41:54 start → 23:41:55 `activity:request` → 23:42:00 `activity:end`（取消），无每秒 update；23:46:05 start → 06 request → 18 fail → 18 update（只在阶段变化）。`evidence/v3-M8-25/device/r65-diag-final.txt`。
- **快捷入口收不到**：SwiftUI scene App 里 App 图标快捷入口从 `UIScene.ConnectionOptions.shortcutItem`（冷启动）/ `windowScene(_:performActionFor:)`（热启动）到达，AppDelegate 的 `launchOptions[.shortcutItem]` / `application(_:performActionFor:)` 收不到。修后 r65 冷启动实测：点快捷入口 → 开屏 → 直接落识曲并进入聆听（`r65-shortcut-2.png`，「正在聆听… 还能听 8 秒」）。
- **后台起录音被拒**：r65 23:35:41 `recognize.start:seconds=12` + `audio.owner:acquire:recognize` 成功后 `recognize.capture.live:engine` → `recognize.capture.failed:recognize-engine` → `recognize.fail:captureUnavailable`（卡片「没采到声音 · 麦克风可能被别的 App 占着」`r65-retry-1.png`）。对照：前台先开一轮、0.8s 后 home → 12s 轮在后台跑完（r63 22:24:40 start/home 40.068/capture 46/52、fail 52 tooQuiet，无自动续轮，`r63-diag-t109-fixed.txt`）——后台「继续」可以，后台「从零开始」不行。
- **后台 Intent 被挂起**：r63 22:33:27 `recognize.start` 后直到 22:34:06 回前台才有后续（`r63-diag-after-retry2.txt`）——`openAppWhenRun=false` 的 Intent 若只 `post` 就返回，系统会挂起 App，工作停在 await 处。
- **首次实时活动授权**：r63 装包后锁屏出现「允许 JZ 音乐的实时活动？」+「要继续允许 JZ 音乐的实时活动吗？」（`r63-lock-now.png`），未点「始终允许」前灵动岛被别的 App 占着；老板点完后灵动岛出现我们的「识别失败 重试/查看结果」（`r63-island-expanded.png`）。
- **创建/取消/单轮**：r65 23:41:54 开始 → 按 home → 展开灵动岛（正在识别 0:10 / 共 12s / 取消识别 / 查看结果，`r65-listening-expanded.png`）→ 点「取消识别」→ 23:42:00 `recognize.cancel` + `activity:end`、卡片消失（`r65-cancel-after.png`）。
- **后台重试改前台**：r65 23:35:41 后台重试被拒（见上）→ 老板选 A「点小卡重试直接打开 App 并开始」。

## 根因（为什么）

1. 灵动岛每秒重绘：模型每次倒计时状态变化都 `Activity.update`；iOS 对活动更新会重绘灵动岛 → 肉眼「一直闪」。正确做法是让 Widget 用系统原生计时（`Text(timerInterval:)`/`ProgressView(timerInterval:)`）+ 只在阶段变化（listening→resolving→result/noMatch/failed、收藏）update。
2. Scene 生命周期：快捷入口不在 AppDelegate 的 launch/performAction 回调里，而在 SceneDelegate 的连接选项 / windowScene 回调里。
3. 后台从零起录音：`AVAudioSession` 激活后 `AVAudioEngine`（输入）在后台被系统拒绝（App 被小组件/实时活动 Intent 唤醒，非后台音频模式已运行态）。只有「前台已启动的录音会话」切后台能继续。
4. 后台 Intent 保活：`openAppWhenRun=false` 的 Intent 返回后系统挂起 App；要让路由完成动作必须让 `perform()` 等（`postAndWaitForHandling` + `acknowledge`）。
5. 多 App 实时活动：API 只允许管理自己 App 的活动；排序只能靠 `ActivityContent.relevanceScore`（iOS 16.2+ / 18 生效），不能结束/恢复别的 App 的活动。
6. 自动弹开：只有带 `AlertConfiguration` 的 `activity.update(content, alertConfiguration:)` 才会触发系统「提醒」式展开灵动岛/横幅（需用户允许实时活动提醒）；纯 update 只会静默刷新。

## 有效解法（现在怎么做）

- **T112 闪**：`RecognizeActivitySnapshot` 加稳定 `listeningEndsAt`；`RecognizeActivityPolicy.hasSamePublishedContent` 忽略 listening 的每秒 `remainingSeconds`；Widget `Text(timerInterval:)/ProgressView(timerInterval:)`（EmptyView 标签，避免多余的已用秒数「0:02」）；展开态 listening 右上留空（避免「0:…」挤断）。`relevanceScore`：listening/resolving 100、result 90、noMatch/failed 70。
- **T113 快捷入口**：`AppDelegate.application(_:configurationForConnecting:options:)` 返回 `JZSceneDelegate`（`UIWindowSceneDelegate`）：`scene(_:willConnectTo:options:)` 读 `connectionOptions.shortcutItem`、`windowScene(_:performActionFor:)` 收热启动 → 只 `IntentInbox.shared.post(.startRecognition)`；AppDelegate 旧快捷入口代码删除。
- **T109/T113 重试**：`RetryRecognitionIntent` 改 `openAppWhenRun = true` + `post(.retryRecognition)`；`AppIntentRouter.route(.retryRecognition)` 关弹层 → 切识曲 Tab → `retryFromSystemAwaitingStart()`；只有 `CancelRecognitionIntent` 仍是后台（`LiveActivityIntent` + `openAppWhenRun=false` + `IntentInbox.shared.postAndWaitForHandling(.cancelRecognition)`，等路由处理完）。
- **T115 自动弹开**：`RecognizeActivityPublisherLive` 在「刚到 result」的 update 带 `AlertConfiguration(title: 听出来了, body: 歌名 · 歌手, sound: .default)`（只一次）。
- **首次授权**：新装后需要用户在锁屏/通知允许实时活动（「始终允许」）；属系统行为，App 不能绕过——验收/交付说明里如实写。

## T116 追加（2027-01-01）：小卡不做，用灵动岛代替（开关文案口径）

- 老板 2027-01-01：「听歌识曲小卡不做了，用灵动岛单纯代替小卡（小卡因系统原因做不了）」。
- 口径：识曲页开关文案 `开启后台识别小卡` → `开启后台识别`；说明改为「离开 App 也能继续听环境声，识曲状态显示在灵动岛；iOS 不能录其他 App 内部声音，戴耳机时听不到」；锁屏由系统随实时活动自动渲染，**不作为交付目标**；App 内不显示；切到别的 App 才显示灵动岛。
- 涉及：`RecognizeCopy.backgroundToggleTitle/Detail`、`RecognizeActivityTests` 锚点、`RecognizeUITests` 提示文案、需求/计划文档。

## 防再犯（闸 / 结构约束）

- G28 R1（`tools/gates/g28_system_single_source.py` + 考试）：7 个 Intent 白名单；`RetryRecognitionIntent` 必须 `openAppWhenRun = true` + `IntentInbox.shared.post(`；`CancelRecognitionIntent` 必须 `openAppWhenRun = false` + `LiveActivityIntent` + `postAndWaitForHandling(`；前台 Intent 不得用 `postAndWaitForHandling`；重试改回 false/取消改回 post 都有红例。
- 单测：`IntentInboxTests.testPostAndWaitForHandlingReturnsOnlyAfterAcknowledge`；`RecognizeActivityTests`（listeningEndsAt、`hasSamePublishedContent`、`relevanceScore`、旧 JSON 解码缺失 endsAt）；`RecognizeEngineTests`（单轮/手动重试/取消）。
- 真机流程清单（每次动到识曲/实时活动必须重跑）：新装后授权；前台开始→0.8s 内 home→后台跑完停住且不自动续轮（诊断无第二条 `recognize.start`）；小卡展开收听→取消（后台 `recognize.cancel`+`activity:end`）；小卡重试→回 App 识曲页并开新一轮；快捷入口冷/热启动落识曲并开始；识别出结果那次自动弹开（`AlertConfiguration`）；诊断里 listening 期间不得出现逐秒 `activity:update`。

## 检索提示（下次遇到什么先看这张）

- 「识曲灵动岛闪 / 每秒刷新 / 后台重试没声音 / AVAudioEngine 后台 / 小卡重试 / 取消识别 / 听歌识曲快捷入口长按 / 自动弹开灵动岛 / 首次允许实时活动 / relevanceScore / 小卡不做 / 开启后台识别」→ 先看这张。
- 相关：KB-0057（真机时序纪律）、KB-0058（分享一键自动）。

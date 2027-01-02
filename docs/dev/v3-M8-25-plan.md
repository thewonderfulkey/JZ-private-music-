# v3-M8-25 计划（2026-12-31：更多菜单 / 分享卡片与歌曲 / 识曲持续与灵动岛）

> 状态：已收口（2027-01-02 交付 2.5.27 (34) / r71：T105–T110、T114、T115、T116–T118、T120、T122 均已验；T102/T104 已按老板 2027-01-01 指示取消；T119 搜索去重 / T121 收藏去重经老板 2027-01-02 确认不是 bug——两首歌手/演唱不同的歌、测试误判——已撤；T120 未收录歌手头像兜底；T122 锁屏/控制中心进度跟随 seek）。需求：`docs/requirements/2026-12-31-更多菜单与分享及识曲小卡.md`。
> 老板拍板：菜单保留三点+原生小菜单；分享=发卡片+发歌两种；卡片纸色 JZ 风；识曲=实时活动灵动岛+后台麦克风+快捷入口；识曲只在切到别的 App 时显示灵动岛（T116：小卡不做了，用灵动岛代替）。
> 2026-12-31 19:23 T108 追加拍板：发歌曲取消三档手选与低档确认——已下载任意档直发；未下载跟播放同一取流口径（先返回什么音质就分享什么，不召回全部源按音质排序），当前播放的直接用播放缓存，不再次取流。
> 2026-12-31 21:xx T109 纠正：**不自动续轮**；一轮没听出/失败就停在当前态，重试必须手动；灵动岛直接提供「重试」按钮（老板选后台开新一轮）。
> 2026-12-31 21:xx T110 追加：按华为听歌识曲录屏补功能细节（外观自设计）：识曲页「开启后台识别」开关（默认开+常显说明；G24 禁定时器，不做自动消失 toast）；灵动岛听中「取消识别/查看结果」；结果态「播放/收藏/已收藏/继续识别」；结果页收藏心形+继续识别。**2027-01-01 T116：小卡不做了（系统原因做不了），用灵动岛单纯代替小卡；锁屏由系统随实时活动自动呈现，不作为交付目标。**

## 0 历史查重（0-B / 0-C）

- KB：`kb.py search 分享卡片 / 播放器 更多 / 悬浮 / 实时活动 / Widget` 无命中；`search 识曲` 命中 KB-0010（统一 SongRow）、KB-0008（一套引擎）。无旧卡覆盖本需求 → 归类：**新需求 + FR-REC-002 口径变更**（离开自动停 → 继续）；识曲结果/队列仍只走既有引擎。
- git：`git log --all -S "sheet.more.artist"` 命中 5c4dc399（M8-S1）/a5d566cc（M4），只是既有更多菜单/分享入口，没有旧修法可复用。
- 旧闸：`audit_ipa_v3.py`、`check_pbxproj_v3.py`、G28 把 Live Activity / 非 JZCore Widget import / AppDelegate 只投 openDownloads 钉为禁止；本需求批准后需**同步改闸+考试**（见 T107）。
- 归类：T105 = 入口收口（新 UI）；T106 = 新功能；T107 = 新功能 + FR-REC-002 口径变更。

## 1 任务台账（T 编号同 handoff_tasks）

| ID | 任务 | 状态 | 备注 |
|---|---|---|---|
| T105 | 播放页更多菜单收口（原生小菜单，只留分享+心动不感兴趣） | 已验（r71 真机） | 4 项重复入口已核：下载/音源在快捷行、歌手点歌手名、重新解析=失败重试；UI 用例同步改 |
| T106 | 分享：卡片图 + 歌曲文件（临时目录/内嵌封面信息/清理） | 已验（r71 真机） | 已下载直发不删；未下载按 T108 自动取流；内嵌信息；缺封面明确提示 |
| T107 | 识曲：单轮进行中离开不停止 + 后台实时活动（仅切 App 显示）+ 快捷入口 | 已验（r71 真机；切后台/开关沿用旧证据） | T109 纠正后不再自动续轮；不改 App 内 UI 小卡；Live Activity 无 App Group；权限文案更新；G28/audit/workflow 闸同步 |
| T108 | 分享歌曲改为一键自动：取消三档手选/低档确认；取流跟播放同口径、缓存命中不重取 | 已验（r71 真机） | 已下载任意档直发；未下载走 `StreamServing.resolve(intent:)`（8s 预算）；播放缓存复制到临时目录后内嵌信息并清理副本；缓存/用户文件不删不改写 |
| T109 | 识曲口径纠正：取消自动续轮；手动重试（识曲页+小卡重试按钮） | 已验（r71 真机） | 删 `RecognizeSessionPolicy`/`startSession`/`recognize.session.retry`；小卡 noMatch/failed 保留并显示「重试」；`RetryRecognitionIntent`（LiveActivityIntent+AudioRecordingIntent，openAppWhenRun=false）后台开新一轮；识曲页结果外不再隐藏重试 |
| T110 | 按华为识曲录屏补功能：后台小卡开关 + 小卡动作（取消/查看/播放/收藏/继续）+ 结果收藏/继续 | 已验（r71 真机） | 新 SettingKey.recognizeBackground 默认开；`RecognizeActivitySnapshot.isFavorite`（兼容旧 JSON）；`CancelRecognitionIntent`（LiveActivityIntent 后台）；`PlayRecognizedIntent`/`ToggleRecognizedFavoriteIntent`（回 App 唯一播放/收藏入口）；Widget 动作行；结果卡 FavoriteButton + continue；识曲页 Toggle + 常显说明（不做定时 toast，G24）；真机验证小卡交互（T116：小卡取消改灵动岛） |
| T114 | 分享卡片重设计（老板：太丑） | 已验（r71 真机） | 三轮回合：A/B/C 纸色版 → 老板「仿最新单曲/我的歌单」→ D/E/F → 老板选 D 并要「封面缩小、字放大居中、换有主题感字体、装饰填空白」→ D2a/b/c（黑胶/声波/朱印）→ 老板 2027-01-01 23:1x 选 **D2a 黑胶**。已落码：`ShareCardView` 重写（360×480pt：封面 200pt 居中、黑胶唱片右侧滑出、模糊封面底+黑 0.60+暗角、来源徽标、歌名 29.3pt 霞鹜文楷居中/两行自动缩、歌手 14、专辑 10、朱砂短线、底部「来自… · JZ 音乐」居中；无封面深墨底+占位）；`DesignTokens` 新令牌 + `Palette.shareCardBackdrop`；字体 `ios-v3/App/Resources/Fonts/LXGWWenKai-Medium.ttf`（OFL 子集 4.85MB）+ OFL.txt + Info.plist UIAppFonts + pbxproj Resources 登记；样张 `evidence/v3-M8-25/t114-samples/round3/`；r71 真机（0:45 带封面 / 1:22 缺封面）与模拟器真实渲染 `t114-samples/simulator-r71/` 均已核对（2027-01-02） |
| T116 | 识曲小卡取消改灵动岛：开关文案/需求/计划/测试收口 | 已验（r71 真机） | `RecognizeCopy.backgroundToggleTitle`「开启后台识别」+ detail「离开 App 也能继续听环境声，识曲状态显示在灵动岛；…」；`RecognizeActivityTests` 锚点、`RecognizeUITests` 文案同步；需求/计划已改；锁屏随系统实时活动自动呈现、不作交付目标 |
| T117 | 显式「播放」动作（结果卡/灵动岛）同曲暂停不恢复 | 已验（r71 真机） | `Playback.swift` QueueStarting 新增 `playAndStart`；`QueueStarter` = play 成功后若 snapshot.phase == .paused 发 `.command(.play)`；`RecognizeModel.playMain` 改走它；列表点行仍 `play`（T32）；`QueueStarterShuffleTests` +3；KB-0060 |
| T118 | 仅 Wi-Fi 下载 + 蜂窝误拦已缓存（正在播放）分享 | 已验（r71 真机） | `StreamServing` 新增 `resolveLocalOrCached`（StreamEngine 扩展实现，不触网）；`DownloadEngine+Share.beginShareDownload` 删前置 `blockedByNetwork`，`runShareResolve` 先本地/缓存命中 → `acceptShareResolved`，未命中才拦；`StreamEngineTests` +3、`ShareDownloadTests` +2；KB-0058 追加 |
| T120 | 播放页多歌手弹层：未收录/无头像歌手头像兜底显示该歌手专辑封面（老板 00:37 截图 IMG_5492；参考旧版 resolveArtist/songCover） | 已验（r71 真机） | 规则在 JZDomain 扩展 `ArtistSearchRules`：`songCover(from:artistName:)`（只认挂名记录，solo 优先合唱，URL 过 `CoverMatch.acceptableRemoteURL`）；Domain 端口 `ArtistCoverServing` + 唯一实现 `ArtistCoverLookup`（走唯一 `SearchServing`，`recordHistory=false`，复用 `displayCoverURLs`；G25 不许 Player 直接依赖 SearchServing，由 App 组合根 `AppContainer.artistCover` 装配）；`PlayerArtistSheet` 头像优先级：档案头像 → 搜到的挂名歌曲专辑封面 → 当前播放歌曲封面（`PlayerScreen` 传 `model.current?.coverURL`）→ 首字；单测 `ArtistCoverFallbackTests`；KB-0028 追加；r71 真机已验 |
| T122 | 锁屏/控制中心 Now Playing 进度条在拖动播放进度后不更新（与歌曲/歌词进度统一） | 已验（r71 真机） | 根因：`PlaybackReducer` 的 `.seekSettled` 只 `settleSeek` 后返回空 effects，不触发 `.updateNowPlaying` → 锁屏 `ElapsedPlaybackTime` 仍是 seek 前旧值并继续按 rate 外推；修法：`.seekSettled`（有效令牌/当前代次）返回 `[.updateNowPlaying]`，经既有 `pushNowPlaying` 写新落点；测试 `PlaybackReducerTests.testSeekSettledClearsInFlightAndThenTicksApply` 断言 effects、`PlaybackEngineTests.testSeekSettledPushesLockScreenProgress` 断言锁屏写入音频实际落点（118.5）；KB-0009 追加；r71 真机已验（播放中拖动；暂停态 seek 与锁屏拖动未在 r71 单独复测） |

## 2 验收（用户可观察）

- 播放页「...」打开原生小菜单：只有「分享」（心动模式多「不感兴趣」）；下载/音源详情/查看歌手/重新解析从菜单消失，但原入口仍可达。
- 分享面板：卡片/歌曲两模式；卡片按老板选定 D2a 黑胶（深墨模糊底 + 封面 200pt 居中 + 右侧黑胶唱片/朱砂 JZ 标签 + 霞鹜文楷标题；每首底色随封面变化；无链接/二维码）；歌曲只有一个「分享歌曲」按钮（无三档手选、无低档确认）：已下载任意档直发且不删；未下载跟播放同一取流口径（本地/播放缓存优先、本平台/跨平台先到先用，不召回全部源按音质排序），当前播放缓存命中直接复用缓存副本、不重新取流；临时文件内嵌封面/歌名/歌手/专辑，分享/取消后自动删临时文件；缺封面明确提示；用户下载/播放缓存永不删、不改写。
- 识曲（T109/T110 现行）：一次开始只跑一轮；没听出/失败停在当前态，**不自动续轮**；识曲页「再听一次/再试一次」手动重试，结果页「继续识别」手动开新一轮；本轮进行中切 Tab/播放页不停；切到别的 App 时灵动岛显示同一状态，回 App 结束活动；灵动岛 listening/resolving 有「取消识别/查看结果」、noMatch/failed 有「重试/查看结果」、result 有「播放/收藏(已收藏)/继续识别」；识曲页有「开启后台识别」开关（默认开，关闭后离开 App 停止本轮）；结果卡有收藏心形；快捷入口可用；App 内无灵动岛活动；权限文案与事实一致；iOS 只映射到实时活动+后台麦克风（无跨 App 悬浮窗/内录）；小卡不做。

- 多歌手选择卡（T120）：未收录/档案缺图的歌手头像显示该歌手挂名歌曲的专辑封面（solo 优先，合唱其次），搜不到则退当前播放歌曲封面，最后才名字首字——不空白、不灰字母。
- 锁屏/控制中心进度（T122）：App 内拖动播放页进度条后，锁屏/控制中心 Now Playing 进度跟到音频确认的落点并继续按播放速率走（与 App 内进度同一来源）。r71 真机验证的是播放中拖动；暂停态 seek 与锁屏拖动未单独真机复测（同一 reducer 路径由单测覆盖）。

## 3 允许改 / 未动 / 影响面

- 允许改：播放页（TopBar/PlayerScreen/MoreMenu 移除）、新增分享功能（UI/Core/Domain/Platform/App 装配）、识曲（Engine/Model/Screen/Stage/AppContainerRecognize/Widget/Info.plist/AppDelegate）、RootShellView（分享注入 + 去离开取消 + scenePhase 通知）、JZMusicApp/AppContainer（分享装配）、UI 用例、相关闸/考试/需求文档。
- 不许动：下载主流程/目录/记录/下载面板行为（只在 DownloadEngine 增加分享临时下载路径与安全删除）；识曲结果/队列/历史/静音判定；播放/助眠/搜索；旧线 `ios/`；App Group/CarPlay。
- 影响面：共享 DownloadEngine/FilePort（仅新增分享临时方法；主下载回归必跑）；RootShellView（分享模型注入 + scenePhase）；Widget 扩展（新增实时活动/锁屏小组件，不影响今日精选）；系统面闸/出包闸（允许 Live Activity，仍禁 App Group/CarPlay）。

## 4 验证（计划）

- 本地：`python tools/gates/run_all.py`（含更新后的闸考试）、`python tools/ios/check_pbxproj_v3.py`、`python tools/dev/kb.py check`。
- 逻辑：Core/Domain 单测（新增分享/识曲策略/会话/活动快照），测试数不低于基线（1964）。
- CI：verify-fast（gates/logic/adapters）、fast-ipa（device Release 编译 + 出包闸）、ui-targeted（Player/SystemSurface/Recognize/Share 相关用例）。
- 真机：安装 IPA，截图/录屏验证菜单、卡片图、音频文件元数据、识曲切后台灵动岛/锁屏、回 App 同态；证据落 `evidence/v3-M8-25/`。
- 双裁判：证据对账 + 功能裁判，均 PASS 才交付。

## 5 KB 本轮（计划）

- 2027-01-02：KB-0028 追加 T120（多歌手弹层未收录/无头像歌手头像兜底：按歌手名搜歌取挂名歌曲专辑封面 → 当前歌曲封面 → 首字；走唯一 SearchServing，recordHistory=false）；KB-0009 追加 T122（seek 落点确认后补 `.updateNowPlaying`，锁屏 Now Playing 进度与 App 内进度统一；根因=seekSettled 返回空 effects）；T119/T121 经老板确认不是 bug，未改码、无新卡。
- 已更新（2027-01-01）：KB-0061 新增（T114 分享卡片重设计：仿 App 卡语言 + 内置霞鹜文楷子集 + 黑胶装饰 + 字体登记 4 处）；KB-0060 新增（T117 显式播放同曲暂停不恢复 → playAndStart）；KB-0058 追加 T118（Wi-Fi-only+蜂窝先看本地/缓存再拦联网）；KB-0059 追加 T116（小卡改灵动岛、开关文案）；KB-0057 追加慢 runner UI 测试五红复盘（tick 窗口、分享等待、隐藏 Tab isHittable、seek 后滑动被吞）；index 61 张，`kb.py check` 通过。
- 之前已入库：识曲单轮不自动续轮 + 灵动岛动作（KB-0059）、分享取流跟播放同口径/临时目录隔离（KB-0058）、T112/T113/T115（KB-0059）；更多菜单收口属 UI 收口，无独立卡。

## 6 待处理细节（实现中确认）

- **遗留文案（下轮顺手改，非本轮验收点）**：分享面板顶部副标题 `ShareCopy.cardHint` 仍写「以封面为主视觉，生成一张纸色卡片」，与 D2a 深色黑胶卡不符（功能裁判 2027-01-02 指出；为不打乱 r71 已验证指纹未在本轮改码，记下轮文案收口）。
- **内置字体口径**：README/需求写「子集 9977 字」，功能裁判实测字体 cmap 为 9905 个码位（字符清单 9977 → 去重映射后 9905 码位）；文件 4,849,808 B 与 PostScript 名 `LXGWWenKai-Medium` 已核对。

- **UI targeted 52993537166 五红修复（2027-01-01）**：RecognizeUITests 两条 tick 1000/800→2000 + 等待放宽；PlayerUITests 分享两条等「已分享」12→30s；PlayerUITests 歌词 seek 后先 settle 再滑、没出现再滑一次；SystemSurfaceUITests 识曲 Intent 改为断言底栏 `tab.recognize` 选中态（不再依赖隐藏 Tab 的 AX `isHittable`）。KB-0057 追加复盘。

- Live Activity 仅切 App 显示：若系统在 App 内也展示，则改为进入 inactive/background 时创建、回 active 结束；真机取证。
- 音频文件内嵌封面失败（sidecarOnly/缺封面）提示文案与失败清理；卡片缺封面占位。
- `NSSupportsLiveActivities` 与 G28/audit/workflow 闸同步（仍禁 App Group/CarPlay）。
- T108 已落码：`ShareSongServing.beginShareDownload(_:)` 无档位参数；`SharePolicies` 只留注释，规则在 `DownloadEngine+Share.runShareResolve`（`StreamServing.resolve(intent:)` + `TimeBudget.firstAudio`）与 `startShareTransfer`（`.localFile` 就地分享、`.playbackCache` 复制到 `JZShare` 临时副本、`.network` 临时下载）；`ShareModel.sendSong()` 替代 selectTier/confirmTier/declineTier；`ShareSheet` 只留一个按钮 + 已下载提示。
- **T115（2026-12-31 23:4x，老板）**：识别出歌曲时自动弹开灵动岛显示歌名——`RecognizeActivityPublisherLive` 在「刚到 result」的那次 `activity.update` 带 `AlertConfiguration(title: 听出来了, body: 歌名 · 歌手, sound: .default)`（只在阶段变化时提醒一次）；T112 的 Widget 修正：`ProgressView(timerInterval:)` 用 EmptyView 标签（r65 真机多出「0:02」）、展开态右上 listening 留空（原倒计时被挤成「0:…」）。
- **T113/T109 真机修正（2026-12-31 23:3x，r65=f573e776）**：① App 图标长按「听歌识曲」改走 SceneDelegate（`AppDelegate.configurationForConnecting` → `JZSceneDelegate`：冷启动 `connectionOptions.shortcutItem`、热启动 `windowScene(_:performActionFor:)` → 投 `.startRecognition`）；r65 真机冷启动实测：点快捷入口 → 开屏结束 → 直接落识曲 tab 并进入聆听（`evidence/v3-M8-25/device/r65-shortcut-2.png`）。② 小卡「重试/继续识别」真机 r65：后台 Intent 起一轮后 `audio.owner:acquire` 成功但 `recognize.capture.live:engine` / `recognize.capture.failed:recognize-engine` → 「没采到声音」——iOS 不允许 App 被小卡唤醒后在后台从零启动录音；老板选 A：`RetryRecognitionIntent` 改 `openAppWhenRun = true`（回 App 识曲页并开始），只有 `CancelRecognitionIntent` 留后台；G28 同步（LIVE_ACTIVITY_INTENTS 只留 Cancel，重试改 false 红/考试更新）。③ T112：识曲小卡倒计时改系统 `Text(timerInterval:)/ProgressView(timerInterval:)`，模型 `hasSamePublishedContent` 只在阶段/收藏等变化 update（不再每秒 update）；老板 2026-12-31 23:2x 说岛闪先不究。④ T111 分享「闪」：8 帧×0.3s 逐像素对比，分享面板本体平均差 0.02/255，强差异只在顶部灵动岛 Now Playing 波形（老板随后确认「现在闪的没了，先不用灵动岛闪的问题了」）。
- **T109/T110 真机修复（2026-12-31 22:3x，r63=bb3689b8）**：① 后台小卡「重试/继续识别」tapping 后 AppIntent 只 `post` 就返回，iOS 立刻挂起 App，新一轮停在 `audio.owner:acquire:recognize`，直到回前台才继续（诊断 22:33:27 start → 22:34:06 才跑）→ 结构修法：`IntentInbox.postAndWaitForHandling(_:)` + `AppIntentRouter.drain()` 处理完 `acknowledge(_:)`；`RetryRecognitionIntent`/`CancelRecognitionIntent` 必须用它（G28 R1 强制），`RecognizeModel.retryFromSystemAwaitingStart()` 等这一轮真正开始（listening/终态）再返回；只等启动阶段，取消仍可消费。② 多实时活动排序：iOS 不允许 App 结束/踢掉别的 App 的实时活动（如全能签的「已完成」卡），只提供 `ActivityContent.relevanceScore`（iOS 18+）→ `RecognizeActivityPolicy.relevanceScore(for:)`（listening/resolving 100 > result 90 > noMatch/failed 70）随 update/request 传入。③ 新装 App 的实时活动在 iOS 27 需用户在锁屏提示里点「允许 / 始终允许」后才会进灵动岛（系统行为；首次授权前只显示在锁屏并带提示）——不是 App 能绕过的；授权后实测灵动岛出现「识别失败/重试/查看结果」卡（evidence/v3-M8-25/device/r63-island-expanded.png）。④ 真机时序取证纪律见 KB-0057：动作批处理 + 时间戳 + 日志时间线（中间插截图会让 12s 窗口已结束）。
- T107 真机修复（17e5d7ef）：后台轮间重设 AVAudioSession category 被 iOS 拒绝（诊断 `audio-session-recognize-start-failed: audio-session-recognize-category`）→ 第 2 轮报「没采到声音」。结构修法：`RecognizeAudioCapturePort.beginSession()/endSession()` 本轮级音频会话；`RecognizeEngine` 一次 `start` 只跑一轮，本轮内不切 category/不重启引擎。**T109 口径纠正后不再有自动续轮**：删 `RecognizeSessionPolicy`/`startSession`；`.noMatch`/failed 停在当前态；手动重试（识曲页/小卡）重新调 `start`，每次手动开始重新开会话。单测 `testSingleRoundStopsAfterNoMatchAndManualRetryStartsNextRound`（一轮 12s 后无 `recognize.session.retry`、第二行手动重试才出结果）与 `testCancelDuringRoundStopsCaptureAndReleasesSession`。T110 另有：`RecognizeActivitySnapshot` 动作行（取消/重试/查看/播放/收藏/继续）由阶段纯函数决定；`isFavorite` 写入快照且兼容旧 JSON；G28 放行小卡后台 Intent（只 2 个 `openAppWhenRun=false`，必须带 LiveActivityIntent 协议）。待真机验证。

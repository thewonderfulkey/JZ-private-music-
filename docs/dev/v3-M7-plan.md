# v3-M7 施工计划：识曲 + 心动 + 助眠

> **片 1（识曲 REC）状态（2026-12-16，真机前）**：**代码/本机判据/CI/真机准备全部完成，停在真机前**。被验代码 `099da8fb`；本机 `verify.sh` 全绿（**20 闸 + 20 考试**、`swift test` **917 / 0 failures**、`test_baseline=917`、pbxproj **108 对象 / 3 target**）；CI **run #66 四 job 全绿**（gates/logic/simulator/ipa success；simulator 首次排队被取消后 rerun 通过；**UI 86 tests / 0 failures / 0 skipped**、识曲 12 条全过；IPA `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa` 已出并预检）；G24 变异演练 M1–M4 预期红 +「G24 变异演练通过」（`evidence/v3-M7/g24-recognize-drill.log`）；真机前清单 `docs/dev/v3-M7-S1-device-checklist.md` v1.0、14 个 `M7_REC_*.json` 场景、`device_recognize_evidence.py`、`evidence_v3.py` `device/recognize` 38/40 checks、`m7_evidence_selftest.py` 33 PASS 就绪。**真机 D-REC 轮次、`evidence/v3-M7/manifest.json`、独立裁判 `judge-s1.md` 在下一段（机主接手机）完成并回填 §6 与 checklist §8。** 本轮范围 = 识曲全链（FR-REC-001~011、FR-PLAY-014 的 music↔recognize、FR-SET-005 消费、FR-FAV-006 历史写入/UI、D-01/D-04/D-16/D-24、NFR-PRIV-002、E7）+ 新闸 G24 + 真机前停止线。
> **片 2（心动）状态**：未开始；口径与判据在 S2 开工时定稿（本文件 §1.1 为草案；调研 `work/m7-hb-context.md`）。
> **片 3（助眠）状态**：未开始；口径与判据在 S3 开工时定稿（调研 `work/m7-sleep-context.md`；含完整三 owner `AudioSessionArbiter`）。
> **切片调整登记**：架构预估 M7 = 2 片；实拆 3 片（识曲 / 心动 / 助眠），理由见 §0。
>
> 依据：`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md` §4.9/§4.14/§4.15、§5.9/§5.11/§5.12、§6、§11、§12（M7 行）；
> 需求 §5.7 FR-REC-001~011、§5.12 FR-HB-001~008、§5.13 FR-SLEEP-001~008、§5.14 FR-SET-005/007、§9 D-01/D-04/D-05/D-06/D-16/D-24、§10 验收矩阵、§11 U3/A2、附录 A.2；
> 旧版事实（只读）：`docs/ios/IOS-RECOGNIZE.md`、`docs/RECOGNITION.md`、`docs/recognition/听歌识曲免费通道探活报告.md`、`work/m7-rec-context.md`、`work/m7-hb-context.md`、`work/m7-sleep-context.md`、`work/m7-v3-infra.md`；
> 上一里程碑 M6 全部 2 片 PASS（`evidence/v3-M6/judge-s2.md`）；基线 `min_tests=790`（实测 790）、19 道闸 + 19 场考试全绿、74 条 UI 用例 0 失败。

## 0 范围与切片

架构预估 M7 = 2 片；按「一次只动一类风险、每片独立真机 + 证据 + 裁判」实拆为 **3 片**（识曲 / 心动 / 助眠）——识曲引入麦克风+WebKit+双外部通道，心动改动播放模式/队列/接续，助眠引入 AV 混音+资产缓存+三 owner 仲裁；三块风险互不同类，且调研（`work/m7-hb-context.md`、`work/m7-sleep-context.md`）显示心动与助眠各自都需一次完整真机走查，合并成一片会超出一轮可交付范围。**口径调整已显式登记**（架构原估 2 片 → 实拆 3 片；对应「一次只动一类风险」）。

| 片 | 交付 | 不做（留给后面 / 登记缺口） |
|---|---|---|
| **S1 识曲（本轮）** | ① `RecognizeEngine` 状态机（idle/listening/resolving/result/noMatch/failed）+ 取消/离开自动停；② 采集 `RecognizeAudioCaptureLive`（权限、8k Int16、只内存、电平）+ `AudioSessionLive` 识曲采集会话（`.playAndRecord + mixWithOthers` → 恢复 `.playback + mixWithOthers`）；③ 双通道：酷狗裸 PCM（签名/解析）+ 网易 afp（WKWebView 桥 + 表单/解析）；6s 早问酷狗、早命中提前收工；满时长双通道并行；D-16 缺资产单通道降级 + 诊断；④ 结果选择：官方顺序 + 身份/5s 时长/歌手硬闸 + 版本闸；无过闸 → 平台标原唱兜底 → 再无 → 不给播放键；⑤ 结果卡与主结果同源、标签只认平台证据、识别依据；⑥ 其它版本（同歌不同版本、去重、≤10、点行整列为队列）；⑦ 点主结果队列=主+其它版本（FR-REC-011）；⑧ 识曲历史写入/展示/点播/清空（复用 `LibraryStore`）；⑨ 识曲页 UI（舞台动画/倒计时/结果卡/其它版本/最近识过/听 N 秒菜单/错误态，Reduce Motion）；⑩ 搜索不写历史（E7）；⑪ 新闸 **G24 识曲第二源与隐私** + 考试；⑫ 真机前清单/场景/证据工具/裁判模板 + 真机前停止线 | 真机 真机轮次执行、证据包、独立裁判（下一段，等机主接手机）；S2 心动/助眠；内录（ReplayKit，W）；网易指纹资产授权（D-16：保留并标风险）；App Intents「听歌识曲」自动开录（M8，FR-SYS-004）；`FR-SRCH-012/013`（M9）；其它版本搜索行的跨平台原唱继承（需 M2 搜索接网易 `originCoverType`/酷狗 `trans_param.is_original`；见 §4） |
| **S2 心动（下一轮）** | ① `HeartbeatEngine` + 信号（收藏 `addedAt`/下载 `createdAt`/搜索历史/最近播放/导入歌单只读缺口；播放事件新记）；② D-05 唯一参数表（五通道、种子 0.06、默认 1:3、不感兴趣 ×0.15）+ 七项打分/8 类理由/去重惩罚/MMR/六级候选梯子；③ 冷启动热歌（复用 `DiscoverRepository.loadChartSongs`）；④ 两段式预取与接续（复用 `StreamEngine.resolve → MediaCache`；失败降级 ≤10s → 现场算 → 回列表顺序 + 提示）；⑤ 队列只追加/末尾不回（新增 `heartbeatAdvance` 事件，不动 `testHeartbeatStopsAtEndInsteadOfWrapping`）；⑥ 不感兴趣（歌/歌手）+ 设置计数/一键恢复（改 `SettingsUITests` 留位断言与 FR-TRACE 缺口）；⑦ 播放页理由条/更多菜单/队列即将播放；⑧ 新闸 **G25 心动第二源**（若评估需要）+ Demo/UI/真机/证据/裁判 | 后台升档/协同过滤（W，D-06）；搜索历史补日期/导入歌单 store（IMP 另立片；信号缺口语义在 S2 拍板并登记）；真内录；iPad（M8）；M9 迁移/矩阵 |
| **S3 助眠（再下一轮）** | ① `SleepEngine` + `SleepPolicies` + `FadePlanner`/混音纯规则 + 状态机 + 定时（15/30/60/90/自定义 1–720，30s 淡出）；② `SleepMixerLive`（AVAudioEngine 多层混音/单层音量/循环）、`SleepAssetStore`（整类下载/清理/占用/离线）+ `SleepSourceAdapter`（U13 隔离）；③ 发现页侧边栏入口 + 助眠页 + 内置/自定义组合（`Data/SleepPresets.json`）；④ 完整三 owner `AudioSessionArbiter`（music/sleep/recognize）+ 互斥/恢复/锁屏；⑤ 新闸（若评估需要）+ Demo/UI/真机/证据/裁判 | 自带离线音频包（W）；音源许可仍需 U13 核实（开工前拍板）；后台升档；iPad（M8）；M9 迁移/矩阵 |

## 0.1 S1 口径裁决（识曲）

| # | 事项 | 本计划口径 | 依据 / 登记 |
|---|---|---|---|
| R1 | 双通道时序与预算 | **6s 早问只问酷狗**（早问请求预算 `TimeBudget.recognizeChannel` = 6s）；**早问前先用 `RecognizeSilenceRule` 判静音：静音 → 记 `recognize.early.kugou:skip-silent`、不发请求、继续录满**（2026-12-16 真机 r3b 发现旧实现 6s 早问不看静音、静音也会发一次请求；同时保证晚起播声源仍能在满时长那轮识别）；酷狗有非空候选 → 提前收工（不等满、网易不请求；**不要求候选已能过闸**，与旧版一致）；6s 未命中 → 录满设置时长 → **酷狗 + 网易并行**（各 `Deadline.after(TimeBudget.recognizeFinalChannel)` = 15s；含网易首次 wasm 指纹编译）；结果 `ordered` = 酷狗非空用酷狗**官方序**，否则网易官方序；**不重排、不打分**。失败/空：双方未失败且都空 → `noMatch`；任一通道失败且结果为空 → 通道失败（带原因，`FailureCopy.message` 映射）；另一通道有结果 → 用结果（单通道降级，诊断可见）。**解析预算**：候选 5×20 + 同歌宽搜 30 并发，总预算 `TimeBudget.recognizeResolve` = 10s；到点/搜索全失败 → 不转圈，返回 `result` 且 `main=nil`（候选 + 提示），诊断 `recognize.resolve:timeout` | FR-REC-003/009；D-04；D-16；D-24；旧版差异：旧版满时长是「酷狗非空则不问网易」串行；本轮按需求/架构「双通道并行」实现，**早命中轮网易不请求**，两通道均有请求只在未早命中轮成立（验收口径拆两条，见 S1-3） |
| R2 | 时长档 | 12/15/20（默认 12）唯一源 `SettingsPolicies.recognizeSecondsChoices`；识别页右上「听 N 秒」菜单与设置页分段写同一 `SettingsStore.recognizeSeconds`；倒计时/采集总长都取该值；改完下一次开始生效；非法值归一化 | FR-REC-001；FR-SET-005；D-11 |
| R3 | 采集前暂停 | 权限通过后、`startCapture` 前调 `PlaybackRecognizePauser`：播放中（`phase.isActive`）→ `playback.send(.command(.pause))`；**不自动恢复**（用户自己决定；避免打断/意外出声）；离开识曲 Tab/打开播放页/再点麦克风 → `cancel()` 停采集并回 idle | FR-REC-002；FR-PLAY-014；旧版 `player.toggle()` 不恢复 |
| R4 | 权限/失败文案 | 全部用户可见错误/空态文案在 `FailureCopy`（JZCore）；`FailureCopy` 增：无麦克风权限（含"设置 → JZ 音乐 → 麦克风"引导）、没采到声音、几乎没听到声音、没听出来、通道失败（可看原因）、识别没成功；不允许一直转圈；`noMatch` 是独立态（不是 failure）；所有错误态都有「再听一次/再试一次」重试且可恢复 | FR-REC-009；NFR-REL-001；NFR-MULTI-007；G15 |
| R5 | 结果选择闸 | 官方顺序逐候选：命中歌曲须过 **歌手硬闸**（候选歌手或结果歌手**任一侧为空即拒**；否则 `IdentityEngine.singerMatches`）+ **身份闸**（`IdentityEngine.verdict(candidate, song, tolerance: DurationTolerance.recognizePrimary=5s)`；versionAllows 挡 live/cover/inst/remix/clip 的**搜索结果**）+ **时长闸**（两边已知 ≤5s；**候选时长 ≤0 → 直接 nil**，沿用旧判据「候选无时长不给播放键」）；通过者取时长差最小（并列 studio 优先、原序稳定）。**第一条有解析结果的候选 = 主结果**，不跨候选重排。无一条过闸 → `fallbackOriginal`：在 **平台标原唱**（`originalMark == .original`）的候选的搜索结果里，按同歌（`identityKey(baseTitle)` 相等）、非片段、**歌手硬闸**（候选↔结果）、非 live 优先、时长更长优先、官方序稳定选一条；再没有 → `main = nil`（不给播放键）。**翻唱候选**：若 heard 候选本身平台标翻唱（mark 2）但严格闸通过（同歌手/同长）→ 可作主结果并标「翻唱」（旧口径）；FR-REC-004 的「不得播成翻唱」解释为「听到原唱时不得选中搜索里的翻唱/剪辑结果」——版本闸 + 时长闸负责 | FR-REC-004/005；D-01/D-04；旧版 `RecognizeResolveRules.pick` + `OriginalRules.preferredOriginal`；与旧版差异：按需求字面补「平台标原唱兜底」（旧版仅 `main=nil`）；兜底仅限平台证据、带歌手硬闸，不违反 FR-REC-005；翻唱/同名不同歌手口径已拍板（见 §0.1 与本表） |
| R5a | 形态/标签证据（细化 R7） | 形态 `form` 由识曲自己的平台形态规则算（不扩 `IdentityEngine.classifyVersion`，避免动搜索/歌词/B 站身份）：**片段** = 时长 >0 且 (<90s 或 比同歌参照短 40s；参照取同歌池众数/中位数，拿不到只按 <90s)；**Live** = title+album 命中旧 `looksLive` 词表（现场/演唱会/音乐会/音乐节/歌会/巡演/晚会/春晚/跨年/盛典/颁奖/综艺/节目/直播/第N期/星乐坊/市集/派对/音乐汇/音乐现场 + 拉丁 live/concert/unplugged 词边界，含「Live版」）；否则 studio。标签：mark1 → 片段="片段"、live="原唱(Live)"、否则"原唱"；mark4 → 片段="片段"、live="原唱(Live)"、否则"版本"；mark2 → "翻唱"（有原唱歌手时"翻唱 · 原唱：X"）；mark0 → 片段="片段"，变体（标题版本词或专辑含 合辑/翻唱/cover/伴奏/纯音乐 或 live 形态）="版本"，否则 nil；**mark0 永不出"原唱"** | FR-REC-007；D-04；旧 `OriginalRules.label/form/looksLive`；`IdentityEngine.classifyVersion` 覆盖不足（「Live版」/专辑 Live 词），不复用它做形态 |
| R6 | 主结果同源 | 结果卡标题/歌手/专辑/封面/播放键全部取 `RecognizeResult.main`；`main == nil` 时显示 `heard` 候选 + 无播放键 + 提示「找不到同一版本，试试其他版本」；候选信息只进「识别依据」；播放页/队列/MiniPlayer 均用 `main` 的 `DisplayedTrack`（无二次解析/回写） | FR-REC-006；历史事故 v2.4.140；NFR-REL-004 |
| R7 | 标签证据 | 「原唱 / 原唱(Live) / 翻唱 / 片段 / 版本」只来自平台证据：酷狗候选 `is_original`（1 原唱 / 2 翻唱 / 4 原唱但非该录音室版）+ 平台元数据形态（标题/专辑版本词 → live；时长 <90s 或比同歌参照短 40s → 片段；标题/专辑含变体词 → 版本）。`originalMark == .unknown`（网易通道）**不得出「原唱」**；无证据不标。字面量只在 `RecognizeCopy`（JZCore） | FR-REC-007；D-04；历史事故 v2.4.143（同歌手≠原唱）；`OriginalRules` 口径 |
| R8 | 其它版本 | 同歌 = `IdentityEngine.identityKey(IdentityEngine.baseTitle(title))` 相等；池 = 各候选解析结果（带候选 mark）+ 候选题名宽搜（`baseTitle(title)`，limit 30，`recordHistory:false`）结果；排除 main 同一录音（`IdentityEngine.verdict` 双向 + `DurationTolerance.sameRecording`，不造第二套 recordingKey）；去重；排序：平台原唱优先 → 与 heard 同歌手优先 → studio 优先 → 时长升序 → 原序稳定；上限 **10**；行徽标按 R7（搜索补进来的行无平台原唱 mark → 不标原唱） | FR-REC-008；D-04；旧版 `StudioPick.sameSongVersions/dedupeRecordings/excludingRecording` |
| R9 | 队列 | 点主结果 → `QueueStarter.play(from: [main] + others.map(\.track), tapped: main.id, origin: .recognize)`（当前=主，队列=主+其它版本）；点其它版本行 → `play(from: others.map(\.track), tapped: row.id, origin: .recognize)`；点历史行 → `play(from: history, tapped: row.id, origin: .recognize)`；不出现单曲队列；Feature 不手造 `PlayQueue` | FR-REC-011/008/010；FR-PLAY-003；G16；历史 3 次「只播一首」 |
| R10 | 历史 | 仅 `main != nil` 时 `LibraryStore.recordRecognized(main)`（`LibraryRules` 去重/上限 50/最新在前，不另造存储）；`main == nil` 不写；识曲页「最近识过」显示**全部 `history()`（≤50）**（存储 50 与展示一致；旧版展示 10、本轮按 FR-REC-010 展示 50，已拍板）；点条目以**历史整列**为队列起播；清空仍走设置页既有入口（`SettingsModel.clearRecognizeHistory`）→ 回识曲页刷新；`RecognizeControlling.clearHistory()` 仅转发（UI 不用）；杀进程不丢 | FR-REC-010；FR-FAV-006；FR-SET-007 |
| R11 | 不写搜索历史（E7） | 候选解析与 title-only 宽搜全部 `SearchRequest(recordHistory: false)`；用户手动搜索不变；真机快照 `search_history` 不因识曲增长 | 需求 E7/M6-S2 E7；FR-REC；G 闸/单测 |
| R12 | 隐私 | 录音 PCM 只在内存（capture 只返回 `Data`，不写文件）；不上传录音；只按既有协议上传酷狗裸 PCM / 网易指纹；权限文案已含「不保存、也不上传」（Info.plist 既有）；无录音文件写盘 | FR-REC-002；NFR-PRIV-002；C4；D-REC 沙盒快照 |
| R13 | 音频会话 | 采集：`.playAndRecord + [.mixWithOthers, .defaultToSpeaker]` + `overrideOutputAudioPort(.speaker)`；结束恢复 `.playback + [.mixWithOthers]`（不掐其他 App）；真正起播由 `PlaybackEngine.activateForPlayback()` 独占；采集前已暂停本机播放；采集结束用户点播新结果（主/其它版本/历史）→ 走 `.load` → 独占起播；`AudioSessionLive` 是唯一 AVAudioSession 配置点；三 owner 完整仲裁（含助眠）留 S3。**已知缺口（登记）**：暂停的旧歌恢复走 `.play` effect，不重新 `activateForPlayback()`（`PlaybackEngine.swift:94-105`），会留在 `.playback + mixWithOthers` 混音；本轮不改 M3 共享文件，留 S3 `AudioSessionArbiter` 收口（真机若不满足再评估带回归修改） | FR-PLAY-014；C4；旧版 `AudioCapture` 会话口径 |
| R14 | D-16 降级 | 网易指纹资产缺失/不可用/编码失败 → 网易通道返回 failure，引擎用酷狗结果照常出结果（诊断 `recognize.channel.netease:failure:...` + `recognize.fingerprint:...`）；酷狗也失败才报通道失败；本机假环境（`JZ_RECOGNIZE_SINGLE_CHANNEL=1`）+ 单测 + UI 用例演练；**真机删资产演练**未做（登记缺口，V1 前/M9 补） | D-16；D-24；U3 |
| R15 | 识曲页 UI/交互 | 5 Tab 保持（`AppTab.recognize` 变真实页面，保留 `screen.recognize`）；单按钮舞台：idle 提示 / listening 涟漪+电平条+倒计时环（再点取消）/ resolving 雷达弧 / result 成功脉冲+结果卡 / noMatch & failed 抖动+文案；Reduce Motion 时去掉位移/循环动画只保留淡入与倒计时；「听 N 秒」菜单（听中/辨认中禁用）；「最近识过」空态给 3 条使用提示；深色可读；MiniPlayer 不被遮挡；令牌只用 `Palette/Typography/Spacing`（G12）；**结果播放不自动弹播放页**（起播后 MiniPlayer 更新，用户点 MiniPlayer 进播放页；与 Discover/收藏一致；旧版会自动开播放页，本轮按 v3 现状改，已拍板）；`leave()` 只取消进行中的聆听/辨认、**保留已出结果**（切 Tab/开播放页都调它）；`testAllFiveTabsAreReachable` 不设 `JZ_DEMO` 启动：识曲页首帧不弹权限、不建 WebKit、不等网络 | FR-REC-001/002/009；NFR-UI；旧版 `RecognizeStage/RecognizeView`；原型 `10-recognize-result.png`；G12/G15 |
| R16 | 无权限 → 去设置 | 无权限态显示 `FailureCopy.recognizeNoPermissionTitle/Detail` + **可见**按钮「去设置」（`recognize.openSettings`），经 `SystemSettingsOpening` 端口（JZPlatform `SystemSettingsOpeningLive`：`UIApplication.openSettingsURLString`）打开系统设置；Features 不碰 `URL(string:)`/`UIKit`（G02）；UI demo 用 no-op；真机手动轮验「去设置」跳转；不重复弹系统权限框 | FR-REC-009/A.2「无权限去设置」；C4；G02/G24 |

## 1 S1 退出判据（识曲）

> 判据类型：**L** = JZCoreKit 单测（WSL/Linux 可跑）；**G** = 静态闸/考试；**U** = 模拟器 XCUITest（离线 demo，确定性）；**D** = 必须真机（机主接手机，下一段）。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| **S1-1** | 状态机/单按钮/取消/离开自动停：idle→listening(倒计时 12/15/20)→resolving→result/noMatch/failed；再点取消；离开识别 Tab/打开播放页自动停；取消回 idle、不晚到出结果、不写历史；重试可恢复；非法时长归一 | L：`RecognizeEngineTests`（cancelDuringListening/resolving、restartClearsOld、durationNormalize）；U：`testRecognizeStartsCountdownAndCancels`、`testLeavingRecognizeTabCancelsListening`；D：r7 | REC-001/002 |
| **S1-2** | 采集与隐私：先暂停本机播放再采集；权限拒绝→引导文案；采集失败→文案；无声→「麦克风没采到声音」；过小声→「几乎没听到声音」；音频只在内存不落盘；采集会话 `.playAndRecord + mixWithOthers`，结束恢复 `.playback + mixWithOthers` | L：`RecognizeEngineTests`（`testPausePlaybackBeforeStartingCapture`、`testPermissionDeniedFailsWithoutPausingOrStartingCapture`、`testCaptureStartFailureFailsWithCaptureUnavailable`、`testNoCapturedPCMFailsWithCaptureUnavailable`、`testTooQuietFailsAndThresholdBoundaryPasses`、`testSingleClickDoesNotUnlockChannels`、`testQuietEarlySnapshotSkipsAskButAudibleFullStillQueriesBoth`、`testQuietRoomCalibrationProfileSkipsChannelsAndRecordsDistribution`、`testCancelWhileListeningStopsCaptureAndReturnsIdle`）+ `RecognizeSilenceTests`（窗 AC-RMS + 有效时长 13 条：静音/单次瞬态/首尾瞬态/安静底噪/安静+0.02 瞬态/2s 小音量人声/持续可听/阈值边界/直流/过短/3s 有声/分布与多门槛/诊断字段）；G：G24 R3/R4（使用点唯一/不落盘）；U：`testNoPermissionShowsSettingsGuidance`、`testQuietEnvironmentShowsTooQuietCopy`；D：r1（暂停音乐/沙盒无音频文件/权限弹窗）、r3b、r7 | REC-002/009；NFR-PRIV-002；C4；PLAY-014 |
| **S1-3** | 双通道识别：6s 早问酷狗命中→提前收工（网易不请求）；6s 未中→录满→酷狗+网易并行（正常轮两通道均有请求）；酷狗官方序优先、空则网易、不重排不打分；酷狗失败网易成功 / 网易失败酷狗成功 / 双方失败→通道失败（带原因）/ 双方空→没听出来；D-16 缺资产降级单通道 + 诊断 | L：`RecognizeEngineTests`（`testEarlyKugouHitStopsAtSixSecondsAndSkipsNetease`、`testEarlyMissThenFullRunQueriesBothChannels`、`testKugouFailureNeteaseSuccessUsesNetease`、`testNeteaseFailureKugouSuccessUsesKugou`、`testBothChannelsFailProducesChannelFailedWithReadableReason`、`testBothChannelsEmptyIsNoMatch`）；`RecognizeRulesTests.testOrderedCandidates*`（官方序不重排不打分）；`RecognizeProtocolTests`（签名 golden/请求参数/解析/错误码/指纹 PCM）；G：G24 R1（免打分）；U：`testMainPlayQueuesMainPlusOtherVersions`、`testChannelFailureShowsReason`、`testNeteaseUnavailableDegradesToKugou`；D：r1（早命中 <12s）、r5（20s 档、6s 未中→两通道均请求）、r3c（通道失败） | REC-003/009；D-04/D-16/D-24 |
| **S1-4** | 结果选择闸：1:48 剪辑/翻唱/Live/伴奏不当主结果；同名不同歌手不自动播；时长差 >5s 不通过、≤5s 通过；无过闸→平台标原唱兜底；再无→不给播放键；主结果=将播放的那条 | L：`RecognizeRulesTests`（`testResolveRejectsClipCandidateAndClipResult`、`testResolveRejectsLiveCoverInstrumentalRemixAndClipResults`、`testResolveRejectsSameTitleDifferentSinger`、`testResolveDurationGateBoundaryAtFiveSeconds`、`testResolveUnknownCandidateDurationIsAlwaysRejected`、`testFallbackOriginal*`、`testResolvePicksClosestDuration`）；`RecognizeEngineTests`（`testClipCandidateDoesNotBecomeMainAndStudioWins`、`testFallbackToPlatformOriginalWhenNoCandidatePassesGate`、`testNoPassAndNoPlatformOriginalGivesMainNilAndOthersFromBroad`）；U：`testClipIsNotChosenAsMain`、`testSameNameOtherSingerDoesNotAutoplay`、`testCoverFallsBackToPlatformOriginal`；D：r1（真实结果卡字段/播放/队列） | REC-004/005；D-01/D-04 |
| **S1-5** | 结果卡同源与标签：卡面 title/artist/album/cover/播放键 = `main`；`main=nil` 显示候选+无播放键+提示；「识别依据」含通道/候选/时长/早命中；标签只认平台证据（mark 1→原唱/原唱(Live)/片段；2→翻唱；4→版本；unknown 不出原唱）；字面量只在 JZCore | L：`RecognizeRulesTests`（`testMainBadgeMatrix`、`testMainBadgeNeverSaysOriginalForUnknownMark`、`testBadgeMarksOrderingCoverFragmentLiveThenMark`、`testEvidence*`、`testEvidenceMinimalSameMain`）；U：`testMainPlayQueuesMainPlusOtherVersions`、`testClipIsNotChosenAsMain`、`testCoverFallsBackToPlatformOriginal`；G：G24 R6（原唱字面量只在 JZCore）；D：r1/r2 字段比对（结果卡=播放页=MiniPlayer） | REC-006/007 |
| **S1-6** | 其它版本与队列：其它版本=同歌不同版本、去重、≤10；点主结果→队列=主+其它版本（当前=主）；点其它版本行→队列=其它版本整列（当前=所点行）；「来自识曲」；无单曲队列；历史行→队列=历史整列 | L：`RecognizeRulesTests`（otherVersionsSameSongDedupe/limit10/sort/excludesMain）；`RecognizeEngineTests`（resultHasMainPlusOthers）；U：`testMainPlayQueuesMainPlusOtherVersions`（`sheet.queue.row.0..N`、当前项、`来自识曲`）、`testOtherVersionRowQueuesOtherVersions`；G：G16 + G24 R2；D：r2（真实队列） | REC-008/011；FR-PLAY-003；G16 |
| **S1-7** | 识曲历史：成功结果写 `LibraryStore`（去重/≤50/最新在前）；`main=nil` 不写；识曲页展示最近识过；点条目以历史整列起播；设置清空后为空且回页刷新；杀进程不丢；不另造存储 | L：`RecognizeEngineTests`（`testHistoryReadWriteAndClearForwarding`、`testRestartFromResultStartsFreshAndWritesNewHistory`、`testCancelWhileResolvingDoesNotEmitLateResultOrWriteHistory`）；既有 `LibraryStoreTests.testRecognizeHistoryCapDedupeClearAndReload`；U：`testHistoryAppearsPlaysAndClears`（含设置清空→0 首+空态）；G：G24 R4（唯一历史）；D：r1（历史落盘）、r6a/r6b（换歌 +1/点播/清空） | REC-010/FAV-006/SET-007 |
| **S1-8** | 不写搜索历史（E7）：候选解析 + 宽搜全部 `recordHistory:false`；手工搜索照常写 | L：`RecognizeRulesTests.testSearchKeywordsLimitsAndRecordHistoryFalseForCandidateAndBroad`（JZDomainTests）+ `RecognizeEngineTests`（`testEarlyMissThenFullRunQueriesBothChannels` 断言全部 `recordHistory=false`）；既有 `SearchEngineTests`；D：r1 快照 `search_history` 不变 | E7；REC |
| **S1-9** | 设置时长消费：设置页 12/15/20 与识别页菜单同源；识别倒计时/总长=设置值；改 20 后倒计时 20；重启保留 | L：`RecognizeRulesTests.testRecognizePoliciesNormalizeAndConstants`/`RecognizeEngineTests.normalizedDuration`；既有 `SettingsPoliciesTests`/`SettingsUITests`；U：`testRecognizeStartsCountdownAndCancels`；D：r5（20s 档倒计时 20） | FR-SET-005；FR-REC-001 |
| **S1-10** | 识曲页 UI 状态/可读/相邻面：idle 提示+空历史 3 条提示；listening 倒计时+取消；resolving 「正在辨认…」；result 卡+其它版本+历史；noMatch/failed 文案+重试；深色可读；Reduce Motion 不位移；MiniPlayer 不遮挡；5 Tab 可达；既有 74 条 UI + 917 tests 全绿 | U：`RecognizeUITests`（12 条）+ 既有 74 条；G：G12/G15/G02；D：r8/dark（深色/浅色识曲页可读） | REC-001/002/009；NFR-UI |
| **S1-11** | 新闸 G24「识曲第二源与隐私」+ 考试（规则见 §2.6）：R1 免打分/官方序；R2 主结果同源/Features 不重搜不构造/Resolver 必须用 `IdentityEngine`+`DurationTolerance.recognizePrimary`/禁单元素数组起播；R3 采集/WebKit/开设置使用点唯一（JZAudio/JZPlatform）；R4 录音只内存/唯一历史/禁文件与 UserDefaults；R5 Features 禁 sleep/Timer/asyncAfter、Recognize Domain/Adapter 禁 `try?`/空 catch；R6 原唱字面量只在 JZCore；R7 `DemoRecognize`/`JZ_RECOGNIZE_` 不渗入产品包；红/绿/逃逸/环境样本考试；README/run_all 注册（20 闸 + 20 考试）；G24 变异演练（M1–M4 预期红） | `gates.txt` 含 G24 与 G24 考试 PASS；`evidence/v3-M7/g24-recognize-drill.log`（若做）；`local-verify.txt` | NFR-ARCH-001/002/005；NFR-PRIV-002；FR-REC-004/005/007/011 |
| **S1-12** | 相邻面回归：搜索/收藏/最近/下载/播放页/设置/发现/五 Tab 不退化；`SettingsUITests`、`PlayerUITests`、`DiscoverUITests` 等全绿；`test_baseline.txt` 抬高；旧线冻结；pbxproj 通过 | CI 四 job；`run_all.py`；`verify.sh`；`pbxproj` 检查 | 全 / NFR-TEST-002 |
| **S1-13** | 真机前停止线：本机判据全绿 + 代码 commit/push + CI 四 job 全绿 + 真机清单/场景/证据工具/裁判模板就绪 + 文档回填；**停在真机前** | 计划状态行、`v3-M7-S1-device-checklist.md`、`M7_REC_*.json`、`evidence_v3.py` S1 entry 自测、`judge-v3.md` M7-S1 段 | NFR-ARCH-010 |
| **S1-14** | 真机 真机轮次（下一段）：在线真实歌曲识别（早命中/满时长双通道）、结果卡同源、主+其它版本队列、其它版本队列、历史落盘/点播/清空、暂停音乐、无音频文件、搜索历史不变、安静环境、离线通道失败、取消/离开自动停、深色 | `evidence/v3-M7/` manifest `device/recognize` checks；`judge-s1.md` | REC-001~011 |

## 1.1 S2 心动退出判据（草案；S2 开工时定稿）

> 初稿，依据 `work/m7-hb-context.md`（五通道/半衰期/D-05/理由/惩罚/预取接续/队列/不感兴趣/信号缺口/11 项待拍板 T）；开工时先逐项拍板并回填 §0.2，再按本表落判据。G24 已被识曲占用；心动新闸建议从 **G25** 起号（是否铸由 S2 开工评估）。

| # | 判据 | 类型 |
|---|---|---|
| **S2-1** | 心动：第 4 播放模式；五路信号（下载/收藏/导入歌单/搜索/播放）按时间衰减；D-05 参数唯一表（五通道、种子 0.06、默认 1:3、不感兴趣 ×0.15 直到一键恢复）；理由取最强证据且文案与证据一致 | L/G/U/D |
| **S2-2** | 心动：去重/惩罚（本会话已播、不感兴趣、已在队列；同歌手连播降权、最近听过降权）；连听 6 首不重复、不连 3 首同歌手；冷启动无画像先热歌榜并标理由 | L/U/D |
| **S2-3** | 心动：预取与接续（提前算下一首并预取；失败降级：等 ≤10s → 现场算 → 回列表顺序 + 提示，不静默停）；队列只追加、末尾不回开头；上一首/队列可用；不感兴趣入口 + 设置计数/一键恢复；播放页理由条 | L/U/D |
| **S2-4** | 心动：信号缺口按拍板落地（搜索历史日期/播放事件/导入歌单只读/不感兴趣持久化），不造第二套书签/历史；`SettingsUITests` 留位断言按 M7 口径更新；相邻面回归 | L/G/U/D |
| **S2-5** | 心动：真机（连听不重复/接续/锁屏/不感兴趣/恢复）+ 证据 + 独立裁判 PASS；FR-HB-001~008 追溯；断言只增不减 | 全 |

## 1.2 S3 助眠退出判据（草案；S3 开工时定稿）

> 初稿，依据 `work/m7-sleep-context.md`（84 音源/8 分类、双层资产存储、混音/定时/淡出、三 owner 仲裁、侧栏入口、5 项必拍板：U13 许可/缓存目录/组合/月亮图标/源失效验证）；开工时先拍板并回填 §0.3，再落判据。

| # | 判据 | 类型 |
|---|---|---|
| **S3-1** | 助眠：发现页侧边栏入口（无其它占位）；84 音源/8 分类/卡片开关/多层混音/单层音量；在线源不可达/断网未下载明确提示；内置/自定义组合（命名/持久化/删除） | L/G/U/D |
| **S3-2** | 助眠：定时 15/30/60/90/自定义 1–720；到点先淡出 30s 再停；整类下载/清理缓存/占用/已下载断网可放；状态保留；与音乐互斥（开始助眠暂停音乐；起播音乐停助眠） | L/G/U/D |
| **S3-3** | 音频会话：`AudioSessionArbiter` 三 owner（music/sleep/recognize）唯一仲裁；互斥/恢复/混音规则；S1 识曲与 S2 心动不退化 | L/G/U/D |
| **S3-4** | 助眠：真机（出声/混音/耳听淡出/离线/锁屏/互斥）+ 证据 + 独立裁判 PASS；FR-SLEEP-001~008 追溯；断言只增不减；新闸（若需要，G26+） | 全 |

## 2 关键契约（S1）

> 完整接口与字段见 `work/m7-rec-contracts.md` §1.1/§1.1a（实现 Agent 对齐用）。这里只记结构与纪律。

### 2.1 分层与文件归属
| 层 | 文件 | 负责 |
|---|---|---|
| JZCore | `RecognizeModels.swift`、`RecognizeRules.swift`、`RecognizeMotion.swift`、`RecognizeCopy.swift`、`RecognizeSilence.swift`（2026-12-16 r3b 修复新增：窗 AC-RMS 静音规则）、`Policies/RecognizePolicies.swift`、`FailureCopy.swift`（增补）、`Identity.swift`（增 `baseTitle`） | rec-core |
| JZDomain | `Recognize/{RecognizePorts,RecognizeEngine,PlaybackRecognizePauser}.swift`、`Recognize/Parsing/{KugouRecognizeProtocol,NeteaseRecognizeProtocol,FingerprintPCM}.swift` | rec-core |
| JZNetwork | `Recognize/{KugouRecognizeAdapter,NeteaseRecognizeAdapter}.swift` | rec-adapters |
| JZPlatform | `Recognize/{NeteaseFingerprintLive,RecognizeTickerLive,SystemSettingsOpeningLive}.swift` | rec-adapters |
| JZAudio | `Recognize/RecognizeAudioCaptureLive.swift`、`AudioSessionLive.swift`（增补） | rec-adapters |
| JZFeatures | `Recognize/{RecognizeModel,RecognizeScreen,RecognizeStage,RecognizeResultCard,RecognizeVersionRow,RecognizeHistorySection}.swift` | rec-ui |
| App | `AppContainer.swift`（仅属性/构造调用）、`AppContainerRecognize.swift`（新，无 `+` 名）、`JZMusicApp.swift`、`FeatureFactory.swift`、`RootShellView.swift`、`DemoRecognize.swift`（新）、`Resources/Recognizer/*`（资产）、`project.pbxproj`（App/UITests/资源登记） | rec-ui + lead（pbxproj） |
| UITests | `RecognizeUITests.swift`（新） | rec-ui |
| Gates | `tools/gates/g24_recognize_second_source.py`、`g24_recognize_second_source_test.py`、`run_all.py`、`README.md` | rec-gate |
| Tools/证据 | `tools/dev/device_recognize_evidence.py`、`tools/dev/recognize_manual_verify.py`（如做离线手动轮）、`tools/dev/scenarios/mtc/M7_REC_*.json`、`tools/dev/evidence_v3.py`（增 S1 entry）、`tools/dev/judge-v3.md`（M7-S1 段） | rec-evidence |
| Docs | `docs/dev/v3-M7-plan.md`、`docs/dev/v3-M7-S1-device-checklist.md`、`docs/requirements/FR-TRACE.md`（M7 段） | lead |

**共享文件纪律**：`AppContainer.swift`/`RootShellView.swift`/`JZMusicApp.swift`/`FeatureFactory.swift`/`project.pbxproj`/`test_baseline.txt`/`docs/**` 由 rec-ui 或 lead 单写；其它线不改。`Identity.swift`/`FailureCopy.swift` 只 rec-core 写。`AudioSessionLive.swift` 只 rec-adapters 写。新增业务文件放 SwiftPM 包内不需要改 pbxproj；App/UITests 新文件与资源由 lead 登记。

### 2.2 允许改 / 不许动 / 影响面（S1）
- **允许改**：上表列出的新文件 + `Identity.swift`（只增 `baseTitle`）+ `FailureCopy.swift`（只增识曲文案）+ `AudioSessionLive.swift`（只增采集会话方法，不改播放行为）+ `AppContainer.swift`/`JZMusicApp.swift`/`FeatureFactory.swift`/`RootShellView.swift`（只加识曲接线，recognize Tab 替换占位）+ `project.pbxproj`（App/UITests 新文件 + 三个资产）+ `test_baseline.txt` + 闸/工具/文档/测试/场景。
- **不许动**：既有搜索/播放/收藏/最近/下载/导入/发现/设置/歌词的行为与文案；既有 790 条单测（S1 后基线 917）与 74 条 UI 用例（只增不改，除 `test_baseline.txt` 抬高）；`ios/` 旧线（冻结）；不新增 `MusicPlatform` case；不引入第三方依赖；不造第二套身份/搜索/历史/队列/错误文案。
- **影响面**：音频会话共享（播放/采集互斥）；`RootShellView` 识曲 Tab 由占位变真实页（既有 `testAllFiveTabsAreReachable` 仍断言 `screen.recognize`）；`SettingsStore.recognizeSeconds` 新增消费方；`LibraryStore` 识曲历史新增写/读/播；`SearchEngine` 新增自动调用方（必须 `recordHistory:false`）；`AppContainer` 增加服务；App 包体 +~397KB 资源；UI 测试时长 +~8-10 条。

### 2.3 识曲标识与文案（UI 测试/真机 OCR 共用）
- 标识（以最终代码 `JZFeatures/Recognize/**` 为准）：`screen.recognize`（内容区 header 的 staticText「识曲」）、`recognize.mic`、`recognize.stage.state`、`recognize.countdown`、`recognize.status.title`、`recognize.status.detail`（failed 态改 `recognize.failure.text`）、`recognize.result.card/title/artist/album/badge/evidence/play/noplay/hint`、`recognize.other.section/count/row.N/badge.N`、`recognize.history.section/empty/row.N`、`recognize.retry`、`recognize.openSettings`、`recognize.duration.menu`、`recognize.duration.N`。
- 关键文案（`FailureCopy`/`RecognizeCopy`，以最终实现为准；真机 OCR 关键词同步到场景与 evidence）：`点一下麦克风，开始听`、`正在聆听…`、`还能听 N 秒`、`正在辨认…`、`听出来了`、`这次没听出来`、`识别没成功`、`再听一次`、`再试一次`、`其他版本`、`最近识过`、`识别依据：`、`找不到同一版本，试试其他版本`、`原唱`、`原唱(Live)`、`翻唱`、`片段`、`版本`、`没有麦克风权限`、`几乎没听到声音`、`没采到声音`、`确认声源还在放`、`手机是外放`。
- `FailureCopy` 增补（G15 词表只在 JZCore）：无权限/没采到/几乎没声音/没听出来/通道失败/识别没成功/再听一次/再试一次。

### 2.4 诊断事件（真机证据 grep）
`recognize.start:seconds=N`、`recognize.permission.denied`、`recognize.capture.failed:<reason>`、`recognize.early.kugou:hit=N|miss`、`recognize.channel.kugou:ok=N|failure:<reason>`、`recognize.channel.netease:ok=N|failure:<reason>`（另有 `skipped-short`）、`recognize.fingerprint:<...>`、`recognize.resolve:main=1|0,others=N`、`recognize.capture:peak=…,rms=…,active=…,wmed=…,wmax=…,act0.004=…,act0.010=…,act0.020=…`（录满画像）、`recognize.capture.early:…`（6s 早问前同套画像）、`recognize.early.kugou:skip-silent`、`recognize.cancel`、`recognize.fail:<kind>`、`recognize.history:written`。识曲静音判据：`RecognizeSilenceRule`（`RecognizePolicies.silenceWindowSeconds=0.2`、`silenceEdgeTrimSeconds=0.5`、`silenceWindowRMSThreshold=0.010`（2026-12-17 真机二次标定：安静底噪 0.0052 > 旧线 0.004）、`silenceMinimumActiveSeconds=1`（按样本数累计）、`silenceCalibrationThresholds=[0.004,0.010,0.020]`（只诊断探针）；6s 早问前与录满后同源）。

### 2.6 新闸 G24「识曲第二源与隐私」规则（与 rec-gate 对齐）
> 扫描 `ios-v3/Packages/*/Sources/**` + `ios-v3/App/**`（Tests/UITests 不扫）；输出 `path:line: [G24] msg`；逃逸 `// gate-g24-ok <理由>` 同行 + 非空理由。完整规则/允许处/已知限制见 `tools/gates/README.md` G24 段。
- **R1 免打分/官方序**：识曲源码禁 `memberScore|RecognizeScore|fuseCandidates|\bfuse\b|candidateScore|scoreWeight|rankingScore|reRank|rescore`（按实际代码定；不重排/不打分靠规则+单测）。
- **R2 主结果同源/不重搜/整列队列**：`JZFeatures/Recognize/**` 禁 `SearchServing|SearchEngine|SearchRequest|IdentityEngine|RecognizeRules\.|QueueFactory|PlayQueue\(|RecognizeEngine\(|AudioCaptureLive\(|NeteaseFingerprintLive\(`；Features/Domain 禁单元素数组起播 `play(from: [x]`；`JZDomain/Recognize/**` 禁 `PlayQueue\(|QueueFactory\.|DisplayedTrack\(`；`JZCore/RecognizeRules.swift` 必须同时含 `IdentityEngine` 与 `DurationTolerance.recognizePrimary`。
- **R3 采集/指纹/开设置使用点唯一**：`AVAudioApplication|requestRecordPermission|AVAudioEngine\s*\(|installTap\s*\(` 只许 `JZAudio/**`；`import WebKit|WKWebView\s*\(|WKUserContentController|openSettingsURLString|UIApplication\.shared\.open` 只许 `JZPlatform/**`。
- **R4 录音只内存/唯一历史**：识曲相关文件禁 `AVAudioFile\s*\(|AVAudioRecorder|FileManager|FileStore|writeAtomically|Data\s*\(\s*contentsOf:|\.write\s*\(\s*to:|UserDefaults|@AppStorage`；任何识曲文件禁字符串 `Data/RecognizeHistory.json`。
- **R5 禁延时/禁吞错（识曲范围）**：`JZFeatures/Recognize/**` 禁 `Task\.sleep|asyncAfter|\bTimer\b|ContinuousClock`；`JZDomain/Recognize/**`、`JZAudio/**/Recognize*`、`JZPlatform/Recognize/**` 禁 `try?` 与空 `catch {}`。
- **R6 原唱字面量只在 JZCore**：`JZDomain/Recognize/**`、`JZFeatures/Recognize/**`、adapter `Recognize*` 禁字符串字面量含 `原唱`（徽标文案只来自 `RecognizeCopy`/`FailureCopy`）。
- **R7 demo 隔离**：`ios-v3/Packages/*/Sources/**` 禁 `DemoRecognize|JZ_RECOGNIZE_`（App/UITests/Tests 允许）。

### 2.5 旧版算法/协议锚点（只读）
- 采集：`ios/JZMusicHelper/Services/AudioCapture.swift`（8k Int16 mono、`.playAndRecord + [.mixWithOthers, .defaultToSpeaker]` + speaker、结束 `.playback + [.mixWithOthers]`；peak=0.008 阈值；level boost 5.5/平滑 0.55/0.45）。
- 酷狗：`KugouRecognizer.swift`（endpoint/salt/签名/参数/解析）；`docs/recognition/听歌识曲免费通道探活报告.md` §2.1。
- 网易：`NeteaseRecognizer.swift`（表单/解析）、`NeteaseFingerprint.swift` + `Recognizer/` 三资产（WKWebView 桥、`window.__encode`、`AndroidBridge.onResult`、12s float32 base64）、`FingerprintPCM.swift`。
- 选择/其它版本：`RecognizeResolveRules.swift`、`StudioPick.swift`（coreName/isCleanTitle/sameSongVersions/recordingKey/originalVersion）、`OriginalRules`（`StudioPick.swift` 后半：平台证据/标签/继承/primary）、`RecognizeView.swift`（`resolveVersions`/`fillOtherVersions`/`listen`/`recognizeChannels`/`earlyHit`）。
- 历史事故（必须钉住）：1:48 剪辑当主结果；翻唱顶掉原唱；同名不同歌手自动播；「原唱」只凭同歌手；「只播一首」3 次；显示与播放不同源。

## 3 缺口登记（S1 诚实缺口；真机前登记，2026-12-17 真机后追补 13/14）
1. **其它版本搜索行的跨平台原唱继承**：v3 搜索适配器未接网易 `song/detail.originCoverType` 与酷狗 `trans_param.is_original` 继承；搜索补进来的其它版本行不标「原唱」（无证据不标），候选/兜底主结果按酷狗 `is_original` 标注。FR-REC-007 的"无证据不标"满足；如需"抽 10 条结果核对平台标注"更多覆盖，留 M2 搜索增强（另片）。
2. **D-16 真机删资产演练**：本机单测 + UI（`JZ_RECOGNIZE_SINGLE_CHANNEL=1`）覆盖降级；真机未删资产（需第二个无 wasm 的包）；V1 前/M9 补。
3. **App Intents「听歌识曲」自动开录**（FR-SYS-004）：M8；本片不接。
4. **真机运行全部未验到真机段**：权限弹窗、真实双通道识曲、真实音频会话、听筒/外放、锁屏等（真机轮次）。
5. **网易指纹资产授权（U3/D-16/D-24）**：保留、默认开、老板已知情；无授权与 SLA 风险仍在；删/换通道只需换端口实现。
6. **识别成功率**：依赖外部两通道；本片验收"链路正确 + 结果闸正确 + 可解释失败"，不做 10 次成功率统计（需求 A2 真机 10 次统计留 M9 矩阵或真机段按预算抽测；请求预算见 checklist）。
7. **S2 心动 / S3 助眠未开始**：本片不占位、不接设置里心动不感兴趣计数/恢复（S2）；`AudioSessionArbiter` 三 owner 在 S3 收口（S1 只做 music↔recognize 的暂停 + 采集会话切换/恢复）。
8. **G04 启动禁延时**：实际 `tools/gates` 无 G04（历史缺口，非本片新增）；识曲不使用业务 sleep 等待数据，倒计时走可注入 ticker；G24 R5 只守识曲范围（Features 禁 sleep/Timer）。
9. **恢复暂停的旧歌不重新独占音频会话**：`PlaybackEngine` 只在 `.load` 调 `activateForPlayback()`；`.play`（恢复暂停）不调 → 识曲采集结束恢复 `.playback + mixWithOthers` 后，恢复旧歌为混音而非独占。新结果起播走 `.load` 独占正常。本轮不改 M3 共享文件；登记缺口，S3 `AudioSessionArbiter` 收口（真机若不满足再评估带 M3 回归的修改）。
10. **`Info.plist`「不上传」文案与识曲协议事实冲突（需老板/需求拍板；本轮未改）**：FR-REC-002 与 `NSMicrophoneUsageDescription` 写「录音不会保存，也不会上传」；但酷狗通道必须 POST 8k 裸 PCM、网易通道必须 POST 指纹。这是需求原文与实现事实的矛盾（旧版同样存在）。本轮不改 Info.plist/需求文案（避免擅自改隐私声明）；建议对外口径改为「不在本机保存；片段只发送给酷狗/网易识别服务」，由老板/需求 owner 拍板。功能不阻塞；真机报告与交付说明会点名。
11. **D-16 无授权资产登记**：`docs/decisions/` 尚无 D-16 文件；建议本片或 V1 前补一份登记（保留理由/风险/默认开/降级演练/复查条件）；本轮在计划/FR-TRACE 记录，不新增决策文件（沿用需求 D-16/D-24 已拍板）。
12. **`Track.OriginalInfo.mark` 与 `RecognizeOriginalMark` 两套 mark 表示**：本轮识曲独立 `RecognizeOriginalMark`（不碰旧 `Track.OriginalInfo`）；长期统一登记为技术债；搜索行原唱证据缺口见 §3-1。
13. **静音阈值 0.010 的边界（2026-12-17 真机实测登记）**：安静底噪（未遮麦 0.0052；遮麦 `rms 0.0036/wmed 0.0037/wmax 0.0044`）与 ≥45% 外放（r2/r3a/r4/r5/r6a 均过 6s 门）之间分离；但**电脑外放音量 <~30% 会落进 0.010 边缘**（r1 首跑 PC 22% 实测 `recognize.capture:rms=0.0093,active=4.34,wmed=0.0096,wmax=0.0111,act0.004=11.34,act0.010=4.34,act0.020=0.00`，6s 早问判太小声），属环境音量问题而非判据错误 → 真机/验收时外放须 ≥50%（并保持电脑系统音量不被改动）。**注意 r1 第三跑（PC ~26%）早问 6s 仍过门（`early:peak=0.0540,rms=0.010…`）**，说明 0.010 在 25% 左右是擦边；低于 25% 不可靠。
14. **`r6a` 截图的其它版本行歌手名字面转义（观察项；非本片判据）**：`m7-r6a-07-history.png` 实见搜索补入的其它版本行显示 `周杰伦\u0026林俊杰`/`周杰伦\u0026徐林\u0026Will Jay`（JSON 转义 `\u0026` 未被解码为 `&`）。不影响识曲 12 轮与 37 checks（r6a 19/19 PASS），登记为后续修复/验收项（建议 M8 前修，并排查搜索/其它版本行歌手名拼接的其他转义字符）。

## 4 并行写盘纪律（S1）
| 线 | Agent | 写盘范围 |
|---|---|---|
| 核心 | rec-core | JZCore 识曲文件 + `Identity.swift`(baseTitle) + `FailureCopy.swift`(识曲文案) + JZDomain/Recognize/** + Core/Domain 测试 |
| 适配 | rec-adapters | JZNetwork/Recognize/** + JZPlatform/Recognize/** + JZAudio/Recognize/** + `AudioSessionLive.swift`(采集方法) + `App/Resources/Recognizer/*` |
| UI | rec-ui | JZFeatures/Recognize/** + `AppContainer*.swift`/`JZMusicApp.swift`/`FeatureFactory.swift`/`RootShellView.swift`/`DemoRecognize.swift` + `UITests/RecognizeUITests.swift` |
| 闸 | rec-gate | `tools/gates/g24_recognize_second_source*.py` + `run_all.py` + `README.md` |
| 证据 | rec-evidence | `tools/dev/device_recognize_evidence.py`、`recognize_manual_verify.py`（如需）、`scenarios/mtc/M7_REC_*.json`、`evidence_v3.py`、`judge-v3.md`、checklist |
| 主线 | lead | `project.pbxproj`、`test_baseline.txt`、`docs/dev/v3-M7-plan.md`、`docs/requirements/FR-TRACE.md`、集成/验证/CI/提交 |

## 5 真机前停止线（S1 本轮终点）
**本轮（真机前）必须做到**：
1. S1 代码/测试全部落地（判据先红后绿）、工作区干净、commit 并 push；
2. 本机判据全绿：`bash tools/dev/verify.sh`（WSL）= 20 道闸 + 20 场考试 + `swift test` 断言数 ≥ 新基线、0 skip；`tools/ios/check_pbxproj_v3.py` 通过；
3. CI 四 job 全绿：gates / logic / simulator（含新增 `RecognizeUITests` 全过、既有 74 + 新增 0 失败）/ ipa（出未签名包）；
4. 真机准备就绪：`docs/dev/v3-M7-S1-device-checklist.md`（轮次/场景/机器判据/快照/诚实限制）、`M7_REC_*.json`、`device_recognize_evidence.py` + `evidence_v3.py` S1 entry 自测、`judge-v3.md` M7-S1 段；
5. 文档回填：计划状态行、`FR-TRACE` M7 段（S1 状态/缺口）、真机前状态；
6. 停在真机前，向老板报告：CI run 号、本机判据、真机清单入口、需要老板做什么（装包/播放歌曲/录屏）、未验项。

**本轮不做（下一段）**：真机轮次执行与录屏/截图/快照、证据包 `evidence/v3-M7/` 的 manifest、独立裁判、最终包发群；S2 心动、S3 助眠；M8/M9。

## 6 真机执行记录（进行中；2026-12-16 21:40 状态）
> **当前状态（交接用；2026-12-17 00:40）**：真机 sweep 完成：`pre → probe → r1（第2跑 28/28）→ r2（第3跑 29/29）→ r3a（11/11）→ r3b（4 次全部未过，判红）→ r3c（手动，expect 全中）→ r4（自动 10/10 + 手动 expect 全中）→ r5（25/25）→ r6a（第2跑 19/19）→ r6b（15/15）→ r7（27/27 + 2 diff）→ r8（第2跑 38/38）→ cleanup（25/25）→ post`；**预算 16/16**（老板批 14→15→16；probe 1、r1×2、r2×3、r3a 1、r3b×4、r3c 1、r4 1、r5 1、r6a×2）；`post == pre`；`dark`/`d16` skipped。**唯一产品缺陷 = r3b `tooQuiet` 不可达**：安静抽屉/预暂停/媒体 0/勿扰/PC 静音下仍 `noMatch`（`silencePeakThreshold=0.008` 全局 peak 判据过敏感）；详见 checklist §8.5 与 `evidence/v3-M7/device/recognize/r3b_silent/FINDING-too-quiet.md`。其余轮次全 PASS、无假结果/无录音/搜索/收藏/旧版未动。**本 build `099da8fb` 不能绿交付**；`r6a_history/before.json` count=2（attempt1 副产物）≠ r5 count=1 → `r6_history_tap_play` 证据检查在本 build 红（未改判据；新 build 重跑恢复）；`m7_evidence_selftest` 合成测试全 PASS，真实 v3-M7 入口预期红；manifest 未生成/未冻结。**修复已落码并提交 `2391140b`（2026-12-17 00:40 状态）**：`RecognizeSilenceRule`（200ms 窗去直流 AC-RMS ≥0.004 的有效窗数，首尾各裁 0.5s，有效 <1s → tooQuiet；删 `silencePeakThreshold=0.008`）+ 6s 早问门卫（静音 `recognize.early.kugou:skip-silent`、不请求、继续录满）+ 诊断 `recognize.capture:peak/rms/active` + 单测（`RecognizeSilenceTests` 8 条 + 引擎 3 条；夹具 PCM 改 AC 方波）；工具校准提交 `14377c35`/`e8f7ffa3`（tap_var / r8 target_y / r3b 诊断页 expect）。本机证据已按新 commit 重生成：`swift test` **927 / 0**（基线 927）、20 闸 + 20 考试（`evidence/v3-M7/{local-verify,gates,swift-test}.txt`）、G24 演练 `HEAD=2391140b`（169.5s，`g24-recognize-drill.log`）。**CI #67**（head=`2391140b`）：gates/logic/ipa success；simulator UI 测试运行中（已知慢，全量 ~65-80min）。**下一步**：CI simulator 绿 → 取新包签名 → **按时间链规矩（所有真机证据 `captured_at ≥ code commit_time`），新 commit 后旧 build 的全部真机证据失效，需在新包上重跑整套真机轮次（含 r3c/r4 手动录屏；需老板另批预算；清单口径 ≤10 次 + 重试）** → manifest → 独立裁判。attempt 留档：r1/r2/r6a/r8 各 `attempt*/`、r3b 4 次；真机阶段未改产品代码（取证工具/场景改动见 checklist §8.2/§8.3）。
> **2026-12-17 二次标定（当前停点）**：`2391140b` 真机自动轮跑完：`r1 28/28`、`r2 29/29`、`r3a 11/11` 全 PASS（完整识别 3 次）；`r3b` 两次均落 `这次没听出来`——attempt1 诊断 `recognize.capture:peak=0.0196,rms=0.0052,active=11.63` 证明安静底噪 **0.0052（-45.7dBFS）高于旧门槛 0.004（-48dBFS）**；attempt2（遮麦）因自动轮期间手机被反复点按把状态冲乱、诊断页未打开（**非滚动惯性**；`probe_08/10/12/14/15/16` 为证，见 checklist §8.7）。**二次标定修复**：`silenceWindowRMSThreshold` `0.004→0.010`（约 -40dBFS）；有效时长按样本数累计（等价 1s）；`recognize.capture` 与新增 `recognize.capture.early`（6s 早问前）都记 `peak/rms/active/wmed/wmax/act0.004/act0.010/act0.020`（探针门槛 `silenceCalibrationThresholds` 只诊断不判定）；**单测 927→933**（`RecognizeSilenceTests` 13 条 + 引擎安静房间画像 1 条，判据先红后绿）；r3b 场景 JSON 不改（`播放诊断` 在首屏 y=0.39；改 `target_y` 反而拖不动）；工具校准 `32fc03b3`：r5 诊断页滚动改 `target_y=0.60` 滚到 `recognize.early.kugou`（capture 行加长后 6s 早问行被顶到屏外）；`2391140b` 真机证据归档 `evidence/v3-M7/device/recognize-2391140b/`。**当前停点**：二次标定修复 **commit `efc6607c`** 已 push；本机证据按新 commit 重生成（`swift test` 933/0、20 闸 + 20 考试、G24 演练 HEAD=`efc6607c` 116.6s）；CI **#68**（id 49975067562）**四 job 全 success**（simulator 13:37 完成；UI 86/0/0）→ IPA `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`（4,162,462B）已取回 → 整套真机重跑（老板批新 build 完整识别 **12 次**；含 r3c/r4 手动录屏；`dark`/`d16` skipped）→ manifest → 独立裁判；旧 build `2391140b` 真机证据已归档 `evidence/v3-M7/device/recognize-2391140b/`。
> **2026-12-17 21:26–22:38：`efc6607c` 真机 sweep 完成（全部 PASS）**：签名装包 `JZ 音乐_2.5.0_20261217212639.ipa`（4,294,145B）→ 清理+**pre** 干净 → `r1 28/28`、`r2 29/29`、`r3a 11/11`、**`r3b 20/20`**、`r3c 10/10`（机主录屏）、`r4 10/10`+机主录屏、`r5 25/25`、`r6a 19/19`、`r6b 15/15`、`r7 27/27`+2 diff、`r8 38/38`、`cleanup 25/25` → **`post==pre`**；`probe`/`dark`/`d16` skipped；预算 **10/12**。环境波折（均非产品，已归档重试）：PC 系统音量被降 22%/26% 致 r1/r3a 首跑误判、USB 隧道瞬断 1 次、r3b `skip-silent` OCR 折行（修 `expect_text` 跨行匹配 `17514fe6`）、r4 系统设置偶发落 App 列表页。**标定实测**：r1 首跑（PC 22%、满 12s）`peak=0.0466,rms=0.0093,wmed=0.0096,wmax=0.0111,act0.004=11.34,act0.010=4.34,act0.020=0.00`；r3b（遮麦）`peak=0.0146,rms=0.0036,wmed=0.0037,wmax=0.0044,act0.004=2.54,act0.010=0.00`（**旧线 0.004 下 2.54s 会误判有声，新线 0.010 正确落太小声**）、`recognize.early.kugou:skip-silent`、**0 通道请求**。**证据包**：`evidence/v3-M7/manifest.json`（22:40 生成）**7 criteria**（6 预设备 + `device/recognize`）+ ci 全绿、`device/recognize` **37 checks 全 true**、`issues=[]`、`first_captured_at=21:29:40`、`last_captured_at=22:37:49`、device shots 542；`m7_evidence_selftest.py` 全 PASS。**独立裁判（2026-12-17）**：`judge-s1.md` **VERDICT: PASS**（无阻断项；7 条非阻断文档/口径建议已在判决后回填：criteria 计数 7、预算 10/12、截图口径、过时措辞、缺口登记、时间戳、r6a `\u0026` 观察项；`manifest.json` 冻结后未动，`git diff --name-only efc6607c..HEAD -- ios-v3/ ios/` 为空）。**本轮交付完成：判据全过 + 裁判 PASS**。详细回填见 checklist §8.7 与 `evidence/v3-M7/S1-EVIDENCE-INDEX.md` §6。
- 真机：iPhone 15（iOS 27.2.1）；被验包 = S1 最终代码 `099da8fb` 的 CI 未签名包 `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`（4,149,913B）→ 全能签局域网签名 `build/signed/JZ 音乐_2.5.0_20261216204511.ipa`（4,280,485B）→ 安装成功、旧数据保留；设备操作串行 `--lease lead-mtc`。真机阶段**未改产品代码**；仅回填场景坐标/校准取证工具（见 checklist §8.3）。
- 轮次（以 `docs/dev/v3-M7-S1-device-checklist.md` 为准）：`pre` →（`probe` 可选校准）→ `r1`（外部声源真实早命中：权限/倒计时/结果卡/徽标/证据/其它版本/播放同源/队列/历史+1/无音频文件/搜索不增/诊断仅酷狗）→ `r2`（主结果队列=主+其它版本、当前=主；点第 2 个其它版本→队列=其它版本整列；历史去重说明）→ `r3a_nomatch`（非音乐声→没听出来+再听一次+无播放键）→ `r3b_silent`（遮麦→几乎没听到声音）→ `r3c_offline`（飞行模式+外放→通道失败；机主手动录屏）→ `r4`（无权限→文案+可见「去设置」→跳系统设置→开启→回 App 可识别；机主配合）→ `r5`（20s 档、点麦克风后约 3s 才起播→6s 早问未中→满 20s 酷狗+网易均请求→结果→恢复 12 秒）→ `r6a_history`（换第 2 首→历史 +1、首条最新、点第 2 条=历史整列）→ `r6b_clear`（设置清空→0 首+空态）→ `r7`（播放中进识曲自动暂停；取消/切 Tab/开播放页自动停；可再播）→ `r8`（深色/五 Tab/收藏/播放页/设置/四模式/无旧占位）→ `cleanup` → `post`；可选 `dark`、`d16`（默认 skipped，登记缺口）。
- 请求预算：整个真机片 ≤10 次完整识别尝试（每次含两通道各 1 请求 + 候选解析/宽搜若干，按既有搜索链）；顺序执行、不并发、不重试；遇 429/403/验证码立即停并如实记录。详见 checklist §0.5。
- 证据：`evidence/v3-M7/device/recognize/<轮>/`（mtc manifest + 快照 + 手动报告 + 截图/diff）；`device/recognize` checks 38 项（probe 做）/40（probe+dark+d16）；真机后 `evidence_v3.py --round v3-M7 --code-sha <sha> --device-slices recognize` 生成 manifest → 独立裁判 `judge-s1.md` → 回填本 §6 与 checklist §8。

## 7 历史停止线
- S2/S3 开工前：等上一片真机 + 证据 + 独立裁判 PASS 后再进；S2 口径/判据届时定稿并回填 §0.2/§1.1；S3 回填 §0.3/§1.2。每片独立 commit/CI/出包/真机/证据/裁判。

### 7.1 真机前状态自检（2026-12-16，结果）
| 项 | 结果 |
|---|---|
| 代码 commit/push | ✅ `099da8fb`（branch `v3/m5-library`）：`d6540eb6` 主体 78 文件 +18,970/−388 → `56feebeb` 舞台编译修 → `1444c77a` UI 测试编译修 → `5859276b` UI 用例补 `tapStage()` + 节拍 → `cbabb5b7` noMatch 节拍/超时 → `099da8fb` 菜单禁用改验行为 + 模型忙碌守卫 |
| 工作区干净（M7 范围） | ✅ M7 代码/测试/工具/文档/资源已提交；仅历史未跟踪文件（archive/work/probes 等赛前既有）不在库 |
| `verify.sh` 本机全绿 | ✅ 20 闸 + 20 考试（40 项）+ `swift test` **917 / 0 failures**（基线 917，0 skip）+ pbxproj 108 对象/3 target；证据 `evidence/v3-M7/{local-verify,gates,swift-test}.txt` |
| G24 + 演练 | ✅ 62 红 + 12 绿 + 3 环境考试全过；真实仓库扫描 0 命中；`g24-recognize-drill.log`（HEAD=`099da8fb`，mtime 18:31）M1–M4 预期红 +「G24 变异演练通过」（161.9s，副本 `build/g24-drill`；M1 含 G24 R2e + `RecognizeRulesTests` 红） |
| 全量改动 Swift 语法 | ✅ `swiftc -parse` 0 错；CI 模拟器 + Device Release 编译均通过（#66）；本机无 Xcode，SwiftUI/UI 实际编译/执行以 CI 为准 |
| CI 四 job（run #66，`099da8fb`） | ✅ gates/logic/simulator/ipa 全 success（run https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/49774895469；simulator 首次排队 15 分钟被 GitHub 取消、`rerun-failed-jobs` 后 success）；**UI 86 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（识曲 12 条全过；既有 74 条全过）；logic success（本机 `swift-test.txt` 实测 917 / 0）；IPA `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`（4,149,913B；三资产在包/Info.plist 预检通过）；识曲 6 张截图 + 既有 player/discover。历史：#61（`d6540eb6`）ipa 编译红 → `56feebeb`；#62（`56feebeb`）simulator UI 测试编译红 → `1444c77a`；#63（`1444c77a`）86 tests / 8 failures（既有 74 条全过；7 条漏 `tapStage()` + 倒计时/重试取消时序）→ `5859276b` → `cbabb5b7`；#64 被 #65 取消；#65（`cbabb5b7`）86 tests / 1 failure（菜单禁用断言；11/12 识曲过、既有 74 条过）→ `099da8fb` |
| 真机准备 | ✅ checklist v1.0（445 行；轮次/场景/机器判据/快照/手动轮/诚实限制）；14 个 `M7_REC_*.json`（268 唯一 id）；`device_recognize_evidence.py` selftest 15 PASS；`evidence_v3.py` `device/recognize` 38 checks（+dark/d16=40）；`m7_evidence_selftest.py` 33 PASS + 1 SKIP（真实真机证据未落盘）；`judge-v3.md` M7-S1 段（CI/真机占位已标）；`judge-s1` 待真机段 |
| 已知未验 | 真机 D-REC 全轮、真机权限弹窗、网易 wasm 挂载、真实双通道、音频会话、独立裁判（下一段）；缺口见 §3/§5 |

# v3-M7 施工计划：识曲 + 心动 + 助眠

> **片 1（识曲 REC）状态（2026-12-16，真机前）**：**代码/本机判据/CI/真机准备全部完成，停在真机前**。被验代码 `099da8fb`；本机 `verify.sh` 全绿（**20 闸 + 20 考试**、`swift test` **917 / 0 failures**、`test_baseline=917`、pbxproj **108 对象 / 3 target**）；CI **run #66 四 job 全绿**（gates/logic/simulator/ipa success；simulator 首次排队被取消后 rerun 通过；**UI 86 tests / 0 failures / 0 skipped**、识曲 12 条全过；IPA `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa` 已出并预检）；G24 变异演练 M1–M4 预期红 +「G24 变异演练通过」（`evidence/v3-M7/g24-recognize-drill.log`）；真机前清单 `docs/dev/v3-M7-S1-device-checklist.md` v1.0、14 个 `M7_REC_*.json` 场景、`device_recognize_evidence.py`、`evidence_v3.py` `device/recognize` 38/40 checks、`m7_evidence_selftest.py` 33 PASS 就绪。**真机 D-REC 轮次、`evidence/v3-M7/manifest.json`、独立裁判 `judge-s1.md` 在下一段（机主接手机）完成并回填 §6 与 checklist §8。** 本轮范围 = 识曲全链（FR-REC-001~011、FR-PLAY-014 的 music↔recognize、FR-SET-005 消费、FR-FAV-006 历史写入/UI、D-01/D-04/D-16/D-24、NFR-PRIV-002、E7）+ 新闸 G24 + 真机前停止线。
> **片 2（心动）状态（2026-12-17 开工；2026-12-18 00:10 本机实现完成）**：老板已拍板 T1–T11 全 A（§0.2）；判据已定稿（§1.1）；施工契约/文件归属/G25/缺口/停止线见 §8。**本轮先做全部不需要真机的部分（判据先红 → 落码 → 闸/单测/UI → 本机 verify → CI 四 job → 真机清单/场景/证据工具），到真机前停下叫机主接手机**；真机轮次、证据包 manifest、独立裁判 `judge-s2.md` 在下一段。调研 `work/m7-hb-context.md`；前序记录 `work/m7-hb-contracts.md`（如建）。
> **本机实现状态（2026-12-18 00:10；00:22 修 CI #69 后 1093）**：S2 落码完成（6 条并行线：hb-core/hb-playback/hb-domain/hb-ui/hb-gate/hb-evidence）；本机 `verify.sh` 全绿 = **21 闸 + 21 考试（G01–G25 + G25 考试）** + `swift test` **1093 / 0 failures**（基线 933→1093，0 skip）+ pbxproj 114 对象/3 target；G25 真实仓库 0 命中、考试 56 红+29 绿+3 环境、演练 M1–M4 预期红（`evidence/v3-M7/g25-heartbeat-drill.log`）；新增 `HeartbeatUITests` 8 条 + `SettingsUITests` 1 条（待 CI 真编译/运行）。
> **CI 过程（2026-12-18）**：run **#69**（`fa0d47c8`）gates 绿；**logic 红**于 `HeartbeatPlayRecorderTests.testStopClosesOpenAndStopsRecording`（macOS 时序暴露真竞态：`stop()` 与在途 `handle` 交错，迟到更新把 `open` 重新置回 → stop 后 `hasOpenEvent` 恒真/多写事件）→ 修 `HeartbeatPlayRecorder.handle/start` 的 `started` 守卫 + 确定性回归 `testStopDuringInFlightRecordDoesNotReopenOpenEvent`（挂起 append 制造交错窗口），`swift test` 1093/0、G25/G03/G06 绿 → commit `9ee0b97e` 重跑 **#70**（gates ✅、logic ✅）→ 为让 CI 导出心动模拟器关键截图（`simulator/evidence-v3-shots/heartbeat/`），在 `0ce2b1c2` **仅改 `.github/workflows/ios-v3.yml`**（+31 行，产品代码零改动）并 push → **被验代码 = `0ce2b1c2`**（`9ee0b97e` 产品代码 + workflow 截图导出；`#70` 被并发组取消，**#71** 为最终运行）。**#71 四 job 全绿**（gates / logic / simulator / ipa；simulator 91.3min，**UI 95 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（4686s；`HeartbeatUITests` 8 条全过、`SettingsUITests` 11 条）、16 张 `heartbeat/` 模拟器截图；IPA `JZ-Music-v2.5.0-0ce2b1c-r71-ios-unsigned.ipa` 4,511,112 B；sha256 `1A18D838…C9E286`）。**预设备** `manifest-pre-device-0ce2b1c2.json`：7 criteria 全 ok、ci ok、1411 张截图引用；真机前证据提交 **`d140e83d`**（02:20）。**真机前停止线已达**（§8.7 1–5 项完成，第 6 项=停下叫机主接手机）。教训：异步 recorder 的 stop 必须防在途回调（同 M3 generation 口径）；CI workflow 截图导出白名单新增图务必同步（S2 因此补 `heartbeat_wanted`）。
> **S2 真机段完成（2026-12-18 20:46；被验代码 `0ce2b1c2` 未改）**：真机 **22 个 runs 全 PASS**（h7_cold/prep 7/7、h7_cold 33/33、prep p1..p6 8/13/8/8/13/11、h4/b 41/41、h4/a 38/38、h1 34/34、h1/relaunch 5/5、h2 29/29、h3 27/27、h3/restart 6/6、h3/restore 5/5、h3/restart2 6/6、h5/setup 11/11、h6/setup 17/17、h6/diag 7/7、h8 31/31、cleanup 36/36）；`evidence/v3-M7/manifest.json` **8 criteria 全 ok**（`device/heartbeat` ok=true、**53 checks 全 true**、issues=[]；`g25-heartbeat-drill.log` ok；`ci` ok）；device/heartbeat 截图 864 张（manifest 引用截图合计 3031 张）；录屏 `manual/H6.mov` 15,447,245 B sha256 `a4b6f66b3d479f6d85b912d541ad75110f46a604793b271142eed5d63f190933`；`first_captured_at=2026-12-18T13:48:51+08:00 ≥ commit_time`；独立裁判第一轮 `judge-s2-attempt1-FAIL.md` FAIL（3 阻断：h4b/h7 状态重置未登记、文档先写裁判 PASS；另 7 条数字/归因）→ 已按 MUST_FIX 修正（checklist §8.3 #14–#16、§8.4；manifest 重生成：eligible 纪元修复 + 2 条重置偏差入 `unverified`）→ 第二轮 FAIL（仅文档一致性）→ 修正 → **第三轮 PASS（`judge-s2.md`，MUST_FIX 无）**；`git diff --name-only 0ce2b1c2..HEAD -- ios-v3/ ios/` 为空。真机口径变更 16 条 + 缺口（h5 gap/歌名/诊断未验等）见 `docs/dev/v3-M7-S2-device-checklist.md` §8；**M7 片 2 心动：判据全过 + 裁判 PASS，交付完毕**。
> **片 3（助眠）状态（2026-12-18 开工，非真机段）**：老板拍板按调研推荐 A 全部开工（§0.3）；判据已定稿（§1.2）；施工契约/文件归属/G26·G27/缺口/停止线见 §9。**本轮先做全部不需要真机的部分（判据先红 → 落码 → 闸/单测/UI → 本机 verify → CI 四 job → 真机清单/场景/证据工具），到真机前停下叫机主接手机**；真机轮次、证据包 manifest、独立裁判 `judge-s3.md` 在下一段。调研 `work/m7-sleep-context.md`（含完整三 owner `AudioSessionArbiter`）。
> **S3 本机实现状态（2026-12-19 03:10；被验 commit `08b03f32`）**：S3 落码完成（8 条并行线：sleep-core / sleep-domain / sleep-assets / sleep-arbiter / sleep-adapters / sleep-ui / sleep-gate / sleep-evidence）；本机 `bash tools/dev/verify.sh` 全绿 = **23 闸 + 23 考试**（177.9s）+ `swift test` **1375 / 0 failures / 0 skip**（基线 1093→1375，S3 增量 282；26.3s）+ pbxproj **120 对象 / 3 target**；G26/G27 真实仓库 0 命中 + 考试 77红/32绿/3环境 与 38红/20绿/3环境 + 变异演练 M1–M4 预期红（`evidence/v3-M7/g26-g27-sleep-drill.log`，01:19 在 `08b03f32` 复跑，12,603 B，sha256 `CFF3CD4F…`，23.4s）；新增 `SleepUITests` 12 条；真机前就绪：checklist v1.0、21 个 `M7_SLEEP_*.json`（**334** 唯一 check id）、`device_sleep_evidence.py`（43 PASS）、`evidence_v3.py` `device/sleep` 61 checks、`m7_s3_evidence_selftest.py`（**97 PASS**）、judge S3 段、预设备请求/索引。**CI 过程**：run **#72**（`f7583f6f`）gates/logic 绿，ipa 编译红（`SleepVolumeSheet` 调 `SleepCopy.volumeLevel(percent:)` 多带标签）→ 修标签 `767a2034`；同时把发现栈改路径驱动（切 Tab 重建仍稳定回助眠页，`RootViewModel.discoverPath`）并把音量弹层 220→300pt（4 行完整可见）`aa626ce4`→`4432bd56`；**run #75**（`50327517779`，`4432bd56`）：gates ✅ / logic ✅（macOS 1375/0）/ ipa ✅ / simulator 编译+A-1+截图 ✅；UI 实测 **105/107**（既有 95 全过；SleepUITests **10/12**：`testDownloadCategoryCacheUsageAndRemoveAll`、`testSourceFailureAndDownloadFailureNotice` 红于工具栏 `Menu` 的 XCUITest AX 滚动 `kAXErrorCannotComplete`，非产品行为失败）→ 测试侧改「点可见中心」`08b03f32`（产品代码零改动；本机 verify 01:19 仍全绿）→ **run #76**（`50347047445`，`08b03f32`，`run_attempt 3`）**四 job 全绿**：gates ✅ / logic ✅（macOS 1375/0）/ simulator ✅（**UI 107/0/0**、4452.5s、SleepUITests 12/12、TEST SUCCEEDED）/ ipa ✅（`JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B，sha256 `565E973A…`）；过程：run #76 的 ipa 在 attempt 1/2 各排队 15min 被 GitHub 取消（无步骤，非代码失败）→ `rerun-failed-jobs` 两次，attempt 3 成功；预设备 `manifest-pre-device-08b03f32.json` 7/7 全 ok；CI sleep 模拟器截图未导出（workflow 精确匹配；非判据；已登记）；证据提交在 `08b03f32` 之后；`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 为空。**真机段下一段（机主接手机）**。
> **S3 真机段状态（2026-12-19 15:20 +0800）**：真机走查完成；`device/sleep` **21 runs 全 PASS / 61 checks 全 true / issues=[]**；`evidence/v3-M7/manifest.json` **9 criteria 全 ok**；`unverified=19`、`optional_rounds.skipped=["d_s09"]`；3 个录屏（DS02/DS04/DS10）sha/bytes 与 audio-scan 一致；`first/last_captured_at` ≥ commit_time；真机发现/校正/缺口见 checklist §8。独立裁判第 2 轮 `judge-s3.md` **PASS（MUST_FIX 无）**；判据全过 + 裁判 PASS，交付完毕（§9.7/§8.5）。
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
| **S3 助眠（当前）** | ① `SleepEngine` + `SleepPolicies` + `FadePlanner`/混音纯规则 + 状态机 + 定时（15/30/60/90/自定义 1–720，30s 淡出）；② `SleepMixerLive`（AVAudioEngine 多层混音/单层音量/循环）、`SleepAssetStore`（整类下载/清理/占用/离线）+ `SleepSourceAdapter`（U13 隔离）；③ 发现页侧边栏 + 月亮入口 + 助眠页 + 内置/自定义组合（`Data/SleepPresets.json`）；④ 完整三 owner `AudioSessionArbiter`（music/sleep/recognize）+ 互斥/恢复/锁屏路由；⑤ 新闸 **G26 助眠第二源** + **G27 音频 owner/NowPlaying** + Demo/UI/真机清单/证据工具 | 真机段已完成（2026-12-19；见 checklist §8）；独立裁判第 2 轮 PASS（judge-s3.md，MUST_FIX 无）；交付完毕；U13 许可/可达性核实（真机段 D-S09；本轮登记未验）；自带离线音频包（W）；后台升档；设置页助眠入口；旧自定义组合迁移；iPad（M8）；M9 迁移/矩阵 |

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

## 0.2 S2 口径裁决（2026-12-17 老板拍板：T1–T11 全部按调研推荐 A）

> 来源：`work/m7-hb-context.md` §5.3 T1–T11；老板 2026-12-17 选「全部按推荐 A」。下面是落码必须遵守的唯一口径；与旧版行为有差异的，以本表为准（D-05「以实现口径为准」的延续）。

| # | 口径（A） | 落地约束（可执行） |
|---|---|---|
| **T1** | 队列：进入心动**保留原队列+原 index**；推荐只 `append` 到队尾并跳到新尾；`upcoming` 独立于队列；回退按列表 `index+1`（存在才走）；多曲到末→停+提示、**不回绕**；单曲队列→重播当前+提示；退出保留队列；手动点歌 `adoptSeed`（清 upcoming、重规划、seed=该曲）；重进心动 seed=当前曲 | 不改 `PlaybackAdvance.nextIndex(.heartbeat)` 与 `itemEnded` 无下一项分支（`testHeartbeatStopsAtEndInsteadOfWrapping` 保持绿）；新增 `PlaybackEvent.heartbeatAdvance(DisplayedTrack)`；`QueueStarter.append` 无调用方→删除；不预 append |
| **T2** | 接续时间：**正常路径（预取命中）≤2s**；**降级路径**最多等 `fallbackWait=10s` → 现场算 → 回列表顺序+提示（允许 >2s 且必有提示）；真机按两条分别取证 | `HeartbeatTiming.standard.fallbackWait=10s`；等待用事件驱动（continuation/deadline），不轮询；需求 FR-HB-006 字面矛盾按本行解释并写进 FR-TRACE |
| **T3** | 冷启动：**无收藏/下载/导入/搜索 且 已关闭播放事件 <3** → 先热歌榜（理由=官方名次）；达标后画像接管；热榜空/离线→资料库/回退+提示；热榜复用发现页当日缓存 | `HeartbeatPolicies.coldStartPlayThreshold=3`；`isColdStart` 纯函数可测；只调 `DiscoverRepository.loadChartSongs(force:false)` |
| **T4** | 去重/惩罚：**硬排除**=本会话已播+已在队列+不感兴趣歌曲；最近 2 首同主歌手→排除；最近 1 首同主歌手→×0.30；最近 20 首中同主歌手 ≥3→排除；近 7 天听过→×0.15；不感兴趣歌手→×0.15（**全部候选通道统一**）；与最近 5 首标签完全不相交→×0.55；持久化 recent 50 不做硬过滤；MMR 22 分 | `recentArtistWindow=20`、`recentArtistLastWindow=2`、`recentTagWindow=5`；`penalty` 在旧爱/歌单/热榜/资料库同样应用；`sessionPlayed` 只记本 app 会话起播（不从持久化 recent 灌）。**池新鲜度沿用旧口径（C12）**：旧爱/歌单池 48h 内听过不入选、热榜 7 天内听过不入选（属入池资格，不是 penalty）；其余通道 seen7d 走 ×0.15 |
| **T5** | 「默认 1:3」= 已交付滑杆 `oldShare=1/3` =「约 3 首里 1 首旧」（旧:新=1:2）；不改 M5 已验收默认值/文案/测试 | 每首规划时读 `SettingsStore.double(.heartbeatOldShare)`（不缓存）；`wantsOld` 用 Bresenham；D-05 注记进 FR-TRACE |
| **T6** | 身份/版本只复用 `IdentityEngine`/`TextFold`：`primarySinger=artists.first`（trim+简繁折叠）；候选只留 `classifyVersion == .studio`；搜索词命中用显式 `searchKeywordMatches`（关键词命中，**不是同曲身份**）；不复制 `DiscoverRules.pick`/`SearchRanker` | G09 绿；G25 守；歌手上限 ≤2/不邻接只是 HB 候选池排序（`poolFilter`），不做身份判定 |
| **T7** | 播放事件由 `HeartbeatPlayRecorder` 订阅 `PlaybackControlling.updates()` 近似记录（开始/听了多久/是否播完），落 `Data/HeartbeatState.json`（单文件、上限 600）；**不改播放核心** | 换曲/曲终/退出时关闭事件；`completed = ended || position >= duration - 0.5`；坏文件→空+诊断不崩 |
| **T8** | 心动图标改 `sparkles`（避免与收藏心形混） | 只改 `PlaybackMode.symbolName` 一处；`PlaybackQueueTests` 补断言 |
| **T9** | 热榜理由名次=**官方原序名次**（`songs.firstIndex+1`，过滤前），与发现页一致 | `HeartbeatPick.chartRank`/`detail=String(rank)`；单测钉住「过滤掉前 N 行后仍用原始名次」 |
| **T10** | 设置心动组：滑杆 + 「不感兴趣 N 首」（歌曲数）+「恢复被减少推荐的歌」（0 首 disabled）+ 五通道说明；更新 M5 留的「不出现不感兴趣」断言 | `HeartbeatAdmin` 端口；`SettingsModel.heartbeatDislikedCount/restoreHeartbeatDislikes`；identifier `settings.heartbeat.dislikedCount/restore` |
| **T11** | 「即将播放」点播统一走 engine（置顶/移出 upcoming + `heartbeatAdvance`）；曲终/用户下一首/锁屏下一首全部经 `HeartbeatNextProviding`；失败/空→置提示+回退；`MoreMenu` 不感兴趣仅心动出现 | `PlaybackEngine.setHeartbeatNext`；`HeartbeatServing.playNowUpcoming`；观察 `.failed`/paused 置提示/重规划；不静默停、不无限转圈 |

## 0.3 S3 口径裁决（2026-12-18 老板拍板：调研推荐 A 全部）

> 来源：`work/m7-sleep-context.md` §5.2 D1–D12；老板 2026-12-18 选「按推荐 A 全部开工」。下面是落码唯一口径；与旧版行为有差异处以此为准。**本轮非真机段：U13/源可达性不联网、不真机探针，按旧源编码并登记未验。**

| # | 口径（A） | 落地约束（可执行） |
|---|---|---|
| **D1** | U13 音源许可/可达性本轮不核，按旧在线源实现；适配层隔离；真机段 D-S09 再核 | `moodist.mvze.net` 只在 `JZNetwork/Sleep/SleepSourceAdapter.swift`；`SleepCatalog` 只放相对 `path`；本轮不发任何真实源请求；U13/可达性进 §9.6 缺口与 FR-TRACE |
| **D2** | 沿用旧目录：下载 `Library/Application Support/SleepSounds`、缓存 `Library/Caches/SleepSounds`；下载目录排除 iCloud 备份 | 目录名同源 `SleepPolicies.downloadFolderName/cacheFolderName`，`LegacyLayout.sleepLibraryDir/sleepCacheDir` 登记；`SleepAssetFileLive` 用 `URL.applicationSupportDirectory`/`URL.cachesDirectory`；不写 `Documents/`，不污染音乐下载 |
| **D3** | 锁屏/Now Playing 纳入 owner 仲裁与路由 | `AudioSessionArbiter` 兼 `AudioSessionPort` + `RecognitionCaptureSessionPort` + `AudioOwnerArbitrating` + `AudioOwnerRouting`；Sleep 写「助眠模式/层名/整夜循环或定时中」；sleep owner 时远程只收 play/pause/toggle，忽略 next/prev/seek；music owner 恢复歌名；owner 切换先清旧锁屏再交给新 owner |
| **D4** | 发现页入口：侧栏必做 + 右上月亮入口都做 | 侧栏只有「助眠模式」一个入口，无任何占位；`discover.sidebar.button` 打开抽屉；`discover.sleep.button` 直接推助眠页；两入口都到 `screen.sleep` |
| **D5** | 内置组合保留旧 6 套；旧交互边界保留（入页不暂停音乐/失败不自动恢复音乐/重置保留定时/暂停时到点清定时不置 retained/定时后点一下恢复）；改进：淡出中开始/恢复/套组合/重置取消淡出，暂停不取消淡出（按绝对时间走完） | 6 套 built-in 按旧 mix/音量/caption；`SleepEngineTests` 全事件表钉住；面板文案与 `SleepCopy` 对齐 |
| **D6** | 缓存上限 200MB、单文件上限 200MB、自定义组合不设上限 | `SleepPolicies.cacheMaxBytes/maxAssetBytes`；cache LRU 只删 cache，downloads 永不自动淘汰；不新增无需求限制/文案 |
| **D7** | 「删除全部已下载」不二次确认（旧行为，菜单 destructive） | 菜单项 destructive；删除后 `之前已下载` 计数归零；不弹确认框 |
| **D8** | 「源不可达」真机取证本轮不做；离线真机 + 源失效 L/U 假件，登记缺口 | `SleepAssetStore` 用 fake transport 覆盖 4xx/5xx/超时/HTML/空/非音频；真机段只验离线/已下载；D-S08 说明缺口 |
| **D9** | 本片不改设置页 11 组（清理入口只在助眠页） | 不新增 `SettingKey`、不改 `SettingsModel`/`SettingsUITests` 语义；设置页既有 11 组断言保持 |
| **D10** | 新闸 **G26 助眠第二源** + **G27 音频 owner/NowPlaying**；同步检查 G24 R3 | G25 已被心动占用，故用 G26/G27；`run_all.py` 23 闸 + 23 考试；G24 R3 现状已允许 `JZAudio/**` 的 `AVAudioEngine`，落码后跑 G24 确认无需放宽；若误红先收窄规则（不放松到失效） |
| **D11** | 旧自定义组合不迁移（新存 `Data/SleepPresets.json`；不读 `sleep.customPresets.v1`） | 旧 key 在产品源码中完全禁止（G26 R5）；缺口登记；自定义组合真机持久化 D-S03 验证新文件 |
| **D12** | 循环先照旧双 `AVAudioFile` 交替；接缝由真机 D-S10 耳听，明显再升 `scheduleBuffer(.loops)` | `SleepMixerLive` 双文件交替；不在本轮改循环方案；D-S10 记未验 |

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

## 1.1 S2 心动退出判据（2026-12-17 定稿；口径见 §0.2，契约见 §8.3）

> 类型：**L** = JZCoreKit 单测（WSL/Linux 可跑）；**G** = 静态闸/考试；**U** = 模拟器 XCUITest（离线 Demo）；**D** = 真机（下一段，机主接手机）。基线 `min_tests` 按 S2 实测抬升；0 skip。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| **S2-1** | 第 4 模式：固定顺序/持久化（含**无队列改模式也落盘** R13）/图标 `sparkles`；每首推荐曲有理由且理由条可见、非空、来自 `HeartbeatCopy` | L：`PlaybackQueueTests` 回归 + `HeartbeatPoliciesTests.testModeOrderIconAndPersistenceValues` + `PlaybackEngineTests.testModePersistsWithoutQueue`；U：`HeartbeatUITests.testSwitchToHeartbeatShowsReasonAndMode`；D：杀进程重开仍心动（顶栏模式 + `Data/Settings.json` `playMode=heartbeat`）/连听 ≥3 首逐首理由；**锁屏副标题「心动模式」未实现（`NowPlayingItem` 无字段；非 FR 要求）→ 真机 h5 改验锁屏歌名/歌手切换 + gap + 事件，登记缺口** | HB-001、PLAY-002 |
| **S2-2** | 五路信号画像：下载/收藏/导入/搜索/播放五通道权重+软饱和（下载>收藏>导入>搜索>播放）+时间衰减半衰期（60/45/30/10/14 天）+播放质量 clamp+搜索转化 1.0/0.5；搜索词命中走 `IdentityEngine`/`TextFold`（不是第二套身份）；熟悉度滑杆 0/1/3/0.6 各听 6 首，新旧比例符合文案（第 1 首永远新）；import 通道纯逻辑 fixture + 生产只读 `Data/ImportedPlaylists.json` | L：`HeartbeatProfileTests`（权重顺序/五通道/半衰期/quality/search 转化/关键词命中/seen7d）、`HeartbeatMixTests`（wantsOld 图案/第 1 首新）、`HeartbeatEngineTests.testSixPicksAtSliderEndsMatchShare`；`HeartbeatSignalCollectorTests`（五路真实映射：收藏 `addedAt`/下载 `createdAt`/搜索日期/导入 `importedAt`/播放事件）；`LibraryStoreTests` 搜索日期兼容/清空；U：滑杆即时生效用例；D：滑杆两端各 6 首核对（导入通道真机缺口登记） | HB-002、SET-008、D-05 |
| **S2-3** | 理由取最强证据：优先级 下载>收藏>导入>搜索(≥0.12)>常听歌手(≥35)>种子(≥70)>探索；热榜理由=**官方原序名次**；无证据不出现对应理由；文案唯一表 | L：`HeartbeatRankTests`（优先级/阈值边界/不撒谎/热榜名次）、`HeartbeatCopyTests`（8 类文案/空 detail 回退/热榜官方名次）；U：理由条与 upcoming 理由；D：抽 10 首核对理由与真实历史（收藏/下载/搜索/常听/同风格/导入或登记缺口） | HB-003 |
| **S2-4** | 去重/惩罚/多样性：本会话已播/不感兴趣曲/已在队列硬排除；最近 2 首同歌手排除、最近 1 首 ×0.30、最近 20 首同歌手 ≥3 排除；seen7d ×0.15；不感兴趣歌手 ×0.15；标签断裂 ×0.55；MMR 22；**全部通道统一生效**；连听 6 首不重复、不连 3 首同歌手 | L：`HeartbeatRankTests`（各因子/MMR/窗口边界）、`HeartbeatEngineTests`（6 首不重复/不连 3 同歌手/惩罚覆盖旧爱+歌单+热榜+资料库）；D：连听 6 首 + 队列截图核对 | HB-004 |
| **S2-5** | 不感兴趣：播放页理由条、更多菜单（仅心动出现）、队列 upcoming ✕ 三处可点；点当前曲→立即换下一首；upcoming ✕→只移出 upcoming 不打断当前；歌手 ×0.15；设置显示「不感兴趣 N 首」（歌曲数）+ 一键恢复→0 首且按钮 disabled；持久化/坏文件恢复；重启保留 | L：`HeartbeatSignalStoreTests`（持久化/坏文件/计数按歌曲）、`HeartbeatEngineTests`（dislike/歌手降权/恢复/计数）、`HeartbeatPlaybackTests`（dislikeCurrent 走 provider）；U：`HeartbeatUITests`（三入口 + upcoming 行消失）、`SettingsUITests`（count/restore）；D：点 2 次不感兴趣→后续同类变少→恢复→计数 0→重启保留 | HB-005、PLAY-017、SET-008 |
| **S2-6** | 预取与接续：起播后延迟规划（`planDelay`）→ `ensureLookahead(2)` → 候选经 `StreamServing.resolve`（真链 `StreamEngine`/`MediaCache`）预取；正常路径曲终≤2s 接上；降级路径等 ≤10s→现场算→回列表顺序+提示；末尾不回绕；单曲重播+提示；离线/无源必提示不装死；**D-06 不升档** | L：`HeartbeatEngineTests`（起播后规划/预取/upcoming/短名单试流失败换下一个/无候选提示）、`HeartbeatPlaybackTests`（ended 消费 ready pick/等待有上限/现场算/回列表/末尾停/不 wrap）、`HeartbeatPlaybackTests`（只调 `StreamServing.resolve` 非 `QualityStreamServing`）；U：`testFallbackNoticeWhenPlanFails`；D：锁屏连听 6 首 gap 分析（正常 ≤2s、降级 ≤10s+提示）、断网已预取可接/无缓存提示 | HB-006、PLAY-007、D-06 |
| **S2-7** | 队列语义：只追加（旧前缀逐项不变）；upcoming 不占队列；上一首/队列弹层（已播+当前+「即将播放 · 心动模式」）可用；点 upcoming 播放=当前切到该曲；手动点歌 adoptSeed（旧队列保留、未播尾巴跳过、下一首仍推荐）；退出/重进（seed=当前曲）；到末尾不回到开头 | L：`PlaybackQueueTests.testAppendedSkipsDuplicates`、`HeartbeatPlaybackTests`（append-only/前缀不变/previous/manual tap/leave-reenter/末尾不 wrap）、`PlaybackReducerTests.testHeartbeatStopsAtEndInsteadOfWrapping` 回归；U：`HeartbeatUITests`（队列已播+即将播放/点 upcoming/上一首）；D：队列截图+末尾行为+手动点歌 | HB-007、PLAY-003/005 |
| **S2-8** | 冷启动：无收藏/下载/导入/搜索且已关闭播放事件 <3 → 先热歌榜（官方名次）；达到阈值后画像接管；热榜只经 `DiscoverRepository.loadChartSongs(force:false)` 复用当日缓存；热榜失败/离线→资料库/回退+提示、不造假热歌 | L：`HeartbeatEngineTests`（冷启动热榜/阈值接管/热榜唯一来源/离线回退/seed 不带偏）、`HeartbeatCopyTests`（官方名次）；U：`testColdStartShowsHotReason`；D：清数据→播 1 首→切心动→下一首理由「热歌榜第 N 名」→连听 3–5 首接管；离线无热榜提示 | HB-008 |
| **S2-9** | 新闸 **G25 心动第二源** + 考试（R1–R7，见 §8.5）；`run_all.py` 21 闸 + 21 考试；红色样本必红、绿色样本必绿、逃逸标记带理由 | `tools/gates/g25_heartbeat_second_source.py` + `_test.py`；`gates.txt` 含 G25 与 G25 考试 PASS；G25 变异演练（M1–M4 预期红） | NFR-ARCH-001/002/005 |
| **S2-10** | 相邻面回归：非心动模式/队列/播放页/设置/搜索/收藏/下载/识曲/发现不退化；通用预取**仅列表/随机**（`heartbeat`/`repeatOne` 不触发）；不新增身份/设置/收藏/下载/历史第二源；`Data/HeartbeatState.json` 唯一写者；`SettingsUITests` 占位断言按 M7 口径更新 | L：`PlaybackReducerTests`/`PlaybackQueueTests`/`PlaybackEngineTests`/`PrefetchRulesTests`（仅 repeatAll/shuffle）；G：G01/G02/G03/G05/G06/G09/G12/G15/G16/G17/G18/G19/G21/G22/G23/G24 全绿；U：既有 86 条 + 新增全绿 | 全 / PLAY-007 |
| **S2-11** | 断言只增不减、0 skip | `tools/dev/test_baseline.txt` 933 → S2 实测值（`verify.sh` 校验）；CI logic 0 skip | NFR-TEST-002 |
| **S2-12** | 模拟器 UI 全绿 + CI 四 job 全绿；新增 `HeartbeatUITests`；`SettingsUITests`/`PlayerUITests` 相邻断言更新；ipa 出包 | CI gates/logic/simulator/ipa；`build/v3-uitest.log`；IPA 取回 | HB-001~008 |
| **S2-13** | 真机前停止线：本机 verify 全绿 + commit/push + CI 四 job 全绿 + `v3-M7-S2-device-checklist.md`/`M7_HB_*.json`/`device_heartbeat_evidence.py`/`evidence_v3.py` S2 entry/`judge-v3.md` S2 段就绪 + 文档回填；**停在真机前叫机主接手机** | 计划 §8.7、checklist、`m7_s2_evidence_selftest.py`、`judge-s2-request.md` | NFR-ARCH-010 |
| **S2-14** | 真机（下一段）：切模式/理由/连听 6 首不重复不连 3 同歌手/锁屏 6 首 gap/降级/不感兴趣三入口+恢复/滑杆两端/冷启动/队列末尾/手动点歌/重启保留；证据包 `manifest.json` `device/heartbeat` checks 全 true + `judge-s2.md` PASS | `evidence/v3-M7/`、`judge-s2.md` | HB-001~008 |

## 1.2 S3 助眠退出判据（2026-12-18 定稿；口径见 §0.3，契约/文件归属见 §9）

> 类型：**L** = JZCoreKit 单测（WSL/Linux 可跑）；**G** = 静态闸/考试；**U** = 模拟器 XCUITest（离线 Demo）；**D** = 真机（下一段，机主接手机；本轮不做）。基线 `min_tests` 按 S3 实测抬升；0 skip。

| # | 判据 | 判据实现 | FR |
|---|---|---|---|
| **S3-1** | 入口与外壳：发现页 `discover.sidebar.button` 开抽屉；侧栏只有「助眠模式」一个入口且无任何占位文案；`discover.sleep.button`（月亮）也进助眠；`screen.sleep` 可见 8 分类/声音卡；返回回发现；5 Tab 可达；助眠页隐藏 `MiniPlayerBar`，离开恢复 | `SleepCatalogTests`；U `SleepUITests.testSidebarAndMoonEntryOpenSleepWithoutPlaceholder`、`testMiniPlayerHiddenOnSleepAndRestored`；G26 R4；G22/G12/G15 回归；D-S01 | SLEEP-001；APP-010 |
| **S3-2** | 内容完整（功能不丢）：84 音源/8 分类、数量 12/8/16/16/16/6/7/3、81 mp3 + 3 wav、id 唯一、path 形状/扩展名一致；内置 6 套组合（含旧 mix/音量/caption）；**不打包音频资源** | `SleepCatalogTests`（`testCatalogHas84SoundsAcross8CategoriesInOldOrder` / `testCategoryCountsMatchLegacyCatalog` / `testAllSoundIDsUniqueURLSafeAndExtensionMatchesPath` / `testBuiltInPresetsAreSixValidMixes`）；G26 R1/R2/R7；D-S01/D-S09 | SLEEP-002/003；A.2 1–8/16 |
| **S3-3** | 多层混音与单层音量：默认 0.70、clamp、trim=1/√n、0.5s 层包络；3 层同开 → 底栏「正在播放（3）」+ 摘要 + 3 卡选中；单层滑杆只改该层（未开层也可先调）；关 1 层 → 计数减 1 且其余继续；全关 → 底栏消失/释放 owner/清锁屏；准备失败/取消/热层重启/中断/拔耳机 | `SleepPoliciesTests`、`SleepRulesTests`、`SleepEngineTests`（toggle/level/envelope/failure/hot/cancel/interruption）；U `testThreeLayersMixBarAndPerLayerVolume`；D-S02 | SLEEP-002；A.2 6/7/15/16 |
| **S3-4** | 搭配组合：内置一键出层+音量（定时后套同层组合能出声）；存自定义（trim/空名→我的组合/空 mix 拒绝/同名覆盖置顶/新项在前）；应用/删除；`Data/SleepPresets.json` 原子写+`.bak` 恢复；杀进程重开仍在；内置不落盘 | `SleepPresetRulesTests`、`SleepPresetStoreTests`、`SleepEngineTests`；U `testBuiltInPresetApplyCustomSaveDelete`、`testCustomPresetPersistsAcrossRelaunch`；G21/G03/G26 R5；D-S03 | SLEEP-003；A.2 2/3/4 |
| **S3-5** | 定时与 30s 淡出：15/30/60/90 + 自定义 1–720（clamp/非法不静默）+ 关闭；未播放/暂停也可设；到点先 30s 线性淡出再停；停后「已停止 · N 层保留」，点一下恢复；暂停时到点清定时不置 retained；暂停中淡出按绝对时间走完并 retained；新定时替换旧；重置保留定时；淡出中开始/恢复/套组合/重置取消淡出；后台超时 `reconcile`（>30s 直接停，<30s 按 elapsed 接续）；侧栏/离开页面不影响定时 | `SleepRulesTests`（`testFadePlannerStartsAtOneEndsAtZeroLinearly` 等）、`SleepEngineTests`（timer/fade/pause/reset/reconcile）；U `testTimerDialogChoicesCustomValidationAndCancel`；D-S04 | SLEEP-004；A.2 12/13/14/15/16 |
| **S3-6** | 下载/缓存/离线：下载整类（逐条、单条失败继续）/单条；清缓存只清 cache、删全部只删 downloads；占用显示 `已下载 N 个 · 本地 X · 缓存 Y`；下载 > 缓存 > 在线；缓存 200MB LRU、downloads 不淘汰；真实扩展名落盘（wav 三条可播）；离线未下载明确提示且不发请求、已下载/已缓存离线可播；下载/取流失败持续可见可重试；不污染音乐下载页/记录 | `SleepAssetRulesTests`、`SleepAssetStoreTests`、`SleepEngineTests`；U `testDownloadCategoryCacheUsageAndRemoveAll`、`testSingleDownloadDeleteInSheet`、`testOfflineUndownloadedNoticeAndDownloadedStillPlays`；G26 R3/R6；D-S05 | SLEEP-005/008；A.2 8/9/10/11 |
| **S3-7** | 三 owner 互斥与锁屏路由：`AudioSessionArbiter` 唯一 owner；任意时刻 ≤1 owner；music↔sleep、recognize↔music/sleep 切换：先切 owner/清旧锁屏→回调旧 owner yielder→激活新会话，切换途中不 `deactivate`；旧 owner 迟到 release 无效；重复 acquire 幂等、yielder 恰好一次；入页不 acquire；首层准备失败不自动恢复音乐；PlaybackEngine `.load`/`.play` acquire、`.stopAudio` release；锁屏：sleep 写「助眠模式」/层名/整夜循环或定时中；music 恢复写歌名；sleep owner 时远程 play/pause/toggle 控助眠，next/prev/seek 不触发音乐 | `AudioSessionArbiterTests`、`NowPlayingRoutingTests`、`SleepEngineTests`、`PlaybackEngineTests`（`testPlayAcquiresSession`/`testStopReleasesSession` 等）；U `testSleepPausesMusicAndMusicStopsSleep`；G27；D-S06 | SLEEP-006/007；PLAY-009/014；REC-002 |
| **S3-8** | 状态保留：离开页面/切 Tab 引擎状态不变、声音继续；暂停保留层/音量/定时，回来可继续；定时后 retained 离开/回来仍在，点一下恢复；重置清层 + 84 音量回 0.7 + 定时保留；不要求杀进程恢复混音；后台/锁屏由 D 验 | `SleepEngineTests`（pause/resume/yield/retained/reset/no page events）；U `testLeaveReturnRetainsMixAndPauseResume`；G26/G27；D-S07 | SLEEP-007 |
| **S3-9** | 错误文案与不静默：离线/源失效/启动失败/下载失败/组合写盘失败全部走 `FailureCopy`；不暴露 HTTP 码/`localizedDescription`；notice 持续可见直到关闭或重试成功（不 4s 自动消失）；重试成功可清除；`SleepCopy` 非错误文案无 G15 禁用词；下载部分失败不冒充全成功 | `FailureCopyTests`（助眠新增）、`SleepCopyTests`、`SleepEngineTests`（offline/source/download/notice）、`SleepAssetStoreTests`；G15；U `testSourceFailureAndDownloadFailureNotice`；D-S08 | SLEEP-008；NFR-MULTI-007 |
| **S3-10** | 新闸 G26「助眠第二源/占位/源隔离/资产落点/Demo」+ G27「音频 owner/NowPlaying」带考试；G24 回归；`run_all.py` **23 闸 + 23 考试**；G26/G27 变异演练 M1–M4 预期红 | `tools/gates/g26_sleep_second_source.py` + `_test.py`、`g27_audio_owner.py` + `_test.py`、`run_all.py`、`README.md`；`evidence/v3-M7/g26-g27-sleep-drill.log`（或分两个）；G24 保持绿 | NFR-ARCH-001/002/005 |
| **S3-11** | 相邻面回归与基线：既有 1093 条 L 保持绿并只增不减（0 skip）；既有 95 条 UI + 新增 Sleep UI 0 失败 0 skip；Playback/Player/Recognize/Discover/Settings 不退化；G01–G25 全绿；pbxproj 通过；CI 四 job 全绿 | `bash tools/dev/verify.sh`；`test_baseline.txt`；CI run；UI 日志 | 全 / NFR-TEST-002 |
| **S3-12** | 真机前停止线：本机 verify 全绿 + commit/push + CI 四 job 全绿 + `v3-M7-S3-device-checklist.md`/`M7_SLEEP_*.json`/`device_sleep_evidence.py`/`evidence_v3.py` S3 entry/`judge-v3.md` S3 段/`m7_s3_evidence_selftest.py` 就绪 + 文档回填；**停在真机前叫机主接手机** | §9.7、checklist、selftest、judge 请求 | NFR-ARCH-010 |
| **S3-13** | 真机（2026-12-19 已完成，见 checklist §8）：D-S01 入口 / D-S02 三层混音耳听 / D-S03 组合杀进程 / D-S04 1 分钟 30s 淡出（含锁屏） / D-S05 整类下载+飞行模式+文件 / D-S06 双向互斥+锁屏 / D-S07 离页后台暂停保留 / D-S08 离线+源失效缺口 / D-S09 U13 源可达性/许可 / D-S10 接缝长播 / D-S11 相邻回归；`manifest.json` `device/sleep` checks 全 true + `judge-s3.md` PASS | `evidence/v3-M7/`、`judge-s3.md` | SLEEP-001~008；U13 |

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

## 8 S2 心动施工定稿（2026-12-17 开工；口径 §0.2 / 判据 §1.1）

> 老板 2026-12-17 指示：**先做全部不需要真机的部分，到真机前停下叫机主接手机**。本段目标 = 判据先红 → 落码 → 闸/单测/UI → 本机 verify 全绿 → CI 四 job 全绿 → 真机清单/场景/证据工具/裁判模板就绪（§8.7 停止线）；真机轮次/证据包/裁判在下一段。

### 8.1 契约（先落；`JZCore/Heartbeat.swift`、`Policies/HeartbeatPolicies.swift`、`Policies/HeartbeatCopy.swift`、`JZDomain/Heartbeat/HeartbeatPorts.swift` 已由 lead 冻结）

- **JZCore 纯逻辑**（无 I/O、无 `Date()` 默认值、无 `try?`）：
  - `Heartbeat.swift`：`HeartbeatPlayEvent`/`DatedTrack`/`DatedKeyword`/`HeartbeatImportSignal`/`HeartbeatSignals`/`HeartbeatSearchHint`/`HeartbeatProfile`/`RecommendationReason`(8)/`HeartbeatChannel`(5)/`HeartbeatScored`/`HeartbeatPick`(=`HeartbeatRecommendation`)/`HeartbeatHotEntry`/`HeartbeatRankContext`/`HeartbeatSnapshot`/`HeartbeatNextReason`
  - `HeartbeatProfileRules.swift`：`buildProfile(_:)`、`decay`、`playQuality`、`searchQuality`、`features`、`tags`、`languageTag`、`primarySinger`、`cosine`、`searchKeywordMatches`、`bestSearchHint`、`isPlayableCandidate`、`stalenessBonus`
  - `HeartbeatRankRules.swift`：`HeartbeatRanker.score/penalty/diversify/reason/poolFilter/hotPool`、`HeartbeatMix.wantsOld/oldShareSchedule`、`HeartbeatColdStart.isColdStart`
  - `HeartbeatPolicies.swift`：全部数字 + `HeartbeatTiming.standard/.demo`；`HeartbeatCopy.swift`：全部理由/提示/降级/菜单/设置/队列文案
- **JZDomain**：
  - `Heartbeat/HeartbeatSignalStore.swift`（actor，`Data/HeartbeatState.json` 唯一写者：events≤600 + dislikedSongs + dislikedArtists）
  - `Heartbeat/HeartbeatSignalCollector.swift`（五路真实信号；搜索日期来自 `LibraryStore.searchHistoryEntries()`；导入经 `ImportedPlaylistSnapshotReader` 只读 `Data/ImportedPlaylists.json`）
  - `Heartbeat/HeartbeatPlayRecorder.swift`（订阅 `PlaybackControlling.updates()` 近似记录事件，T7）
  - `Heartbeat/HeartbeatEngine*.swift`（`HeartbeatEngine: HeartbeatServing, HeartbeatAdmin, HeartbeatNextProviding`；`start()` 读 store+初始 state+订阅 updates；规划/召回/候选梯子/试流/upcoming/降级/提示/计数；诊断只写 `heartbeat.*`）
  - `Stream/HeartbeatStreamResolver.swift`（`PlaybackTarget(` 唯一桥；只调 `StreamServing.resolve(..., intent: .heartbeat, before:)`；不升档）
  - `Playback/PlaybackEngine.swift`：`setHeartbeatNext`；`.command(.next)` 与 `.ended` 在心动模式先问 provider；无 provider/nil → 原逻辑；`persistSnapshot` 先同步 `.playMode`（无队列也落盘 R13）
  - `Library/LibraryStore.swift` + `LibraryModels.swift`：搜索历史带日期（`SearchHistoryEntry(keyword, recordedAt)`；载荷兼容旧 `[String]` 回填；`searchHistory()` 仍 `[String]`；`recordSearch` 写 now；`clearSearchHistory` 清空；`searchHistoryEntries()` 供信号）
- **JZCore 播放契约**：`PlaybackEvent.heartbeatAdvance(DisplayedTrack)`；`PlaybackMode.heartbeat.symbolName = "sparkles"`；reducer 处理 `.heartbeatAdvance`（append 去重 + 跳新尾 + `start(intent:.heartbeat)`，不改 `itemEnded` 末尾分支）；`PrefetchRules.shouldPrefetch(remaining:index:queueCount:mode:)` 仅 `.repeatAll/.shuffle`；`QueueStarter.append` 删除
- **Features**：`PlayerModel` 注入 `heartbeat: (any HeartbeatServing)?`（默认 nil 兼容旧测试）；`PlayerScreen` 顶栏下 `HeartbeatStrip`；`MoreMenu` 仅心动出现 `sheet.more.dislike`；`QueueSheet` 「即将播放 · 心动模式」段；`SettingsModel` 注入 `heartbeat: (any HeartbeatAdmin)?` + 计数/恢复；`SettingsHeartbeatSection` 计数行+恢复按钮+五通道说明；`FeatureFactory` 签名加可选 `heartbeat`；`DemoHeartbeat` 只换外部端口、跑真实引擎
- **App**：`AppContainer+Heartbeat.swift`（装配 + `startHeartbeatTasks`：`playback.setHeartbeatNext(heartbeat)`、`recorder.start()`、`heartbeat.start()`）；`JZMusicApp` `.task` 在 downloads 之后调用；`AppContainer` 新增存储属性；Demo timing 仅 `JZ_HEARTBEAT_FAST=1`

### 8.2 文件归属（并行写盘不重叠；共享文件单写）

| 线 | 写盘范围 | 交付 |
|---|---|---|
| **lead** | `JZCore/Heartbeat.swift`、`Policies/HeartbeatPolicies.swift`、`Policies/HeartbeatCopy.swift`、`JZDomain/Heartbeat/HeartbeatPorts.swift`、`project.pbxproj`、`test_baseline.txt`、`docs/dev/v3-M7-plan.md`、`docs/requirements/FR-TRACE.md`、`docs/design/.../iOS重写-架构设计.md`、集成/CI/提交 | 契约、基线、文档、集成、CI、真机/证据/裁判收尾 |
| **hb-core** | `JZCore/HeartbeatProfileRules.swift`、`JZCore/HeartbeatRankRules.swift`、`Tests/JZCoreTests/HeartbeatProfileTests.swift`、`HeartbeatRankTests.swift`、`HeartbeatMixTests.swift`、`HeartbeatCopyTests.swift`、`HeartbeatPoliciesTests.swift` | 纯逻辑 + 单测（先红后绿） |
| **hb-playback** | `JZCore/Playback.swift`、`PlaybackReducer.swift`、`PlaybackRules.swift`、`JZDomain/Playback/PlaybackEngine.swift`、`QueueStarter.swift`、`JZDomain/Stream/HeartbeatStreamResolver.swift`、`Tests/JZCoreTests/Playback*Tests.swift`、`Tests/JZDomainTests/Playback*Tests.swift`、`Tests/JZDomainTests/PlaybackFakes.swift` | 事件/reducer/预取收口/provider/mode 落盘/桥 + 测试 |
| **hb-domain** | `JZDomain/Heartbeat/**`（除 `HeartbeatPorts.swift`）、`JZDomain/Library/LibraryStore.swift` + `LibraryModels.swift`（搜索日期）、`Tests/JZDomainTests/Heartbeat*Tests.swift`、`LibraryStoreTests.swift`、`LibraryDataAdminTests.swift`、`HeartbeatFakes.swift` | 引擎/信号存储/采集/播放事件/搜索日期 + 测试 |
| **hb-ui** | `JZFeatures/Player/**`、`JZFeatures/Settings/**`、`JZFeatures/FeatureFactory.swift`、`App/AppContainer.swift`、`App/AppContainer+Heartbeat.swift`、`App/DemoHeartbeat.swift`、`App/JZMusicApp.swift`、`UITests/HeartbeatUITests.swift`、`UITests/SettingsUITests.swift` | 播放页/设置/队列/更多菜单/Demo/App 接线/UI 用例 |
| **hb-gate** | `tools/gates/g25_heartbeat_second_source.py`、`g25_heartbeat_second_source_test.py`、`run_all.py`、`README.md` | G25 + 考试 + 注册 |
| **hb-evidence** | `docs/dev/v3-M7-S2-device-checklist.md`、`tools/dev/device_heartbeat_evidence.py`、`tools/dev/scenarios/mtc/M7_HB_*.json`、`tools/dev/evidence_v3.py`（S2 entry）、`tools/dev/judge-v3.md`（S2 段）、`tools/dev/m7_s2_evidence_selftest.py` | 真机清单/场景/取证工具/裁判模板 |

**共享文件纪律**：`AppContainer.swift`/`JZMusicApp.swift`/`FeatureFactory.swift` 只 hb-ui 写；`Playback*.swift` 只 hb-playback 写；`JZDomain/Heartbeat/**` 只 hb-domain 写；`tools/gates/**` 只 hb-gate 写；`evidence_v3.py`/`judge-v3.md` 只 hb-evidence 写；`project.pbxproj`/`test_baseline.txt`/`docs/dev/v3-M7-plan.md`/`FR-TRACE.md`/架构文档只 lead 写。契约四文件冻结，改动先找 lead。

### 8.3 标识 / 文案 / 诊断 / Demo 开关（UI、场景、证据共用）

- **UI identifier**：`player.heartbeat.strip`（理由条容器）、`player.heartbeat.reason`（当前理由/规划中/默认文案）、`player.heartbeat.notice`（降级/失败提示；仅非空时渲染）、`player.heartbeat.dislike`（当前曲不感兴趣）、`player.heartbeat.planning`（规划中 ProgressView，可省）；`sheet.more.dislike`；`sheet.queue.upcoming`（段标题）、`sheet.queue.upcoming.row.N`、`sheet.queue.upcoming.play.N`、`sheet.queue.upcoming.dislike.N`；`settings.heartbeat.dislikedCount`、`settings.heartbeat.restore`；既有 `settings.heartbeat.slider`/`settings.heartbeat.familiarity`/`settings.heartbeat.note` 保留。
- **文案唯一来源**：`HeartbeatCopy`（理由 8 类/`planning`/`stripDefault`/降级 4 条/`dislike`/队列段/设置组/`settingsNote`）；UI 不写理由/降级字面量（G25 R3），错误词不写（G15）。
- **诊断（只写，不参与判断，G10）**：`heartbeat.pick:channel=<c>,reason=<r>,score=<s>,track=<id>`、`heartbeat.plan:start|done|empty`、`heartbeat.prefetch:ok|failed`、`heartbeat.fallback:list|end|replay|none`、`heartbeat.dislike:track=<id>`、`heartbeat.restore:count=<n>`、`heartbeat.coldstart:on|off`、`heartbeat.mode:on|off`。
- **Demo 开关（仅 DEBUG + `JZ_DEMO=1`）**：`JZ_HEARTBEAT_SIGNALS=seeded|cold`（默认 seeded）、`JZ_HEARTBEAT_PLAN=ok|fail|slow`（默认 ok）、`JZ_HEARTBEAT_FAST=1`（用 `HeartbeatTiming.demo`）、`JZ_HEARTBEAT_RESET=1`（UI 用例启动复位：经真实端口清不感兴趣 + 播放模式回列表循环，避免同模拟器跨用例残留）；`DemoHeartbeatSignals`/`DemoHeartbeatSearch` 只替换外部端口，推荐/队列/播放仍走真实 `HeartbeatEngine`+`PlaybackEngine`+`PlayerModel`。产品/Release 不认这些开关（仅 `#if DEBUG` + demo）。
- **seeded fixture 约定**（UI 断言用；Demo 文件为准）：当前 Demo 队列 3 首（`晴天/稻香/七里香`，周杰伦）；候选池 `Demo 心动 001..030`（歌手 `Demo 歌手 ((N-1)%6+1)`，id `demo-hb-N`，时长 200s；`DemoHeartbeatSearch` 对任何查询返回同一固定序 `001..030`）。**信号与候选共用 TrackID**（否则下载/收藏理由只会在第 3 首旧爱位出现）：下载 `Demo 心动 001`（歌手1，now-1d）；收藏 `Demo 心动 002`（歌手2，now-0.5d）、`003`（歌手3，now-10d）、`004`（歌手4，now-20d）；导入 1 歌单「Demo 歌单」含 `Demo 心动 005/006`（歌手5/6，now-5d）；搜索 2 词「心动」（now-1d）、「歌手」（now-2d）；播放事件 4 条 `Demo 播放 001..004`（歌手2..5，now-1..4d，listened 200s/completed）。预期：第 1 首 = `Demo 心动 001`，理由「你下载过 Demo 歌手 1 的歌」；第 2 首 = `Demo 心动 002`，理由「你收藏过 Demo 歌手 2」；第 3 首（wantOld）= `Demo 心动 003`（oldLove，收藏理由）。`cold`：信号全空 → 热榜 `Demo 热歌 001`，理由「热歌榜第 1 名」（当前曲 晴天 不在热榜）。`JZ_HEARTBEAT_PLAN=fail`：信号空 + 搜索空 + 热榜返回 failure → 规划失败走回退（队列有下一项 → `HeartbeatCopy.fallbackListOrder` + 播下一首；末尾 → `fallbackAtEnd` + 停）。UI 用例可断言首条下载理由、next 后理由变收藏、cold 热榜第 1 名；若实现与 fixture 有出入以实际为准并同步本表。
- **诊断/证据判定**：真机清单将用 OCR 抓 `player.heartbeat.reason`/`notice` 文案与设置计数；`heartbeat.pick` 诊断供交叉核对（写-only）。

### 8.4 新闸 G25「心动第二源」（与 rec-gate 对齐；`run_all.py` 21 闸 + 21 考试）

- **范围**：`ios-v3/Packages/*/Sources/**/*.swift` + `ios-v3/App/**/*.swift`（Tests/UITests 不扫；去注释/去字符串判代码；文案类读字符串字面量）。
- **R1 第二引擎/第二存储**：`HeartbeatEngine(` / `HeartbeatSignalStore(` / `HeartbeatSignalCollector(` / `HeartbeatProfileRules.buildProfile(` / `HeartbeatRanker.` / `HeartbeatMix.` 只许出现在 `JZCore/Heartbeat*`、`JZCore/Policies/Heartbeat*`、`JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift`、`App/**`（组合根）；出圈红。
- **R2 Feature 不读信号/不自算**：`JZFeatures/Player/**`、`JZFeatures/Settings/**` 禁 `HeartbeatEngine(`/`HeartbeatSignalStore(`/`HeartbeatSignalCollector(`/`HeartbeatProfileRules.`/`HeartbeatRanker.`/`HeartbeatMix.`/`HeartbeatColdStart.`/`SearchServing`/`SearchEngine`/`DiscoverRepository`/`DownloadServing`/`LibraryStore`；只许 `HeartbeatServing`/`HeartbeatAdmin`/`HeartbeatSnapshot`/`HeartbeatPick`/`HeartbeatCopy`/`SettingsStore`/`LibraryDataAdmin` 等。
- **R3 理由/提示/降级/设置文案只在 JZCore**：`JZFeatures/Player/**`、`JZFeatures/Settings/**`、`JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift` 的字符串字面量不得含：`你下载过`、`你收藏过`、`来自你导入的`、`搜过「`、`因为你常听`、`你常听的歌手`、`和《`、`同风格`、`为你探索`、`热歌榜第`、`大家都在听`、`暂无新歌`、`正在按你的口味`、`已停在最后一首`、`选不出下一首`、`已减少《`、`恢复被减少`、`向左更多没听过`；文案只许引用 `HeartbeatCopy.*`/`FailureCopy.*`。
- **R4 无第二存储/缓存**：HB 相关文件（`JZCore/Heartbeat*`、`JZCore/Policies/Heartbeat*`、`JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift`、`JZFeatures/Player/**`、`JZFeatures/Settings/**`）禁 `UserDefaults`/`@AppStorage`/`heartbeat_disliked`/`heartbeat_events`/`Caches/Heartbeat`/`hb_` 缓存前缀；字符串 `Data/HeartbeatState.json` 只许 `JZCore/Policies/HeartbeatPolicies.swift` 与 `JZDomain/Heartbeat/HeartbeatSignalStore.swift`。
- **R5 取流/落盘/升档**：`JZDomain/Heartbeat/**` + `JZDomain/Stream/HeartbeatStreamResolver.swift` 禁 `URLSession`/`FileManager`/`MediaCache`/`cache.store`/`QualityStreamServing`/`resolve(quality`/`DownloadEngine`/`DownloadResolver`/`AVAudio`；候选只经 `HeartbeatStreamResolving`→`StreamServing.resolve`；不新建 `Caches/Heartbeat`。
- **R6 纯逻辑/不睡**：`JZCore/Heartbeat*.swift` 禁 `Date()`（无参数构造）、`Task.sleep`、`URLSession`、`FileManager`、`JSONFileStore`；`JZDomain/Heartbeat/**` 禁 `Task.sleep`（等待用 `ContinuousClock().sleep(until:)`/Deadline）；`JZDomain/Heartbeat/**` 禁 `try?` 与空 `catch`（与 G03 一致，引擎/存储不得吞错；G03 已兜，G25 补 `Catch` 只在 `Heartbeat` 范围语义同 G03）。
- **R7 队列入口**：`JZDomain/Heartbeat/**` 禁 `.startQueue(`/`QueueFactory.`/`PlayQueue(`/`QueueStarter`（只许 `PlaybackEvent.heartbeatAdvance` 经 `PlaybackControlling.send`）；`JZFeatures` 不直接 `send(.heartbeatAdvance`（走 `HeartbeatServing`/`PlayerModel`）。
- **R8 Demo 隔离**：产品包 `Sources/**` 禁 `DemoHeartbeat`/`JZ_HEARTBEAT_`（App/UITests/Tests 允许；`#if DEBUG` 也不放行产品层）。
- **逃逸**：`// gate-g25-ok` 同行 + 非空理由；其它闸标记不放行。**考试**：每规则红样本/绿样本/逃逸样本/环境断言；README 规则与限制作实。真实仓库必须 0 命中（误报走「收窄规则/结构解」，不放宽到失效）。**变异演练**（本机 WSL，不进 CI）：M1 去掉 `penalty` 全通道（HeatbeatRankTests 红）/ M2 Player 自己调 `SearchServing`（G25 R2 红）/ M3 引擎写 `UserDefaults`（R4 红）/ M4 产品包混入 `DemoHeartbeat`（R8 红）→ 预期红日志 `evidence/v3-M7/g25-heartbeat-drill.log`。

### 8.5 相邻面与既有测试要改的地方（明示，不算放松）

- `SettingsUITests` 95-96 行「不应出现不感兴趣」→ 改为断言 `settings.heartbeat.dislikedCount` 存在且默认「0 首」、`settings.heartbeat.restore` 存在且 disabled；新增计数/恢复/滑杆两端用例（或独立 `testHeartbeatFamiliaritySliderAndDislikeCount`）。
- `PlaybackQueueTests.testModeCycleFollowsFixedOrder` 保留；新增图标断言；`PlaybackReducerTests` 新增 prefetch 模式用例；既有 `testPrefetchTriggersInsideTwentyToThirtySecondsWindow` 用 `.repeatAll` helper 保持绿（`playing()` 默认 `.repeatAll`）。
- `PlaybackEngineTests` 既有用例补 `setHeartbeatNext` 默认 nil 行为不变；新增无队列改模式落盘（R13）。
- `PlayerModel` 现有 `hasNext` 心动分支改为 `index+1 < count || !upcoming.isEmpty || isPlanning`；`PlayerUITests` 既有 5 条按默认模式（listLoop）路径不变。
- `LibraryStoreTests` 搜索历史既有断言（20/去重/清空/重载）保持；新增日期兼容/回填/清空用例；`MigrationEngineTests` 写 `[String]` 仍可读（兼容）。
- `SettingsModel` 既有构造/测试补 `heartbeat` 可选；`FeatureFactory` 默认参数保持旧调用可编译。
- G01：新增数字全部进 `HeartbeatPolicies`/`HeartbeatTiming`；Demo 延迟用 `HeartbeatTiming.demo`；`// gate-g01-ok` 只留真正演示数据。
- G06：`HeartbeatEngine` 拆扩展文件（每个类型/扩展 ≤400 行、文件 ≤600）；`AppContainer` 新装配进 `AppContainer+Heartbeat.swift`；`PlayerModel`/`SettingsModel` 留在 400 行内。

### 8.6 诚实缺口（S2 开工登记；真机后回填）

1. **导入歌单通道真机**：IMP 未落地；生产只读 `Data/ImportedPlaylists.json`（迁移才会写）；真机无法造真实导入信号 → 第五通道由单测 fixture + UI demo 证明，真机核对导入理由登记缺口（M9/IMP 后补）。
2. **旧心动数据迁移**：旧 `heartbeat_events.json`/`UserDefaults` dislikes/`favorite_dates`/`search_dates` 不在 `LegacyLayout`；M9 迁移对齐（不写第二份旧文件读取）。旧用户升级后口味/搜索日期从零开始。
3. **搜索历史日期回填**：旧 `[String]` 按列表序回填（最新=now，每旧一项 -1.5 天，封顶 30 天）；不是真实日期，旧数据衰减为近似。
4. **播放事件近似**：`completed` 由 position/duration 近似（≥98% 或距尾 ≤0.5s），非系统精确 ended；T7 口径。
5. **首曲理由**：手点/种子曲（非推荐）不造假理由；strip 显示规划中/模式名；推荐曲才有理由。
6. **曲终接续 gap**：`StreamEngine` 的整首缓存是 fire-and-forget；正常路径 ≤2s 需真机录屏量；若缓存未落盘则重解析可能 >2s（按 T2 记为降级或登记）。
7. **`SettingsUITests` 占位断言更新**：属范围推进（M7 补计数/恢复），不是放松。
8. **`Info.plist` 识曲文案冲突、r6a `\u0026` 转义**：S1 遗留，不属 S2；不在此片改。
9. **锁屏副标题「心动模式」未实现**（2026-12-17 发现）：`NowPlayingItem` 只有 title/artist/album/duration/position/isPlaying/artworkURL，`NowPlayingSystem` 不写副标题；FR-HB-001/FR-PLAY-009 均未要求锁屏显示模式名。**本轮不改 M3 共享契约**；真机 h5 改验「锁屏歌名/歌手随 6 首切换 + 音频 gap + 已关闭事件 + 重开顶栏=心动模式 + `Settings.playMode=heartbeat`」，缺口登记。
10. **真机轮次/证据包/独立裁判**：下一段（机主接手机）。

### 8.7 真机前停止线（本轮终点；到点停下叫机主接手机）——**2026-12-18 02:20 已达成**

1. ✅ S2 代码/测试/闸落地（判据先红后绿）：`fa0d47c8`（S2 全链）→ `9ee0b97e`（CI #69 recorder 竞态修复）→ `0ce2b1c2`（仅 workflow 截图导出，**被验代码**）；工作区 S2 范围干净、已 push；
2. ✅ `bash tools/dev/verify.sh` 全绿：**21 闸 + 21 考试** + `swift test` **1093 / 0**（基线 933→1093，0 skip）+ pbxproj 114 对象/3 target；`evidence/v3-M7/{local-verify,gates,swift-test}.txt` 于被验 commit 后重生成；
3. ✅ CI **#71**（`0ce2b1c2`，id `50103250900`）四 job 全绿：gates / logic（1093/0）/ simulator（**UI 95 tests / 0 failures / 0 skipped / TEST SUCCEEDED**，4686s；`HeartbeatUITests` 8 + `SettingsUITests` 11；16 张 `heartbeat/` 截图）/ ipa（`JZ-Music-v2.5.0-0ce2b1c-r71-ios-unsigned.ipa` 4,511,112 B）；
4. ✅ 真机准备就绪：`docs/dev/v3-M7-S2-device-checklist.md` v1.0、23 个 `M7_HB_*.json`（385 check id）、`device_heartbeat_evidence.py`（selftest 29 PASS）+ `evidence_v3.py` `device/heartbeat`（56 checks）+ `m7_s2_evidence_selftest.py`（62 PASS）、`judge-v3.md` S2 段、`judge-s2-request.md`（真机前定稿）；
5. ✅ 文档回填：计划状态/§8、FR-TRACE M7-S2 段（8 行状态已回填 CI #71）、架构 §4.14/§5.11/§6.2、`S2-EVIDENCE-INDEX.md`、`manifest-pre-device-0ce2b1c2.json`（7 criteria 全 ok / ci ok）；证据提交 `d140e83d`、`911e5bf4`、`503078be`；
6. ✅ 已停下向老板报告（02:20）：CI run 号/本机判据/清单入口/需要机主做什么/未验项；**等机主接手机**。

**真机段入口（下一段）**：被验 `0ce2b1c2`；按 `v3-M7-S2-device-checklist.md` §1 顺序 `pre → h7_cold → prep(p1..p6) → h4/b → h4/a → h1(+relaunch) → h2 → h3(+restart/restore/restart2) → h5 → h6 → h8 → cleanup → post` → `evidence_v3.py --code-sha 0ce2b1c2 --device-slices heartbeat`（8 条 criteria）→ 填 `judge-s2-request.md`/索引 → 独立裁判 `judge-s2.md`；预算 ≤120 外部请求轮次；机主手动 4 类见 checklist §0.3（h5 锁屏录屏 ~22–28min、h6 飞行录屏 ~4–5min、清数据确认、prep 可选协助）。

### 8.8 关键锚点（旧版只读）
- `ios/JZMusicHelper/Services/HeartbeatRules.swift`（571 行：参数/画像/打分/惩罚/MMR/理由/文案）；`HeartbeatEngine.swift`（859 行：召回/候选梯子/预取/降级/事件/不感兴趣）；`PlaybackRules.swift`（预取仅列表/随机）；`AudioPlayer.swift`（`heartbeatStartIndex`/`takeNext`/`planAndPlayHeartbeat`/`fallbackFromQueue`/`dislikeCurrentSong`）；`NowPlayingView.swift`（理由条/菜单/队列即将播放）；`SettingsView.swift`（滑杆/计数/恢复）。
- 调研口径：`work/m7-hb-context.md` §2.2–2.15、§3、§4.2–4.12、§5.3。


## 9 S3 助眠施工定稿（2026-12-18 开工；口径 §0.3 / 判据 §1.2）

> 老板 2026-12-18 指示：继续 S3，**需要手机实测的先不做**；并按调研推荐 A 全部开工（§0.3）。本段目标 = 判据先红 → 落码 → 闸/单测/UI → 本机 verify 全绿 → CI 四 job 全绿 → 真机清单/场景/证据工具/裁判模板就绪（§9.7 停止线）；真机轮次/证据包/裁判在下一段。**U13 许可/可达性本轮不联网、不真机探针。**

### 9.1 契约（lead 已冻结，改动先找 lead）

- **JZCore 纯逻辑**（无 I/O、无 `Date()` 默认值、无 `try?`、无 sleep）：
  - `Policies/SleepPolicies.swift`（已冻结）：`timerChoices=[15,30,60,90]`、`customTimerRange=1...720`、`fadeOutSeconds=30`、`tickSeconds=1/30`、`layerFadeStep=1/15`、`defaultLayerVolume=0.7`、`layerVolumeRange=0...1`、`cacheMaxBytes=200MB`、`maxAssetBytes=200MB`、`downloadFolderName/cacheFolderName="SleepSounds"`、`presetsPath="Data/SleepPresets.json"`、`playableExtensions`（引用 `StreamPolicies.playableContainers`）。
  - `Policies/SleepCopy.swift`（已冻结）：全部非错误文案（入口/组合/定时/混音条/下载/音量 sheet/空态/锁屏）。
  - `FailureCopy.swift`（已增补）：`sleepOffline`、`sleepSourceUnavailable`、`sleepStartFailed`、`sleepPresetSaveFailed`、`sleepLoadFailed(_:)`、`sleepDownloadFailed(_:)`、`sleepDownloadPartial(_:)`、`sleepPlayFailure(_:soundName:)`、`sleepDownloadFailure(_:soundName:)`。
  - `Time.swift`：`TimeBudget.sleepAsset=30s`；`LegacyLayout.swift`：`sleepLibraryDir/sleepCacheDir`（引用 Policies 目录名）。
  - `SleepRules.swift`（sleep-core 落；**只依赖 JZCore 类型**）：`FadePlanner.master/remainingSeconds`；`SleepMixRule.clampLevel/trim/effectiveVolume/advanceEnvelope`；`SleepTimerRules.clampMinutes(_:)` + `remainingSeconds(endsAt: Date?, now: Date)`；`SleepAssetRules`（内嵌 `FileFacts`；`fileName(id:fileExtension:)`、`usage(files:)`、`evictionPlan(files:limit:)`、`validate(status:headers:body:maxBytes:) -> AppFailure?`）。
  - `SleepPresetRules.swift`（sleep-domain 落，放 `JZDomain/Sleep/`）：`caption(mix:soundNames:)`、`upsert(name:mix:id:existing:soundNames:) -> SleepPreset?`、`remove(_:from:)`（trim/空名→`SleepCopy.defaultPresetName`/空 mix 拒绝/同名覆盖置顶/新项在前/isCustom=true）；纯规则、无 I/O。
- **JZDomain 模型/端口**（已冻结）：
  - `Sleep/SleepModels.swift`：`SleepSoundID`/`SleepCategoryID`/`SleepSound`/`SleepCategory`/`SleepMixItem`/`SleepPresetID`/`SleepPreset`/`SleepTimerState`/`SleepPhase`/`SleepLayerPhase`/`SleepLayerState`/`SleepNoticeKind`/`SleepNotice`/`SleepAssetStatus`/`SleepSnapshot`/`SleepMixerEvent`。
  - `Sleep/SleepPorts.swift`：`SleepMixerPort`、`SleepScheduling`/`SleepScheduledTask`、`SleepPresetStoring`、`SleepSourceAdapting`、`SleepAssetArea`/`SleepAssetFile`/`SleepAssetFilePort`/`SleepAssetStoring`、`SleepServing`（命令表见文件）。
  - `Audio/AudioOwner.swift`：`AudioOwner`、`AudioOwnerArbitrating`、`AudioOwnerRouting`；`Ports.swift`：`RecognitionCaptureSessionPort`。
- **JZDomain 实现**：
  - `Sleep/SleepCatalog.swift`（sleep-domain）：84 条 + 8 分类 + 6 内置组合；**只放相对 path，无 baseURL/域名**；`lookup` 字典；`sounds(in:)`；`builtInPresets`。
  - `Sleep/SleepEngine*.swift`（sleep-domain）：`actor SleepEngine: SleepServing`；依赖 `SleepMixerPort`/`SleepAssetStoring`/`SleepPresetStoring`/`SleepScheduling`/`AudioOwnerArbitrating`/`NowPlayingPort`（sleep scoped）/`DiagnosticsPort`/`clock`；按扩展拆文件（每类型/扩展 ≤400 行、文件 ≤600）。
  - `Sleep/SleepPresetStore.swift`（sleep-domain）：actor；`JSONFileStore`；`SleepPolicies.presetsPath`；只存自定义；`.bak` 恢复/坏文件空+诊断。
  - `Sleep/SleepAssetStore.swift`（sleep-assets）：actor；`SleepAssetStoring`；`SleepAssetFilePort` + `HTTPTransport` + `NetworkStatusPort` + `SleepSourceAdapting`；in-flight 合并；LRU；校验；整类顺序下载。
  - `Audio/AudioSessionArbiter.swift`（sleep-arbiter）：actor，`AudioSessionArbiter: AudioSessionPort, RecognitionCaptureSessionPort, AudioOwnerArbitrating, AudioOwnerRouting`；init `(session: any AudioSessionPort, capture: any RecognitionCaptureSessionPort, nowPlaying: any NowPlayingPort, diagnostics: any DiagnosticsPort)`；scoped `NowPlayingPort`（update/clear 只在 owner 匹配时转发；commands 按 owner 过滤：sleep 只收 play/pause/toggle，忽略 next/prev/seek）。
- **JZMusicAdapters**：
  - `JZNetwork/Sleep/SleepSourceAdapter.swift`：唯一 `moodist.mvze.net`；`url(for:)` 由 `baseURL + sound.path` 生成；不联网。
  - `JZAudio/Sleep/SleepMixerLive.swift`：AVAudioEngine 多层/双 `AVAudioFile` 交替循环/单层音量/暂停恢复/事件；不配 session、不写 NowPlaying；只消费 `SleepMixerEvent`；用 `SleepSessionObserver`（放 `AudioSessionObserver.swift`）。
  - `JZAudio/AudioSessionObserver.swift`：增 `SleepSessionObserver`（通知 → `SleepMixerEvent`，读 `shouldResume`/route）；`AVAudioSession` 只出现在 `AudioSessionLive.swift` 与本文件。
  - `JZAudio/Sleep/SleepAssetFileLive.swift`：`FileManager` 实现 `SleepAssetFilePort`；旧目录名；downloads 设 `isExcludedFromBackup`；原子写；touch/remove/removeAll/url。
  - `JZPlatform/Sleep/SleepSchedulerLive.swift`：`SleepScheduling`；`ContinuousClock().sleep` / ticker Task；可取消；不在启动路径。
  - `JZAudio/AudioSessionLive.swift`：仅加 `RecognitionCaptureSessionPort` conformance（方法已存在）；`JZAudio/Recognize/RecognizeAudioCaptureLive.swift`：init 的 `session` 类型改为 `any RecognitionCaptureSessionPort`（测试不再能直接传 `AudioSessionLive` 之外的东西；App 传 arbiter）。
- **Playback / 识别接线**：
  - `PlaybackEngine.swift`：`.play` effect 先 `await session.activateForPlayback()` 再 `audio.play()`；`.stopAudio` effect 在 `nowPlaying.clear()` 后 `await session.deactivate()`；其余不动（`startQueue` 的 update 在 `.load` 之前可被忽略，`.load`/`.resolveSucceeded` 会在 acquire 后重发 update）。
  - App 组合根：`PlaybackEngine(... nowPlaying: arbiter.nowPlayingPort(for: .music), session: arbiter, ...)`；`SleepEngine(... arbiter: arbiter, nowPlaying: arbiter.nowPlayingPort(for: .sleep), ...)`；`RecognizeAudioCaptureLive(session: arbiter, ...)`；`wireAudioOwners()` 注册：`.music → playback.send(.command(.pause))`（weak playback）、`.sleep → sleepEngine.yieldToMusic()`（weak engine）、`.recognize → recognizeModel.cancel()`（weak model）；在 `JZMusicApp.task` 最开始 await（在 `playback.start()` 前）。
- **Features/App**：
  - `SleepModel`（`@MainActor @Observable`）：只读 `SleepSnapshot`、只发 `SleepServing` 命令；`selectedCategory` 仅展示态；`start()`/`reconcile()` 转发；不持第二真值。
  - `RootViewModel`：`showsSidebar`、`sleepPresented`；`RootShellView`：ZStack + `SidebarOverlay`；`MiniPlayerBar` 在 `selectedTab == .discover && sleepPresented` 隐藏；Discover 栈 `.navigationDestination(isPresented: sleepBinding) { SleepScreen(model: sleepModel) }`；`DiscoverScreen` topBlock 加 ☰ + 月亮；`onOpenSidebar`/`onOpenSleep` 默认参数保持旧调用可编译。
  - `AppContainer+Sleep.swift` + `App/DemoSleep.swift` + `AppContainer.swift` + `JZMusicApp.swift`（lead 写）：真/假端口装配；`JZ_SLEEP_*` 只在此；`JZ_SLEEP_RESET=1` 只清 demo 自定义组合（`Data/SleepPresets.json`），不动产品数据。

### 9.2 文件归属（并行写盘不重叠；共享文件单写）

| 线 | 写盘范围 | 交付 |
|---|---|---|
| **lead** | 冻结契约（Policies/SleepCopy/FailureCopy/Time/LegacyLayout/SleepModels/SleepPorts/AudioOwner/Ports）、`App/AppContainer.swift`、`App/AppContainer+Sleep.swift`、`App/DemoSleep.swift`、`App/JZMusicApp.swift`、`project.pbxproj`、`test_baseline.txt`、`.github/workflows/ios-v3.yml`、`docs/dev/v3-M7-plan.md`、`FR-TRACE.md`、架构文档、`evidence/v3-M7/*`、集成/CI/提交 | 契约、装配、基线、文档、CI、集成 |
| **sleep-core** | `JZCore/SleepRules.swift`、`Tests/JZCoreTests/SleepRulesTests.swift`、`SleepAssetRulesTests.swift`、`SleepPoliciesTests.swift`、`SleepCopyTests.swift` | 纯规则 + 单测（先红后绿）；不改冻结契约；不引用 JZDomain 模型 |
| **sleep-domain** | `JZDomain/Sleep/SleepEngine.swift` + `SleepEngine+*.swift`、`SleepPresetStore.swift`、`SleepPresetRules.swift`、`Tests/JZDomainTests/SleepCatalogTests.swift`、`SleepEngineTests.swift`、`SleepPresetStoreTests.swift`、`SleepPresetRulesTests.swift`、`SleepFakes.swift` | 引擎/组合规则与存储 + 测试（**目录 `SleepCatalog*.swift` 已由 lead 冻结**：84/8/6 原样搬运、只读） |
| **sleep-assets** | `JZDomain/Sleep/SleepAssetStore.swift`、`Tests/JZDomainTests/SleepAssetStoreTests.swift`、`SleepAssetFakes.swift` | 资产双层存储/下载/LRU/校验 + 测试 |
| **sleep-arbiter** | `JZDomain/Audio/AudioSessionArbiter.swift`（可拆 `+NowPlaying`）、`JZDomain/Playback/PlaybackEngine.swift`（仅 .play/.stopAudio 两处）、`Tests/JZDomainTests/AudioSessionArbiterTests.swift`、`NowPlayingRoutingTests.swift`、`PlaybackEngineTests.swift`（只增用例）、`PlaybackFakes.swift`（只增能力） | 三 owner 仲裁/锁屏路由/播放接线 + 测试 |
| **sleep-adapters** | `JZNetwork/Sleep/SleepSourceAdapter.swift`、`JZAudio/Sleep/SleepMixerLive.swift`、`JZAudio/Sleep/SleepAssetFileLive.swift`、`JZPlatform/Sleep/SleepSchedulerLive.swift`、`JZAudio/AudioSessionObserver.swift`（+SleepSessionObserver）、`JZAudio/AudioSessionLive.swift`（+conformance）、`JZAudio/Recognize/RecognizeAudioCaptureLive.swift`（init 类型） | 平台适配器（编译以 CI 为准；本机 `swiftc -parse`） |
| **sleep-ui** | `JZFeatures/Sleep/**`、`JZFeatures/Shell/SidebarOverlay.swift`、`RootShellView.swift`、`RootViewModel.swift`、`JZFeatures/Discover/Home/DiscoverScreen.swift`、`JZFeatures/FeatureFactory.swift`、`UITests/SleepUITests.swift` | 助眠页/侧栏/发现入口/模型/UI 用例（不改 App/pbxproj） |
| **sleep-gate** | `tools/gates/g26_sleep_second_source.py` + `_test.py`、`g27_audio_owner.py` + `_test.py`、`run_all.py`、`README.md`、`tools/dev/g26_g27_sleep_drill.py`、`evidence/v3-M7/g26-g27-sleep-drill.log`；G24 只读核对（若需改先通知 lead） | G26/G27 + 考试 + 注册 + 演练 |
| **sleep-evidence** | `docs/dev/v3-M7-S3-device-checklist.md`、`tools/dev/device_sleep_evidence.py`、`tools/dev/scenarios/mtc/M7_SLEEP_*.json`、`tools/dev/evidence_v3.py`（S3 entry）、`tools/dev/judge-v3.md`（S3 段）、`tools/dev/m7_s3_evidence_selftest.py`、`evidence/v3-M7/judge-s3-request.md`、`evidence/v3-M7/S3-EVIDENCE-INDEX.md` | 真机清单/场景/取证工具/裁判模板；不跑真机 |

**共享文件纪律**：`AppContainer.swift`/`JZMusicApp.swift`/`project.pbxproj`/`test_baseline.txt`/`docs/**`/`.github/**` 只 lead 写；`JZDomain/Sleep/**` 中 Catalog/Engine/Preset 归 sleep-domain，AssetStore 归 sleep-assets；`JZDomain/Audio/**` 归 sleep-arbiter（`AudioOwner.swift` 冻结）；`JZFeatures/**` 归 sleep-ui；`tools/gates/**` 归 sleep-gate；`tools/dev/evidence_v3.py`/`judge-v3.md` 归 sleep-evidence；`ios-v3/App/**`/`UITests` 的 pbxproj 登记由 lead 做。发现契约缺口先在任务里回报 lead，不自行改冻结文件。

### 9.3 标识 / 文案 / 诊断 / Demo 开关（UI、场景、证据共用）

- **入口/外壳 identifier**：`discover.sidebar.button`（a11y 打开侧边栏）、`discover.sleep.button`（a11y 助眠）、`sidebar.panel`、`sidebar.scrim`、`sidebar.sleep.entry`、`sidebar.brand`、`screen.sleep`（根 ScrollView/标题容器，`app.descendants(...)[*]` 可查）、`tab.discover`/`tab.favorites`/`tab.downloads`/`tab.recognize`/`tab.settings`（既有）、`player.mini`/`player.playpause`（既有）。
- **助眠页 identifier**：`sleep.notice`、`sleep.notice.dismiss`；`sleep.preset.<presetID>`（内置与自定义共用；自定义 id 为 UUID）、`sleep.preset.save`、`sleep.preset.delete.<presetID>`；`sleep.category.<categoryID>`；`sleep.tile.<soundID>`（整卡容器，可带 a11y label/value）、`sleep.tile.<soundID>.toggle`（左图标按钮；a11y label「打开/关掉 <名>」）、`sleep.tile.<soundID>.name`（点名字开 sheet）、`sleep.tile.<soundID>.level`（卡内 Slider）、`sleep.tile.<soundID>.downloaded`（绿勾，label「已下载」）；`sleep.mixbar`、`sleep.mixbar.title`、`sleep.mixbar.summary`、`sleep.mixbar.reset`、`sleep.mixbar.toggle`；`sleep.timer.button`（label：`定时` / `m:ss` / `淡出中`）、`sleep.timer.custom.field`、`sleep.timer.custom.confirm`、`sleep.timer.custom.cancel`、`sleep.timer.custom.hint`；`sleep.library.menu`、`sleep.library.downloadCategory`、`sleep.library.clearCache`、`sleep.library.removeAll`；`sleep.volume.sheet`、`sleep.volume.slider`、`sleep.volume.level`、`sleep.volume.download`、`sleep.volume.remove`、`sleep.volume.toggleLayer`、`sleep.volume.done`；`sleep.footer.downloaded`（label：`已下载 N 个 · 本地 X · 缓存 Y`）。
- **文案唯一来源**：非错误文案只引 `SleepCopy.*`；错误/提示只引 `FailureCopy.*`（`G15` 禁词：失败/错误/无法/超时/重试/暂无/网络/请稍后/不可用/不能播放，Features 字面量不得出现；`G26 R8` 再守关键文案不散落）。`SleepCopy` 已冻结；如需新增先找 lead。
- **诊断（只写，不参与判断，G10；以落码实际字面量为准，证据/checklist 已按实际校准）**：
  - 引擎：`sleep.start:presets=N,downloaded=N`、`sleep.toggle:<id>:on|off|resume`、`sleep.prepare:ok:<id>`、`sleep.prepare:failed:<id>:<offline|source|load|start>`、`sleep.timer:set:<minutes>|cancel|fired`、`sleep.fade:start|done`、`sleep.stop:retained|idle`、`sleep.yield:music|recognize`、`sleep.reconcile:noop|fade|stop|cleared`、`sleep.preset:save:<uuid>|delete:<uuid>|save:failed:<token>|delete:failed:<token>`、`sleep.notice:<kind>`；Store：`sleep.preset:recovered:backup`、`sleep.preset:load:failed:<token>`。
  - 仲裁：`audio.owner:acquire:<owner>`、`audio.owner:release:<owner>`、`audio.owner:yield:<old>-><new>`、`audio.owner:stale-release:<owner>`、`audio.session:deactivate`（正常每首起播 `.load`+`.play` 会记 2 次 `acquire:music`，不是重复 bug）。
  - 资产：`sleep.asset:playable:download|cache|remote|offline`、`sleep.asset:playable:failed:<id>:<reason>`、`sleep.asset:download:ok|failed:<id>[:<reason>]`、`sleep.asset:category:ok=N,failed=M`、`sleep.asset:cache:trimmed=N`、`sleep.asset:refresh:downloaded=N,cacheBytes=N`、`sleep.asset:refresh:failed:<reason>`、`sleep.asset:cache:cleared`、`sleep.asset:downloads:removed`；平台：`sleep.mixer.*`、`sleep.file:*`。
- **Demo 开关（仅 DEBUG + `JZ_DEMO=1`；产品/Release 不认）**：`JZ_SLEEP_OFFLINE=1`（离线；预置 `rain-on-window` 已下载；未下载播放抛 `.offline` 且不发请求）、`JZ_SLEEP_SOURCE_FAIL=1`（未下载取流失败 `.decodeFailed`）、`JZ_SLEEP_DOWNLOAD_FAIL=1`（下载失败）、`JZ_SLEEP_RESET=1`（启动清 `Data/SleepPresets.json` 及其 `.bak`，仅 demo 测试钩子）。`DemoSleep*` 只替换 mixer/asset/source，**真实 `SleepEngine`/`SleepCatalog`/`SleepRules`/`SleepSchedulerLive`/`AudioSessionArbiter`/`PlaybackEngine` 不换**；`JZ_SLEEP_*` 只在 `ios-v3/App/DemoSleep.swift` 与 `AppContainer+Sleep.swift` 读。
- **关键目录 ID（UI/证据/场景用）**：雨 `light-rain/heavy-rain/thunder/rain-on-window/rain-on-car-roof/rain-on-umbrella/rain-on-tent/rain-on-leaves`；噪声 `white-noise/pink-noise/brown-noise`（wav）；内置组合 `rainy-night/seaside/forest-night/fireplace/journey/deep-sleep`；分类顺序 `nature/rain/animals/things/places/transport/urban/noise`。Demo 默认选中 `nature`；UI 用例切到「雨」。
- **Demo 夹具**：`DemoSleepAssetStore` 下载成功每条记 1 MiB（`1_048_576`），`playableFile` 在线取流成功记 1 MiB 缓存（下载项不算缓存）；`JZ_SLEEP_OFFLINE` 预置 `rain-on-window` 已下载；`JZ_SLEEP_RESET` 仅清自定义组合。UI 断言只依赖 `已下载 N 个 · 本地 X · 缓存 Y` 的 N 与 `缓存 0 MB` 等稳定串，不硬编码文件系统。

### 9.4 新闸 G26 / G27（与 gate 线对齐；`run_all.py` 23 闸 + 23 考试）

- **G26「助眠第二源/占位/源隔离/资产落点/Demo」**（`tools/gates/g26_sleep_second_source.py`；扫描 `ios-v3/Packages/*/Sources/**` + `ios-v3/App/**`；Tests/UITests 不扫）：
  - R1 目录唯一：`SleepSound(` 只许 `JZDomain/Sleep/SleepCatalog*.swift`；`SleepCatalog` 只许 `JZDomain/Sleep/**` + `ios-v3/App/**`（App 是组合根/Demo，允许用真实目录；**Features/其它层不得直接读静态目录，只读快照**——`SleepSound(` 仍只在 Catalog；考试钉住 Features 读 Catalog 红、Demo/App 绿）；`SleepPreset(` 构造只许 Catalog/Core 规则/Domain/App（Features 不得造）。
  - R2 源地址唯一：`moodist.mvze.net` 只在 `JZNetwork/Sleep/SleepSourceAdapter.swift`；`/sounds/` 只在 `SleepCatalog*.swift` 与 `SleepSourceAdapter.swift`；`URL(string:` 在 `JZDomain/Sleep/**`、`JZFeatures/Sleep/**` 禁；`SleepSourceAdapter(` 只在 App/SleepSourceAdapter。
  - R3 混音/调度落点：`AVAudioEngine(|AVAudioPlayerNode(|AVAudioFile(` 只许 `JZAudio/**`；`JZDomain/Sleep/**`、`JZFeatures/Sleep/**` 禁 `Task.sleep|asyncAfter|Timer|ContinuousClock|AVFoundation|AVAudio|FileManager|URLSession|UserDefaults|@AppStorage`；调度只许 `JZPlatform/Sleep/**` 或 `JZAudio/SleepScheduler*`。
  - R4 侧栏占位/入口：`JZFeatures/**` 字符串禁 `更多入口陆续搬进来|更多入口|敬请期待|即将上线|陆续搬进来`；`JZFeatures/**` 只许一个 `sidebar.*.entry` 且必须是 `sidebar.sleep.entry`；`SidebarOverlay.swift` 必须存在且含 `sidebar.panel`/`sidebar.scrim`/`sidebar.sleep.entry`。
  - R5 组合/路径唯一：产品源码禁 `sleep.customPresets.v1`；`Data/SleepPresets.json` 字面量只许 `SleepPolicies.swift`（字符串）；`SleepPresetStore(` 只在 App/Store；`UserDefaults` 在 `JZDomain/Sleep/**` 禁。
  - R6 资产存储唯一：`FileManager|URLSession|DownloadEngine(|MediaCacheLive(|DownloadFileWriter(|DownloadRecordStore(` 在 `JZDomain/Sleep/**`/`JZFeatures/Sleep/**` 禁；`SleepAssetStore(` 只在 App/Store；`SleepAssetFileLive(` 只在 App/JZAudio；Sleep 文件字符串禁 `Documents/Download/Music`/`Data/Downloads.json`。
  - R7 运行时不打包音频：`ios-v3/App/Resources` 与 `ios-v3/Packages/**/Resources` 下不得出现 `.mp3/.wav/.m4a/.aac/.flac/.ogg/.ape`。
  - R8 文案唯一：`JZFeatures/Sleep/**`、`JZFeatures/Shell/SidebarOverlay.swift`、`JZDomain/Sleep/**`、`JZDomain/Audio/**` 字符串禁关键文案：`正在播放|已暂停|已停止|搭配组合|存下当前混音|定时关闭|下载与存储|已下载|还没下载|助眠模式|我的组合|到点后先淡出|清理播放缓存|删除全部已下载|点左边图标`（引用 `SleepCopy`/`FailureCopy`）。
  - R9 Demo 隔离：产品包 `Sources/**` 禁 `DemoSleep|JZ_SLEEP_`（App/UITests/Tests 允许；`#if DEBUG` 不放行）。
  - 逃逸 `// gate-g26-ok` 同行+理由；考试含红/绿/逃逸/环境；README 规则+边界；真实仓库 0 命中（误报先收窄规则/结构解，不放宽到失效）。变异演练：M1 Features 自己列 soundID/Catalog；M2 Features 写源域名；M3 Domain 里 `Timer`/`FileManager`；M4 产品包混入 `DemoSleep`/`JZ_SLEEP_` → 预期红。
- **G27「音频 owner / NowPlaying 第二源」**（`tools/gates/g27_audio_owner.py`；同扫描范围）：
  - R1 唯一仲裁：`AudioOwnerArbitrating` conformance 只许 `AudioSessionArbiter*`；`AudioSessionArbiter(` 只在 App/arbiter；`AudioSessionPort` conformance 只许 `AudioSessionLive.swift`/`AudioSessionArbiter*`；`AudioSessionLive(` 构造只在 App/AudioSessionLive；`registerYielder(` 只在 App/arbiter。
  - R2 唯一会话配置：`AVAudioSession` 只许 `JZAudio/AudioSessionLive.swift` 与 `JZAudio/AudioSessionObserver.swift`；`setCategory|setActive` 只在 AudioSessionLive；SleepMixer/Feature/Domain 不得出现。
  - R3 NowPlaying 唯一写/路由：`NowPlayingCenter(` 只在 App/NowPlayingCenter.swift；`NowPlayingCenter` 类型只在 App/JZAudio；`MPNowPlayingInfoCenter|MPRemoteCommandCenter` 只在 `JZAudio/NowPlayingSystem.swift`；`NowPlayingPort` conformance 只许 `NowPlayingCenter.swift`/`AudioSessionArbiter*`；Features 禁 `NowPlayingPort|NowPlayingCenter`；产品源码禁 `isSleeping|sleepPageVisible|onWillStart|yieldToMusic(releaseSession|SleepAudioEngine.shared`。
  - R4 owner 错误用点：`AudioOwner` 类型只在 Domain/Audio、Domain/Sleep、App、JZAudio（仲裁/演示）；Features 禁 `AudioOwner`；`beginRecognitionCapture|endRecognitionCapture` 调用只许 RecognizeAudioCaptureLive/arbiter/AudioSessionLive；SleepEngine/Features 禁 `AudioSessionPort`。
  - 逃逸 `// gate-g27-ok`；考试红/绿/逃逸/环境；README；变异演练：M1 第二个 arbiter/owner 状态；M2 SleepMixer 配 session；M3 Feature/Domain 造 `NowPlayingCenter`；M4 写 `isSleeping` 标志 → 预期红。
- **G24 回归**：R3a 现状允许 `JZAudio/**` 的 `AVAudioEngine`，因此 `SleepMixerLive` 不应触发；G24 考试/真实仓库落码后必须复跑；若误红由 gate 线收窄白名单并补考试（先通知 lead）。

### 9.5 相邻面与既有测试要改的地方（明示，不算放松）

- `PlaybackEngine`：`.play` 增 `session.activateForPlayback()`、`.stopAudio` 增 `session.deactivate()`；既有测试用 `FakeSession`（空操作）应保持绿；新增 `testPlayAcquiresSession`、`testStopReleasesSession`、`testPauseDoesNotRelease`、`testLoadAcquiresSession`、`testSleepAcquirePausesMusicViaArbiter` 等（用真实 `AudioSessionArbiter` + fake session/nowPlaying）。
- `RootShellView` 增 `sleepModel` 参数（App 唯一调用点；`JZMusicApp` 由 lead 改）；`RootViewModel` 新增路由状态；`DiscoverScreen` 新增 `onOpenSidebar`/`onOpenSleep` 默认参数；既有 `DiscoverUITests`（模块顺序/搜索/新旧标识/滚动）与 `SearchFocusUITests`/`JZMusicHelperUITests` 必须全绿；发现页顶部因 ☰/月亮多一行，旧「首屏可见模块」若受高度影响由 lead/UI 线实测调整（不改断言口径）。
- `testAllFiveTabsAreReachable` 保持；`SettingsUITests` 11 组不新增助眠项；`DownloadsUITests`/`FavoritesUITests`/`PlayerUITests`/`RecognizeUITests` 回归；`HeartbeatUITests` 回归。
- `RecognizeAudioCaptureLive` init 类型改为 `any RecognitionCaptureSessionPort`；`RecognizeEngineTests`/`RecognizeFakes` 若直接构造 `RecognizeAudioCaptureLive` 需同步（目前测试用 `RecognizeFakes`，预计不动；CI 编译为准）。`AppContainerRecognize.swift` 由 lead 传 `arbiter`；`PlaybackRecognizePauser` 保留（双 pause 幂等；owner 由 arbiter 切换）。
- `G24`/`G25`/`G01`/`G02`/`G03`/`G06`/`G12`/`G15`/`G21`/`G22`/`G23` 全绿；G22 R3 会扫 `DiscoverScreen` 新按钮，新代码不得出现策略 token；G06：`SleepEngine`/视图拆文件，`AppContainer` class body 保持 ≤400（新增 SleepWiring 属性；若超，抽已有代码到 `AppContainer+Sleep`/其它扩展由 lead 处理）。
- `project.pbxproj`：新增 `App/AppContainer+Sleep.swift`、`App/DemoSleep.swift`、`UITests/SleepUITests.swift` 登记（lead 用 `tools/dev/add_pbxproj_file_v3.py`；`+` 文件名自动加引号）；`check_pbxproj_v3.py` 通过。
- `.github/workflows/ios-v3.yml`：新增 sleep 截图导出白名单（`SleepUITests` 的 `attachScreen("助眠-…")` → `evidence-v3-shots/sleep/`）；simulator timeout 100→140min（95+12 条 UI，S2 实测 91.3min）；其余 job 不变。
- `test_baseline.txt`：1093 → 实测（只增不减；0 skip）。

### 9.6 诚实缺口（S3 开工登记；真机段回填）

1. **U13 音源许可/可达性**：本轮不联网、不真机探针；`moodist.mvze.net` 84 条是否仍可达、Content-Type/大小、许可/归属全部**未验**；真机段 D-S09 核；可换源只改 `SleepSourceAdapter`。
2. **出声/混音/耳听淡出/接缝**：L/U 只验状态与文案；三层同时可闻、单层响度变化、30s 渐降、跨循环接缝、无爆音必须 D-S02/S04/S10；本轮未验。
3. **后台/锁屏/互斥**：定时在锁屏/后台走完、锁屏显示与远程键、双向不叠声必须 D-S04/S06/S07；本轮 U 仅验 demo 状态（PlaybackEngine 真实 + AudioPortDemo）与锁屏路由 L。
4. **真实文件落盘/飞行模式**：D-S05；本轮 `SleepAssetFileLive` 只由 CI 编译，`SleepAssetStore` 用 fake file/HTTP 覆盖逻辑；真实下载/离线/占用核对未验。
5. **源失效真机**：按 D8 用 L/U 假件 + 真机离线；真机「源不可达」提示登记未验。
6. **旧自定义组合迁移**：不迁移（D11）；旧 `UserDefaults[sleep.customPresets.v1]` 不读；升级旧组合丢失，M9/后续再议。
7. **旧版 `SleepView` 视觉/触感**：v3 无 Haptics，不继承；色彩用 `Palette`（不照旧朱砂）；iPad 多列留 M8。
8. **循环方案**：先双 `AVAudioFile`（D12）；MP3/AAC padding 接缝由 D-S10 耳听；若明显再升 `scheduleBuffer(.loops)`。
9. **Demo 定时不加速**：U 只验定时菜单/自定义校验/倒计时/取消/倒计时文案；30s 淡出与 retained 由 L（假时钟）+ D（真机 1 分钟）验。
10. **真机轮次/证据包/独立裁判**：下一段（机主接手机）。

### 9.7 真机前停止线（本轮终点；到点停下叫机主接手机）

1. S3 代码/测试/闸落地（判据先红后绿）；工作区 S3 范围干净、commit/push；
2. `bash tools/dev/verify.sh` 全绿：**23 闸 + 23 考试** + `swift test` ≥ 基线（0 skip）+ pbxproj + 旧线冻结；
3. CI 四 job 全绿（gates / logic / simulator 含 SleepUITests / ipa）；记录 run 号/UI 计数/IPA；
4. 真机准备就绪：`docs/dev/v3-M7-S3-device-checklist.md`、`tools/dev/scenarios/mtc/M7_SLEEP_*.json`、`tools/dev/device_sleep_evidence.py`（`--selftest`）、`evidence_v3.py` `device/sleep` entry、`m7_s3_evidence_selftest.py`、`judge-v3.md` S3 段、`judge-s3-request.md`；
5. 文档回填：计划状态/§9、FR-TRACE M7-S3 段、架构 §4.15/§5.12/§6.3/§6.5、`S3-EVIDENCE-INDEX.md`；预设备 manifest（如生成）不得带红；
6. 停下向老板报告：CI run/本机判据/清单入口/机主手动项/未验项；**等机主接手机**。

**状态（2026-12-19 03:10；真机前停止线）**：第 1–5 项完成；第 6 项已停下报告（等机主接手机）。被验 commit `08b03f32`（`commit_time=2026-12-19 01:14:13 +0800`）；CI run #76（id `50347047445`，attempt 3）四 job 全绿：UI 107/0/0（SleepUITests 12/12，4452.5s）、IPA `JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa`（4,997,206 B / `565E973A…`）；预设备 `manifest-pre-device-08b03f32.json` 7/7 全 ok；`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 为空；CI sleep 模拟器截图未导出（workflow 精确匹配；非判据，真机以 `device/sleep/**` 截图为主；下轮修 workflow 一行）。

**真机段已完成（2026-12-19；被验 commit `08b03f32` 未改）**：按 `v3-M7-S3-device-checklist.md` §8 执行 D-S01..D-S11 + cleanup/post；`device/sleep` 21 runs 全 PASS、61 checks 全 true、issues=[]；真机成品 `evidence/v3-M7/manifest.json` 9 criteria 全 ok；`unverified` 19 条（U13/D-S09 skipped；D-S06 锁屏“定时中”显示差异等）；独立裁判第 2 轮 `judge-s3.md` **PASS（MUST_FIX 无）**；判据全过 + 裁判 PASS，交付完毕。真机关键事实/发现与缺口见 checklist §8.1–§8.4；证据索引见 `evidence/v3-M7/S3-EVIDENCE-INDEX.md`。

### 9.8 关键锚点（旧版只读 / 调研）

- `work/m7-sleep-context.md` §1.2（A.2 16 条）、§2.1–2.13（84 目录/6 组合/混音/定时/缓存/互斥/旧 UI）、§4.1–4.18（v3 接入建议）、§5.2（D1–D12）。
- 旧版：`ios/JZMusicHelper/Services/SleepCatalog.swift`、`SleepAudioEngine.swift`、`SleepLibrary.swift`、`SleepPresetStore.swift`；`ios/JZMusicHelper/Views/SleepView.swift`、`DiscoverSidebar.swift`、`NowPlayingCenter.swift`；`docs/ios/FULL-TEST-CHECKLIST.md` M01–M06。
- v3 现状：`AudioSessionLive.swift`、`AudioSessionObserver.swift`、`NowPlayingCenter.swift`/`NowPlayingSystem.swift`、`PlaybackEngine.swift`、`RootShellView.swift`/`RootViewModel.swift`、`DiscoverScreen.swift`、`AppContainer.swift`/`AppContainer+Heartbeat.swift`/`AppContainerRecognize.swift`、`FeatureFactory.swift`、`DemoPorts.swift`、`HeartbeatUITests.swift`、`DiscoverUITests.swift`、`tools/gates/g24*/g25*/run_all.py`、`tools/dev/add_pbxproj_file_v3.py`。

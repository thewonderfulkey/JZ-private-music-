# M7 片 1（识曲）证据索引（二次标定 build `efc6607c` 真机完成 v4）

> 状态：**二次标定 build 真机完成 + 独立裁判 PASS（2026-12-17）**——真机修复链：旧 build `099da8fb`（CI #66）真机 sweep 暴露 **r3b `tooQuiet` 不可达** → 修复 `2391140b`（CI #67：窗 AC-RMS + 有效时长判静音、6s 静音不发早问、诊断 `peak/rms/active`；本机 927/0）→ 该 build 真机自动轮 `r1 28/28`、`r2 29/29`、`r3a 11/11` 全 PASS，但 r3b 两次仍落 `这次没听出来`（attempt1 诊断 `recognize.capture:peak=0.0196,rms=0.0052,active=11.63`：**安静底噪 0.0052 > 旧线 0.004**；attempt2 诊断页被自动轮期间的外部点按冲乱，非产品问题，见 checklist §8.7）→ **二次标定 `efc6607c`**（CI #68：阈值 `0.004→0.010`、窗口 RMS 分布 `wmed/wmax` + 多门槛探针 `act0.004/0.010/0.020`、6s 早问也记画像；本机 **933/0**、20 闸 + 20 考试、G24 演练过）。**`efc6607c` 真机整套重跑完成（2026-12-17 21:26–22:38）**：`pre` 干净 → r1 28/28、r2 29/29、r3a 11/11、r3b 20/20、r3c 10/10、r4 10/10+手动、r5 25/25、r6a 19/19、r6b 15/15、r7 27/27+2 diff、r8 38/38、cleanup 25/25 → `post==pre`；`manifest.json` **7 criteria**（6 预设备 + `device/recognize`）+ ci **全绿**、`device/recognize` **37 checks 全 true**、`issues=[]`；**独立裁判 `judge-s1.md` 待送审/落盘**（时间链：真机 `first_captured_at=21:29:40` ≥ commit `12:21:37`；旧 build 证据归档 `device/recognize-099da8fb/`、`device/recognize-2391140b/`，只作发现记录、未混入本 manifest）。
> 被验代码：`efc6607c`（分支 `v3/m5-library`；CI #68）。旧 build：`099da8fb`（CI #66）、`2391140b`（CI #67）。
> 判据：`docs/dev/v3-M7-plan.md` §0.1 R1–R16、§1 S1-1~S1-14、§3 缺口；真机清单 `docs/dev/v3-M7-S1-device-checklist.md`；判决标准 `tools/dev/judge-v3.md`「判决标准（M7 片 1 识曲…）」段；追溯 `docs/requirements/FR-TRACE.md` M7 片 1 段。

## 0 一页状态（二次标定 `efc6607c` 真机前）

| 项 | 结果 | 证据 |
|---|---|---|
| 本机 `verify.sh` | **20 闸 + 20 考试**（40 项，159.2s）+ `swift test` **933 / 0 failures**（基线 933；0 skip）+ pbxproj **108 对象 / 3 target** | `local-verify.txt`（12:27）、`gates.txt`（12:30）、`swift-test.txt`（12:27）——均在 `efc6607c` commit（12:21:37）之后生成 |
| G24 闸 + 考试 + 变异演练 | 真实仓库 0 命中；M1–M4 预期红 +「G24 变异演练通过」（HEAD=`efc6607c`，116.6s） | `gates.txt`、`g24-recognize-drill.log`（12:32） |
| CI run #68（`efc6607c`） | **四 job 全 success**：gates / logic / simulator / ipa；UI **86 / 0 / 0 / TEST SUCCEEDED**（3628.0s）；IPA `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`（4,162,462B，2.5.0(1)） | `ci/run.json`、`ci/jobs.json`、`simulator/`、`ipa/` |
| `2391140b` 真机自动轮 | r1 28/28、r2 29/29、r3a 11/11 全 PASS；r3b 两次失败（阈值 0.004 低于底噪 0.0052；attempt1 归档）；完整识别 5 次 | `device/recognize-2391140b/`、checklist §8.7 |
| `099da8fb` 真机 sweep | 除 r3b 外全 PASS（16/16 预算；只作发现记录） | `device/recognize-099da8fb/`、checklist §8 |
| `efc6607c` 真机 D-REC | **完成（2026-12-17 21:26–22:38）**：`pre` 干净 → r1 28/28、r2 29/29、r3a 11/11、r3b 20/20、r3c 10/10（手动）、r4 10/10+手动、r5 25/25、r6a 19/19、r6b 15/15、r7 27/27+2 diff、r8 38/38、cleanup 25/25 → `post==pre`；`device/recognize` ok、**37 checks 全 true**、`issues=[]`；预算 10/12 | `device/recognize/**`、`manifest.json`、checklist §8.7 |
| 独立裁判 | **PASS**（无阻断项；7 条非阻断文档/口径建议已回填） | `judge-s1-request.md`、`judge-s1.md` |

## 1 CI run #68 事实（`efc6607c`，2026-12-17）

- run：https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/49975067562（#68，run id 49975067562）。**四 job 全 success**：gates、logic、simulator、ipa（simulator 13:37 完成）。
- `simulator/build/v3-uitest.log`：**86 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（3627.956s；既有 74 条 + `RecognizeUITests` 12 条全过；`quiet` 场景仍为「几乎没听到声音」）。
- logic：`swift-test.txt` 实测 `Executed 933 tests, with 0 failures`（基线 933）；CI logic 同跑 `verify.sh`。
- IPA：`JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`（4,162,462B；版本仍 2.5.0(1)；artifact 已取到 `ipa/`；6 张识曲截图在 `simulator/evidence-v3-shots/recognize/{listening,result,versions,no-match,no-permission,history}.png`）。
- 与 `2391140b`（CI #67）的差异：静音阈值 `0.004→0.010`（安静底噪 0.0052 标定）+ 有效时长按样本数累计 + `recognize.capture` 增 `wmed/wmax/act0.004/act0.010/act0.020` + 新增 `recognize.capture.early`（6s 早问前画像）+ 单测 927→933（`RecognizeSilenceTests` 9→13、引擎安静房间画像 1 条）+ 文档/基线。
- 旧 build 历史：`099da8fb`（CI #66，917/0，UI 86/0，IPA `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`）→ `2391140b`（CI #67 四 job success，927/0，UI 86/0，IPA `JZ-Music-v2.5.0-2391140-r67-ios-unsigned.ipa`；真机自动轮 r1/r2/r3a PASS、r3b 两次 noMatch）。
- 本机证据均晚于 `efc6607c` commit（`2026-12-17T12:21:37+08:00`）：`local-verify.txt` 12:27、`gates.txt` 12:30、`swift-test.txt` 12:27、`g24-recognize-drill.log` 12:32（HEAD=`efc6607c`）；CI 证据于取回后回填。
- 预设备 manifest：`manifest-pre-device.json`（`--code-sha efc6607c`；`--device-slices __none__` 排除真机证据；6 个 criteria + ci 全绿）；`2391140b` 的预设备清单归档为 `manifest-pre-device-2391140b.json`，`099da8fb` 的为 `manifest-pre-device-099da8fb.json`。最终 `manifest.json` 在 `efc6607c` 真机 sweep 后生成。

## 2 真机轮次与 checks 对应

- 轮次目录（`evidence/v3-M7/device/recognize/<轮>/`）：`pre` →（`probe` 可选，跳过省 1 次识别）→ `r1` → `r2` → `r3a_nomatch` → `r3b_silent` → `r3c_offline` → `r4` → `r5` → `r6a_history` → `r6b_clear` → `r7` → `r8` → `cleanup` → `post`；可选 `dark`、`d16`（默认 skipped）。
- **checks**：必选 20 项 + 附加 17 项 + `probe_no_audio_files` = 38；做 `dark`/`d16` 各 +1 → 40。**r3b 的 check 17 `r3_silent_copy` 已扩到诊断页**（`r3b-diag-capture`/`r3b-diag-early`/`r3b-diag-skip-silent`/`r3b-diag-no-kugou`/`r3b-diag-no-netease`；场景共 20 条结果，最小条数仍 ≥10；新 build 诊断行含 `wmed/wmax/act*` 与 `recognize.capture.early`，OCR 匹配 `recognize.capture` 前缀不变）。
- 最小结果条数：r1 24 / r2 24 / r3a 10 / r3b 10 / r3c 8 / r4 9 / r5 21 / r6a 16 / r6b 12 / r7 22 / r8 32 / cleanup 20；probe 6 / dark 10 / d16 12。
- 手动轮：`r3c_offline`（飞行模式+外放→通道失败；机主录屏 → `discover_manual_verify.py` → `r3c_offline/manual-report.json`）；`r4`（系统设置关/开麦克风；机主配合 + `r4/manual-report.json`）。
- 预算：老板批 `efc6607c` 完整识别 **12 次**；预期必需 7 次（r1、r2、r3a、r3c、r4、r5、r6a；r3b 静音应 0 通道请求；`probe` 跳过）+ 重试余量；顺序、不并发、不重试；遇 429/403/验证码立即停并记录。`2391140b` 实际用掉 5 次（r1、r2、r3a、r3b×2）。

## 3 判据 → 证据映射（S1-1~S1-14；`efc6607c` 真机 12 轮全 PASS + 裁判 PASS）
| 判据 | 本机/CI/模拟器证据 | 真机证据（`efc6607c` 待跑） |
|---|---|---|
| S1-1 状态机/取消/离开自动停 | `RecognizeEngineTests`（cancel/restart/duration）; UI `testRecognizeStartsCountdownAndCancels` | r7 |
| S1-2 采集/暂停/隐私/权限/静音 | `RecognizeEngineTests`（pause order/permission/capture/`testTooQuietFailsAndThresholdBoundaryPasses`/`testSingleClickDoesNotUnlockChannels`/`testQuietEarlySnapshotSkipsAskButAudibleFullStillQueriesBoth`/`testQuietRoomCalibrationProfileSkipsChannelsAndRecordsDistribution`）+ `RecognizeSilenceTests`（13 条：窗 AC-RMS + 有效时长；阈值 0.010、探针 0.004/0.010/0.020；安静底噪 / 安静+0.02 瞬态 / 2s 小音量人声 / 分布与多门槛 / 诊断字段）; G24 R3/R4; UI `testNoPermissionShowsSettingsGuidance`/`testQuietEnvironmentShowsTooQuietCopy` | r1、r3b（含诊断页 5 条 + `recognize.capture` 新字段）、r7、`*no_audio_files` |
| S1-3 双通道/早问/并行/失败/降级 | `RecognizeEngineTests`（early hit/full dual/kugou-only/netease-only/both fail/empty）；`RecognizeProtocolTests`；G24 R1；UI `testChannelFailureShowsReason`/`testNeteaseUnavailableDegradesToKugou` | r1（早命中+仅酷狗诊断+`recognize.capture.early`）、r5（20s 满时长两通道）、r3c（离线通道失败） |
| S1-4 结果闸 | `RecognizeRulesTests`（clip/cover/live/singer/duration/fallback）; `RecognizeEngineTests`; UI `testClipIsNotChosenAsMain`/`testSameNameOtherSingerDoesNotAutoplay`/`testCoverFallsBackToPlatformOriginal` | r1/r2 |
| S1-5 结果卡同源/标签 | `RecognizeRulesTests`（badge/evidence）; UI `testMainPlayQueuesMainPlusOtherVersions`; G24 R6 | r1/r2 |
| S1-6 其它版本/队列 | `RecognizeRulesTests`（otherVersions/limit10/sort/dedupe）; UI `testMainPlayQueuesMainPlusOtherVersions`/`testOtherVersionRowQueuesOtherVersions`; G16+G24 R2 | r2 |
| S1-7 历史 | `RecognizeEngineTests`（history forward/write）; `LibraryStoreTests` 既有; UI `testHistoryAppearsPlaysAndClears`; G24 R4 | r1/r6a/r6b |
| S1-8 E7 搜索不写历史 | `RecognizeRulesTests.testSearchKeywordsLimitsAndRecordHistoryFalseForCandidateAndBroad`; `RecognizeEngineTests.testEarlyMissThenFullRunQueriesBothChannels`; `SearchEngineTests` 既有 | r1（search 不增） |
| S1-9 设置时长消费 | `RecognizeRulesTests.testRecognizePoliciesNormalizeAndConstants`; `RecognizeEngineTests.testDurationNormalizationDrivesCountdownAndTotal`; UI `testRecognizeStartsCountdownAndCancels`; `SettingsUITests` 既有 | r5 |
| S1-10 UI 状态/可读/相邻面 | `RecognizeUITests` 12 条 + 既有 74 条；G12/G15/G02 | r8/dark |
| S1-11 G24 闸/考试/演练 | 20 闸+20 考试；`g24-recognize-drill.log`（HEAD=`efc6607c`，116.6s） | — |
| S1-12 相邻面回归 | CI #68 四 job；`run_all`；pbxproj；旧线冻结 | r8 |
| S1-13 真机前停止线 | 本索引 + checklist §8.7 | — |
| S1-14 真机 D-REC | — | **`efc6607c` 待整套重跑**（含 r3b 二次标定）+ `judge-s1.md` |

## 4 诚实缺口（与计划 §3 / FR-TRACE / checklist §8 一致）
1. **旧 build 的真机证据对 `efc6607c` 无效**：时间链要求全部真机证据 `captured_at ≥ efc6607c` commit；`099da8fb`、`2391140b` 的 sweep 只作发现记录（已归档 `device/recognize-099da8fb/`、`device/recognize-2391140b/`）。
2. **r3b 二次标定已真机验证（20/20 PASS）**：遮麦 `recognize.capture:peak=0.0146,rms=0.0036,active=0.00,wmed=0.0037,wmax=0.0044,act0.004=2.54,act0.010=0.00,act0.020=0.00`、`recognize.early.kugou:skip-silent`、0 通道请求；**旧线 0.004 下 `act0.004=2.54s` 会当有声，新线 0.010 下 `act0.010=0.00` 正确落太小声**。边界：外放 <~30% 会落 0.010 边缘（r1 首跑 22% 实测 `rms=0.0093,wmed=0.0096`），须 ≥50%。
3. **`2391140b` r3b attempt2 诊断页未打开**：真因是自动轮期间手机被反复点按（`probe_08/10/12/14/15/16`：11:13:53/11:14:00/11:14:18 三次自行重新聆听、11:14:14 设置页 → 11:14:19 又回聆听页），非滚动惯性；r3b 场景 JSON 不改；下次遮麦要求手机平放、布/纸盖麦、自动轮期间不碰手机（§0.6-4）。
4. 其它版本搜索行的跨平台原唱继承未接（v3 搜索无 `OriginalInfo`）：搜索补入行不标「原唱」；主结果/兜底按酷狗候选 `is_original`。
5. D-16 真机删资产降级未做：本机单测 + UI `testNeteaseUnavailableDegradesToKugou` 覆盖；`d16` 可选轮默认 skipped。
6. `Info.plist`「不上传」文案与酷狗/网易协议事实冲突：本轮未改（需老板/需求拍板；建议改「不在本机保存，片段只发送给酷狗/网易识别服务」）。
7. 暂停旧歌恢复不重新独占会话（`PlaybackEngine` 只在 `.load` `activateForPlayback`）：新结果起播独占正常；S3 `AudioSessionArbiter` 收口。
8. 识别成功率不做统计门（需求 A2 的 10 次统计留 M9）；真机是场景样本。
9. 首次麦克风权限弹窗仍未观测（装包前已授权；r4 只覆盖关闭→去设置→开启）；`dark` skipped；App Intents 自动开录留 M8；心动 S2、助眠 S3 未开始。

## 5 `efc6607c` 真机段执行记录（照 checklist §0–§3；2026-12-17 已执行完成）
1. CI #68 四 job 全绿 → `py -3.14 tools/dev/ci_fetch_v3.py --sha efc6607c --round v3-M7 --require-success`；`manifest-pre-device.json` 六 criteria 全绿。
2. 签名装包（需手机 USB 在线 + 热点/全能签无线传输可达 172.20.10.1:8080）：`py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M7/ipa/<新 IPA>" --out build/signed`。
3. `device_kill_app.py` → `device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/pre/snapshot.json`（按 checklist §0.1 核对基线；基线脏则按 §0.1 先走 App 内 cleanup 临时轮 + `device_discover_evidence.py --clean-cache` 再重拍 pre）。
4. 自动轮：`pre` → `r1`（`m7_audio_runner.py --audio work/m7-audio/qingtian15.wav`）→ `r2`（同歌）→ `r3a`（`whitenoise.wav`）→ 停，叫机主做 `r3b`（平放/布盖麦、不碰屏；可选 PC 房间监听）→ `r3c`（飞行模式录屏）→ `r4`（关麦克风 + 录屏）→ `r5`（`--trigger r5-tap-mic --delay 3.2`）→ `r6a`（`daoxiang15.wav`，先拍 `before.json`）→ `r6b` → `r7`（+2 份 ui-diff，region `0.756,0.846,0.790,0.874`）→ `r8` → `cleanup` → `post`；每轮 `device_kill_app.py` + `device_recognize_evidence.py --snapshot-json`；`dark`/`d16` skipped。
5. 手动轮录屏：机主发群 → `tools/notify/lark_fetch.py` 抓入 `tools/notify/inbox/` → 复制 `manual/R3C.mov`、`manual/R4.mov` → `discover_manual_verify.py`（expect/forbid 口径见 checklist §2）。
6. 生成 manifest：`py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha efc6607c --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json --device-slices recognize`；跑 `m7_evidence_selftest.py`（真实 v3-M7 项应 PASS），冻结证据。
7. 按 `efc6607c`/CI #68 更新 `judge-s1-request.md`、`judge-v3.md` 回填事实 → 独立裁判 → `judge-s1.md` → 回填本索引 §0/§6、checklist §8.7、计划 §6、FR-TRACE。

## 6 真机执行结果
- **旧 build `099da8fb` sweep（2026-12-16，已归档 `device/recognize-099da8fb/`；不作为任何后续 build 证据）**：预算 16/16；`pre → probe → r1(第2跑 28/28) → r2(第3跑 29/29) → r3a(11/11) → r3b(4 次，红) → r3c(手动) → r4(自动 10/10+手动) → r5(25/25) → r6a(第2跑 19/19) → r6b(15/15) → r7(27/27+2 diff) → r8(第2跑 38/38) → cleanup(25/25) → post`；`post == pre`；唯一产品缺陷 r3b `tooQuiet` 不可达（checklist §8.5/§8.6）；预算与发现见 checklist §8.1。
- **`2391140b`（2026-12-17 01:33–11:15，已归档 `device/recognize-2391140b/`；不以本 build 交付）**：`pre` 基线干净（0/0/0/12 秒/system/收藏 `你比从前快乐`/旧版未变/音频干净）；自动轮 `r1 28/28`（早命中 晴天/周杰伦、仅酷狗、历史 `[晴天]`）、`r2 29/29`、`r3a 11/11` 全 PASS；`r3b` 两次失败：attempt1（11:01，未遮麦）`这次没听出来` + 诊断 `peak=0.0196,rms=0.0052,active=11.63`、kugou ok=0/netEase ok=0；attempt2（11:13，遮麦）结果仍 `这次没听出来`，诊断页被外部点按冲乱未打开（`probe_08/10/12/14/15/16` 为证；完整分析见 checklist §8.7）。完整识别 5 次（r1、r2、r3a、r3b×2）。
- **`efc6607c` sweep（2026-12-17 21:26–22:38；完成）**：装包 `build/signed/JZ 音乐_2.5.0_20261217212639.ipa`（4,294,145B）→ 旧数据保留；清理临时轮（`M7_REC_CLEANUP` 25/25 + clean-cache）→ **pre** 干净（`21:29:40`：0/0/0/12 秒/system/收藏 `你比从前快乐`/旧版未变/音频干净/缓存空）；**r1 28/28 PASS**（`21:46`：早命中 晴天/周杰伦、仅酷狗 ok=5、无 netease、历史 `[晴天]`、音频干净）；**r2 29/29 PASS**（`21:54`：早命中、主+其它版本队列、`otherrow=(加速挑战版)`、历史仍 1）；**r3a 11/11 PASS**（`21:58`：白噪声→`这次没听出来`+`再听一次`、历史仍 1、`recent=4`、音频干净）；**r3b 20/20 PASS**（`22:06`：遮麦→`几乎没听到声音`+`再试一次`；诊断 `recognize.capture:peak=0.0146,rms=0.0036,active=0.00,wmed=0.0037,wmax=0.0044,act0.004=2.54,act0.010=0.00,act0.020=0.00`、`recognize.capture.early:peak=0.0144,rms=0.0034,active=0.00,wmed=0.0034,wmax=0.0045,act0.004=0.57,act0.010=0.00`、`recognize.early.kugou:skip-silent`、无 `recognize.channel.*`；历史仍 1、音频干净；attempt1 19/20 因 `skip-silent` OCR 折行→修 `expect_text` 跨行匹配 `17514fe6` 后重跑 20/20，attempt1 归档 `r3b_silent/attempt1-ocrwrap/`）；**r3c 离线手动轮 PASS**（`manual/R3C.mov` 10,530,604B/49.4s/33 帧：`识别没成功`/`酷狗通道`/`网易通道`/`检查网络`/`再试一次` 各 4 帧、forbid 0；实际原因「网络不可用，等网恢复后重试」；`r3c_offline/snapshot.json` 历史仍 1、音频干净）；**r4 自动轮 10/10 PASS**（`22:18`：无权限文案+可见「去设置」+不聆听/无结果；点去设置→系统设置 JZ 音乐页「麦克风」；attempt1 9/10 因系统设置偶发落 App 列表页→归档 `r4/attempt1-settings-applist/` 重跑）；**r4 机主录屏 PASS**（`manual/R4.mov` 5,876,362B/53.0s/36 帧：`需要麦克风权限` 14、`去设置` 14、`麦克风` 22、`听出来了` 4、`识别依据` 4；forbid 全 0；`r4/snapshot.json` 历史仍 1、音频干净）；**r5 25/25 PASS**（`22:25`：20 秒档→晚 3.2s 起播→`early.kugou:miss`→酷狗 ok=5+网易 ok=3→恢复 12 秒）；**r6a 19/19 PASS**（`22:29`：换《稻香》→历史 `[稻香, 晴天]` 1→2、点第 2 条晴天→队列=历史整列 `来自识曲`）；**r6b 15/15 PASS**（`22:30`：清空→`0 首`+空态）；**r7 27/27 PASS + 2 diff**（`22:32`：暂停/取消/切 Tab/开播放页/再播；diff 均 `changed=true, ratio=0.182292`）；**r8 38/38 PASS**（`22:35`）；**cleanup 25/25 + clean-cache**；**post==pre**（`22:37:49`：0/0/0/12 秒/system/收藏/旧版/音频/缓存全等）。`optional_rounds={"ran":[],"skipped":["d16","dark","probe"]}`。环境波折（非产品，已归档重试）：r1 首跑 PC 音量 22%→6s 早问判太小声、2 条红（`r1/attempt1-lowvol/`）；r1 二跑 USB 隧道瞬断（App 已早命中出结果；`r1/attempt2-usbdrop/`）；r3a 首跑 PC 音量 26%→白噪声判太小声（`r3a_nomatch/attempt1-lowvol/`）；r2/r3a 重跑在 PC 音量 45–50% 下绿（volwatch 100s 稳定 0.500）；r3b attempt1 OCR 折行（`r3b_silent/attempt1-ocrwrap/`）；r4 attempt1 系统设置偶发落 App 列表页（`r4/attempt1-settings-applist/`）。**标定实测**：r1 首跑满 12s（PC 22%）`peak=0.0466,rms=0.0093,active=4.34,wmed=0.0096,wmax=0.0111,act0.004=11.34,act0.010=4.34,act0.020=0.00`；r1 三跑 6s（PC ~26%）`recognize.capture.early:peak=0.0540,rms=0.010…`（截图截断）过门早命中；r3b 遮麦 `act0.004=2.54`（旧线会误判）/`act0.010=0.00`（新线正确落太小声）。**预算**：完整识别 **10/12**（r1×3 含 `attempt2-usbdrop` 计入、r2、r3a×2、r3c、r4、r5、r6a；r3b 0）；通道请求尝试约 15（含离线失败 3）。**证据包**：`manifest.json`（`generated_at=2026-12-17T14:37:56+00:00`=22:37:56+08，mtime 22:37:58）**7 criteria**（6 预设备 + `device/recognize`）+ ci 全绿、`device/recognize` ok、37 checks 全 true、`issues=[]`、`first_captured_at=21:29:40`、`last_captured_at=22:37:49`、shots 542；`m7_evidence_selftest.py` 全 PASS。**独立裁判（2026-12-17）**：`judge-s1.md` **VERDICT: PASS**（无阻断项；7 条非阻断文档/口径建议已回填：criteria 7、预算 10/12、截图口径、过时措辞、缺口登记、时间戳、r6a `\u0026` 观察项；`manifest.json` 冻结后未动）。**本轮交付完成：判据全过 + 裁判 PASS**。

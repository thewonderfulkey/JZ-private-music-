# M7 片 1（识曲）证据索引（修复 build `2391140b` 真机前 v2）

> 状态：**修复 build 真机前（2026-12-17）**——旧 build `099da8fb`（CI #66）真机 sweep 已完成：除 r3b 外全 PASS，r3b 判红（`tooQuiet` 不可达=软件缺陷）；修复 `2391140b`（CI #67 四 job 全绿、本机 927/0、G24 演练通过）已就绪。**2391140b 的整套真机轮次、`manifest.json`、独立裁判待重跑/回填**（时间链要求证据晚于被验 commit；旧 build 真机证据不用于本 manifest）。
> 被验代码：`2391140b`（分支 `v3/m5-library`；工具校准 `14377c35`/`e8f7ffa3`；CI #67，head=`2391140b`）。旧 build：`099da8fb`（CI #66；其真机证据在 `device/recognize/**`，仅作发现记录；见 checklist §8）。
> 判据：`docs/dev/v3-M7-plan.md` §0.1 R1–R16、§1 S1-1~S1-14、§3 缺口；真机清单 `docs/dev/v3-M7-S1-device-checklist.md`；判决标准 `tools/dev/judge-v3.md`「判决标准（M7 片 1 识曲…）」段；追溯 `docs/requirements/FR-TRACE.md` M7 片 1 段。

## 0 一页状态（2391140b 真机前）

| 项 | 结果 | 证据 |
|---|---|---|
| 本机 `verify.sh` | **20 闸 + 20 考试**（40 项）+ `swift test` **927 / 0 failures**（基线 927；0 skip）+ pbxproj **108 对象 / 3 target** | `local-verify.txt`、`gates.txt`、`swift-test.txt`（均在 `2391140b` commit 23:39 之后重生成：23:45/23:47） |
| G24 闸 + 考试 + 变异演练 | 真实仓库 0 命中；M1–M4 预期红 +「G24 变异演练通过」（HEAD=`2391140b`，169.5s） | `gates.txt`、`g24-recognize-drill.log` |
| CI run #67（`2391140b`） | **四 job 全 success**；UI **86 / 0 / 0 / TEST SUCCEEDED**（3745.6s）；IPA `JZ-Music-v2.5.0-2391140-r67-ios-unsigned.ipa`（4,155,148B，2.5.0(1)） | `ci/run.json`、`ci/jobs.json`、`simulator/`、`ipa/` |
| 旧 build `099da8fb` 真机 sweep | ✅ 除 r3b 外全 PASS（预算 16/16：r1 第2跑 28/28、r2 第3跑 29/29、r3a 11/11、r3b 4 次判红、r3c 手动、r4 自动+手动、r5 25/25、r6a 第2跑 19/19、r6b 15/15、r7 27/27+2 diff、r8 第2跑 38/38、cleanup 25/25、post==pre） | `device/recognize/**`、checklist §8（§8.5 finding、§8.6 修复） |
| `2391140b` 真机 D-REC | **未执行**（需老板新批预算 + r3c/r4 录屏；整套重跑） | 待重跑 `device/recognize/**` |
| 独立裁判 | **未送审** | `judge-s1-request.md`（待按 2391140b 更新）、`judge-s1.md` 待落盘 |

## 1 CI run #67 事实（`2391140b`，2026-12-17）

- run：https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/49835533045（#67）。**四 job 全 success**：gates、logic、ipa、simulator。
- `simulator/build/v3-uitest.log`：**86 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（3745.643s；既有 74 条 + `RecognizeUITests` 12 条全过；`quiet` 场景仍为「几乎没听到声音」）。
- logic：`swift-test.txt` 实测 `Executed 927 tests, with 0 failures`（基线 927）；CI logic 同跑 `verify.sh`。
- IPA：`JZ-Music-v2.5.0-2391140-r67-ios-unsigned.ipa`（4,155,148B；版本仍 2.5.0(1)；artifact 已取到 `ipa/`）。
- 与旧 build `099da8fb`（CI #66）的差异：r3b `tooQuiet` 判据修复（`RecognizeSilenceRule` 200ms 窗 AC-RMS + 有效时长；6s 早问静音不发请求；诊断 `recognize.capture:peak/rms/active`；删单一 peak 判据）+ 新增/改写单测（`RecognizeSilenceTests` 8 条 + 引擎 3 条；夹具 PCM 改 AC 方波；`testRecognizePoliciesNormalizeAndConstants` 改断言新阈值；基线 917→927）；工具校准 `tap_var`、r8 `target_y`、r3b 诊断页 expect（非产品代码）。
- 旧 build 历史：CI #66（`099da8fb`）四 job success（UI 86/0/0；IPA `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`）；#61–#65 的编译/UI 修复链见 `manifest-pre-device-099da8fb.json` 与 git 历史。
- 本机证据均晚于 `2391140b` commit（`2026-12-16T23:39:10+08:00`）：`local-verify.txt` 23:45、`gates.txt` 23:47、`swift-test.txt` 23:45、`g24-recognize-drill.log` 23:54（HEAD=`2391140b`）、CI 证据于 01:06 取回。
- 预设备 manifest：`manifest-pre-device.json`（`--code-sha 2391140b`；生成时用 `--device-slices __none__` 排除旧 build 的 device 证据；6 个 criteria 全绿）；旧 build 的预设备清单归档为 `manifest-pre-device-099da8fb.json`（历史：917 tests、CI #66）。最终 `manifest.json` 在 2391140b 真机 sweep 后生成。

## 2 真机轮次与 checks 对应

- 轮次目录（`evidence/v3-M7/device/recognize/<轮>/`）：`pre` →（`probe` 可选）→ `r1` → `r2` → `r3a_nomatch` → `r3b_silent` → `r3c_offline` → `r4` → `r5` → `r6a_history` → `r6b_clear` → `r7` → `r8` → `cleanup` → `post`；可选 `dark`、`d16`（默认 skipped）。
- **checks**：必选 20 项 + 附加 17 项 + `probe_no_audio_files` = 38；做 `dark`/`d16` 各 +1 → 40。**r3b 的 check 17 `r3_silent_copy` 已扩到诊断页**（新增 `r3b-diag-capture`/`r3b-diag-early`/`r3b-diag-skip-silent`/`r3b-diag-no-kugou`/`r3b-diag-no-netease`；场景共 20 条结果，最小条数仍 ≥10）。
- 最小结果条数：r1 24 / r2 24 / r3a 10 / r3b 10 / r3c 8 / r4 9 / r5 21 / r6a 16 / r6b 12 / r7 22 / r8 32 / cleanup 20；probe 6 / dark 10 / d16 12。
- 手动轮：`r3c_offline`（飞行模式+外放→通道失败；机主录屏 → `discover_manual_verify.py` → `r3c_offline/manual-report.json`）；`r4`（系统设置关/开麦克风；机主配合 + `r4/manual-report.json`）。
- 预算：旧 build 实际 16/16（老板批 14→15→16；含场景校准重跑）；**新 build 待老板批（建议上限 12）**；清单必选 8 次完整识别 + 重试余量；r3b 静音应 0 通道请求；顺序、不并发、不重试；遇 429/403/验证码立即停并记录。

## 3 判据 → 证据映射（S1-1~S1-14；2391140b 真机项待重跑）
| 判据 | 本机/CI/模拟器证据 | 真机证据（2391140b 待跑） |
|---|---|---|
| S1-1 状态机/取消/离开自动停 | `RecognizeEngineTests`（cancel/restart/duration）; UI `testRecognizeStartsCountdownAndCancels` | r7 |
| S1-2 采集/暂停/隐私/权限/静音 | `RecognizeEngineTests`（pause order/permission/capture/`testTooQuietFailsAndThresholdBoundaryPasses`/`testSingleClickDoesNotUnlockChannels`/`testQuietEarlySnapshotSkipsAskButAudibleFullStillQueriesBoth`）+ `RecognizeSilenceTests`（8 条）; G24 R3/R4; UI `testNoPermissionShowsSettingsGuidance`/`testQuietEnvironmentShowsTooQuietCopy` | r1、r3b（含诊断页 5 条）、r7、`*no_audio_files` |
| S1-3 双通道/早问/并行/失败/降级 | `RecognizeEngineTests`（early hit/full dual/kugou-only/netease-only/both fail/empty）；`RecognizeProtocolTests`；G24 R1；UI `testChannelFailureShowsReason`/`testNeteaseUnavailableDegradesToKugou` | r1（早命中+仅酷狗诊断）、r5（20s 满时长两通道）、r3c（离线通道失败） |
| S1-4 结果闸 | `RecognizeRulesTests`（clip/cover/live/singer/duration/fallback）; `RecognizeEngineTests`; UI `testClipIsNotChosenAsMain`/`testSameNameOtherSingerDoesNotAutoplay`/`testCoverFallsBackToPlatformOriginal` | r1/r2 |
| S1-5 结果卡同源/标签 | `RecognizeRulesTests`（badge/evidence）; UI `testMainPlayQueuesMainPlusOtherVersions`; G24 R6 | r1/r2 |
| S1-6 其它版本/队列 | `RecognizeRulesTests`（otherVersions/limit10/sort/dedupe）; UI `testMainPlayQueuesMainPlusOtherVersions`/`testOtherVersionRowQueuesOtherVersions`; G16+G24 R2 | r2 |
| S1-7 历史 | `RecognizeEngineTests`（history forward/write）; `LibraryStoreTests` 既有; UI `testHistoryAppearsPlaysAndClears`; G24 R4 | r1/r6a/r6b |
| S1-8 E7 搜索不写历史 | `RecognizeRulesTests.testSearchKeywordsLimitsAndRecordHistoryFalseForCandidateAndBroad`; `RecognizeEngineTests.testEarlyMissThenFullRunQueriesBothChannels`; `SearchEngineTests` 既有 | r1（search 不增） |
| S1-9 设置时长消费 | `RecognizeRulesTests.testRecognizePoliciesNormalizeAndConstants`; `RecognizeEngineTests.testDurationNormalizationDrivesCountdownAndTotal`; UI `testRecognizeStartsCountdownAndCancels`; `SettingsUITests` 既有 | r5 |
| S1-10 UI 状态/可读/相邻面 | `RecognizeUITests` 12 条 + 既有 74 条；G12/G15/G02 | r8/dark |
| S1-11 G24 闸/考试/演练 | 20 闸+20 考试；`g24-recognize-drill.log`（HEAD=2391140b） | — |
| S1-12 相邻面回归 | CI #67 四 job；`run_all`；pbxproj；旧线冻结 | r8 |
| S1-13 真机前停止线 | 本索引 + checklist §8.6 | — |
| S1-14 真机 D-REC | — | **2391140b 待整套重跑**（含 r3b 新判据）+ `judge-s1.md` |

## 4 诚实缺口（与计划 §3 / FR-TRACE / checklist §8 一致）
1. **旧 build `099da8fb` 的真机证据对 `2391140b` 无效**：时间链要求全部真机证据 `captured_at ≥ 2391140b` commit；需在新包上整套重跑（含 r3c/r4 录屏）；旧 build 的 sweep 只作发现记录。
2. **r3b 修复待新 build 真机复测**：阈值用旧安卓实测的 -48dB 线（窗 RMS ≥0.004、有效 ≥1s、首尾裁 0.5s）；新 build 的 r3b 诊断页会记录 `peak/rms/active`，据此标定；新 build 若仍非「几乎没听到声音」→ 如实判红并调整。
3. 其它版本搜索行的跨平台原唱继承未接（v3 搜索无 `OriginalInfo`）：搜索补入行不标「原唱」；主结果/兜底按酷狗候选 `is_original`。
4. D-16 真机删资产降级未做：本机单测 + UI `testNeteaseUnavailableDegradesToKugou` 覆盖；`d16` 可选轮默认 skipped。
5. `Info.plist`「不上传」文案与酷狗/网易协议事实冲突：本轮未改（需老板/需求拍板；建议改「不在本机保存，片段只发送给酷狗/网易识别服务」）。
6. 暂停旧歌恢复不重新独占会话（`PlaybackEngine` 只在 `.load` `activateForPlayback`）：新结果起播独占正常；S3 `AudioSessionArbiter` 收口。
7. 识别成功率不做统计门（需求 A2 的 10 次统计留 M9）；真机是场景样本。
8. 旧 build 的 r6a 证据链副作用：`r6a_history/before.json` count=2（attempt1 副产物）≠ r5 count=1 → `r6_history_tap_play` 在旧 build 红；未改判据。**新 build 干净顺序重跑**（r5 count1 → r6a before 1 → after 2）应恢复；r6a 场景已改 `tap_var`。
9. 首次麦克风权限弹窗仍未观测（装包前已授权；r4 只覆盖关闭→去设置→开启）；`dark` skipped；App Intents 自动开录留 M8；心动 S2、助眠 S3 未开始。

## 5 `2391140b` 真机段执行入口（新预算批准后照 checklist §0–§3）
1. CI #67 四 job 全绿：✅；artifact 已取（`ci/ipa/simulator` 更新）；`manifest-pre-device.json` 六 criteria 全绿。
2. 签名装包：`py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M7/ipa/JZ-Music-v2.5.0-2391140-r67-ios-unsigned.ipa" --out build/signed`。
3. `device_kill_app.py` → `device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/pre/snapshot.json`（按 checklist §0.1 核对基线；旧 build 设备证据会被新轮次覆盖，r3b attempt4 已归档）。
4. 按 checklist §1/§2/§3 跑 `probe`（可选校准）→ `r1..r8` → `cleanup`/`post`；每轮 `mtc_runner.py --lease lead-mtc` + `device_recognize_evidence.py --snapshot-json`；r3b 用新场景（诊断页 5 条 expect）；手动轮 `r3c`/`r4` 机主配合录屏 → `discover_manual_verify.py`；`dark`/`d16` 按预算 skipped。
5. 生成 manifest：`py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha 2391140b --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json --device-slices recognize`；跑 `m7_evidence_selftest.py`（真实 v3-M7 项应 PASS），冻结证据。
6. 按 2391140b/CI #67 更新 `judge-s1-request.md`（被验代码、CI、927 tests、G24 HEAD、新 IPA、真机事实）→ 独立裁判 → `judge-s1.md` → 回填本索引 §0/§6、checklist §8、计划 §6、FR-TRACE。

## 6 真机执行结果
- **旧 build `099da8fb` sweep（2026-12-16，已归档；不作为 2391140b 证据）**：预算 16/16；`pre → probe → r1(第2跑 28/28) → r2(第3跑 29/29) → r3a(11/11) → r3b(4 次，红) → r3c(手动) → r4(自动 10/10+手动) → r5(25/25) → r6a(第2跑 19/19) → r6b(15/15) → r7(27/27+2 diff) → r8(第2跑 38/38) → cleanup(25/25) → post`；`post == pre`；唯一产品缺陷 r3b `tooQuiet` 不可达（已修，checklist §8.5/§8.6、`r3b_silent/FINDING-too-quiet.md`）；预算与发现见 checklist §8.1。
- **`2391140b` sweep**：**未执行**（待老板批新预算 + r3c/r4 录屏）。回填项：轮次/条数、识别/通道请求数、r3b 诊断值（peak/rms/active/无 channel）、r6a 干净历史链、手动轮录屏/帧、`manifest.json` 生成时间与 `device/recognize` checks、`optional_rounds`、裁判结果。

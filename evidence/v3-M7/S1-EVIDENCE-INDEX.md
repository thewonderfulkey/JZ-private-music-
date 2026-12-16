# M7 片 1（识曲）证据索引（真机前定稿 v1.0 → 真机后回填 §6）

> 状态：**真机前定稿（2026-12-16）**——代码/本机/CI/模拟器 + 真机准备全部完成；真机 D-REC 轮次、`manifest.json`、独立裁判 `judge-s1.md` 在下一段（机主接手机）完成后回填 §6。
> 被验代码：`099da8fb`（分支 `v3/m5-library`；主体 `d6540eb6` → `56feebeb` → `1444c77a` → `5859276b` → `cbabb5b7` → `099da8fb`，后五笔为 CI 编译/UI 用例/时序修复；见 §1）。真机段不改产品代码；若改了必须重跑 CI 并换 `--code-sha`。
> 判据：`docs/dev/v3-M7-plan.md` §0.1 R1–R16、§1 S1-1~S1-14、§3 缺口；真机清单：`docs/dev/v3-M7-S1-device-checklist.md` v1.0；判决标准：`tools/dev/judge-v3.md`「判决标准（M7 片 1 识曲…）」段；追溯：`docs/requirements/FR-TRACE.md` M7 片 1 段。

## 0 一页状态（真机前）

| 项 | 结果 | 证据 |
|---|---|---|
| 本机 `verify.sh` | **20 闸 + 20 考试**（40 项）+ `swift test` **917 / 0 failures**（基线 917；0 skip）+ pbxproj **108 对象 / 3 target** | `local-verify.txt`、`gates.txt`、`swift-test.txt`（均在最终代码 `099da8fb` 之后重生成） |
| G24 闸 + 考试 + 变异演练 | 真实仓库 0 命中；62 红 + 12 绿 + 3 环境；M1–M4 预期红 +「G24 变异演练通过」（HEAD=`099da8fb`，mtime 18:31，161.9s） | `gates.txt`；`g24-recognize-drill.log` |
| CI run #66（`099da8fb`） | **四 job 全 success**；UI **86 / 0 / 0 / TEST SUCCEEDED**（识曲 12 条全过、既有 74 条全过）；IPA `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`（4,149,913B，三资产/Info.plist 预检通过）；识曲 6 张截图 | `ci/run.json`、`ci/jobs.json`、`simulator/`、`ipa/`（`ci_fetch_v3.py --sha 099da8fb --round v3-M7 --require-success`） |
| 真机准备 | checklist v1.0、14 个 `M7_REC_*.json`（268 唯一 id）、`device_recognize_evidence.py` selftest 15 PASS、`evidence_v3.py` `device/recognize` 38 checks（+dark/d16=40）、`m7_evidence_selftest.py` 33 PASS + 1 SKIP | `docs/dev/v3-M7-S1-device-checklist.md`、`tools/dev/scenarios/mtc/M7_REC_*.json`、`tools/dev/device_recognize_evidence.py`、`tools/dev/m7_evidence_selftest.py` |
| 真机 D-REC | **未执行**（下一段，机主接手机） | `device/recognize/**` 待落盘 |
| 独立裁判 | **未送审**（真机后） | `judge-s1-request.md`、`judge-s1.md` 待落盘 |

## 1 CI run #66 事实（`099da8fb`，2026-12-16）
- run：https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/49774895469（#66）。**结论：四 job 全 success**；simulator 首次排队 15 分钟被 GitHub 取消（未开始）→ `rerun-failed-jobs` 后成功（同 run #66 / 同 head_sha `099da8fb`）。历史：
  - **#61**（`d6540eb6`）：gates/logic 绿；ipa 红（`RecognizeStage` 缺 `import JZDomain` + 倒计时动画 duration 类型）→ `56feebeb`。
  - **#62**（`56feebeb`）：gates/logic/ipa 绿；simulator 红（`RecognizeUITests` 历史队列断言缺 `lastTitle:`，UI 测试 target 编译失败）→ `1444c77a`。
  - **#63**（`1444c77a`）：gates/logic/ipa 绿；simulator 红：**86 tests / 8 failures**，全部为 `RecognizeUITests`（既有 74 条 0 失败；7 条漏 `tapStage()` + 倒计时首值/重试取消时序）→ `5859276b`（补 `tapStage()` + 节拍）→ `cbabb5b7`（noMatch 节拍 1000ms/超时 16s）。
  - **#64**（`5859276b`）：被 #65 取代（`cancel-in-progress`）。
  - **#65**（`cbabb5b7`）：gates/logic/ipa 绿；simulator 红：**86 tests / 1 failure**（`testRecognizeStartsCountdownAndCancels` 的菜单禁用断言；其余 11 条 Recognize 全过、既有 74 条全过；5 张识曲截图）→ `099da8fb`（菜单禁用改验真实按钮 AX + 行为；`RecognizeModel.setRecognizeSeconds` 加忙碌守卫）。
  - **#66**（`099da8fb`）：**最终代码**；四 job 全 success（simulator 重跑通过）。
- jobs（#66）：gates success、logic success（本机/`swift-test.txt` 实测 `Executed 917 tests, with 0 failures`；CI logic 跑同一 `verify.sh` 逻辑段与基线 917，job success）、ipa success、simulator success（`rerun-failed-jobs`）。
- UI 实测（`simulator/build/v3-uitest.log`）：**86 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（既有 74 条全过 + `RecognizeUITests` 12 条全过；`RecognizeUITests` 套件 12 条名单见 judge-v3 M7 段）。
- artifact：`v3-simulator-evidence`（`evidence/v3-M7/simulator/`：`build/v3-uitest.log`、`build/a1-drill-result.log`、`evidence-v3-shots/recognize/{listening,result,versions,no-match,no-permission,history}.png`、`build/v3-sim-build.log`）；`JZ-Music-v3-m0-ios-ipa`（`JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`，2.5.0(1)，4,149,913B）。
- **IPA 预检（本机读 artifact）**：三资产在 `Payload/JZMusicHelper.app/` 根（`afp_wasm_b64.js` 308272B sha256 `c6aa4616…`、`sandbox.bundle.js` 89115B `1790063f…`、`recognizer.html` 1784B `994e691f…`，与旧版/源码逐字节一致 → D-16 资源确实进包）；`Info.plist`：`CFBundleShortVersionString=2.5.0`、`CFBundleVersion=1`、`NSMicrophoneUsageDescription` 存在、`UIBackgroundModes=["audio"]`、`UIFileSharingEnabled=true`；主二进制 13,434,688B、Widget 1,860,544B。
- **manifest 读法提醒**：`criteria[id=g24-recognize-drill.log]` 的 `executed=64 / failures=6` 来自演练 M1 变异后 `RecognizeRulesTests` 的**预期红**（演练内部子步骤，日志明写「M1 预期红」）；该 criterion `ok=True` 的依据是 `✔ M1`…`✔ M4` + 「G24 变异演练通过」，不是 0 failures。
- 真机前 manifest：`evidence/v3-M7/manifest-pre-device.json`（`--code-sha 099da8fb`，本地+CI+模拟器/G24 criteria 全绿、时间链通过；**不含** `device/recognize`；真机后按 §5 步骤 5 重新生成 `manifest.json`）。
- CI 事实以 `manifest.criteria[*]` 与 `manifest.ci` 为准；本文件不替代 manifest。

## 2 真机轮次与 checks 对应（真机后逐项回填）
- 轮次目录（`evidence/v3-M7/device/recognize/<轮>/`）：`pre` →（`probe` 可选）→ `r1` → `r2` → `r3a_nomatch` → `r3b_silent` → `r3c_offline` → `r4` → `r5` → `r6a_history` → `r6b_clear` → `r7` → `r8` → `cleanup` → `post`；可选 `dark`、`d16`（默认 skipped）。
- **checks 总表见 checklist §5 / `tools/dev/evidence_v3.py` `device_recognize_entry`**：必选 20 项 + 附加 17 项 + `probe_no_audio_files` = 38；做 `dark`/`d16` 各 +1 → 40。
- 最小结果条数：r1 24 / r2 24 / r3a 10 / r3b 10 / r3c 8 / r4 9 / r5 21 / r6a 16 / r6b 12 / r7 22 / r8 32 / cleanup 20；probe 6 / dark 10 / d16 12。
- 手动轮：`r3c_offline`（飞行模式+外放→通道失败；机主录屏 → `discover_manual_verify.py` 抽帧 OCR → `r3c_offline/manual-report.json`）；`r4`（系统设置关/开麦克风；机主配合 + `r4/manual-report.json`）。
- 预算：整个真机片 ≤10 次完整识别尝试；顺序、不并发、不重试；遇 429/403/验证码立即停并记录（checklist §0.5）。

## 3 判据 → 证据映射（S1-1~S1-14；真机项待回填）
| 判据 | 本机/CI/模拟器证据 | 真机证据（待跑） |
|---|---|---|
| S1-1 状态机/取消/离开自动停 | `RecognizeEngineTests`（cancel/restart/duration）; UI `testRecognizeStartsCountdownAndCancels` | r7 |
| S1-2 采集/暂停/隐私/权限/静音 | `RecognizeEngineTests`（pause order/permission/capture/tooQuiet）; G24 R3/R4; UI `testNoPermissionShowsSettingsGuidance`/`testQuietEnvironmentShowsTooQuietCopy` | r1、r3b、r7、`*no_audio_files` |
| S1-3 双通道/早问/并行/失败/降级 | `RecognizeEngineTests`（early hit/full dual/kugou-only/netease-only/both fail/empty）; `RecognizeProtocolTests`; G24 R1; UI `testChannelFailureShowsReason`/`testNeteaseUnavailableDegradesToKugou` | r1（早命中+仅酷狗诊断）、r5（20s 满时长两通道）、r3c（离线通道失败） |
| S1-4 结果闸 | `RecognizeRulesTests`（clip/cover/live/singer/duration/fallback）; `RecognizeEngineTests`; UI `testClipIsNotChosenAsMain`/`testSameNameOtherSingerDoesNotAutoplay`/`testCoverFallsBackToPlatformOriginal` | r1/r2 |
| S1-5 结果卡同源/标签 | `RecognizeRulesTests`（badge/evidence）; UI `testMainPlayQueuesMainPlusOtherVersions`; G24 R6 | r1/r2 |
| S1-6 其它版本/队列 | `RecognizeRulesTests`（otherVersions/limit10/sort/dedupe）; UI `testMainPlayQueuesMainPlusOtherVersions`/`testOtherVersionRowQueuesOtherVersions`; G16+G24 R2 | r2 |
| S1-7 历史 | `RecognizeEngineTests`（history forward/write）; `LibraryStoreTests` 既有; UI `testHistoryAppearsPlaysAndClears`; G24 R4 | r1/r6a/r6b |
| S1-8 E7 搜索不写历史 | `RecognizeRulesTests.testSearchKeywordsLimitsAndRecordHistoryFalseForCandidateAndBroad`; `RecognizeEngineTests.testEarlyMissThenFullRunQueriesBothChannels`; `SearchEngineTests` 既有 | r1（search 不增） |
| S1-9 设置时长消费 | `RecognizeRulesTests.testRecognizePoliciesNormalizeAndConstants`; `RecognizeEngineTests.testDurationNormalizationDrivesCountdownAndTotal`; UI `testRecognizeStartsCountdownAndCancels`; `SettingsUITests` 既有 | r5 |
| S1-10 UI 状态/可读/相邻面 | `RecognizeUITests` 12 条 + 既有 74 条；G12/G15/G02 | r8/dark |
| S1-11 G24 闸/考试/演练 | 20 闸+20 考试；`g24-recognize-drill.log` | — |
| S1-12 相邻面回归 | CI 四 job；`run_all`；pbxproj；旧线冻结 | r8 |
| S1-13 真机前停止线 | 本索引 + checklist §7 | — |
| S1-14 真机 D-REC | — | `device/recognize/**` + `judge-s1.md` |

## 4 诚实缺口（与计划 §3 / FR-TRACE / checklist §6 一致）
1. 其它版本搜索行的跨平台原唱继承未接（v3 搜索无 `OriginalInfo`）：搜索补入行不标「原唱」；主结果/兜底按酷狗候选 `is_original`。
2. D-16 真机删资产降级未做：本机单测 + UI `testNeteaseUnavailableDegradesToKugou` 覆盖；`d16` 可选轮默认 skipped。
3. `Info.plist`「不上传」文案与酷狗/网易协议事实冲突：本轮未改（需老板/需求拍板；建议改「不在本机保存，片段只发送给酷狗/网易识别服务」）。
4. 暂停旧歌恢复不重新独占会话（`PlaybackEngine` 只在 `.load` `activateForPlayback`）：新结果起播独占正常；S3 `AudioSessionArbiter` 收口。
5. 识别成功率不做统计门（需求 A2 的 10 次统计留 M9）；真机是场景样本（≤10 次尝试）。
6. 真机端到端全部未验（权限/真实双通道/网易 wasm 挂载/音频会话/静音阈值/离线/去设置）；App Intents 自动开录留 M8；心动 S2、助眠 S3 未开始。

## 5 真机段执行入口（下一段照 checklist §0–§3）
1. 确认 CI #66 四 job 全绿；`py -3.14 tools/dev/ci_fetch_v3.py --sha 099da8fb --round v3-M7 --require-success`。
2. 签名装包：`py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M7/ipa/JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa" --out build/signed`。
3. `device_kill_app.py` → `device_recognize_evidence.py --snapshot-json evidence/v3-M7/device/recognize/pre/snapshot.json`（按 checklist §0.1 核对基线）。
4. 按 checklist §1/§2/§3 跑 `probe`（可选校准）→ `r1..r8` → `cleanup`/`post`；每轮 `mtc_runner.py --lease lead-mtc` + `device_recognize_evidence.py --snapshot-json`；手动轮 `r3c`/`r4` 机主配合录屏/操作 → `discover_manual_verify.py`。
5. 生成 manifest：`py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha 099da8fb --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json --device-slices recognize`；重跑 `m7_evidence_selftest.py`（真实 v3-M7 项应转 PASS）。
6. **重生成真机前本机证据（代码 commit `099da8fb` 之后）**：✅ 已完成（drill mtime 18:31、verify 18:32、gates 18:34，均 ≥ `commit_time` 18:26:27；`manifest-pre-device.json` 时间链通过）。真机段不改代码；若改代码须整套重来（重跑 CI + 重生成四件套）。
7. 写 `judge-s1-request.md` → 起独立裁判（`tools/dev/judge-v3.md`「M7 片 1 识曲」段；不读源码/不改文件/不信 declarations）→ `judge-s1.md`（VERDICT/REASONS/MUST_FIX）→ 有 MUST_FIX 先补/修再重判 → PASS 后回填本索引 §0/§6、checklist §8、计划 §6、FR-TRACE（真机项改「已验（真机）」并附证据路径）。

## 6 真机执行结果（待下一段回填）
- 真机：iPhone 15（iOS 27.2.1）；被验包 `JZ-Music-v2.5.0-099da8f-r66-ios-unsigned.ipa`（签名后安装）。
- 轮次/条数/checks：待回填。
- 实际识别次数/通道请求数/歌名/徽标/重试：待回填。
- 手动轮（r3c/r4）实际文案/录屏/帧：待回填。
- `manifest.json` 生成时间/`device/recognize` checks（38/40）/`optional_rounds.ran/skipped`：待回填。
- 裁判：待回填。

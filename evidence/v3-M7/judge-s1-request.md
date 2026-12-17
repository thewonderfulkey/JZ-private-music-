# M7 片 1（识曲）独立裁判请求（二次标定 build `efc6607c`；真机后定稿）

> 状态：**二次标定 build 真机前草稿（2026-12-17 13:40）**——被验对象、判据链、CI/本机事实已按 `efc6607c` 定稿；**真机 D-REC 轮次、`device/recognize` 事实、`manifest.json` 生成时间在真机 sweep 后回填**（搜 `【真机后回填】`），回填后去掉标记再送独立裁判。
> 请求独立裁判只读证据、盲审并给出 `VERDICT / REASONS / MUST_FIX`；裁判不要读产品源码、不要改任何文件、不要相信 `declarations` 自述，只核对 manifest 的 facts、CI、日志/截图/字节证据互证。

## 1 被验对象

- **被验代码**：`efc6607c`（分支 `v3/m5-library`；`manifest.git.commit = efc6607c`，`git.commit_time = 2026-12-17T12:21:37+08:00`）。其后只应有工具/证据/文档提交：`32fc03b3`（r5 诊断页滚动改 `target_y=0.60`，`[skip ci]`）、`90886b3c`（预设备文档+证据，`[skip ci]`）及真机后文档/证据提交；**真机阶段不得改产品代码**（若改必重跑 CI 并换 `--code-sha`）。
  - **真机修复链**：`099da8fb`（CI #66；旧 build 真机 sweep 除 r3b 外全 PASS，暴露 r3b `tooQuiet` 不可达）→ `2391140b`（CI #67；`RecognizeSilenceRule` 200ms 窗 AC-RMS + 有效时长、6s 静音不发早问、诊断 `peak/rms/active`；本机 927/0；真机自动轮 `r1 28/28`、`r2 29/29`、`r3a 11/11` PASS，但 r3b 两次仍 `noMatch`：安静底噪 rms 0.0052 > 旧线 0.004）→ **`efc6607c`**（CI #68；阈值 `0.004→0.010`、窗口 RMS 分布 `wmed/wmax` + 多门槛探针 `act0.004/0.010/0.020`、6s 早问也记画像；单测 927→933）。
- **证据包**：`evidence/v3-M7/manifest.json`（命令：`py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha efc6607c --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json --device-slices recognize`；【真机后回填：generated_at / mtime】）。
- **判据口径**：`docs/dev/v3-M7-plan.md` §0.1 R1–R16、§1 S1-1~S1-14、§3 缺口、§6；真机清单 `docs/dev/v3-M7-S1-device-checklist.md`（§8.7 二次标定；§8 旧 build 发现记录）；判决标准 `tools/dev/judge-v3.md`「判决标准（M7 片 1 识曲…）」段；需求 `docs/requirements/2026-12-12-iOS重写-需求文档.md`（FR-REC-001~011、FR-PLAY-014、FR-SET-005/007、FR-FAV-006、NFR-PRIV-002、E7）；追溯 `docs/requirements/FR-TRACE.md` M7 片 1 段。
- **可核对材料（只读）**：`manifest.json`、`manifest-pre-device.json`、`ci/run.json`、`ci/jobs.json`、`ipa/JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`、`local-verify.txt`、`gates.txt`、`swift-test.txt`、`g24-recognize-drill.log`、`simulator/build/v3-uitest.log`、`simulator/build/a1-drill-result.log`、`simulator/build/v3-sim-build.log`、`simulator/evidence-v3-shots/recognize/**`、`device/recognize/**`、`S1-EVIDENCE-INDEX.md`、`docs/dev/v3-M7-plan.md`、`docs/dev/v3-M7-S1-device-checklist.md`、`docs/requirements/FR-TRACE.md`；旧 build 证据归档：`device/recognize-099da8fb/**`、`device/recognize-2391140b/**`（只作发现记录，**不用于本 manifest**）。

## 2 判据链（请逐条核对 manifest 字段与证据字节）

1. **本机判据**：`criteria[id=local-verify.txt].ok=true`，含「✅ 判据全过」；`gates.txt` ok：**20 道闸 + 20 场考试**全绿（含 **G24 识曲第二源/隐私** + G24 考试；G01/G02/G03/G06/G09/G15/G16/G19/G21 等回归）、`pbxproj 检查通过：108 个对象，3 个 target`；`swift-test.txt`：`executed=933`、`failures=0`、`min_tests=933`（基线 927→933：`RecognizeSilenceTests` 9→13 + 引擎 `testQuietRoomCalibrationProfileSkipsChannelsAndRecordsDistribution` 1；识曲相关套件 138 条：`RecognizeRulesTests` 56+8、`RecognizeMotionTests` 10、`RecognizeSilenceTests` 13、`RecognizeEngineTests` 32、`RecognizeProtocolTests` 19）；`g24-recognize-drill.log` ok：HEAD=`efc6607c`，M1–M4 预期红 +「G24 变异演练通过」（116.6s；M1 含 G24 R2e + `RecognizeRulesTests.testResolveDurationGateBoundaryAtFiveSeconds` 红；M2/M3/M4 只验 G24，日志自述）。
2. **CI（run #68）**：`ci.ok=true`；`ci.run_number=68`、`ci.head_sha=efc6607c` 与 `manifest.git.commit` 一致；四 job（gates/logic/simulator/ipa）`conclusion=success`（simulator 13:37 完成）；`simulator/build/v3-uitest.log`：**86 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（3628.0s；既有 74 条全过；`RecognizeUITests` 12 条全过，点名见 judge-v3 M7 段）；logic success（本机/`swift-test.txt` 实测 `Executed 933 tests, with 0 failures`）；`ipa` 出 `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`（2.5.0(1)；4,162,462B；**本机预检：三资产在 `Payload/JZMusicHelper.app/` 根、sha256 与源码一致；Info.plist 2.5.0(1)/麦克风文案/audio 后台/文件共享齐全**）；识曲 6 张关键截图在 `simulator/evidence-v3-shots/recognize/{listening,result,versions,no-match,no-permission,history}.png`。
3. **A-1 依赖方向演练**：`criteria[id=build/a1-drill-result.log].ok=true`，输出「A-1 演练通过」；G19 三注入 + G02 注入全红（`simulator/build/a1-*.log`）。
4. **真机：识曲**（【真机后回填】）：`criteria[id=device/recognize].ok=true`、`checks` 全 true、`issues=[]`；必选轮 `pre`/`r1`/`r2`/`r3a_nomatch`/`r3b_silent`/`r3c_offline`/`r4`/`r5`/`r6a_history`/`r6b_clear`/`r7`/`r8`/`cleanup`/`post` 全 `verdict=PASS`、条数 ≥ 下限（pre 基线；r1 24 / r2 24 / r3a 10 / r3b 10 / r3c 8 / r4 9 / r5 21 / r6a 16 / r6b 12 / r7 22 / r8 32 / cleanup 20）；**20 个必选 checks 名逐项 true**：`pre_baseline`、`pre_no_audio_files`、`r1_history_added`、`r1_no_audio_files`、`r1_search_history_unchanged`、`r1_data_unchanged`、`r2_queue_origin`、`r2_current_is_primary`、`r2_alternatives_queue`、`r3_no_match_no_play`、`r3_silent_copy`、`r3_no_fake_result`、`r4_permission_guidance`、`r5_countdown_20`、`r6_history_tap_play`、`r6_history_cleared`、`r7_paused`、`r7_leave_stops`、`r8_data_unchanged`、`cleanup_post_equal_pre`；可选 `probe`/`dark`/`d16` 的 `optional_rounds.ran/skipped` 如实（`d16` 可 skipped，缺口已登记）；`first_captured_at` ≥ `git.commit_time`。
   - **r1（外部声源真实早命中）**：`r1/` 结果卡/播放页/队列逐字段一致；历史 +1；音频扫描无新增；`search_history` 不增；诊断仅 `recognize.channel.kugou`（无 netease）、`recognize.early.kugou:hit`；新 build 另有 `recognize.capture.early`（6s 早问画像）。
   - **r2（其它版本/队列）**：主结果播放 → 队列 = 主 + 其它版本、当前=主、来源「来自识曲」；点第 2 个其它版本 → 队列 = 其它版本整列、当前=所点；历史正常。
   - **r3a / r3b / r3c（没听出来 / 太小声 / 离线失败）**：无结果卡/播放键；文案与重试按钮符合；**r3b 是本次二次标定的核心**：`r3b-diag-capture`/`r3b-diag-early`/`r3b-diag-skip-silent`/`r3b-diag-no-kugou`/`r3b-diag-no-netease` 全中，诊断行含 `wmed/wmax/act0.004/act0.010/act0.020` 与 `recognize.capture.early`，且全程 **0 通道请求**；r3c 由机主录屏抽帧 OCR + 手动报告（`r3c_offline/manual-report.json`）佐证「离线→通道失败可看原因」。
   - **r4（无权限）**：手动轮；文案 + 可见「去设置」；机主操作开权限后回 App 可识别（`r4/manual-report.json` + 快照）。
   - **r5（20s 档双通道）**：倒计时 20；诊断 `recognize.early.kugou:miss` + kugou + netease 两通道；无「早命中」；恢复 12 秒。
   - **r6a / r6b（历史）**：换第 2 首 → 历史 +1 且首条最新；点第 2 条 → 队列 = 历史整列、当前=所点；清空 → 0 首 + 空态 + 3 条提示。
   - **r7（暂停/离开）**：播放中进识曲自动暂停（UI 图标差分 `changed_ratio`）；取消/切 Tab/开播放页自动停；可再播。
   - **r8（回归/相邻面）**：五 Tab/收藏/播放页/设置/四模式/无旧占位/深色；`dark` 可选。
   - **pre/post/cleanup**：收藏/最近/搜索/识曲历史/设置/旧数据与 pre 对齐；`audio_files` 全程无新增（`present:false`/`unexpected:[]`/`scan_errors:[]`）。
5. **时间链**：`manifest.git.commit=efc6607c`；`git.commit_time=2026-12-17T12:21:37+08:00`；本地 `local-verify.txt`（12:27）/`gates.txt`（12:30）/`swift-test.txt`（12:27）/`g24-recognize-drill.log`（12:32）与真机全部 `captured_at` 必须 ≥ 该时间；`device/recognize` 最早 `captured_at` 挂 `log_mtime`，早于 commit → 整条红；`manifest` 同时输出 `first_captured_at` / `last_captured_at`。
6. **诚实缺口**（与计划 §3、FR-TRACE、checklist §8.7 一致，裁判核对是否如实登记而非夸大）：`099da8fb`/`2391140b` 旧 build 真机证据只作发现记录、不用于本 manifest；`2391140b` r3b attempt2 诊断页被外部点按冲乱（非产品；`probe_08/10/12/14/15/16` 为证）；其它版本搜索行跨平台原唱继承未接；D-16 真机删资产未做（`d16` skipped + 单测/UI 降级覆盖）；`Info.plist`「不上传」文案与协议事实冲突（未改，需老板拍板）；暂停旧歌恢复不重新独占会话（S3 收口）；识别成功率统计留 M9；App Intents 留 M8；S2 心动/S3 助眠未开始。

## 3 真机执行摘要（【真机后回填】）

- 真机/系统：iPhone 15（iOS 27.2.1）；被验包 `JZ-Music-v2.5.0-efc6607-r68-ios-unsigned.ipa`（签名后安装，保留旧数据）。
- 轮次与条数：待回填（`manifest.criteria[id=device/recognize].runs`）。
- 完整识别尝试次数 / 通道请求数 / 实际歌名、通道、徽标、重试：待回填。
- r3b 诊断数字（二次标定核心）：待回填（`recognize.capture` 的 `peak/rms/wmed/wmax/act0.004/act0.010/act0.020`、`recognize.capture.early`、是否 0 通道请求）。
- 手动轮 r3c/r4 录屏帧与报告：待回填。
- `optional_rounds.ran/skipped`：待回填（probe skipped、dark/d16 skipped 预期）。
- 真机期间发现并处理的问题（如坐标/滚动校准、现场换歌）：待回填；**不得改口径/造假**。
- 已知未做（如实）：`d16`（需另一个无 wasm 降级包，超出本片出包范围）；`dark` 视真机时间；不补识别成功率统计。

## 4 需要裁判回答的

- 按 `tools/dev/judge-v3.md`「M7 片 1 识曲」输出格式：`VERDICT`、`REASONS`（每条引用 manifest 具体字段/值 / 文件名 / 哈希）、`MUST_FIX`。
- 特别核对：manifest 时间顺序与 `head_sha`（`efc6607c`）；`local-verify`/`gates`/`swift-test`/`g24` 四件套与本机实测数一致（933/0、20+20、108/3、G24 116.6s）；CI #68 四 job、UI 86/0 与 12 条识曲用例、IPA 名/大小；截图 6 张在 `recognize/`；真机 20 必选 checks 逐项 true、runs 条数下限、`device/recognize` 时间链；r1/r2/r5/r6/r7 关键事实（早命中仅酷狗、双通道、队列整列、历史整列、暂停/离开）；**r3b 二次标定：`几乎没听到声音` + 0 通道请求 + 诊断数字落在 0.010 之下**；`audio_files` 无新增；pre/post/cleanup 对齐；`r3c`/`r4` 手动轮 OCR/报告与快照；诚实缺口是否如实登记；旧 build 证据是否确实未混入本 manifest。
- **不要**把 `declarations` 当证据；不要读源码；不要改文件；发现证据互相矛盾或缺失 → 列 `MUST_FIX` 并给 `VERDICT: FAIL`。

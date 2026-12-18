# M7 片 3（助眠）证据索引（**真机前定稿 v0.3**，2026-12-19 03:10；待真机段回填）

> 状态：**真机前定稿 v0.3（2026-12-19 03:10；不跑真机、不联网）**——真机前就绪物已落盘：真机清单 v1.0（`docs/dev/v3-M7-S3-device-checklist.md`）、21 个 `M7_SLEEP_*.json` 场景（**334** 个唯一 step id；`device/sleep` **61** 项 checks 逐项核）、`tools/dev/device_sleep_evidence.py`（`--selftest` **43 PASS**）、`tools/dev/evidence_v3.py` `device/sleep` entry（**61 checks**；`--device-slices sleep`；缺日志/缺证据目录 → 红占位）、`tools/dev/m7_s3_evidence_selftest.py`（**97 PASS**）、`evidence/v3-M7/g26-g27-sleep-drill.log`（01:19 复跑：G26/G27 M1–M4 预期红 + 真实仓库 0 命中 350 文件 + 23.4s）。**本机最终已回填（`verify.sh` 23+23 + 1375/0/0 + pbxproj 120）；CI run #76（id `50347047445`，run_attempt 3）四 job 全绿（UI 107/0/0，SleepUITests 12/12；IPA `JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B / sha256 `565E973A…`）；预设备 `manifest-pre-device-08b03f32.json` 7/7 全 ok；真机轮次、`device/sleep/**`、S3 成品 `manifest.json`、`judge-s3.md` 在下一段生成并按 §5 回填。**
> 被验代码：**被验 commit `08b03f32`**（分支 `v3/m5-library`；`git log -1`：`test(v3-M7-S3): SleepUITests 下载菜单改用可见中心点按（run #75：10/12，2 条 Menu AX 滚动失败）`；`commit_time=2026-12-19 01:14:13 +0800`）。CI **run #76 / id `50347047445`，run_attempt 3，四 job 全绿**：gates ✅、logic ✅（macOS 1375/0）、simulator ✅（UI 107/0/0、4452.5s、TEST SUCCEEDED；SleepUITests 12/12）、ipa ✅（`JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B；sha256 `565e973a53ab37ddcbe81d335ee58d1401f1acf9bf5e8eab97e9aa0c6c423d4c`）。被验 commit 后 `git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 应为空（证据/工具/文档提交只在 `tools/dev/`、`docs/`、`evidence/`）。
> 判据：`docs/dev/v3-M7-plan.md` §0.3 D1–D12、§1.2 S3-1~S3-13、§9；真机清单 `docs/dev/v3-M7-S3-device-checklist.md` v1.0（待 §8 真机回填）；判决标准 `tools/dev/judge-v3.md`「M7 片 3 助眠」段；裁判请求 `judge-s3-request.md`（预设备）；需求 FR-SLEEP-001~008、FR-PLAY-014、FR-APP-010、A.2 16 条、U13；调研 `work/m7-sleep-context.md` §1.5/§4.16。
> 真机证据目录（待生成）：`evidence/v3-M7/device/sleep/{pre,d_s01,d_s02,d_s03,d_s03_relaunch,d_s04,d_s04_lock,d_s05,d_s05_clean,d_s06,d_s06_lock,d_s07,d_s08,d_s10,d_s11,cleanup,post,manual}/`；`g26-g27-sleep-drill.log`；成品 `manifest.json`。**不动 S1/S2 证据与索引**（`S1-EVIDENCE-INDEX.md`、`S2-EVIDENCE-INDEX.md`、`judge-s1*`、`judge-s2*` 属前片）。

## 0 一页状态与未验项

| 项 | 状态 | 证据 |
|---|---|---|
| 本机判据 / 闸 / 基线 | **已回填（S3 最终，01:19）**：`verify.sh` 全绿 = **23 闸 + 23 考试**（177.9s）+ `swift test` **1375 / 0 failures / 0 skip**（基线 1375）+ `pbxproj` **120 对象/3 target** + 旧线冻结；`local-verify.txt` 含「判据全过」；`gates.txt` 23+23 全绿；`swift-test.txt` 1375；`SleepUITests` 12 条已落盘 + 既有 95 = 107；CI 实测 107/0/0（见 CI 行） | `evidence/v3-M7/{local-verify,gates,swift-test}.txt`、`simulator/build/v3-uitest.log`（CI #76 实测） |
| G26 助眠第二源 + G27 音频 owner/NowPlaying | **已落盘（01:19 在被验 commit `08b03f32` 上复跑；12,603 B；sha256 `CFF3CD4F…`；23.4s）**：HEAD=`08b03f32`（=被验 commit；见 CI #76）；真实仓库 G26/G27 0 命中（350 Swift 文件）；G26 M1–M4 + G27 M1–M4 预期红；「G26/G27 变异演练通过」**23.4s**；`gates.txt`（01:19）**23 闸 + 23 考试（46 项）全绿 177.9s**（G26/G27 + 考试均 ✅）+ `pbxproj` 120 对象 | `evidence/v3-M7/g26-g27-sleep-drill.log`、`gates.txt` |
| CI | **四 job 全绿**：run **#76** / id **`50347047445`**（被验 commit `08b03f32`；`run_attempt 3`——ipa job 前两次排队 15min 被 GitHub 取消，第三次拿到 runner 成功；见下方 CI 过程）；gates ✅、logic ✅（macOS 1375/0）、simulator ✅（**UI 107/0/0**、4452.5s、SleepUITests 12/12、TEST SUCCEEDED）、ipa ✅（`JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B；sha256 `565E973A…`） | `ci/run.json`、`ci/jobs.json`、`simulator/build/v3-uitest.log`、`ipa/JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` |
| 真机 `device/sleep` | **未跑（待下一段）**：61 checks（可选 d_s09 +1）、21 个 runs、3 个录屏（DS02/DS04/DS10）、13 快照、12 诊断、9 手动报告、3 audio-scan、cleanup clean-cache；`--device-slices sleep` 缺证据目录/缺 g26-g27 日志时给**红占位**（已由 S3 selftest 钉住，不假绿） | `manifest-pre-device-08b03f32.json`（7/7，真机前）；S3 成品 `manifest.json` 待真机段 |
| 独立裁判 | **未开始**：`judge-s3.md` 待真机后盲审（FAIL attempt 归档 `judge-s3-attemptN-FAIL.md`） | `judge-s3-request.md`（预设备）、`judge-s3.md`（待生成） |
| 真机前就绪物（已验） | checklist v1.0；21 场景 /**334 step id**（61 checks 由 `device/sleep` 核）；`device_sleep_evidence.py`（43 PASS）；`device/sleep` 61 checks；`m7_s3_evidence_selftest.py`（**97 PASS**）；judge S3 段；本索引；请求模板；本机 `verify.sh` 全绿；g26-g27 01:19；`gates.txt` 23+23；`swift-test` 1375；预设备 `manifest-pre-device-08b03f32.json`（7 criteria 全 ok） | §1、§3 |
| **未验/缺口（真机前登记；真机后按 §5 更新）** | ① **U13 源可达性/许可**（D-S09 skipped；需老板批预算，默认不执行）→ 不得写成已验；② 源失效/下载失败真机（L/U 假件 + demo UI 覆盖；真机只离线）；③ 三层可闻/单层响度/30s 淡出/接缝/无爆音（真机 D-S02/S04/S10 耳听+录屏；L/U 不能冒充）；④ 锁屏/后台/远程键/旧 2.4.110（真机 D-S04 锁屏/D-S06 锁屏/D-S07；锁屏后系统录屏停 → 耳听+诊断+解锁截图）；⑤ 录屏依赖系统「屏幕录制」含 App 内声（若缺 → 外录/耳听，记缺口，不调阈值迁就）；⑥ 整夜/耗电内存不验（D-S10 仅 4min×2 层）；⑦ 旧 `SleepSounds` 缓存 3 个会被 D-S05 清掉（pre 记录 3 → post 0，预期）；旧版已下载若存在须先确认保留口径（pre_sleep_clean 会红）；⑧ 杀进程不保留混音/定时（引擎内存态；D-S03 只验自定义组合）；D11 旧自定义组合不迁移；⑨ 首跑坐标 TBD（D-S01/D-S02 截图后校准 §4.2；失败归档重跑）；⑩ 诊断 OCR 优先复制全文（折行/漏读）；⑪ 200MB LRU/单文件上限/离线 demo 由 L/U 覆盖；⑫ 设置页无助眠入口（D9；`d_s11-settings-no-sleep` 验）；⑬ **中断恢复可能抢 sleep owner**（FR-TRACE 片 3 缺口；非 S3-7 承诺；D-S06 如遇观察登记）；⑭ **`application/octet-stream` 嗅探**（D-S09 记录 `content_type` 顺带核）；⑮ **CI 模拟器 sleep 截图未导出**（workflow 导出块对 sleep 用精确匹配 `name == want`，其它套件用 `want in name`；Sleep 附件名带后缀未命中，`exported=41` 不含 sleep；UI 用例 12/12 通过；非判据，真机以 `device/sleep/**` 截图为主；下轮/真机段修 workflow 一行并重导） | checklist §6、`manifest.unverified`（待生成；默认 **12 条**，d_s09 执行则 11 条） |

> **S3 未跑时**：`--device-slices sleep`（或空）产生两条红占位：`g26-g27-sleep-drill.log`（若日志缺）与 `device/sleep`（若目录缺）→ `evidence_v3.py` 退出码 1，**不会假绿**；`--device-slices recognize` / `heartbeat` 不追加本片占位（S1/S2 切片不混）。`--device-slices pre` 用于 S3 真机前预设备（7 条：base 5 + g24 + g25；不含 `g26-g27` / `device/sleep`，不用于判决）；`pre` 只对历史 g24/g25 免当前 commit 时间链（不重跑旧演练），`none` 仍保留旧语义（S3 时旧 g24/g25 会被时间链判红，不用于 S3）；`g26-g27` 仅 `want("sleep")` 才收（S1/S2 切片不追加）。

> **CI 过程（诚实记录）**：run #75（`50327517779`，`4432bd56`）gates/logic/ipa 绿，simulator 红于 2 条 `SleepUITests`（`testDownloadCategoryCacheUsageAndRemoveAll`、`testSourceFailureAndDownloadFailureNotice`：工具栏 `Menu` 的 XCUITest AX 滚动 `kAXErrorCannotComplete`；既有 95 条全过 + Sleep **10/12**）；产品代码未因该红改动，仅测试侧把菜单改「点可见中心」`08b03f32`（`git diff 4432bd56..08b03f32` 仅 `ios-v3/UITests/SleepUITests.swift`）；**run #76**（`50347047445`，`08b03f32`）四绿：gates ✅ / logic ✅ / simulator ✅（UI **107/0/0**、Sleep 12/12、4452.5s）/ ipa ✅。过程波折：run #76 的 ipa job 在 attempt 1/2 各排队 15min 被 GitHub 取消（无步骤，非代码失败；macOS runner 队列）→ `rerun-failed-jobs` 两次，attempt 3 拿到 runner 成功；simulator artifact `exported=41` 未含 sleep 截图（workflow 精确匹配未命中；非判据，见未验 ⑮）。

## 1 轮次表（**计划**；真机段照 checklist §0–§3 执行并回填实际）

| # | 轮次（`device/sleep/<目录>`） | 场景（`tools/dev/scenarios/mtc/`） | 机主 | 机器产物 | 核心判据（checks） |
|---|---|---|---|---|---|
| 0 | `pre` | `M7_SLEEP_PRE` | 确认基线 | `pre/snapshot.json`、`pre/manifest.json`、`pre/snapshot_after.json` | `pre_baseline`、`pre_sleep_clean`、`pre_quiesced` |
| 1 | `d_s01` | `M7_SLEEP_DS01` | — | `manifest.json` + 截图 | `d_s01_sidebar_entry`、`d_s01_no_placeholder` |
| 2 | `d_s02` | `M7_SLEEP_DS02` | 录屏+耳听 | `manifest.json`、`diag-ocr.json`、`audio-scan.json`、`manual-report.json`、`manual/DS02.mov` | `d_s02_three_layers`、`d_s02_sheet_volume`、`d_s02_close_one_layer`、`d_s02_all_off`、`d_s02_diag`、`d_s02_recording`、`d_s02_manual_ear` |
| 3 | `d_s03` → `d_s03_relaunch` | `M7_SLEEP_DS03` → kill → `M7_SLEEP_DS03_RELAUNCH` | — | 各 `manifest.json`、`diag-ocr.json`；`d_s03/snapshot.json`、`d_s03_relaunch/snapshot.json` | `d_s03_builtin`、`d_s03_saved`、`d_s03_persisted_applied`、`d_s03_deleted` |
| 4 | `d_s04` | `M7_SLEEP_DS04` | 录屏+耳听 | `manifest.json`、`diag-ocr.json`、`audio-scan.json`、`manual-report.json`、`manual/DS04.mov` | `d_s04_timer_menu_cancel`、`d_s04_recording`、`d_s04_fade_foreground`、`d_s04_retained_recover`、`d_s04_paused_timer`、`d_s04_manual_ear` |
| 5 | `d_s04_lock` | `M7_SLEEP_DS04_LOCK_SETUP` → 机主锁屏 → `M7_SLEEP_DS04_LOCK_DIAG` | 锁屏+耳听 | `setup/manifest.json`、`diag/manifest.json`、`diag/diag-ocr.json`、`manual-report.json` | `d_s04_lock_setup`、`d_s04_lock`、`d_s04_lock_manual` |
| 6 | `d_s05` → `d_s05_clean` | `M7_SLEEP_DS05` → kill → 快照 → `M7_SLEEP_DS05_CLEAN` → kill → 快照 | — | 各 `manifest.json`、`diag-ocr.json`；各 `snapshot.json` | `d_s05_download_category`、`d_s05_single_wav_playable`、`d_s05_clean_actions`、`d_s05_no_music_pollution`、`d_s05_clean_no_music_pollution`、`d_s05_clean_deleted_files` |
| 7 | `d_s06` | `M7_SLEEP_DS06` | 耳听 | `manifest.json`、`diag-ocr.json`、`manual-report.json`、`snapshot.json` | `d_s06_music_to_sleep`、`d_s06_sleep_to_music`、`d_s06_reenter_paused_resume`、`d_s06_mini_hidden_restored`、`d_s06_manual_no_overlap`、`d_s06_clean_quiet` |
| 8 | `d_s06_lock` | `M7_SLEEP_DS06_LOCK_SETUP` → 机主锁屏/远程键 → `M7_SLEEP_DS06_LOCK_DIAG` | 锁屏+远程键+耳听 | `setup/manifest.json`、`diag/manifest.json`、`diag/diag-ocr.json`、`manual-report.json`、`snapshot.json` | `d_s06_lock_owner`、`d_s06_lock_manual` |
| 9 | `d_s07` | `M7_SLEEP_DS07` → 机主锁屏 10s → `M7_SLEEP_DS07_LOCK_DIAG` | 锁屏 10s+耳听 | `manifest.json`、`lock_diag/manifest.json`、`lock_diag/diag-ocr.json`、`manual-report.json` | `d_s07_leave_tab`、`d_s07_background`、`d_s07_pause_retains`、`d_s07_lock`、`d_s07_reset_keeps_timer`、`d_s07_manual` |
| 10 | `d_s08` | `M7_SLEEP_DS08_SETUP` → 机主飞行 → `M7_SLEEP_DS08_DIAG` | 飞行+耳听 | `setup/manifest.json`、`diag/manifest.json`、`diag/diag-ocr.json`、`manual-report.json`、`before.json`、`snapshot.json` | `d_s08_setup`、`d_s08_manual`、`d_s08_diag_offline`、`d_s08_notice_persistent_clean` |
| 11 | `d_s09`（**可选，默认 skipped**） | —（U13 探针，另批预算） | 需老板批 | `d_s09/source-probe.json`、`d_s09/manifest.json`（若做） | `d_s09_source_probe`（可选 +1）；默认不做 → `optional_rounds.skipped=["d_s09"]` + `unverified` |
| 12 | `d_s10` | `M7_SLEEP_DS10` | 录屏+耳听 | `manifest.json`、`diag-ocr.json`、`audio-scan.json`、`manual-report.json`、`manual/DS10.mov`、`snapshot.json` | `d_s10_long_play`、`d_s10_seam_ear`、`d_s10_data_sane` |
| 13 | `d_s11` | `M7_SLEEP_DS11` → 机主锁屏音乐 → `M7_SLEEP_DS11_LOCK_DIAG` | 锁屏音乐 | `manifest.json`、`lock_diag/manifest.json`、`manual-report.json`、`snapshot.json` | `d_s11_regression`、`d_s11_data_sane`、`d_s11_lock_diag`、`d_s11_manual` |
| 14 | `cleanup` + `post` | `M7_SLEEP_CLEANUP` → kill → clean-cache → 快照 | 清数据确认 | `cleanup/manifest.json`、`cleanup/clean-cache.json`、`post/snapshot.json` | `cleanup_actions`、`cleanup_post_restored` |
| — | 通用 | — | — | 3 录屏 + 3 audio-scan + ≥60 截图 | `sleep_videos_present`、`sleep_video_integrity`、`sleep_shots_present` |

- `runs`：21 个（`pre`、`d_s01`、`d_s02`、`d_s03`、`d_s03_relaunch`、`d_s04`、`d_s04_lock/setup`、`d_s04_lock/diag`、`d_s05`、`d_s05_clean`、`d_s06`、`d_s06_lock/setup`、`d_s06_lock/diag`、`d_s07`、`d_s07/lock_diag`、`d_s08/setup`、`d_s08/diag`、`d_s10`、`d_s11`、`d_s11/lock_diag`、`cleanup`）；`d_s09` 可选（默认 skipped）。
- 真机执行顺序/实际 passed–total/attempt 归档 → §5 回填。

## 2 判据对照（S3-1~S3-13 → checks / 证据）

| 判据 | 主证据（manifest） | 互补证据 |
|---|---|---|
| S3-1 入口与外壳 | `d_s01_sidebar_entry`、`d_s01_no_placeholder`、`d_s06_mini_hidden_restored` | `SleepUITests`（`testSidebarAndMoonEntryOpenSleepWithoutPlaceholder`、`testMiniPlayerHiddenOnSleepAndRestored`）、`gates.txt`（G26 R4/G22/G12/G15） |
| S3-2 内容完整 | `d_s01`（8 分类/卡/组合可见）、`d_s03_builtin`；`swift-test.txt` `SleepCatalogTests` | G26 R1/R2/R7；D-S09 未验（不冒充） |
| S3-3 多层混音/单层音量 | `d_s02_three_layers`、`d_s02_sheet_volume`、`d_s02_close_one_layer`、`d_s02_all_off`、`d_s02_diag`、`d_s02_recording`、`d_s02_manual_ear` | `SleepPoliciesTests`/`SleepRulesTests`/`SleepEngineTests`、UI `testThreeLayersMixBarAndPerLayerVolume` |
| S3-4 搭配组合 | `d_s03_builtin`、`d_s03_saved`、`d_s03_persisted_applied`、`d_s03_deleted`；`d_s03*` 快照 | `SleepPresetRulesTests`/`SleepPresetStoreTests`、UI `testBuiltInPresetApplyCustomSaveDelete`/`testCustomPresetPersistsAcrossRelaunch`；G21/G03/G26 R5 |
| S3-5 定时 30s 淡出 | `d_s04_timer_menu_cancel`、`d_s04_fade_foreground`、`d_s04_retained_recover`、`d_s04_paused_timer`、`d_s04_recording`、`d_s04_manual_ear`、`d_s04_lock_setup`、`d_s04_lock`、`d_s04_lock_manual`；`d_s04/audio-scan.json.fade` | `SleepRulesTests`/`SleepEngineTests`、UI `testTimerDialogChoicesCustomValidationAndCancel`；G01 |
| S3-6 下载/缓存/离线 | `d_s05_*`（6）、`d_s08_*`（4）；`d_s05*`/`d_s08*` 快照 | `SleepAssetRulesTests`/`SleepAssetStoreTests`、UI `testDownloadCategoryCacheUsageAndRemoveAll`/`testSingleDownloadDeleteInSheet`/`testOfflineUndownloadedNoticeAndDownloadedStillPlays`；G26 R3/R6 |
| S3-7 互斥/锁屏 | `d_s06_music_to_sleep`、`d_s06_sleep_to_music`、`d_s06_reenter_paused_resume`、`d_s06_manual_no_overlap`、`d_s06_clean_quiet`、`d_s06_lock_owner`、`d_s06_lock_manual`、`d_s11_lock_diag`、`d_s11_manual`；`d_s06*` diag owner | `AudioSessionArbiterTests`/`NowPlayingRoutingTests`/`SleepEngineTests`/`PlaybackEngineTests`、UI `testSleepPausesMusicAndMusicStopsSleep`；G27 |
| S3-8 状态保留 | `d_s07_leave_tab`、`d_s07_background`、`d_s07_pause_retains`、`d_s07_lock`、`d_s07_reset_keeps_timer`、`d_s07_manual` | `SleepEngineTests`、UI `testLeaveReturnRetainsMixAndPauseResume` |
| S3-9 错误文案/不静默 | `d_s08_diag_offline`、`d_s08_notice_persistent_clean`、`d_s08_manual` | `FailureCopyTests`/`SleepCopyTests`、UI `testSourceFailureAndDownloadFailureNotice`；G15；D-S09 未验 & 源失效 L/U 登记 |
| S3-10 G26/G27 + 考试 + 演练 | `gates.txt`（23+23）、`g26-g27-sleep-drill.log`、`G24` 回归；`swift-test.txt` | `ci.jobs`（gates/logic） |
| S3-11 相邻回归与基线 | `d_s11_regression`、`d_s11_data_sane`、`d_s11_manual`；`swift-test.txt`（`executed`/0 failures/0 skip）；`v3-uitest.log`（107 = 95+12）；`gates.txt` | CI 四 job；pbxproj；D-S11 锁屏音乐 |
| S3-12 真机前停止线 | `local-verify.txt`、`gates.txt`、`swift-test.txt`、`ci/`、`manifest-pre-device-08b03f32.json` | 本索引/清单/请求/裁判模板；`m7_s3_evidence_selftest.py` 97 PASS；本机 23+23/1375/120 已回填；CI gates+logic 绿、simulator/ipa 排队 |
| S3-13 真机 D-S01..D-S11 + cleanup/post | `device/sleep` 61 checks 全 true、`issues=[]`、runs 21 PASS、`unverified`（默认 12 条）、`first/last_captured_at`、`manual_videos`、`shots`；`g26-g27-sleep-drill.log`；`ci` | 独立裁判 `judge-s3.md` PASS |

**61 项 checks 索引**（与 checklist §5 一一对应；可选 `d_s09_source_probe` 另 +1）：`pre_baseline`、`pre_sleep_clean`、`pre_quiesced`、`d_s01_sidebar_entry`、`d_s01_no_placeholder`、`d_s02_three_layers`、`d_s02_sheet_volume`、`d_s02_close_one_layer`、`d_s02_all_off`、`d_s02_diag`、`d_s02_recording`、`d_s02_manual_ear`、`d_s03_builtin`、`d_s03_saved`、`d_s03_persisted_applied`、`d_s03_deleted`、`d_s04_timer_menu_cancel`、`d_s04_recording`、`d_s04_fade_foreground`、`d_s04_retained_recover`、`d_s04_paused_timer`、`d_s04_manual_ear`、`d_s04_lock_setup`、`d_s04_lock`、`d_s04_lock_manual`、`d_s05_download_category`、`d_s05_single_wav_playable`、`d_s05_clean_actions`、`d_s05_no_music_pollution`、`d_s05_clean_no_music_pollution`、`d_s05_clean_deleted_files`、`d_s06_music_to_sleep`、`d_s06_sleep_to_music`、`d_s06_reenter_paused_resume`、`d_s06_mini_hidden_restored`、`d_s06_manual_no_overlap`、`d_s06_clean_quiet`、`d_s06_lock_owner`、`d_s06_lock_manual`、`d_s07_leave_tab`、`d_s07_background`、`d_s07_pause_retains`、`d_s07_lock`、`d_s07_reset_keeps_timer`、`d_s07_manual`、`d_s08_setup`、`d_s08_manual`、`d_s08_diag_offline`、`d_s08_notice_persistent_clean`、`d_s10_long_play`、`d_s10_seam_ear`、`d_s10_data_sane`、`d_s11_regression`、`d_s11_data_sane`、`d_s11_lock_diag`、`d_s11_manual`、`cleanup_actions`、`cleanup_post_restored`、`sleep_videos_present`、`sleep_video_integrity`、`sleep_shots_present`。

## 3 证据文件（**计划/待生成**；真机后填实际字节/sha/张数）

| 类别 | 路径 | 数量/口径 |
|---|---|---|
| 快照 | `device/sleep/{pre/snapshot.json, pre/snapshot_after.json, d_s03/snapshot.json, d_s03_relaunch/snapshot.json, d_s05/snapshot.json, d_s05_clean/snapshot.json, d_s06/snapshot.json, d_s06_lock/snapshot.json, d_s08/before.json, d_s08/snapshot.json, d_s10/snapshot.json, d_s11/snapshot.json, post/snapshot.json}` | 13 份（`captured_at`；`--snapshot-json` 只读） |
| 诊断 | `device/sleep/{d_s02,d_s03,d_s03_relaunch,d_s04,d_s05,d_s05_clean,d_s06,d_s10}/diag-ocr.json`、`d_s04_lock/diag/diag-ocr.json`、`d_s06_lock/diag/diag-ocr.json`、`d_s07/lock_diag/diag-ocr.json`、`d_s08/diag/diag-ocr.json` | 12 份（优先 `--diag-text-json` 复制全文；备选 `--diag-ocr-json` 截图 OCR；`source` 标明） |
| 手动报告 | `device/sleep/{d_s02,d_s04,d_s04_lock,d_s06,d_s06_lock,d_s07,d_s08,d_s10,d_s11}/manual-report.json` | 9 份（机主/操作者；`checks[].id` 与 §5 对齐） |
| 录屏 | `device/sleep/manual/{DS02,DS04,DS10}.mov` | 3 个（系统屏幕录制含声；sha/bytes 与 audio-scan 一致；DS02/DS04 ≥500KB、DS10 ≥1MB） |
| 音频分析 | `device/sleep/{d_s02,d_s04,d_s10}/audio-scan.json` | 3 份（`envelope` + `fade`；`d_s04` 的 `fade.ok/drop_db/buckets_db/halves_declining` 是淡出机器判据） |
| 清理 | `device/sleep/cleanup/clean-cache.json`、`post/snapshot.json` | `ok == true`；removed 清单 |
| 截图 | `device/sleep/**/*.png` | ≥60 张（`sleep_shots_present`） |
| 演练日志 | `evidence/v3-M7/g26-g27-sleep-drill.log` | 已有（01:19 在候选 `08b03f32` 上复跑）：12,603 B / sha256 `CFF3CD4F…`；HEAD=`08b03f32`；G26/G27 M1–M4 预期红；真实仓库 G26/G27 0 命中（350 文件）；23.4s |
| 成品 | `evidence/v3-M7/manifest.json` | 真机段 9 criteria（含 `device/sleep`、`g26-g27-sleep-drill.log`、`ci`）；`--device-slices sleep`。**当前 `manifest.json` 仍是 S2 成品（`0ce2b1c2`，8 criteria）**；S3 预设备成品见 `manifest-pre-device-08b03f32.json`（7 criteria 全 ok + ci ok） |
| 可选 | `device/sleep/d_s09/source-probe.json`、`d_s09/manifest.json` | 仅当老板批预算且执行；默认不存在（`unverified`） |
| 归档 | `device/sleep/*-attempt*/` | 失败尝试（坐标/OCR/录屏/其他）；保留不删，manifest 只认最终 `<轮>/` |

## 4 缺口（真机前登记；真机后与 `manifest.unverified`、checklist §8.4 对齐）

1. **U13 源可达性/许可（D-S09）**：默认不执行（需老板先批请求预算）；84 条 `moodist.mvze.net` 源可达性/Content-Type/大小/许可**未验**；`optional_rounds.skipped=["d_s09"]` + `unverified`；不得写成已验。
2. **源失效/下载失败真机**：按 D8 不碰真实源；4xx/5xx/超时/HTML/空/非音频/加密/超限由 `SleepAssetStoreTests` 假 transport + `SleepUITests.testSourceFailureAndDownloadFailureNotice`（demo）覆盖；真机只验离线（D-S08）。
3. **出声/混音/淡出/接缝**：三层可闻、单层响度、30s 渐降、跨循环接缝、无爆音只能真机耳听（+ 录屏音频包络辅助趋势/有声/时长）；机器不能分离「哪一层」在响；若录屏不含 App 内声 → 外录/耳听为主并登记（不调阈值迁就）。
4. **锁屏/后台/远程键**：D-S04 锁屏/D-S06 锁屏/D-S07 必须真机；锁屏后系统录屏停 → 锁屏淡出靠耳听 + 诊断（`fired`/`reconcile` + `stop:retained`）+ 解锁截图；若系统挂起导致瞬间停/无淡出 → 耳听 false → 判红；远程 next/prev/seek 由机主手动 + owner 诊断 + 音乐快照互证。
5. **整夜/长时/耗电内存**：D-S10 仅 1 层 mp3 + 1 层 wav 各 4 分钟；不验整夜循环、低电量/来电/多任务/耗电与内存曲线（M9/长测）。
6. **旧版遗留**：`Library/Caches/SleepSounds` 3 个 legacy 缓存（pre 记录）在 D-S05 清缓存时被清（post 0，预期）；`Application Support/SleepSounds` 若存在旧已下载 → `pre_sleep_clean` 红，先与 lead/老板确认保留口径（D2 沿用旧目录；「删除全部已下载」会一并删）；不迁移旧 `UserDefaults sleep.customPresets.v1`（D11）。
7. **状态持久化边界**：杀死进程不保留混音/定时（引擎内存态；无 `SleepState.json`）；D-S03 只验自定义组合持久化；`Data/SleepPresets.json` 是唯一落盘。
8. **Demo/UI 覆盖**：`JZ_SLEEP_*` 仅 DEBUG + `JZ_DEMO=1`，真机不认；200MB LRU/单文件上限/demo 离线/源失败/下载失败由 L/U 覆盖；真机 200MB 不触发淘汰。
9. **坐标/OCR**：首跑 D-S01/D-S02 截图后校准 §4.2；失败尝试归档；诊断 OCR 折行/漏读 → 优先复制全文；仍缺如实记录（不放宽）。
10. **`manual-report` 为证词**：耳听/锁屏/飞行由机主确认，裁判可打折；缺项/`ok!=true` → 对应 check 红；不写「应该没问题」。
11. **`Data/HeartbeatState.json` 事件不随 cleanup 清空**：post 只要求 disliked 0、可解析、`events >= pre`（`pre_ref` 为纯助眠轮次参照；PRE auto-resume 可能 +1；D-S06/D-S11 音乐播放会再涨）；睡眠本身不写心跳/最近/收藏/搜索/识曲/音乐下载。
12. **真机执行结果/环境波折/失败重跑**：待 §5 回填（含实际请求轮次、是否遇 429/403、坐标校准实际值、attempt 归档、判据校正——不得放宽）。

## 5 回填位（真机段填写；未填项保持 `待回填`，不得先写成 PASS）

- [x] **本机（已回填）**：`verify.sh` 全绿 = 23 闸 + 23 考试（177.9s）+ `swift test` 1375/0 failures/0 skip（基线 1375）+ pbxproj 120 对象/3 target；`local-verify`/`gates`/`swift-test` 01:19；G26/G27 01:19 复跑（350 文件/23.4s）。
- [x] **被验代码 / CI / UI（已回填）**：被验 commit `08b03f32`（`commit_time=2026-12-19 01:14:13 +0800`）；CI run #76/id `50347047445`（`run_attempt 3`）四 job 全绿；UI **107/0/0**（95+12；4452.5s；SleepUITests 12/12；TEST SUCCEEDED）；IPA `JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B、sha256 `565e973a…`。
- [x] **真机前预设备 manifest（已回填）**：`manifest-pre-device-08b03f32.json`（1,119,234 B；`--device-slices pre`；7 criteria 全 ok = local-verify/gates/swift-test/a1/v3-uitest + g24/g25 历史演练；`ci.ok=true`；`git.commit=08b03f32`）；`criteria[2]` 仍 `swift-test.txt`；S2 `manifest.json` 保留未动。
- [ ] **真机成品 manifest**：`py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha 08b03f32 --device-slices sleep --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json`；9 criteria（含 `g26-g27`、`device/sleep`）待真机段。
- [ ] **真机 21 runs passed/total**：逐轮（pre/d_s01/…/cleanup）+ `captured_at`；`manifest.unverified` 条数；`optional_rounds`。
- [ ] **关键事实**：pre/post 摘要；D-S01 入口；D-S02 三层/弹层/卡内滑杆/关层/录音；D-S03 `raintest` 落盘 mix/重开/删除；D-S04 淡出六桶/`drop_db`/暂停到点/锁屏（fired|reconcile）；D-S05 9 文件/清缓存/删全部/Download·Music 计数；D-S06 互斥 yield 计数/MiniPlayer/锁屏 owner；D-S07 后台/锁屏/重置保定时；D-S08 离线提示持续/零 remote；D-S10 两段长播/缓存/接缝耳听；D-S11 回归/锁屏音乐；cleanup/post。
- [ ] **录屏/音轨**：3 个 `manual/*.mov` 字节/sha256；`audio-scan` 的 `fade`/`envelope` 实测；`sleep_videos_present`/`sleep_video_integrity`。
- [ ] **坐标校准**：§4.2 实测值（D-S01/D-S02 截图后）；场景/attempt 归档。
- [ ] **失败/重跑/环境波折**：attempt 目录；原因；预算（实际外部轮次、是否遇 429/403/验证码）。
- [ ] **证据包/裁判**：`manifest.json` 9 criteria 全 ok；`S3-EVIDENCE-INDEX.md` 定稿；`judge-s3-request.md` 回填；`judge-s3.md` 结论（FAIL attempt 归档）；`git diff --name-only <sha>..HEAD -- ios-v3/ ios/` 空；S1/S2 证据/索引未动。
- [ ] **计划/追溯状态行**：`docs/dev/v3-M7-plan.md` 片 3 状态、FR-TRACE M7-S3 段（lead 负责）。

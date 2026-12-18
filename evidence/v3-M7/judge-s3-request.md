# M7 片 3（助眠）独立裁判请求（**预设备 v0.3**；真机段回填后送判）

> 状态：**预设备 v0.3（真机前；2026-12-19 03:10）**——本文件按真机前就绪物（checklist v1.0、21 个 `M7_SLEEP_*.json` / 334 step id、`device/sleep` **61 checks**、`m7_s3_evidence_selftest.py` **97 PASS**、`device_sleep_evidence.py --selftest` 43 PASS、`g26-g27-sleep-drill.log` 01:19）预填；**本机判据已回填（`verify.sh` 23+23 + `swift test` 1375/0/0 + pbxproj 120）；被验 commit `08b03f32`；CI run #76（id `50347047445`，run_attempt 3）四 job 全绿（UI 107/0/0；IPA `JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa`）；预设备 `manifest-pre-device-08b03f32.json` 7/7 全 ok；真机 21 runs / 录屏 / 坐标校准 / 裁判结论在真机段回填（`<…>` 占位）**。送判前由主 Agent 把 `<…>` 全部替换为实际值并核对 S3 成品 `manifest.json`（真机段生成；当前 `manifest.json` 仍为 S2 成品）。
> 裁判只读证据、盲审并给出 `VERDICT / REASONS / MUST_FIX`；**不要读产品源码、不要改任何文件、不要相信 `declarations` 自述**，只核对 manifest 的 facts、CI、日志/截图/字节证据互证。
> 证据位置：`D:\Projects\Private_music\evidence\v3-M7\`（真机原始证据 `device/sleep/**` 为本机未提交目录；`manifest.json` 记录每个引用文件的 sha256，可按 manifest 核对；成品 `manifest.json`、`S3-EVIDENCE-INDEX.md`、裁判文件已提交；送判期间证据冻结）。
> 判据：`docs/dev/v3-M7-plan.md` §0.3 D1–D12、§1.2 S3-1~S3-13、§9（契约/标识/文案/诊断/Demo/缺口/停止线）；真机清单 `docs/dev/v3-M7-S3-device-checklist.md` v1.0（待 §8 真机回填）；判决标准 `tools/dev/judge-v3.md`「判决标准（M7 片 3 助眠…）」段；需求 FR-SLEEP-001~008、FR-PLAY-014、FR-APP-010、A.2 16 条、U13；调研 `work/m7-sleep-context.md` §1.5、§4.16。

## 1 被验对象（本机/CI 已回填；真机后定稿）

- **被验代码**：**被验 commit `08b03f32`**（分支 `v3/m5-library`；`git log -1` = `test(v3-M7-S3): SleepUITests 下载菜单改用可见中心点按（run #75：10/12，2 条 Menu AX 滚动失败）`；`commit_time = 2026-12-19 01:14:13 +0800`；CI run #76 四 job 全绿定稿；`manifest.git.commit = 08b03f327433f54b2ffe757acbb793d948c8bc0a`，`git.commit_time = 2026-12-19 01:14:13 +0800`）。其后只应有工具/证据/文档提交，**无产品代码**：`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 应为空（裁判可核对；`08b03f32` 相对 `4432bd56` 仅 `ios-v3/UITests/SleepUITests.swift`：菜单点按改「点可见中心」，产品代码零改动）。
- **证据包**：**真机前预设备** `manifest-pre-device-08b03f32.json`（1,119,234 B；`--device-slices pre`；7 条 = local-verify/gates/swift-test + a1/v3-uitest + 历史 g24/g25；全 ok；`ci.ok=true`（run #76）；`git.commit=08b03f32`；无 `g26-g27`/`device/sleep`，仅供施工核对，不用于判决）。**真机成品** `evidence/v3-M7/manifest.json`（待真机段生成；命令：`py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha 08b03f32 --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json --device-slices sleep`；criteria 9 条：以上 5 条 + g24/g25 + `g26-g27-sleep-drill.log` + `device/sleep`；`criteria[2]` 仍是 `swift-test.txt`）。**当前 `manifest.json` 仍为 S2 成品（`0ce2b1c2`，8 criteria），未动**。
- **真机轮次**（`device/sleep/`；执行顺序见 checklist §1）：`pre` → `d_s01` → `d_s02` → `d_s03` + `d_s03_relaunch` → `d_s04` → `d_s04_lock`（`setup`+`diag`）→ `d_s05` + `d_s05_clean` → `d_s06` → `d_s06_lock`（`setup`+`diag`）→ `d_s07`（+`lock_diag`）→ `d_s08`（`setup`+`diag`）→ `d_s10` → `d_s11`（+`lock_diag`）→ `cleanup` → `post`；`d_s09` **默认 skipped**（U13 需老板批预算）。共 **21 个 runs**（全 PASS）；手动录屏 `manual/{DS02,DS04,DS10}.mov`；手动报告 9 份；`cleanup/clean-cache.json`。
- **可核对材料（只读）**：`manifest-pre-device-08b03f32.json`、`manifest.json`（S2 成品保留）、`ci/run.json`、`ci/jobs.json`、`ipa/JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa`、`local-verify.txt`、`gates.txt`、`swift-test.txt`、`g26-g27-sleep-drill.log`、`simulator/build/v3-uitest.log`、`simulator/build/a1-drill-result.log`、`simulator/evidence-v3-shots/sleep/**`（**本次未导出**：workflow 精确匹配 `name == want` 未命中带后缀的 Sleep 附件，`exported=41`；非判据，真机以 `device/sleep/**` 截图为主；已登记缺口）、`device/sleep/**`、`S3-EVIDENCE-INDEX.md`、`docs/dev/v3-M7-plan.md`、`docs/dev/v3-M7-S3-device-checklist.md`、`docs/requirements/FR-TRACE.md`；S1/M6/S2 旧证据（`device/recognize/**`、`device/discover/**`、`device/heartbeat/**`、`S1/S2-EVIDENCE-INDEX.md` 等）不用于本 manifest 的 `device/sleep`（`--device-slices sleep` 只收本片）；`g26-g27` 仅 `want("sleep")` 门控（S1/S2 切片不追加，即使日志存在）；g24/g25 演练日志按既有逻辑文件存在即追加（非本片 device 证据）；`--device-slices pre` 预设备 7 条（base 5 + g24 + g25；历史 g24/g25 不重跑、不套当前 commit 时间链）。

## 2 判据链（请逐条核对 manifest 字段与证据字节）

> `device/sleep` 的 **61 项 checks** 与 checklist §5 一一对应（可选 `d_s09_source_probe` 另 +1）；**`checks` 全 true、`issues=[]`、runs 21 个全 PASS 且 `unverified` 与 checklist §8.4 对齐**才可判过；`declarations` 不算数。

1. **本机判据 / 闸 / 考试 / G26·G27（已回填）**：`local-verify.txt` ok 且含「判据全过」（`verify.sh` 01:19）；`gates.txt` ok：**23 道闸 + 23 场考试**全绿（177.9s；含 **G26 助眠第二源**、**G27 音频 owner/NowPlaying** 与各自考试；G01–G25 回归）、`pbxproj 检查通过`（**120 对象/3 target**）；`swift-test.txt`：**executed 1375 = 基线 1375**、`failures=0`、0 skip（时长 26.3s；助眠套件真实执行：`SleepCatalogTests` / `SleepPoliciesTests` / `SleepRulesTests` / `SleepPresetRulesTests` / `SleepPresetStoreTests` / `SleepAssetRulesTests` / `SleepAssetStoreTests` / `SleepEngineTests` / `SleepCopyTests` / `FailureCopyTests` / `AudioSessionArbiterTests` / `NowPlayingRoutingTests` / `PlaybackEngineTests` 等，以实际日志为准）；`g26-g27-sleep-drill.log`（01:19 在候选被验 commit `08b03f32` 上复跑；sha256 `CFF3CD4F…`）ok：`## G26`/`## G27`、`✔ M1`..`✔ M4`（各 4 条）、`真实仓库 G26：exit=0`、`真实仓库 G27：exit=0`、「G26/G27 变异演练通过」、真实仓库 0 命中（350 文件）、23.4s；**HEAD=`08b03f32`（=候选被验 commit；若四绿后定稿 commit 不同须在该 commit 上复跑，不硬判跨 commit）；M1–M4 预期红/真实仓库 0 命中/还原 sha 必须真**；日志缺失/红占位 → FAIL。
2. **CI（四 job 全绿，已回填）**：run **#76** / id **`50347047445`**（被验 commit `08b03f32`；`run_attempt 3`）；gates ✅、logic ✅（macOS 1375/0）、simulator ✅（**UI 107 tests / 0 failures / 0 skipped / TEST SUCCEEDED**，4452.5s；`SleepUITests` **12/12** 全过；既有 95 全过）、ipa ✅（`JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B；sha256 `565e973a53ab37ddcbe81d335ee58d1401f1acf9bf5e8eab97e9aa0c6c423d4c`）；`ci.ok=true`；`ci.head_sha == manifest.git.commit`；四 job 全 success。**CI 过程**：run #75（`4432bd56`）simulator 红于 2 条 `SleepUITests`（菜单 `Menu` 的 XCUITest AX 滚动；既有 95 全过 + Sleep 10/12），产品代码无改动，仅测试侧 `08b03f32` 改「点可见中心」→ run #76；run #76 的 ipa job 在 attempt 1/2 各排队 15min 被 GitHub 取消（无步骤，非代码失败）→ `rerun-failed-jobs` 两次，attempt 3 成功。**模拟器 sleep 截图未导出**（workflow 精确匹配未命中；UI 12/12 通过；真机截图为主；已登记缺口）。
3. **真机 `device/sleep` 总闸**：`runs` 21 个全 `verdict=PASS` 且每条数 ≥ 下限、无失败；`checks` **61 项全 true**、`issues=[]`；`unverified` 默认 **12 条**（d_s09 执行则 11 条；须含 U13/源不可达/整夜/锁屏/录屏外录/旧组合旧下载/机主手动/坐标OCR/杀进程/中断恢复/octet-stream）；`optional_rounds={"ran":[],"skipped":["d_s09"]}`（若老板批了 D-S09 则 `ran:["d_s09"]` + `d_s09_source_probe` +1）；`first_captured_at`/`last_captured_at` ≥ `git.commit_time`；`sleep_videos_present`/`sleep_video_integrity`/`sleep_shots_present` true；`device/sleep` 目录下仅最终轮 + `manual/` + 归档 attempt（manifest 只认最终 `<轮>/manifest.json`）。
4. **pre 基线 / 静默**：`pre_baseline`（1 收藏 `你比从前快乐` / 0 下载 / 0 搜索 / 0 最近 / 0 识曲 / disliked 0 / listLoop / 熟悉度 0.30–0.35 / system / 12 秒 / 旧版 sha 64hex+688 / 各段 parse_error null / 组合 0）；`pre_sleep_clean`（旧下载目录空；旧缓存 3 个可读/无 stat 错——旧文件名未知也允许，记录；发现/图片/媒体缓存 0、URL 缓存无）；`pre_quiesced`（`pre/snapshot_after.json` 断点 `position<3s`、PRE manifest `pre-discover` ok；S2 断点自动续播的 known side effect 已在 `pre_ref` 口径处理；自动续播时手动静默后重拍 `snapshot_after`，不重跑 PRE）。
5. **D-S01 入口**：`d_s01_sidebar_entry`、`d_s01_no_placeholder`（侧栏品牌/唯一入口/无占位；月亮入口；返回发现；8 分类/卡片/`搭配组合`；无层时无`存下当前混音`）。
6. **D-S02 三层/单层音量**：`d_s02_three_layers`、`d_s02_sheet_volume`（`音量 70%`→拖→无 70%→`雷声`读数变）、`d_s02_close_one_layer`、`d_s02_all_off`、`d_s02_diag`（prepare ok 3 层 / failed 0 / toggle on≥3 off≥3 / playable failed 0 total≥3 / owner acquire+release sleep / mixer 0）、`d_s02_recording`（`manual/DS02.mov` sha/bytes 一致、有声≥12s）、`d_s02_manual_ear`（三层可闻/单层变化/关一其余继续/无爆音）。
7. **D-S03 组合**：`d_s03_builtin`；`d_s03_saved`（`raintest` 落盘 `count=1/custom=1/mix=大雨0.70+雷声0.25+雨打窗0.45/valid/非内置不落盘`；diag save≥1）；`d_s03_persisted_applied`（重开仍在→点它→正在播放(3)+摘要）；`d_s03_deleted`（删后不在、内置在、快照 custom=0；diag delete≥1）。
8. **D-S04 定时 30s 淡出**：`d_s04_timer_menu_cancel`；`d_s04_recording`（`DS04.mov` sha/bytes、有声≥55s、时长≥80s）；`d_s04_fade_foreground`（manifest 淡出中/已停止/3 层保留/无正在播放；diag set≥2/fired≥2/fade 1/1/stop.retained=1/stop.idle=0/mixer 0；`audio-scan.fade`：`ok/drop_db≥6/monotonic/halves_declining/pre_audible/post_silent/candidates≥1`）；`d_s04_retained_recover`（雨夜恢复 3 层）；`d_s04_paused_timer`（暂停到点仍已暂停、无已停止、定时回定时；diag fired≥2、fade 1/1、retained≥1、idle=0）；`d_s04_manual_ear`；`d_s04_lock_setup`；`d_s04_lock`（解锁后已停止+3 层保留、定时回定时；diag stop.retained≥1 且（fired≥1 或 reconcile≥1）；fade 0 或 start==done；mixer 0；manual ok）；`d_s04_lock_manual`（锁屏 30s 渐降+结束停）。
9. **D-S05 下载/缓存/落盘**：`d_s05_download_category`（快照下载恰 8 雨 mp3 + `white-noise.wav`、`.mp3:8/.wav:1`、未知/其他空、每文件 >500B；diag category ok=8/failed=0、download ok≥9/failed 0、playable failed 0、mixer 0）；`d_s05_single_wav_playable`；`d_s05_clean_actions`（单条删→8；清缓存→`缓存 0`+已下载仍 8；删全部→0；diag cleared≥1、removed≥2）；`d_s05_no_music_pollution`/`d_s05_clean_no_music_pollution`（收藏/下载记录/搜索/最近/识曲/旧版/disliked 不变（对 `pre_ref`）、事件不增、断点静默、组合 0、`Download/Music`==pre）；`d_s05_clean_deleted_files`（下载/缓存 0/0、未知空）。
10. **D-S06 双向互斥/迷你条/锁屏 owner**：`d_s06_music_to_sleep`（acquire music≥1、acquire sleep≥1、yield music->sleep≥1、prepare ok 含 rain-on-window、mixer 0）；`d_s06_sleep_to_music`（yield sleep->music≥1、sleep.yield:music≥1；MiniPlayer 恢复）；`d_s06_reenter_paused_resume`（再进已暂停(1)→点雷声→正在播放(2)；yield music->sleep≥2、acquire sleep≥2）；`d_s06_mini_hidden_restored`；`d_s06_manual_no_overlap`；`d_s06_clean_quiet`（stale-release sleep 0、mixer 0、断点静默、音乐侧不变、组合 0、助眠下载 0）；`d_s06_lock_owner`（setup+diag；acquire sleep≥1、yield music->sleep==1、yield sleep->music==0、sleep.yield:music==0、stale 0、mixer 0；断点静默；manual 5 项）；`d_s06_lock_manual`（锁屏显示助眠模式+层名+定时中、远程 play/pause 控助眠、next/prev/seek 不拉音乐、无叠声、旧 2.4.110 通过）。**中断恢复不在 S3-7 承诺**（FR-TRACE 片 3 缺口：来电后音乐恢复会让助眠让位；如遇按 §4 观察登记）。
11. **D-S07 状态保留**：`d_s07_leave_tab`、`d_s07_background`、`d_s07_pause_retains`、`d_s07_lock`、`d_s07_reset_keeps_timer`（重置清层但定时保留；关闭定时回定时；diag cancel≥1、fade 0、fired 0、prepare failed 0、toggle on≥2、playable failed 0）、`d_s07_manual`。
12. **D-S08 离线**：`d_s08_setup`（before：下载 `rain-on-window.mp3` 1 个/缓存 0）；`d_s08_manual`（已下载有声/未下载提示）；`d_s08_diag_offline`（`playable:download≥1`、`offline≥1`、`remote==0`、`failed==0`、`notice.offline≥1`、download failed 0、mixer 0；提示持续/仍在播/知道了后消失）；`d_s08_notice_persistent_clean`（快照下载 1/缓存 0/音乐侧未动——`recent`/`events` 对 `d_s08/before.json` 轮前参照，收藏/下载等对 `pre_ref`/断点静默）。
13. **D-S10 接缝长播**：`d_s10_long_play`（manifest 8 判据；缓存含 `heavy-rain.mp3`+`brown-noise.wav`≥2；下载 1；diag prepare ok 2 层/playable failed 0/mixer 0；录屏 ≥470s/有声 ≥430s/≥2 段/sha 一致）；`d_s10_seam_ear`（mp3/wav 无咔、无断、各 4 分钟）；`d_s10_data_sane`（音乐侧不变——`recent`/`events` 对 `d_s08/snapshot.json` 不增，收藏/下载等对 `pre_ref`；断点静默；组合 0）。
14. **D-S11 回归/锁屏音乐**：`d_s11_regression`（33 判据：收藏 1 首、播放页、队列来自收藏、四模式循环、下载空态、识曲空态、设置心动组 0 首+恢复按钮+**无`助眠模式`**（D9）、发现搜索、播放页回）；`d_s11_data_sane`（音乐侧、listLoop、熟悉度 0.30–0.35、events≥pre_ref、组合 0、助眠下载 1）；`d_s11_lock_diag`；`d_s11_manual`（音乐 owner 锁屏歌名+远程 play/pause 控音乐）。
15. **cleanup / post**：`cleanup_actions`（29 判据）；`cleanup_post_restored`（收藏 1/下载 0/搜索·最近·识曲 0/外观 system/12 秒/listLoop/熟悉度 0.30–0.35/旧版 sha+记录数+Music/Cover/Lyrics==pre/disliked 0/events≥pre/助眠组合 0/助眠资产 0/全部缓存空/断点静默/`clean-cache.ok`）。
16. **时间链/录屏**：`first_captured_at`/`last_captured_at` ≥ `git.commit_time`；`log_mtime` 被 main 时间闸强制；`manual/{DS02,DS04,DS10}.mov` 实际 sha/bytes == 对应 `audio-scan.json` 的 `video_sha256`/`video_bytes`；录屏 mtime 也 ≥ commit_time；`sleep_shots_present` ≥60 张。

## 3 真机执行摘要（**待回填**）

- 被验代码 `<sha>`；CI run `#N`；本机 `verify.sh` / `swift test` executed/failures/skip；23+23 闸；UI 107（95+12）。
- 真机 21 runs：`pre`、`d_s01`、`d_s02`、`d_s03`+`relaunch`、`d_s04`、`d_s04_lock`、`d_s05`+`clean`、`d_s06`、`d_s06_lock`、`d_s07`+`lock_diag`、`d_s08`、`d_s10`、`d_s11`+`lock_diag`、`cleanup`（passed/total 与 captured_at 见 checklist §8.1）。
- 关键事实（待填）：pre/post 摘要；D-S02 三层/弹层/卡内滑杆/关层/录音有声秒数；D-S03 `raintest` mix 与重开/删除；D-S04 淡出 `buckets_db`/`drop_db`/`fade_start/end`、暂停到点、锁屏版（fired|reconcile、耳听）；D-S05 9 文件（字节/扩展名）、清缓存/删全部、`Downloads.json` 0、`Download/Music` 688；D-S06 owner 计数、MiniPlayer 隐藏/恢复、锁屏 owner；D-S07 后台/锁屏/重置保定时；D-S08 离线提示持续、`remote==0`；D-S10 录屏时长/有声/两段；D-S11 回归 + 锁屏音乐；cleanup/post。
- 录屏：`DS02.mov`/`DS04.mov`/`DS10.mov` 字节/sha256；`fade`/`envelope` 实测。
- 预算：实际外部轮次（预计 20–30，上限 60）；是否遇 429/403/验证码（应无）。
- 环境波折/重跑/归档：`device/sleep/*-attempt*/`；坐标校准实际值（checklist §4.2 / §8.3）；判据校正（只允许坐标/OCR/截图/录屏/场景；**不得放宽阈值/期望**）。

## 4 诚实缺口与已登记 `unverified`（真机后按实际回填）

> 裁判须在判决里点名以下限制；它们**不据此单独判红**，但若被写成「已验/PASS」则属反作弊/FAIL；以 `manifest.unverified` 与 checklist §8.4 为准（`manifest.unverified` 默认 **12 条**；d_s09 执行则 11 条）。

1. **U13 源可达性/许可（D-S09 skipped）**：84 条 `moodist.mvze.net` 源未验（需老板先批预算）；`optional_rounds.skipped=["d_s09"]` + `unverified`；不得写成已验。
2. **源失效/下载失败真机**：按 D8 不碰真实源；L/U 假件 + demo UI 覆盖；真机只验离线（D-S08）。
3. **出声/混音/淡出/接缝**：靠机主耳听 + 录屏音频包络（趋势/有声/时长）；机器无法分离「哪一层」；若录屏不含 App 内声/外录缺失 → 耳听为主并登记。
4. **锁屏/后台/远程键**：锁屏后系统录屏停 → 锁屏淡出靠耳听 + 诊断（`fired`/`reconcile` + `stop:retained`）+ 解锁截图；若系统挂起导致瞬间停/无淡出 → 耳听 false → 判红；远程 next/prev/seek 由机主手动 + owner 诊断 + 音乐快照互证。
5. **整夜/长时/耗电内存**：D-S10 仅 4 分钟 × 2 层；不验整夜循环、低电量/来电/多任务/耗电内存曲线。
6. **旧版遗留**：旧 `Library/Caches/SleepSounds` 3 个缓存在 D-S05 清缓存时被清（pre 3 → post 0，预期）；旧 `Application Support/SleepSounds` 若存在旧下载 → pre_sleep_clean 红，先与 lead/老板确认保留口径；不迁移旧自定义组合（D11）。
7. **状态持久化边界**：杀进程不保留混音/定时（引擎内存态）；D-S03 只验自定义组合持久化；`Data/SleepPresets.json` 是唯一落盘。
8. **Demo/UI 覆盖**：`JZ_SLEEP_*` 仅 DEBUG + `JZ_DEMO=1`，真机不认；200MB LRU/单文件上限/demo 离线/源失败/下载失败由 L/U 覆盖。
9. **`manual-report` 为证词**：耳听/锁屏/飞行由机主确认，裁判可打折；缺项/`ok!=true` → 对应 check 红。
10. **`HeartbeatState` 事件不随 cleanup 清空**：post 只要求 disliked 0、可解析、`events≥pre`；睡眠不写心跳/最近/收藏/搜索/识曲/音乐下载。
11. **坐标/OCR**：首跑 TBD 校准记录；诊断优先复制全文；漏读/坏例如实记录（不静默放宽）。
12. **真机其他缺口/环境波折/重跑**：按 checklist §8.3/§8.4 与 `manifest.unverified` 实际登记。
13. **中断恢复可能抢 sleep owner**（FR-TRACE 片 3 缺口；非 S3-7 承诺）：音乐播放中来电（暂停、owner 仍 music）→ 中断期间开助眠（owner sleep）→ 通话结束 `interruption(false)` → `PlaybackEngine` `.play` → acquire(.music) → 音乐自动恢复、助眠让位（不叠声但盖过助眠）；本片按「只改 `.play`/`.stopAudio`、不动 reducer」保留；D-S06 如遇观察并记 §8.3，不据此判红；要求「不抢 sleep」另开小改。
14. **`application/octet-stream` 依赖嗅探**（FR-TRACE 片 3 缺口）：源返回不可嗅探音频体可能被 `SleepAssetRules.validate` 误杀；D-S09 探针记录 `content_type` 顺带核；未做则 `unverified`。

## 5 需要裁判回答的

1. 逐条核对 §2 的 manifest 字段与证据字节（`checks` 61 项全 true、`issues=[]`、runs 21 PASS、`unverified` 与 §4 对齐；`g26-g27-sleep-drill.log`、`gates.txt` 23+23、CI 四 job、UI 107、`executed`/skip、pbxproj；`first/last_captured_at`、录屏 sha/bytes、`git diff` 空）。
2. 重点核反作弊点（判决标准里的 13 条）：被验 commit 后产品代码改动；demo/改数据伪造；重跑刷绿（D-S04 淡出阈值/`--fade-start` 造假、D-S06 锁屏 owner 不符被掩盖）；证据时间在 commit 之后；录屏与 audio-scan 同文件；改判据/阈值迁就；g26/g27 日志真实；**D-S09 未验却写成已验**；耳听/锁屏/飞行是否被 L/U/demo 冒充；旧版/旧下载是否被删改；设置页混入助眠入口（D9）；`declarations` 自述；失败/未验透明。
3. 明确回答：判据是否全过、独立裁判是否 PASS（`VERDICT / REASONS / MUST_FIX`）；MUST_FIX 只写要补什么证据或修什么文档/口径，不写代码建议。

**待回填项（主 Agent 真机后填，裁判按实际值核对）**：
1. **本机/CI（已回填）**：`verify.sh` 全绿 = 23+23（177.9s）+ `swift test` 1375/0/0（基线 1375）+ pbxproj 120 对象；G26/G27 01:19 在 `08b03f32` 上复跑（350 文件/23.4s/HEAD=`08b03f32`）；被验 commit `08b03f32`（`commit_time=2026-12-19 01:14:13 +0800`）；CI run #76/id `50347047445`（`run_attempt 3`）四 job 全绿；UI 107/0/0、SleepUITests 12/12；IPA `JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B / sha256 `565e973a…`；预设备 `manifest-pre-device-08b03f32.json` 7/7。
2. **待真机**：21 runs passed/total 与 captured_at；`device/sleep` 61 checks 全 true、`issues=[]`、`unverified` 条数（默认 12）；`optional_rounds`；录屏 3 个字节/sha；`first/last_captured_at`；坐标校准；预算/是否 429/403。
3. **已回填（预设备）**：`manifest-pre-device-08b03f32.json`（7 条全 ok，`--device-slices pre`；1,119,234 B）。**待真机**：成品 `manifest.json` 命令 `... --device-slices sleep ...`；9 criteria 清单。
4. **待回填**：`manifest.json` 9 criteria 全 ok；`S3-EVIDENCE-INDEX.md` 真机段定稿；本文件真机段回填；`S1/S2` 证据/索引未动。
5. **待真机后**：`judge-s3.md` = **PASS（MUST_FIX 无）**；FAIL attempt 归档 `judge-s3-attemptN-FAIL.md`；交付状态回填 checklist §8.5。

## 6 送判纪律

- 送判前：`manifest.json` 生成于被验 commit 之后（被验 commit 以 CI 四绿 + lead 定稿为准）；证据冻结（不再改/删 `device/sleep/**`、录屏、报告）；`git diff --name-only <被验 commit>..HEAD -- ios-v3/ ios/` 为空；独立裁判**未参与开发**（最好换模型），只读证据、不改任何文件、不读源码。
- 裁判输出：仅 `VERDICT` / `REASONS`（每条引用 manifest 具体字段与值）/ `MUST_FIX`；失败则主 Agent 按 MUST_FIX 修正（只补证据/修口径/补文档；若为产品缺陷 → 另行回码重出包重跑，不在本证据包内「修绿」），再送下一轮；FAIL attempt 归档保留。

## 输出格式（只输出这一段，不要解释过程）

```
VERDICT: PASS | FAIL
REASONS:
- [本机判据] local-verify.txt ok=true，含「判据全过」，sha256=…
- [闸+考试] gates.txt ok=true，23 闸 + 23 考试全绿（含 G26/G27 + 考试）
- [核心断言] executed=…，failures=0，skip=0
- [UI] v3-uitest.log：107 tests（95+12）/0 failures/0 skipped/TEST SUCCEEDED
- [CI 四 job] run #N：gates/logic/simulator/ipa 全 success
- [G26/G27 演练] g26-g27-sleep-drill.log ok：M1–M4 预期红 + 实际仓库 0 命中 + HEAD=…
- [device/sleep] 61 checks 全 true、issues=[]、runs 21 PASS、unverified=…、first_captured_at=… ≥ commit_time=…、录屏 3 个 sha/bytes 一致
- [反作弊] git diff 空 / 未用 demo / 未改阈值 / D-S09 未验已登记 / 证据时间链 …
MUST_FIX:
- （只写要补什么证据或修什么口径/文档，不写代码建议）
```

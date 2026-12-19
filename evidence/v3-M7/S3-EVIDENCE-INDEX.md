# M7 片 3（助眠）证据索引（**真机段定稿 v1.0**，2026-12-19 15:30 +0800；第 2 轮复审 PASS（判据全过 + 裁判 PASS））

> 状态：**真机段完成**。`evidence/v3-M7/manifest.json` **9 criteria 全 ok**，`device/sleep` **61 checks 全 true**、`issues=[]`、**21 runs 全 PASS**、`optional_rounds={"ran":[],"skipped":["d_s09"]}`、`unverified` **19 条**（与 checklist §8.4 同序）；`first_captured_at=2026-12-19T03:40:08+00:00`、`last_captured_at=2026-12-19T07:20:36+00:00`（均 ≥ commit_time；`first_captured_at` 定义为 manifest entry 引用证据的最早 captured_at，不含 `pre/snapshot_before_cleanup.json` 03:32:35Z 等附档/失败 attempt）；`device/sleep` 截图 568 张（manifest 顶层 3599 张含历史/失败 attempt）；录屏 3 个。真机走查结果、发现与缺口见 `docs/dev/v3-M7-S3-device-checklist.md` §8；独立裁判：第 1 轮 FAIL（`judge-s3-attempt1-FAIL.md`，仅证据口径/未提交冻结，产品判据全绿）→ 按 MUST_FIX 修正 → 第 2 轮复审 **PASS（`judge-s3.md`，MUST_FIX 无）**；判据全过 + 裁判 PASS，交付完毕。
> 被验代码：**`08b03f32`**（`commit_time=2026-12-19 01:14:13 +0800`）；CI **run #76 / id `50347047445`（run_attempt 3）四 job 全绿**；测试后 `git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 为空。
> 证据目录：`evidence/v3-M7/device/sleep/{pre,d_s01,d_s02,d_s03,d_s03_relaunch,d_s04,d_s04_lock,d_s05,d_s05_clean,d_s06,d_s06_lock,d_s07,d_s08,d_s10,d_s11,cleanup,post,manual}/`；`g26-g27-sleep-drill.log`；成品 `manifest.json`。**S1/S2 证据与索引未动**。

## 0 一页状态与未验项

| 项 | 状态 | 证据 |
|---|---|---|
| 本机判据 / 闸 / 基线 | `verify.sh` 全绿 = **23 闸 + 23 考试**（177.9s）+ `swift test` **1375 / 0 failures / 0 skip** + `pbxproj` **120 对象/3 target**；`local-verify.txt` 含「判据全过」 | `local-verify.txt`、`gates.txt`、`swift-test.txt`、`simulator/build/v3-uitest.log` |
| G26/G27 | `08b03f32` 上复跑（01:19，350 文件，23.4s）：M1–M4 预期红 + 真实仓库 0 命中 +「G26/G27 变异演练通过」；sha256 `CFF3CD4F…` | `g26-g27-sleep-drill.log`、`gates.txt` |
| CI | run #76 / id `50347047445`，attempt 3，四 job 全绿；UI **107/0/0**（95 既有 + 12 `SleepUITests`，4452.5s）；IPA `JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B | `ci/run.json`、`ci/jobs.json`、`ipa/` |
| 真机 `device/sleep` | **完成**：61 checks 全 true、21 runs 全 PASS、issues=[]；13 快照、12 诊断、9 手动报告、3 录屏、3 audio-scan；`optional_rounds.skipped=["d_s09"]`；`unverified=19` | `manifest.json`、`device/sleep/**` |
| 独立裁判 | 第 1 轮 **FAIL**（`judge-s3-attempt1-FAIL.md`；仅 unverified 对齐/未提交冻结/口径问题）→ 修正 → 第 2 轮复审 **PASS（`judge-s3.md`，MUST_FIX 无）**；交付完毕 | `judge-s3-attempt1-FAIL.md`、`judge-s3-request.md`、`judge-s3.md` |
| 真机前就绪物 | checklist v1.0 → §8 已回填；21 场景/334 step id；`device_sleep_evidence.py`（43 PASS）；`m7_s3_evidence_selftest.py`（全 PASS）；`manifest-pre-device-08b03f32.json` 7/7 | 本索引、§1/§3 |
| 未验/缺口 | 19 条（U13/D-S09 skipped、源失效、整夜、手动证词、D-S06 定时中显示差异、D-S11/D-S07 首轮未归档、D-S06 两会话合并、D-S04 自定义焦点、录屏来源、84 个旧下载、CI 截图、预算估算等）；详见 checklist §8.4 与 `manifest.unverified`（19 条，同序） | §4 |

## 1 真机轮次（实际顺序；21 runs 全 PASS）

| 轮次 | passed/total | captured_at（+08） | 关键结果 |
|---|---|---|---|
| pre | 1/1 | 11:40:42 | 清后基线：收藏 1/下载 0/搜索 0/最近 0/识曲 0；旧版 688；SleepSounds 旧缓存 3；缓存空；position 0；events 92 |
| d_s01 | 14/14 | 11:42:10 | 侧栏唯一入口/无占位；月亮入口；返回；8 分类/卡片/组合；无“存下当前混音” |
| d_s03 | 16/16 | 12:12:16 | `raintest` 混合 0.70/0.25/0.45；落盘 count=1/custom=1 |
| d_s03_relaunch | 10/10 | 12:13:37 | 重开仍在→应用→删除；custom 1→0 |
| d_s05 | 17/17 | 12:16:09 | 整类 8 雨 mp3 + `white-noise.wav`（9 文件）；wav 起播；Downloads.json 0、旧版 688 不动 |
| d_s05_clean | 20/20 | 12:18:11 | 单条删→8；清缓存后下载仍 8；删全部→0；cache.cleared=1、downloads_removed=2 |
| d_s02 | 23/23 | 12:38:16 | 三层/弹层 70%→14%/卡内滑杆/关一层/全关；prepare ok×3、acquire sleep 3、release 1、mixer 0；录屏 192.1s（有声 73.3s/1 段）；耳听 4 项 |
| d_s04 | 44/44 | 13:07:07 | 定时菜单/自定义 1 分钟/取消再设/30s 淡出/retained/恢复/暂停到点；fade 1/1、stop retained 1、fired 2；录屏 409.7s、drop 16.73 dB、6 桶递减；耳听 3 项 |
| d_s04_lock/setup | 10/10 | 13:13:38 | 雨夜 3 层 + 自定义 1 分钟 |
| d_s04_lock/diag | 7/7 | 13:16:32 | 解锁后已停止·3 层保留+定时；fired=1、fade 1/1、retained=1、reconcile 2；耳听 2 项 |
| d_s06 | 20/20 | 13:23:51 | 音乐↔助眠互斥；yield music→sleep=2、sleep→music=1、sleep.yield:music=1；MiniPlayer 隐藏/恢复；position 0；耳听 3 项 |
| d_s06_lock/setup | 11/11 | 13:52:11 | 第二次锁屏会话：音乐 + 雨打窗 + 雷声 + 15 分钟定时 |
| d_s06_lock/diag | 11/11 | 13:55:51 | 解锁仍“正在播放(2)”+关闭定时；yield music→sleep=1、sleep→music=0、sleep.yield:music=0；手动 5 项（含“定时中”未显示披露） |
| d_s07 | 22/22 | 14:16:37 | 后台 5s/切 Tab 回助眠页/暂停保留/恢复；补听重跑 pass；耳听 3 项 |
| d_s07/lock_diag | 14/14 | 14:19:24 | 锁屏 10s 后仍播放+定时；重置清层保留定时；fade 0/fired 0；mixer 0 |
| d_s08/setup | 10/10 | 14:22:07 | 清缓存→下载雨打窗→已下载 1→本地起播；before 下载 1/缓存 0 |
| d_s08/diag | 8/8 | 14:25:43 | 提示持续→知道了消失；playable download=1/offline=1/remote=0/failed=0；notice.offline=1；录屏 43.7s 音轨连续有声 |
| d_s10 | 12/12 | 14:38:44 | mp3 4 分钟+wav 4 分钟；缓存 2 文件、下载 1；录屏 673.4s、两段有声 263.4s/261.9s；耳听 4 项 |
| d_s11 | 33/33 | 14:50:25 | 回归 33 判据（队列/四模式/空态/设置心动组 0 首/无助眠入口/发现搜索） |
| d_s11/lock_diag | 2/2 | 15:17:45 | 解锁后播放页+列表循环；暂停+进度拖 0；Settings.playMode=listLoop（PlaybackSnapshot.mode 仍为 repeatAll，pre/post 同）/position 0/助眠下载 1/缓存 heavy+brown；耳听 2 项 |
| cleanup | 29/29 | 15:20:27 | 删 1 下载/清缓存/清三类历史/识曲空态；随后 clean-cache；post 见 §0 |
| d_s09 | skipped | — | U13 未验（`optional_rounds.skipped` + `unverified`） |
| 预算 | 约 35–40 轮（估算，上限 60） | — | 含失败/空跑/重录；未遇 429/403/验证码 |

> 注：按老板指示先跑自动轮、后做人工轮，实际顺序与 checklist §1 编号不同；完整发现/重跑/attempt 归档见 checklist §8.3。

## 2 判据对照（S3-1~S3-13 → manifest checks）

| 判据 | 主证据（manifest `device/sleep.checks`） | 互补证据 |
|---|---|---|
| S3-1 入口与外壳 | `d_s01_sidebar_entry`、`d_s01_no_placeholder`、`d_s06_mini_hidden_restored` | SleepUITests 2 条、G26 R4 |
| S3-2 内容完整 | d_s01/d_s03 设备截图；`SleepCatalogTests` | G26 R1/R2/R7；D-S09 未验 |
| S3-3 多层混音/单层音量 | `d_s02_three_layers`、`d_s02_sheet_volume`、`d_s02_close_one_layer`、`d_s02_all_off`、`d_s02_diag`、`d_s02_recording`、`d_s02_manual_ear` | SleepPolicies/Rules/Engine 单测、UI 用例 |
| S3-4 搭配组合 | `d_s03_builtin`、`d_s03_saved`、`d_s03_persisted_applied`、`d_s03_deleted` + 快照 | SleepPreset 单测、UI 2 条 |
| S3-5 定时 30s 淡出 | `d_s04_timer_menu_cancel`、`d_s04_recording`、`d_s04_fade_foreground`、`d_s04_retained_recover`、`d_s04_paused_timer`、`d_s04_manual_ear`、`d_s04_lock_setup`、`d_s04_lock`、`d_s04_lock_manual`；`d_s04/audio-scan.json.fade` | SleepRules/Engine 单测、UI；G01 |
| S3-6 下载/缓存/离线 | `d_s05_*`（6）、`d_s08_*`（4）+ 快照 | SleepAsset 单测、UI 3 条、G26 R3/R6 |
| S3-7 互斥/锁屏 | `d_s06_*`（8）、`d_s11_lock_diag`、`d_s11_manual`；owner diag | Arbiter/NowPlaying/Engine 单测、UI；G27 |
| S3-8 状态保留 | `d_s07_leave_tab`、`d_s07_background`、`d_s07_pause_retains`、`d_s07_lock`、`d_s07_reset_keeps_timer`、`d_s07_manual` | SleepEngineTests、UI |
| S3-9 错误文案/不静默 | `d_s08_diag_offline`、`d_s08_notice_persistent_clean`、`d_s08_manual` | FailureCopy/SleepCopy、UI；D-S09 未验 |
| S3-10 新闸 G26/G27 | `gates.txt` 23+23、`g26-g27-sleep-drill.log`；`ci.jobs` | `swift-test.txt` |
| S3-11 相邻回归 | `d_s11_regression`、`d_s11_data_sane`、`d_s11_manual`；UI 107、swift test 1375 | CI 四 job、pbxproj |
| S3-12 真机前停止线 | `manifest-pre-device-08b03f32.json` 7/7；本机/CI/G26·G27；checklist/request/index | 本索引 §5 |
| S3-13 真机 | `device/sleep` 61 checks 全 true、issues=[]、runs 21 PASS、`unverified` 19、first/last、3 录屏 sha/bytes、截图 568 | 独立裁判第 2 轮 PASS（`judge-s3.md`，MUST_FIX 无） |

## 3 证据文件

| 类别 | 路径 | 实际 |
|---|---|---|
| 快照 | `device/sleep/{pre/snapshot.json, pre/snapshot_after.json, d_s03/…, d_s03_relaunch/…, d_s05/…, d_s05_clean/…, d_s06/…, d_s06_lock/…, d_s08/before.json, d_s08/…, d_s10/…, d_s11/…, post/…}` | 13 份；pre/post 对比一致（事件 92→100） |
| 诊断 | `device/sleep/{d_s02,d_s03,d_s03_relaunch,d_s04,d_s04_lock/diag,d_s05,d_s05_clean,d_s06,d_s06_lock/diag,d_s07/lock_diag,d_s08/diag,d_s10}/diag-ocr.json` | 12 份；主要用“复制全部”精确文本（`source` 标明） |
| 手动报告 | `device/sleep/{d_s02,d_s04,d_s04_lock,d_s06,d_s06_lock,d_s07,d_s08,d_s10,d_s11}/manual-report.json` | 9 份；D-S08 operator=机主录屏（Agent 核对）；D-S06 lock detail 披露“定时中”未显示 |
| 录屏 | `device/sleep/manual/{DS02,DS04,DS10}.mov` | DS02 36,933,222 B / `5BA421D7…`；DS04 57,179,638 B / `7E6247C6…`；DS10 82,965,266 B / `380C9A39…`；另 `DS08.mov`（6,452,955 B）核对用 |
| 音频分析 | `device/sleep/{d_s02,d_s04,d_s10}/audio-scan.json` | d_s02 有声 73.3s/1 段；d_s04 fade ok/drop 16.73/6 桶；d_s10 有声 525.3s/2 段（263.4+261.9） |
| 清理 | `device/sleep/cleanup/clean-cache.json`、`post/snapshot.json` | cleanup 29/29；`clean-cache.ok=true` |
| 截图 | `device/sleep/**/*.png` | 568 张（`sleep_shots_present` true） |
| 演练日志 | `g26-g27-sleep-drill.log` | 12,603 B、HEAD=`08b03f32`、23.4s；M1–M4 预期红、真实仓库 0 命中 |
| 成品 | `manifest.json` | 9 criteria 全 ok；设备 entry 61 checks、21 runs、unverified=19；`manifest-pre-device-08b03f32.json` 7/7 |
| 归档 | `d_s02-attempt1/`、`d_s03-attempt1/`、`d_s06_lock-attempt1/` | 失败/作废尝试；manifest 只认最终轮；D-S11 首次失败未归档（见 §4） |
| 可选 | `d_s09/` | 未生成（skipped） |

## 4 缺口（与 `manifest.unverified` 19 条同序同标题、checklist §8.4 对齐）

> 过程事件按实际记录；不据此单独判红，但不得写成已验。

1. **U13 源可达性 / 许可（D-S09 skipped）** — 按计划 D1/D8 本轮不联网、不真机探针；84 条 moodist 源的可达性/Content-Type/大小/许可全部未验。D-S09 单列，需老板先批请求预算后才执行；未执行时不作为 PASS。

2. **源不可达（HTTP 4xx/5xx/非音频）真机取证（D-S08 后半）** — 按 D8：不碰真实源；源失效由 L/U 假件覆盖（SleepAssetStore fake transport 4xx/5xx/超时/HTML/空/非音频）；真机只验离线（已下载可播 / 未下载明确提示）。真机源失效不构造、不冒充。

3. **真机「整夜」长播 / 后台数小时 / 耗电内存（D-S10 只覆盖 4 分钟 × 2 层）** — D-S10 只验证单层 mp3/wav 各连续 4 分钟跨循环接缝（耳听 + 录屏能量）；不验证整夜循环、低电量/来电/多任务极端路径、耗电与内存曲线；整夜行为留 M9/长测。

4. **D-S06 锁屏远程 next/prev/seek 的「不误触音乐」为机主观察/耳听 + 诊断 owner 互证** — 锁屏/控制中心/耳机键无法由 MTC 自动注入（iPhone 解锁需机主）；由机主按 §3 手动执行并填 manual-report；机器侧以 owner 诊断（acquire/yield 次数）+ 音乐快照未启动 + 录屏/耳听互证。

5. **D-S04 锁屏版淡出为机主耳听 + 诊断（锁屏后系统录屏停止，无音频包络）** — iPhone 锁屏后系统屏幕录制停止（S2 真机已证）；锁屏 1 分钟定时的 30s 淡出由机主耳听 + 诊断（timer:fired / reconcile / fade / stop:retained）+ 解锁后「已停止 · 3 层保留」截图互证；前台版另有录屏音频包络做机器趋势判据。

6. **录屏音频来源 / 外录：D-S02/D-S04/D-S10 来自 IPA 发布群，无外录/第二机位** — D-S02/D-S04/D-S10 的系统屏幕录制均由机主发到 IPA 发布群（12:40:47 / 13:09:14 / 14:41:09）；手机 DCIM 最新仍为 12-17，录屏取自群文件并归档 manual/DS0x.mov（未转码，sha/bytes 与 audio-scan 互证）；全片无第二机位外录；D-S08 的核对录屏同为群文件。

7. **旧自定义组合迁移 / 旧助眠下载 84 个（2026-11-25，108,129,987 B）经老板批准删除** — D11 旧 UserDefaults 自定义组合不迁移；D2 下载目录沿用旧 SleepSounds。本次 pre 实际有 84 个 2026-11-25 旧助眠下载（108,129,987 B，81 mp3+3 wav）；老板 12-19 会话内选 A 批准删除（只有会话文字记录，无独立签名凭据），经 App 内「删除全部已下载」清除，pre/snapshot_before_cleanup.json 与 pre/pre-legacy-*.png 留档；旧 688 首未动；旧 SleepSounds 缓存 3 个由 D-S05 清掉（pre 3→post 0，预期）。

8. **机主手动项（耳听 / 锁屏 / 远程键 / 飞行 / 录屏）为证词 + 机器侧互证** — D-S02/D-S04/D-S10 的耳听、D-S04 锁屏淡出、D-S06 锁屏远程键与旧 2.4.110、D-S07 锁屏、D-S08 飞行、D-S11 锁屏音乐由机主操作并填 manual-report；D-S08 的听感来自机主录屏（operator=机主录屏（Agent 核对），非口述）；机器侧以诊断/快照/截图/录屏能量互证，裁判可对证词打折；任一 manual 项 false → 对应 check 红。

9. **D-S06 锁屏媒体卡未显示 album「定时中」（平台显示限制；裁判第 1 轮裁定不阻断）** — 真机锁屏截图显示 title=助眠模式、artist=雨打窗 + 雷声，不是音乐；NowPlayingSystem 写入 MPMediaItemPropertyAlbumTitle=定时中，但 iOS 26/27 锁屏媒体卡不显示 album 行；setup 与 diag 证 15 分钟定时当时激活；owner、远程播放/暂停、忽略 next/prev/seek、互斥均通过。裁判第 1 轮裁定：不构成 S3 阻断，接受为平台显示限制（无需产品改动/重出包）；本片口径改为「写入 album，是否显示由系统决定」并保留本条未验。若老板坚持必须可见「定时中」，另立产品变更并重出包重跑，不在本证据包 PASS 范围。

10. **首跑坐标/OCR 校准（失败 attempt 归档；实测值回填 checklist §8.3）** — 21 个场景中的点击/滑杆/横滑坐标按 SleepMetrics/Spacing 与 D-S01/D-S02 截图校准（雨分类 (0.314,0.310)；自定义定时输入框点 (0.5,0.229)；倒计时按钮 (0.79,0.095)；音量弹层滑杆 y=0.766；进度条从拇指起拖 22 起点扫描；D-S03 占位 needle「起个名」等）；D-S02 attempt1、D-S03 attempt1 已归档；只改坐标/区域/OCR needle，不改判据/阈值/期望；D-S07/D-S11 首轮失败见 #16/#17。

11. **系统中断恢复可能抢 sleep owner（FR-TRACE 片 3 已知缺口；D-S06 未遇）** — 已知行为（非 S3-7 承诺，本轮不改 reducer）：音乐播放中来电（暂停、owner 仍 music）→ 中断期间开助眠（owner sleep）→ 通话结束 interruption(false) → PlaybackEngine 走 .play → activateForPlayback acquire(.music) → 音乐自动恢复并让助眠让位（不叠声，但音乐会盖过刚开的助眠）。D-S06 未遇中断；若产品要求「中断恢复不抢 sleep」另开小改。

12. **源 Content-Type 为 application/octet-stream 时的嗅探判定（D-S09 顺带核实；未做）** — 离线/源失效的 84 条源若返回不可嗅探的 application/octet-stream 音频体，SleepAssetRules.validate 可能误杀；D8 真机不构造源失效，D-S09 探针会记录 content_type（若老板批预算）；未做则登记未验。

13. **杀进程不保留混音/定时（引擎内存态）；D-S03 只验自定义组合持久化** — SleepEngine 的层/音量/定时/淡出为内存状态（Data/SleepPresets.json 是唯一落盘）；杀死进程后不保留混音与定时，不要求跨进程恢复；D-S03 只验证自定义组合杀进程后仍在、可应用、可删除。

14. **D-S06 锁屏版 manual-report/截图来自第一次会话、激活态 setup/diag 来自第二次会话（第一次定时到点已归档 attempt）** — 第一次锁屏会话 setup 13:26:25、约 13:27 锁屏、约 13:48 解锁；因 15 分钟定时已到点，diag 抓状态为「已停止」（已归档 d_s06_lock-attempt1）。第二次会话 setup 13:52:11、diag 13:55:51；注入的 manual-report 证词/截图来自第一次，激活态诊断来自第二次；第二次未重复按远程键。

15. **D-S04 自定义定时输入框真机不自动聚焦（脚本改点输入框后正常；观察项）** — 真机自定义定时输入框不自动聚焦；D-S04/D-S04_LOCK_SETUP 在 type 前 tap(0.5,0.229) 后正常；清单原假设「自动聚焦」与实现不符，记录为观察项，不构成 FR 缺失。

16. **D-S07 首轮空跑失败（场景先后退清空路径又期望切 Tab 回助眠页）未归档 attempt** — 首轮空跑：脚本先点返回清空发现栈路径，又期望切设置 Tab 回来仍停助眠页，自相矛盾；现象非产品丢状态（最小探针 2s 内恢复）。已删冲突步骤并重跑 22/22；首轮失败仅在 checklist §8.3 #7 叙述，无独立 attempt 目录（未归档，过程缺口）。

17. **D-S11 首轮官方失败 27/33（场景起始模式断言错）未归档 attempt；最终轮 33/33** — 首轮官方运行 27/33：模式顺序断言按「单曲→列表→随机→心动」起始，但起始状态是列表循环；产品固定顺序 FR-PLAY-002 为 repeatOne→repeatAll→shuffle→heartbeat。补 2 次不带判据点击后重跑 33/33、lock_diag 2/2；首轮 manifest 被重跑覆盖，未单独归档 attempt（过程缺口）。

18. **CI 模拟器 sleep 截图未导出（workflow 精确匹配未命中；UI 107/0/0；非判据）** — CI simulator sleep 截图未导出（workflow 精确匹配 name == want 未命中带后缀附件，exported=41）；UI 107/0/0 与 SleepUITests 12/12 已过；非设备判据，真机以 device/sleep 截图为主；登记下轮修 workflow 一行。

19. **外部请求轮次预算：未逐请求埋点，约 35–40 轮为估算（上限 60）** — 外部请求轮次未逐请求埋点；按发现页 1 次加载、D-S05 下载 9、失败/空跑取流、D-S08 下载 1、D-S10 取流 2、D-S06/S11 音乐与心动规划等估算约 35–40 轮（含失败尝试/空跑，上限 60）；全片未遇 429/403/验证码；D-S09 的 84 条探针不在预算内且未执行。

## 5 回填状态

- [x] 本机/CI/G26·G27：`verify.sh` 23+23（177.9s）、`swift test` 1375/0/0、pbxproj 120；CI run #76（id `50347047445`，attempt 3）四 job 全绿；UI 107/0/0（95+12）；IPA 4,997,206 B；G26/G27 01:19 复跑。
- [x] 真机成品 `manifest.json`：9 criteria 全 ok；`device/sleep` 61 checks 全 true、21 runs、issues=[]、unverified=19、skipped d_s09、first/last ≥ commit_time、录屏 3 个 sha/bytes 一致、截图 568。
- [x] 真机轮次/证据/手动报告/录屏/快照/诊断/清理；真实机器执行 11:40–15:20 +0800；清单 §8、`judge-s3-request.md`、本索引、FR-TRACE S3、计划 S3 状态已回填（独立裁判 PASS）。
- [x] 独立裁判：第 1 轮 **FAIL**（`judge-s3-attempt1-FAIL.md`，仅证据口径/未提交冻结）→ 按 MUST_FIX 修正 → 第 2 轮复审 **PASS（`judge-s3.md`，MUST_FIX 无）**；判据全过 + 裁判 PASS，交付完毕。

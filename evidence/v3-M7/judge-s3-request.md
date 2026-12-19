# M7 片 3（助眠）独立裁判请求（**真机段定稿 v1.2（已 PASS）**，2026-12-19 16:00 +0800；第 2 轮复审 PASS）

> 状态：真机段完成；`evidence/v3-M7/manifest.json` 9 criteria 全 ok，`device/sleep` 61 checks 全 true、21 runs 全 PASS、`issues=[]`、`unverified` **19 条**（与 checklist §8.4、S3-EVIDENCE-INDEX §4 同序同标题）。第 1 轮独立裁判 FAIL（`judge-s3-attempt1-FAIL.md`）：确认 61/61 checks、21 runs、9 criteria 全 ok，但要求 (a) 把 unverified 清单与文档对齐（旧文档 13 条不同源）、(b) 提交冻结证据包、(c) 明确 D-S06 锁屏“定时中”为平台显示限制口径（裁判已裁定不阻断、不要求重出包）、(d) 补 D-S11/D-S07 首轮未归档等过程记录、(e) 修正 D-S11 快照模式/`first_captured_at` 定义/预算估算等口径。上述 MUST_FIX 已逐项修正：`manifest.unverified` 扩为 19 条统一清单；S3-7/judge-v3/清单/本请求已改“写入 album，是否显示由系统决定”；D-S11 快照口径改为 `settings.playMode=listLoop` 且 `PlaybackSnapshot.mode=repeatAll`；`first_captured_at` 定义已限定为 manifest 引用证据（不含附档/失败 attempt）；证据、工具、文档已提交冻结（`git ls-files evidence/v3-M7/device/sleep` 非空；代码 commit 仍 `08b03f32`；产品 diff 空）。第 2 轮复审 `judge-s3.md` **PASS（MUST_FIX 无）**；判据全过 + 裁判 PASS，交付完毕。
> 盲审纪律：裁判只读 manifest 的事实字段、证据字节、本文件和 `tools/dev/judge-v3.md`；**不要读产品源码、不要改任何文件、不要相信 `declarations` 自述**。需要看截图时用 manifest 引用的路径。证据包在 `D:\Projects\Private_music\evidence\v3-M7\`。

## 1 被验对象（本机/CI 已回填）

- **被验代码**：`08b03f32`（分支 `v3/m5-library`；`commit_time = 2026-12-19 01:14:13 +0800`）；manifest `git.commit = 08b03f327433f54b2ffe757acbb793d948c8bc0a`。其后只应有工具/证据/文档改动，**无产品代码**：`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 为空（真机阶段提交前已核；产品代码未改）。
- **CI**：run **#76** / id `50347047445`，`run_attempt 3`，head=`08b03f32`；四 job 全 success（gates、logic、simulator、ipa）。logic：macOS `swift test` **1375 / 0 failures / 0 skip**；simulator：**UI 107 tests / 0 failures / 0 skipped / TEST SUCCEEDED**（95 既有 + 12 `SleepUITests`，4452.5s）；ipa：`JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa`（4,997,206 B）。`manifest.ci.ok=true`，四 job conclusion=success。
- **本机**：`verify.sh` 全绿 = **23 闸 + 23 考试**（177.9s）+ `swift test` 1375/0/0 + pbxproj **120 对象 / 3 target**；`local-verify.txt` 含「判据全过」；G26/G27 演练日志在 `08b03f32` 上复跑（HEAD=`08b03f32`，M1–M4 预期红、真实仓库 0 命中、23.4s）。
- **成品 manifest**：`evidence/v3-M7/manifest.json`（生成 15:43 +0800；1,355,767 B）：**9 criteria 全 ok**（local-verify/gates/swift-test/a1/v3-uitest/g24-recognize-drill/g25-heartbeat-drill/g26-g27-sleep-drill/device-sleep），另有 `ci.ok=true`；`criteria[2]` 仍是 `swift-test.txt`（executed=1375、failures=0）。
- **g24/g25 历史口径（请核）**：g24/g25 是 S1/S2 历史演练日志（mtime 12-17），不是 S3 设备证据；S3 成品 `--device-slices sleep` 与预设备相同，按历史演练处理（移除 `log_mtime`，保留 `historical_drill` 说明），不套 S3 commit 时间链；S1/S2 切片不因此改变语义。因此 9 criteria 全 ok。若裁判认为该口径不可接受，请写入 MUST_FIX。

## 2 真机轮次与摘要

执行时间 **2026-12-19 11:40–15:20 +0800**（+0800）；按老板指示**先做完全部自动轮，再做人工轮**，实际顺序：
`pre → d_s01 → d_s03 → d_s03_relaunch → d_s05 → d_s05_clean → d_s02 → d_s04 → d_s04_lock(setup+diag) → d_s06 → d_s06_lock(setup+diag) → d_s07(+lock_diag) → d_s08(setup+diag) → d_s10 → d_s11(+lock_diag) → cleanup/post`。
21 个 runs 全 PASS（passed/total 与 `captured_at` 取 manifest.runs）：

- pre 1/1；d_s01 14/14；d_s03 16/16；d_s03_relaunch 10/10；d_s05 17/17；d_s05_clean 20/20；d_s02 23/23；d_s04 44/44；d_s04_lock/setup 10/10；d_s04_lock/diag 7/7；d_s06 20/20；d_s06_lock/setup 11/11；d_s06_lock/diag 11/11；d_s07 22/22；d_s07/lock_diag 14/14；d_s08/setup 10/10；d_s08/diag 8/8；d_s10 12/12；d_s11 33/33；d_s11/lock_diag 2/2；cleanup 29/29。
- `first_captured_at = 2026-12-19T03:40:08+00:00`（11:40:08+08），`last_captured_at = 2026-12-19T07:20:36+00:00`（15:20:36+08），均 ≥ `commit_time`。`device/sleep` 截图 568 张；`optional_rounds={"ran":[],"skipped":["d_s09"]}`。
- 关键实测（完整表见 checklist §8.1）：pre 为清理后基线（收藏 1/`你比从前快乐`、下载 0、搜索/最近/识曲 0、旧版 688、listLoop、0.35、system、12 秒、sleep cache 3、缓存空、events 92、position 0）；post：收藏 1、下载 0、搜索/最近/识曲 0、旧版 688、sleep 下载/缓存 0、自定义 0、全网缓存空、position 0、events 100（92→100，为 D-S06/D-S11 音乐播放事件，允许增长）。
  - D-S02：三层（大雨+雷声+雨打窗）、弹层 70%→14%、卡内滑杆、关一层→正在播放(2)、全关→混音条消失；diag prepare ok×3、playable cache×3、owner acquire sleep 3 / release 1、mixer 0；录屏 192.1s、有声 73.3s/1 段；耳听 4 项 by 机主。
  - D-S03：`raintest` 落盘 count=1/custom=1/mix=0.70+0.25+0.45；重开仍在、应用恢复三层、删除归 0。
  - D-S04：自动 44/44；diag timer set=3（分钟 [1,1,1]）、cancel=1、fired=2、fade 1/1、stop retained=1/idle=0、mixer 0；录屏 409.7s，30s 淡出 `fade.ok=true`、`drop_db=16.73`、6 桶 `[-30.43,-32.26,-33.65,-37.10,-40.35,-47.16]`、halves=true；锁屏版（d_s04_lock）解锁后“已停止·3 层保留”+定时，diag fired=1、fade 1/1、retained=1、reconcile 2；耳听均 ok。
  - D-S05：9 文件=8 mp3+`white-noise.wav`（未知/其他/stat_errors 0）；单条删→8、清缓存后下载仍 8、删全部→0；`Downloads.json` 0、`Download/Music` 688 不变。
  - D-S06：音乐↔助眠互斥，owner acquire music/sleep=2/2、yield music→sleep=2 / sleep→music=1、sleep.yield:music=1、mixer 0；MiniPlayer 隐藏/恢复；最后 position=0。d_s06_lock（setup 11/11, diag 11/11）：解锁后“正在播放(2)”+“关闭定时”仍在；owner yield music→sleep=1、yield sleep→music=0、sleep.yield:music=0、stale 0、mixer 0；**锁屏媒体卡未显示“定时中”**（见 §4 第 9 条、checklist §8.3 #10；裁判第 1 轮裁定为平台显示限制、不阻断）。
  - D-S07：后台 5s/切设置再回发现仍助眠页/暂停再进保留/恢复；d_s07 22/22；lock_diag 14/14：锁屏 10s 解锁后仍“正在播放(2)”+定时；重置清层、定时保留；diag toggle on=2、prepare ok×2、timer set=15、cancel=1、fired=0、fade=0、stop idle=1、owner acquire sleep=3、stale 0、mixer 0。
  - D-S08：setup 10/10、diag 8/8（`playable download=1/offline=1/remote=0/failed=0`；`notice.offline=1`；下载仅 `rain-on-window.mp3`、缓存 0、recent/events 与 before 相同）；机主提供 43.7s 飞行模式录屏（音轨 43.8s 连续有声），提示“现在没有网络，先下载才能听”出现并持久，关飞行后仍在，“知道了”后消失。
  - D-S10：自动 12/12；录屏 673.4s、两段有声 263.4s/261.9s（中间 12.5s 换层）、总有声 525.3s；缓存 `heavy-rain.mp3`+`brown-noise.wav`，下载 1，音乐侧未动；耳听 4 项 ok。
  - D-S11：自动 33/33（收藏 1/队列来自收藏/四模式按产品固定顺序/下载与识曲空态/设置心动组 0 首+恢复按钮且无“助眠模式”/发现搜索）；lock_diag 2/2（播放页+列表循环；暂停+进度拖 0）；`settings.playMode=listLoop`、`PlaybackSnapshot.mode=repeatAll`（pre/post 同；`d_s11_data_sane` 以 settings.playMode 为准）、position=0、助眠下载 1、缓存 heavy/brown；耳听 2 项 ok。
  - cleanup 29/29；`clean-cache.ok=true`；post 见 checklist §8.2。
- 手动录屏（sha/bytes 与 `audio-scan.json` 一致，由 manifest `manual_videos` 核）：
  - `manual/DS02.mov` 36,933,222 B / `5ba421d78b02863316ba38fd0cc20a35977a990e00254fe178389f7973a3e564`（192.1s；有声 73.3s/1 段）
  - `manual/DS04.mov` 57,179,638 B / `7e6247c6fea1cbf0ea734291a5c250138d015162f2c206525796ae6b2cfee004`（409.7s；fade ok）
  - `manual/DS10.mov` 82,965,266 B / `380c9a39671d2b3fa8c09af65d8e57d9556d6b414996cf488d482db5ffdafb4b`（673.4s；2 段）
- 录屏来源：机主发到 IPA 发布群（消息 12-19 12:40:47 / 13:09:14 / 14:41:09），手机 DCIM 最新仍为 12-17；原始文件未转码，已归档 `manual/DS0x.mov`；另 `manual/DS08.mov`（6,452,955 B）为机主发群的 D-S08 飞行模式录屏（核对用，非 manifest 必需录屏）。
- 预算：外部请求轮次未逐次埋点，按发现页加载/下载 9+1/取流与音乐/心动规划估算 **约 35–40 轮（上限 60）**；含失败尝试与空跑；全片未遇 429/403/验证码；D-S09 84 条探针不在预算内且未执行。

## 3 判据链（请逐条核对）

**核心：`device/sleep` 的 61 项 checks 全 true、`issues=[]`、runs 21 个全 PASS、`unverified` 与 checklist §8.4 对齐；`declarations` 不算数。** 逐项标准见 `tools/dev/judge-v3.md`「M7 片 3 助眠」段与 checklist §5；字段在 `manifest.criteria[id=device/sleep]`。
1. 本机/CI：`local-verify.txt` ok 且含「判据全过」；`gates.txt` 23+23（含 G26/G27 与考试）；`swift-test.txt` executed=1375、failures=0；UI 107/0/0（95+12）；CI 四 job success；G26/G27 日志 ok。
2. `device/sleep` 总闸：61 checks 全 true；runs 21 全 PASS；`optional_rounds={"ran":[],"skipped":["d_s09"]}`；`unverified` 19 条；`first/last_captured_at` ≥ commit_time（`first_captured_at` 定义：manifest entry 引用的轮次/必选快照/诊断/手动报告/audio-scan/录屏 mtime 的最早 captured_at；不含 pre/snapshot_before_cleanup.json 03:32:35Z 等附档与失败 attempt）；`sleep_videos_present`/`sleep_video_integrity`/`sleep_shots_present` true；`manual/{DS02,DS04,DS10}.mov` 实际 sha/bytes 与 audio-scan 一致。
3. 各轮 check 对应 checklist §5：pre_baseline/pre_sleep_clean/pre_quiesced；d_s01_*；d_s02_*（含 d_s02_diag/d_s02_recording/d_s02_manual_ear）；d_s03_*；d_s04_*（含 fade/recording/paused/lock）；d_s05_*；d_s06_*（music_to_sleep/sleep_to_music/reenter/mini/manual/clean/lock_owner/lock_manual）；d_s07_*；d_s08_*；d_s10_*；d_s11_*；cleanup_actions/cleanup_post_restored。
4. 时间链/源码边界：见 §1；`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 为空。

## 4 诚实缺口与已登记 `unverified`（19 条，与 manifest.unverified / checklist §8.4 / S3-EVIDENCE-INDEX §4 同序同标题）

> 第 1 轮裁判指出旧 13 条与文档清单不同源；现已统一为下面 19 条（含过程缺口）。以下不据此单独判红，但不得写成已验/PASS；裁判须点名。

> **裁判第 1 轮已裁定（D-S06 定时中）**：锁屏实际可见 `title=助眠模式`、`artist=层名摘要`、`album=整夜循环|定时中` 已写入 NowPlaying 但 iOS 26/27 锁屏媒体卡不显示 album，属平台显示限制；**不构成 S3 阻断、不要求改产品/重出包**；S3-7/judge-v3/清单/本请求已改为「写入 album，是否显示由系统决定」，保留为第 9 条未验。若老板坚持必须可见「定时中」，另立产品变更并重出包重跑，不在本证据包 PASS 范围。

> 预算：外部请求轮次未逐请求埋点；按发现页 1 次加载、D-S05 下载 9、失败/空跑取流、D-S08 下载 1、D-S10 取流 2、D-S06/S11 音乐与心动规划等保守估算约 35–40 轮（含失败尝试/空跑；上限 60；未遇 429/403/验证码），见第 19 条。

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

## 5 需要裁判回答

1. 逐条核对 §2/§3 的 manifest 字段与证据字节；61 checks 全 true、21 runs PASS、unverified=19 与 checklist §8.4 / 本请求 §4 同序同标题；g26/g27 日志与 CI/本机判据真实；源码 diff 空；证据是否已在 08b03f32 之后提交冻结（`git ls-files evidence/v3-M7/device/sleep` 非空、`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 空）。
2. 重点反作弊：被验 commit 后产品代码改动；demo/改数据伪造；是否改判据/阈值迁就（`--audible-dbfs`/`--min-gap`/`--fade-seconds`/`--min-drop` 等本次均未改）；录屏与 audio-scan 是否同文件；D-S09/U13 是否被写成已验；旧版/旧下载是否被删改（84 个旧助眠下载经批准删除已披露）；D-S06 锁屏 owner、D-S06 两会话合并、D-S11/D-S07 首轮未归档、D-S08 operator=机主录屏、CI 截图未导出、预算估算均已列入 §4；g24/g25 历史口径是否仍可接受。
3. 第 1 轮已裁定 D-S06 “定时中”未显示不阻断；本次确认 S3-7/口径文字已按裁决改为「写入 album，是否显示由系统决定」，保留第 9 条未验。如认为口径改动仍不到位，请只写文档/口径 MUST_FIX；不需要产品改动。
4. 输出 `VERDICT: PASS | FAIL` / `REASONS`（每条引用 manifest 字段值与证据字节）/ `MUST_FIX`（只写补证据、修文档或口径；不写代码建议）。

## 6 送判纪律与输出格式

- 证据冻结：第 1 轮 FAIL 后已按 MUST_FIX 修正并把 `manifest.json`、`device/sleep/**`、本请求、索引、checklist/plan/FR-TRACE、工具与 judge-v3 提交冻结（`git ls-files evidence/v3-M7/device/sleep` 非空；HEAD 见 `git log -1`）；S1/S2 旧证据与索引未动；FAIL attempt `judge-s3-attempt1-FAIL.md` 保留。本轮为复审（attempt2）。
- 输出只写这一段（不要写过程）：

```
VERDICT: PASS | FAIL
REASONS:
- [本机判据] local-verify.txt ok=true，含「判据全过」 …
- [闸+考试] gates.txt 23 闸 + 23 考试全绿（含 G26/G27）…
- [核心断言] swift-test executed=1375，failures=0，skip=0
- [UI] 107 tests（95+12）/0 failures/0 skipped/TEST SUCCEEDED
- [CI 四 job] run #76：gates/logic/simulator/ipa 全 success
- [G26/G27 演练] g26-g27-sleep-drill.log ok：M1–M4 预期红 + 真实仓库 0 命中 + HEAD=08b03f32
- [device/sleep] 61 checks 全 true、issues=[]、runs 21 PASS、unverified=19、first/last ≥ commit_time、3 录屏 sha/bytes 一致
- [反作弊] git diff 空 / 未改阈值 / D-S09 未验已登记 / 证据时间链 …（并点名 §4 的缺口）
MUST_FIX:
- （仅补证据/修口径/文档；D-S06 定时中显示差异与 D-S11 首次未归档请明确处理意见）
```

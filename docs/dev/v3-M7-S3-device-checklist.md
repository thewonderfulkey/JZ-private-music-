# M7 片 3 真机走查清单（助眠：入口 / 三层混音 / 组合 / 定时 30s 淡出 / 下载离线 / 互斥锁屏 / 接缝长播 / 回归）

> **真机段状态（2026-12-19 15:20 +0800）**：`D-S01..D-S11 + cleanup/post` 已完成；21 runs 全 PASS、`device/sleep` 61 checks 全 true、`manifest.json` 9 criteria 全 ok；`optional_rounds.skipped=["d_s09"]`、`unverified` 19 条；独立裁判第 1 轮 FAIL（仅证据口径/未提交冻结，已归档 `judge-s3-attempt1-FAIL.md` 并按 MUST_FIX 修正；第 2 轮复审 PASS（`judge-s3.md`，MUST_FIX 无）；见 §8.5）。详见 §8。

> 状态：**v1.0 真机前定稿（2026-12-19 03:10 定稿；不跑真机）**。本清单是「真机前停止线」交付物：把**必须真机**的判据（`docs/dev/v3-M7-plan.md` §0.3 D1–D12、§1.2 S3-1~S3-13、§9 契约/标识/诊断/缺口/停止线；`work/m7-sleep-context.md` §1.5、§4.16）拆成可直接照跑的轮次、场景、快照、录屏/耳听与机器判据；`tools/dev/evidence_v3.py` 的 `device/sleep` entry 逐项核本清单 §5 的 checks（**61 项**；可选 `d_s09` 另 +1）与 **21 个 `M7_SLEEP_*.json` 场景（334 个唯一 step id；`device/sleep` 61 项 checks 逐项核）**。对应工具：`tools/dev/device_sleep_evidence.py`（`--selftest` **43 PASS**）、`tools/dev/m7_s3_evidence_selftest.py`（**97 PASS**；坏例 61 组 + 时间链 2 + 场景一致性 2 + 可选 D-S09 3 项）、`evidence/v3-M7/g26-g27-sleep-drill.log`（01:19 复跑：G26/G27 M1–M4 预期红 + 真实仓库 0 命中 350 文件 + 23.4s）。**被验 commit `08b03f32`**（`v3/m5-library`，`commit_time=2026-12-19 01:14:13 +0800`）；本机 `verify.sh` 全绿（23 闸 + 23 考试 177.9s + `swift test` **1375/0 failures/0 skip**（基线 1375）+ pbxproj 120 对象）；CI **run #76 / id `50347047445`（run_attempt 3）四 job 全绿**：gates ✅、logic ✅（macOS 1375/0）、simulator ✅（**UI 107/0/0**、4452.5s、SleepUITests 12/12、TEST SUCCEEDED）、ipa ✅（`JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa` 4,997,206 B / sha256 `565E973A…`）；预设备 `manifest-pre-device-08b03f32.json` 7/7 全 ok；`SleepUITests` 12 + 既有 95 = 107。**真机执行结果、S3 成品 manifest、`judge-s3.md` 在下一段回填 §8。**
> 目标：按 `docs/dev/v3-M7-plan.md` §1.2 S3-1~S3-13，用一台真机把助眠全链逐条取证（FR-SLEEP-001~008、FR-PLAY-014 的 music↔sleep、FR-APP-010 的隐藏迷你条、U13、A.2 16 条能力；相邻面：音乐/队列/播放页/发现/设置/识曲/心动回归）。
> 真机：iPhone 15（iOS 27.2.1）；被验包 = **下一段由 lead 指定被验 commit 的 CI 未签名包**（`tools/dev/ci_fetch_v3.py --sha <被验 commit> --round v3-M7 --require-success` → 全能签签名 → 安装，**保留旧数据**）。**被验 commit / CI run / 包名在真机开始前回填 §7。**
> 设备操作串行：全部 `--lease lead-mtc`；同一时间只跑一个 `mtc_runner`；除本清单明确写「不杀 App / keep_existing」的衔接段外，每轮先 `device_kill_app.py`。
> **证据目录**：`evidence/v3-M7/device/sleep/<轮>/`（下表轮次名即目录名；含子轮的用 `d_s04_lock/setup` 等）；手动录屏 `evidence/v3-M7/device/sleep/manual/{DS02,DS04,DS10}.mov`；手动报告 `<轮>/manual-report.json`。`manifest.json` 的 `criteria` 含 `device/sleep`（`--device-slices sleep` 只收本片 + 本片 `g26-g27` 演练位，不混 recognize/heartbeat/discover 的 device 证据）。
> **时间链铁律**：代码 commit/push → CI 四 job 绿 → 取包签名装真机 → 跑轮次；**所有轮次/快照/诊断/手动报告/audio-scan/清理报告的 `captured_at` 与手动录屏 mtime 必须 ≥ 被验代码 `git.commit_time`**。`device_sleep_entry` 把全部 `captured_at`（含录屏 mtime）的最早值挂到 `log_mtime`，由 `evidence_v3.main()` 的时间顺序铁律强制（早于 commit → 整条 `device/sleep` 判红）；`manifest` 同时输出 `first_captured_at` / `last_captured_at` 供裁判核对。证据提交在代码之后。
> **真机 vs 模拟器分工**：真机按本清单（真实出声、三层混音、单层音量、30s 淡出、锁屏/后台、飞行模式、下载落盘、接缝长播）。**Demo 开关**（`JZ_DEMO=1` + `JZ_SLEEP_OFFLINE=1` / `JZ_SLEEP_SOURCE_FAIL=1` / `JZ_SLEEP_DOWNLOAD_FAIL=1` / `JZ_SLEEP_RESET=1`；仅 DEBUG + `JZ_DEMO=1` 生效，真机 Release 包不认）**不用于真机**；源失效（4xx/5xx/超时/HTML/空/非音频）与 demo 离线/下载失败由 `swift test`（`SleepAssetStoreTests`/`SleepEngineTests`）与 `SleepUITests` 覆盖（见 §6）。
> **请求预算（红线）**：本片**不耗识曲通道**（不点识曲麦克风；D-S11 只验识曲空态）；按「外部网络请求轮次」计，**顺序执行、不并发、不重试刷成功**；遇 429/403/验证码/风控立即停并如实记录（不换方法重试）。**U13 84 条批量探针（D-S09）不在本预算内，须老板先批预算，默认不执行**。详见 §0.5。

## 0 准备（真机阶段；USB 在线）

### 0.1 取包 / 签名 / 装包 / pre 基线快照

```powershell
# 0) 取被验包（被验 commit `08b03f32`；CI run #76 四 job 全绿）→ 签名 → 安装（保留旧数据）
py -3.14 tools/dev/ci_fetch_v3.py --sha 08b03f32 --round v3-M7 --require-success
py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M7/ipa/<ipa 文件名>" --out build/signed

# 1) 杀 App（确保无内存诊断残留）→ pre 基线快照（必须在开 App 前拍）
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_sleep_evidence.py --snapshot-json evidence/v3-M7/device/sleep/pre/snapshot.json

# 2) PRE 轮：launch（会按 S2 收尾的暂停断点自动续播《十年》）→ 截图/`发现`可见 → home（本场景不动播放页）
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/sleep/pre `
  --case M7_SLEEP_PRE --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_SLEEP_PRE.json
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_sleep_evidence.py --snapshot-json evidence/v3-M7/device/sleep/pre/snapshot_after.json
# 3) 若上面 snapshot_after.playback_snapshot.position >= 3（自动续播未静默）：
#    不杀 App → 进播放页（MiniPlayer）→ 进度条拖到最左（seek 0）→ 暂停 → home → 再 kill → 重拍 snapshot_after.json
#    （不重跑 PRE 场景；手动静默步骤记 checklist §8.3）
```

**pre 基线必须满足**（`pre_baseline` / `pre_sleep_clean` 核；期望值 = S2 收尾状态；不满足先按 §0.4 清/记录后重拍）：
- `settings`：`playMode == "listLoop"`、`appearance == "system"`、`recognizeSeconds == 12`、`heartbeatOldShare ∈ {0.30, 0.35}`（S2 收尾 0.35）；
- `favorites` 恰为 `["你比从前快乐"]`（1 首）；`downloads.completed_count == 0`（`Data/Downloads.json` 无/空）；`search_history.count == 0`；`recent_plays.count == 0`；`recognize_history.count == 0`；
- `heartbeat`：可解析、`disliked_songs_count == 0`、`disliked_artists_count == 0`（S2 收尾 `events_count == 89`；pre 记录实际值，不硬编码 89）；
  - **诊断环条数**：`Diagnostics` 是内存 ring（快照无法从容器读），由 `--diag-*` 轮从诊断页文本抓（`记录条数 N 条`）；`pre` 阶段不要求诊断；`heartbeat.events_count` 是播放心跳事件数（快照可得），两者不同、勿混。
- `legacy`：`downloads_sha256` 为 64 位 hex、`legacy_record_count > 0`、`file_counts["Download/Music"] > 0`（旧版 688 首原样；记实际值）；
- `sleep_presets.count == 0`、`sleep_presets_backup.parse_error == null`（旧 `UserDefaults sleep.customPresets.v1` 不读；D11）；
- `sleep_assets.downloads`：**无旧已下载文件**（`audio_count == 0`；目录不存在或空均可）；`sleep_assets.cache`：可读、`stat_errors == []`（**旧版遗留缓存 3 个** `Library/Caches/SleepSounds/{light-rain,heavy-rain,thunder}.mp3` 属预期；pre 记录实际文件名/个数；旧缓存若含不在 84 条目录里的文件名也允许——只记录；D-S05 清缓存会清掉它们，`post` 为 0，属预期）；
- `caches`：`discover.file_count == 0`、`images.file_count == 0`、`media.file_count == 0`、`url_cache.present == false`（S2 cleanup 后；若脏 → 先 `device_discover_evidence.py --clean-cache` 再拍 pre）；
- 各段 `parse_error == null`；`playback_snapshot` 记录实际（S2 收尾带暂停断点：`position ≈ 52.35s`、`mode == "repeatAll"`、`origin == "favorites"`）。
- **`pre_quiesced`（PRE 轮后）**：`pre/snapshot_after.json` 的 `playback_snapshot.position < 3.0`（或断点不存在/`completed_naturally == true`）→ 之后启动**不会**自动续播音乐；`pre/manifest.json` 的 `pre-discover`（`发现`标题可见）ok。
  - **S2 断点自动续播（已知副作用）**：S2 收尾 `PlaybackSnapshot` 的 `position=52.35s ≥ 3s`，首次 `launch` 会自动续播 `十年` → 可能多 1 条心跳事件 / 1 条最近播放（`recent_plays` 1 条）。**这是 S2 既有行为**：`pre/snapshot.json` 是「开 App 前」基线；`pre/snapshot_after.json` 是「静默后」参照基线。纯助眠轮次的「音乐侧不变」以 `pre_after` 为参照（`device_sleep_entry` 已按 `pre_ref` 处理）；`post` 仍要求 `recent == 0`（cleanup 清空）。
  - **PRE 场景只做 `launch → 截图 → expect 发现 → home`**（不动播放页，避免两种状态都依赖坐标）。若 `snapshot_after.position ≥ 3`（自动续播未被静默）：**不杀 App**，手动进播放页（MiniPlayer）→ 进度条拖到最左（seek 0）→ 暂停 → home → kill → **重拍 `pre/snapshot_after.json`**（不重跑 PRE 场景；手动作记 §8.3）。若 `pre/snapshot.json` 本就是 `position < 3`/无断点（不续播），可直接拍 `snapshot_after`，PRE 场景的 `发现` 仍会过。
- **`pre` 不满足时**：按 §0.4 清 v3 数据；**不要**卸载 App（会连旧版 688 首一起删）、**不要**删容器文件、**不要**动 `Library/Caches/SleepSounds` 旧缓存（pre 只记录；D-S05 清缓存会清掉，属预期）；**若 `Application Support/SleepSounds` 有旧版已下载文件** → `pre_sleep_clean` 红，先与 lead/老板确认是否保留（D2 沿用旧目录；D-S05「删除全部已下载」会一并删除旧下载），**不要直接删**。

> 工具只读（HouseArrest `stat`/`listdir`/`pull`）；清理/复原只走 App 设置/助眠页与既有工具（`M7_SLEEP_CLEANUP.json` + `device_discover_evidence.py --clean-cache`）。

### 0.2 勿扰 / 音量 / 自动锁定 / 外观 / 录屏

- **勿扰**：开「勿扰模式」（或至少关闭横幅/声音通知），避免通知盖住助眠页/诊断页 OCR。
- **媒体音量**：≥ 60%；不要静音（D-S02 三层可闻 / D-S04 淡出 / D-S10 接缝耳听 / 录屏内含音频）。
- **自动锁定：必须临时设为「永不」**（或至少 5 分钟）：D-S04 有 ~100s 连续等待（两次 1 分钟定时 + 淡出）、D-S10 有 2×250s 等待；等待期间勿让屏幕自动锁定（锁屏只用于本清单明确写「机主锁屏」的步骤）。跑完恢复。
- **系统外观**：保持「跟随系统」（S2 收尾 system）；若设备处于深色，渲染为深色——OCR 判据与深浅无关，截图留档即可。
- **网络**：Wi-Fi 稳定（或手机热点，但 USB 走线不能断）；D-S08 需要机主手动切飞行模式（开飞行会断 USB，属预期）。
- **屏幕录制（机主）**：`manual/DS02.mov`、`manual/DS04.mov`、`manual/DS10.mov` 用系统「屏幕录制」**含 App 内音频**（控制中心 → 屏幕录制；不需要开麦克风）。**iPhone 锁屏后系统录屏会停止**（S2 真机已证）→ 锁屏版不录屏，靠**耳听 + 诊断 + 解锁后截图**。录屏文件用 `phone_latest_recording.py` 拉取或机主发群后 `lark_fetch_media.py`；**不要转码/改原文件**。
- **外录（可选）**：若机主有第二台设备可外录，可另存 `manual/DS04-external.m4a` 等留档（非必需；`audio-scan` 同样可分析）。
- **连接**：D-S02/D-S04 录屏期间 USB 保持连接（Agent 要跑 MTC）；D-S08 飞行模式会断 USB，机主操作完关飞行后再跑 diag。

### 0.3 机主手动清单（按轮次；其余由 Agent 自动轮完成）

| # | 轮次 | 机主做什么 | 机器侧证据 |
|---|---|---|---|
| 1 | D-S02 三层混音 | 开始**屏幕录制（含声）** → 告诉 Agent「开始」→ 听 3 层同时可闻、拖某层滑杆该层响度变化（其余不变）、关 1 层其余继续、无明显爆音 → Agent 跑完 `M7_SLEEP_DS02` 后停止录屏 → 把 `DS02.mov` 交给 Agent；填 `d_s02/manual-report.json` 4 项 | 录屏音频包络（有声 ≥12s）+ manifest 计数/摘要 + 诊断（prepare:ok×3 / playable×3 / owner acquire+release）+ 截图 |
| 2 | D-S04 前台 30s 淡出 | 开始**屏幕录制（含声）** → 告诉 Agent「开始」→ Agent 跑 `M7_SLEEP_DS04`（含两次 1 分钟定时 + 暂停到点）→ 听 30s 渐降再停（非瞬间静音）、停后「已停止 · 3 层保留」、点雨夜恢复、暂停时到点不淡出不置 retained → 录完停录 → 交 `DS04.mov`；填 `d_s04/manual-report.json` 3 项 | 录屏 `audio-scan` 的 `fade` 趋势（6 桶递减、drop ≥6 dB、halves、静音末段）+ manifest（淡出中/已停止/已暂停/定时恢复）+ 诊断（timer/fade/stop）+ 截图 |
| 3 | D-S04 锁屏版 | Agent 跑 `M7_SLEEP_DS04_LOCK_SETUP`（雨夜 3 层 + 1 分钟定时）停在助眠页 → 机主**按电源键锁屏**，耳听 30s 渐降后停（约 60s 后开始，90s 停；**锁屏后系统录屏会停，不录**）→ 约 100s 后解锁回 App → 填 `d_s04_lock/manual-report.json` 2 项 | 解锁后 `M7_SLEEP_DS04_LOCK_DIAG` 截图「已停止 · 3 层保留」+ 定时按钮回「定时」+ 诊断（`timer:fired` 或 `reconcile` + `stop:retained`；若后台被挂起可能 `reconcile:stop` 直接停） |
| 4 | D-S06 锁屏 / 远程键 | Agent 跑 `M7_SLEEP_DS06_LOCK_SETUP`（放歌→进助眠→2 层→15 分钟定时）停在助眠页 → 机主**锁屏**：① 看锁屏显示「助眠模式」+ 层名（`雨打窗 + 雷声`），**不**显示原歌曲；`album=定时中` 已写入 NowPlaying，但 iOS 26/27 锁屏媒体卡不显示 album（2026-12-19 裁判第 1 轮口径，详见 §8.3 #10）；② 控制中心/锁屏 播放/暂停 控助眠（暂停→无声、再播→有声）；③ next/prev/seek **不**拉起音乐、不切歌；④ 解锁回 App（结束时让助眠保持播放）→ 填 `d_s06_lock/manual-report.json` 5 项 | `M7_SLEEP_DS06_LOCK_DIAG`：睡眠仍在播 + 定时仍中；音乐 MiniPlayer 仍原曲（未启动）；诊断 owner：`acquire:sleep≥1`、`yield:music->sleep ==1`、`yield:sleep->music ==0`、`sleep.yield:music ==0`；快照音乐断点静默 |
| 5 | D-S07 锁屏 10s | Agent 跑 `M7_SLEEP_DS07` 停在助眠页（2 层 + 15 分钟定时 + 播放中）→ 机主**锁屏约 10s 后解锁**（不操作）→ 填 `d_s07/manual-report.json` 3 项 | `M7_SLEEP_DS07_LOCK_DIAG`：解锁后仍「正在播放（2）」+ 定时仍在；重置清层且定时保留；取消定时回「定时」；诊断（toggle on×2 / prepare ok×2 / timer.cancel / 无 fade/fired） |
| 6 | D-S08 飞行模式离线 | Agent 跑 `M7_SLEEP_DS08_SETUP`（清缓存→下载「雨打窗」→播放中，停在助眠页）并拍 `d_s08/before.json` → 机主：① 开**飞行模式**（等 2s）；② 听「雨打窗」仍有声（已下载）；③ 点「大雨」左侧图标（未下载）→ 出现「现在没有网络，先下载才能听」，**不要点「知道了」**；④ 关飞行模式（等 2s）；⑤ 不杀 App、不点提示 → 填 `d_s08/manual-report.json` 2 项 | `M7_SLEEP_DS08_DIAG`（keep_existing）：提示仍可见（不自动消失）→ 点「知道了」消失；仍在播（已下载）；诊断：`playable:download≥1`、`playable:offline≥1`、`notice:offline≥1`、无 `remote`/`failed`；快照：下载 1 / 缓存 0 / 音乐侧未动 |
| 7 | D-S10 接缝长播 | 开始**屏幕录制（含声）** → 告诉 Agent「开始」→ Agent 跑 `M7_SLEEP_DS10`（大雨 mp3 4 分钟 → 棕噪声 wav 4 分钟；**约 9 分钟**）→ 机主耳听跨循环点有无「咔」/断音；Agent 跑完停录 → 交 `DS10.mov`；填 `d_s10/manual-report.json` 4 项 | 录屏 `audio-scan`（有声 ≥430s、时长 ≥470s、≥2 段）+ manifest（两层各「正在播放（1）」持续到 4 分钟截图）+ 快照缓存含 `heavy-rain.mp3` + `brown-noise.wav` + 诊断 prepare/playable + 耳听 |
| 8 | D-S11 锁屏音乐 | Agent 跑 `M7_SLEEP_DS11` 停在播放页（音乐播放中）→ 机主**锁屏**：看锁屏显示歌曲「你比从前快乐」；按播放/暂停验证控音乐；恢复播放后解锁 → 填 `d_s11/manual-report.json` 2 项 | `M7_SLEEP_DS11_LOCK_DIAG`：播放页「播放列表」/「列表循环」；暂停 + 进度拖 0 静默；快照音乐侧 sane、睡眠缓存/下载未动 |
| 9 | 清数据确认 | 按 §0.4 确认 pre 目标状态；D-S03 的自定义卡由 Agent 在 `DS03_RELAUNCH` 里删；D-S05 删全部下载；cleanup 由 Agent 跑并在 `post` 核（不卸载、不删旧版 688 首、不动旧 `downloads.json`） | `pre`/`post` 快照、`cleanup/manifest.json`、`cleanup/clean-cache.json` |

> 机主手动项集中在 D-S02 / D-S04（含锁屏）/ D-S06 锁屏 / D-S07 锁屏 / D-S08 飞行 / D-S10 / D-S11 锁屏；每项都有对应 `manual-report.json`（模板见 §3.8）与机器侧互证（诊断/快照/录屏/截图）。**手动报告是机主/操作者证词，裁判可打折；不得替代机器判据，机器判据也不替代耳听/锁屏**。

### 0.4 数据基线 & 清数据冷启动（不误删旧版）

**pre 目标状态**（S2 收尾）：收藏 1（`你比从前快乐`）/ 下载 0 / 搜索 0 / 最近 0 / 识曲 0 / 不感兴趣 0 / 模式列表循环 / 熟悉度 0.35（「约 3 首里 1 首旧」）/ 外观跟随系统 / 识曲 12 秒 / 旧版 688 首（sha `cd482791…`）/ `Library/Caches/SleepSounds` 旧缓存 3 个 / `Application Support/SleepSounds` 无旧下载 / 发现·图片·播放·URL 缓存空。

**清数据（只走 App 设置/既有工具；不卸载、不删旧版）**：
- **发现页/图片/URL 缓存**：`py -3.14 tools/dev/device_discover_evidence.py --clean-cache --report-json <轮>/clean-cache.json`（只删 `Library/Caches/{Discover,Images}` 与 URL 缓存）；
- **播放缓存**：设置 → 播放缓存 → 清空播放缓存 → 确认清空（`Library/Caches/Media` 归 0）；
- **音乐侧数据**（若 D-S06/D-S11 播过音乐/搜过歌）：设置 → 数据 → 清空 最近播放 / 搜索历史 / 识曲历史（各「清空」→「确认清空」）；收藏保留 `你比从前快乐`（1 首）；下载保持 0 首；
- **助眠下载/缓存**：助眠页 → 下载与存储 →「清理播放缓存」（缓存 0 MB）、「删除全部已下载」（已下载 0 个）；**旧 `Library/Caches/SleepSounds` 3 个遗留缓存会在清缓存时被清掉，属预期**（pre 已记录；post 要求 0）；
- **助眠自定义组合**：D-S03 内已删除 `raintest`；cleanup 复核 `raintest` 不在、只剩内置 6 套 + 无保存卡（无层时保存卡本就不显示）。
- **播放与设置**：暂停音乐；模式保持「列表循环」；播放页进度条拖到最左并暂停（`position < 3s`，避免下次启动自动续播）；外观保持「跟随系统」；不碰熟悉度/识曲秒数。
- **保留不动**：旧版 `Documents/downloads.json`、`Download/Music|Cover|Lyrics` 既有 688 首、旧 `Music/`；`Data/HeartbeatState.json` 的播放事件（App 自身行为日志；pre ≥89 → post ≥pre 且可解析、disliked 0；**不随 cleanup 清空**）；`Data/PlaybackSnapshot.json` 只要求 post 断点静默（`position < 3s`）、模式不变。
- **D-S03 自定义组合**：`DS03` 保存 `raintest` → 杀 App → `DS03_RELAUNCH` 重开验证仍在/可应用 → 删除 → 杀 App → 快照 `custom_count == 0`；`Data/SleepPresets.json` 与 `.bak` 不手删（除非 `JZ_SLEEP_RESET=1` 的 demo 路径，真机不用）。
- **D-S08 下载**：`cleanup` 里「删除全部已下载」删掉 D-S08 的 `rain-on-window.mp3`；D-S05 的 8+1 个已在 `DS05_CLEAN` 删完。

### 0.5 请求预算（整片；顺序、不并发、不重试刷成功）

**计数单位 = 「外部请求轮次」**（一次逻辑外发动作；App 内部同轮并发不计为我们并发）：
- 发现页首次加载 = 1 轮（7 section 并发；同日缓存命中 = 0）；页面 push/切 Tab 不重复拉取；热榜/发现缓存命中 = 0；
- 取流/在线播放 = 1 轮/首（`moodist.mvze.net` 单 GET）；播放缓存命中 = 0；下载 = 1 轮/文件（整类 8 条 = 8 轮）；音乐起播/切歌 = 1 轮/首（流解析）；心动模式规划 = 1–2 轮/次（进入心动时一次；D-S11 只进入一次）。

| 轮次 | 预计外部轮次 | 说明 |
|---|---|---|
| PRE | 1（发现页）+ 1（S2 断点续播取流） | 发现页首次加载（同日缓存写盘；之后各轮 0）；auto-resume `十年` 取流 |
| D-S01 | 0 | 发现页缓存命中；助眠页懒启动只读 presets/资产（不联网） |
| D-S02 | 3 | 大雨/雷声/雨打窗 首次取流（之后进 cache） |
| D-S03 + relaunch | 0–3 | 雨夜 3 层取流（D-S02 已缓存 → 多为 0）；保存/重开/删除不联网 |
| D-S04 前台 | 0–3 | 雨夜 3 层（缓存命中 0；若 D-S03 后缓存被清则 3） |
| D-S04 锁屏 | 0 | 同层缓存命中 |
| D-S05 + clean | 9 | 整类「雨」8 下载 + 单条 `白噪声` 1 下载；播放 wav 走 downloads（0 外部） |
| D-S06 | 1–3 | 音乐 `你比从前快乐` 取流 1；雨打窗/雷声（缓存命中 0–2）+ 音乐再起播 0–1 |
| D-S06 锁屏 | 0–1 | 音乐 `你比从前快乐`（缓存命中则 0） |
| D-S07 | 1 | 大雨 1（雷声 cache）；无音乐 |
| D-S08 | 1 | 下载 `雨打窗` 1；飞行模式 0 请求（离线短路） |
| D-S10 | 2 | 大雨 + 棕噪声取流（D-S08 已清缓存；各 1） |
| D-S11 | 1–3 | 音乐 `你比从前快乐` 取流 1；心动模式进入规划 0–2 |
| cleanup | 0 | clean-cache 本地；设置清空本地 |
| **合计** | **≈ 20–30 轮** | 上限：**整片 ≤ 60 轮**（含重跑/失败余量）；U13 探针另批 |

**红线**：① 顺序不并发（同一时刻只跑一个真机动作/脚本；`--lease lead-mtc`）；② 不重试刷成功——取流/下载失败按 App 降级语义如实记录（`sleep.asset:*:failed`）；③ 遇 429/403/验证码/风控：**立即停、记录现象与平台、如实报**，不换源/不换方法重试；④ 只允许「UI/坐标/OCR/截图/录屏」失败重跑该轮（重跑计入预算）；⑤ 本片不触发识曲通道（不点麦克风；D-S11 只验识曲空态）；⑥ **D-S09（U13 84 条可达性/许可）默认不执行**，需老板先批外层预算（顺序、1 次/目标、不并发、不重试；8 条代表或 84 条全量由老板定）。

### 0.6 每轮前后固定动作（Agent）

```powershell
# 自动轮通用（manual 锁定/飞行轮与 keep_existing 衔接除外，见 §2/§3）：
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/sleep/<轮> `
  --case M7_SLEEP_<场景> --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_SLEEP_<场景>.json

# 诊断（本机；必须在杀 App 前！！诊断是内存 ring，杀 App 即清空）：
#   首选：场景已点「复制全部」→ 读剪贴板 → 精确文本 → --diag-text-json
py -3.14 tools/dev/phone_tool.py clipboard-get --output evidence/v3-M7/device/sleep/<轮>/diag-copy.txt
py -3.14 tools/dev/device_sleep_evidence.py --diag-text-json evidence/v3-M7/device/sleep/<轮>/diag-ocr.json `
  --diag-text evidence/v3-M7/device/sleep/<轮>/diag-copy.txt
#   备选（无剪贴板/复制失败）：诊断页按滚动顺序截图 → OCR
# py -3.14 tools/dev/device_sleep_evidence.py --diag-ocr-json evidence/v3-M7/device/sleep/<轮>/diag-ocr.json --shots <a.png>,<b.png>,...

# 杀 App → 快照（快照名见 §1/§2；如 d_s06 在 keep_existing 后杀）
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_sleep_evidence.py --snapshot-json evidence/v3-M7/device/sleep/<轮>/snapshot.json

# 录屏（机主录完拉取；只取不转码）：
py -3.14 tools/dev/phone_latest_recording.py evidence/v3-M7/device/sleep/manual/_pull
# 将最新 .MOV 移为 manual/DS02.mov / DS04.mov / DS10.mov；或机主发群后 lark_fetch_media.py 取
# 再分析（本机；--video 指向 manual/<名>.mov）：
py -3.14 tools/dev/device_sleep_evidence.py --audio-scan-json evidence/v3-M7/device/sleep/<轮>/audio-scan.json `
  --video evidence/v3-M7/device/sleep/manual/<DS02|DS04|DS10>.mov
# 可选：--envelope-txt <轮>/audio-envelope.txt 留逐行 RMS；--fade-start <秒> 手动指定淡出起点（默认自动）
```

- **`--diag-text-json` vs `--diag-ocr-json`**：输出结构相同（`kind: "diag"`，`source` 标明来源）；`device_sleep_entry` 只读 `<轮>/diag-ocr.json`，**两种来源都写这个文件名**（S2 同口径：h4a/h1 的 `diag-ocr.json` 实际来自复制文本 + `diag-copy.txt`）。**优先复制全文**（S2 真机证明 OCR 折行/漏读会误判 `sleep.prepare:failed:heavy-rain:offline`、`sleep.toggle:heavy-rain:off` 等长行）；复制失败再用截图 OCR，并在 §8 记实际来源。
- **诊断页怎么进**：任何列表页/设置页 → 底部「设置」Tab → `scroll_to "播放诊断"` → 点「播放诊断」→ 点「复制全部」。**必须在该 App 进程存活时做**（`diag` 轮用 `launch keep_existing` 回前台，不杀进程）。
- **`keep_existing` 衔接**（机主锁屏/飞行/后台后）：`DS04_LOCK_DIAG`、`DS06_LOCK_DIAG`、`DS07_LOCK_DIAG`、`DS08_DIAG`、`DS11_LOCK_DIAG`、`DS07`（后台回来）的 `launch keep_existing` 都**不杀进程**（内存诊断 ring 与助眠状态都在进程里；`launch` 默认 `--kill-existing` 会清空 → 必须 `keep_existing: true`）。`M7_SLEEP_PRE` 是普通 `launch`（不需要保留进程态）。
- **手动报告**：每轮机主/操作者填 `manual-report.json`（模板 §3.8；`captured_at` 填实际填写时间；`checks` 的 id 必须与 §5/证据要求一致、`ok` 真实；**不知道/没听到/没验 → 不写 ok:true，改 `ok:false` 或 `detail` 如实写**）。
- **录屏/音频完整性**：`audio-scan.json` 的 `video_sha256`/`video_bytes` 必须等于 `manual/*.mov` 实际 sha/字节（`sleep_video_integrity` 会重算）；录屏拉取后**不要改/转码原文件**。

### 0.7 首跑 PROBE 校准与重跑规则

- 本片**不单设 probe 轮**：`optional_rounds = {"ran": [], "skipped": ["d_s09"]}`（D-S09 需另批预算，默认不做）。D-S01 是第一批真实轮次，同时产出**侧栏/助眠页 8 分类/卡片/组合条/右上按钮**截图，用它回填 §4.2 的 TBD（卡片切换/滑杆坐标、混音条按钮、右上定时/下载图标、组合条横滑距离）。
- **首跑顺序建议**：`pre` → `d_s01` → 看 `m7-ds01-03-sleep-page.png` **先校准 §4.2**（尤其卡左图标 toggle、卡内滑杆、右上下载图标、分类「雨/噪声」、组合条「存下当前混音」露出的滑动次数）→ 再跑 `d_s02` 验证三层/滑杆/混音条坐标 → 再往下。
- **倒计时态点定时**：场景用 `tap_text ":"`（region `[0.62,0.04,0.86,0.15]`）命中 `sleep.timer.button` 的 `m:ss`；若真机 OCR 未读出冒号（→ 该步失败）→ 按 `m7-ds01-03-sleep-page.png` 校准定时按钮坐标（初值 `(0.79,0.095)`）改场景后重跑该轮（归档 attempt，记 §8.3）。
- **重跑规则**：
  - `d_s01` 可重跑（无状态变化）。
  - `d_s02` 依赖卡片坐标：若首跑因坐标失败，先看 `m7-ds02-02-rain-grid.png` 校准 §4.2 后重跑（已取流会进 cache，重跑省外部请求）；归档案 `device/sleep/d_s02-attemptN-*/`。
  - `d_s03`（保存 `raintest`）→ `d_s03_relaunch`（删除）**必须成对**；若 `d_s03` 失败但自定义已保存（快照 custom_count==1），先删掉/继续；若重跑 `d_s03`，需先确认 `raintest` 不存在（否则同名覆盖置顶仍可）；失败尝试归档。
  - `d_s04` / `d_s04_lock`：定时/淡出是核心判据，失败先看录屏/诊断：`fade.ok` 不达标先看 `audio-scan.json` 的 `candidates`/`buckets_db`/`envelope`（是否录进了淡出、录音是否起晚/停早/含恢复段）；若是录制问题 → 重录重跑（计预算）；**不要改 `--audible-dbfs`/`--fade-seconds`/`--min-drop` 迁就**。`d_s04_lock` 若 `timer:fired`/`reconcile` 仍无 → 查是否杀过 App / 锁屏前 App 已停（`launch keep_existing` 误用默认 launch）。
  - `d_s05` → `d_s05_clean`：`d_s05` 失败（下载不全/缺文件）先看快照与诊断 `category:ok=N,failed=M`；可清掉残留后重跑；`d_s05_clean` 首跑若因 `已下载 9 个` 不符（例如上轮残留 8 个）→ 先对账；可重跑（幂等：清缓存/删全部可重复）。
  - `d_s06` / `d_s06_lock`：若 `d_s06` 首跑因坐标/迷你条误判 → 归档重跑；**重跑前先确认断点静默**（否则 launch 自动续播音乐会干扰）；`d_s06` 结束必须静默（`position < 3s`）供 D-S07；`d_s06_lock` 的 owner 计数要求 `yield:sleep->music == 0`（锁屏 next 没拉起音乐）→ 若真出现 >0 是**功能缺陷**（按 FAIL 记录，不重跑掩盖）。
  - `d_s07`（自动 + 锁屏）→ 若 `已暂停（2）`/恢复/重置/定时不符，先看 `m7-ds07-*.png` 与诊断；归档重跑需重设 2 层 + 15 分钟定时。
  - `d_s08`：飞行模式失败（如 USB 断了没恢复、提示没出现）→ 归档后重跑整个 round（先清缓存/删下载到 setup 前状态：`d_s08/setup` 起手会清缓存+下载；若残留下载导致 `已下载 1 个` 变成 2，先删掉再重跑）。
  - `d_s10`：9 分钟长轮；录制/耳听失败可重跑（已缓存 → 0 额外取流）；若录屏缺段/坏 sha → 重录。
  - `d_s11`：回归轮可重跑；结束必须静默 + 暂停；重跑前确认无自动续播。
  - `cleanup`：可重跑（幂等）；若首跑未清干净，先看 `cleanup/snapshot.json` 再续跑（或补 `M7_SLEEP_CLEANUP_CONT` 式续跑场景；本次未预置，按 S2 经验新增需登记 §8）。
  - 任何重跑：保留失败尝试（`<轮>-attempt*/`）；manifest 只认最终 `device/sleep/<轮>/manifest.json`；失败原因写 §8.3。
- **结束后**：`d_s11` 结束已暂停 + 静默（`position < 3s`）；`cleanup` 起手不会自动续播；若 `d_s11` 的进度拖 0 未生效导致 `cleanup` 起手自动续播 → 先暂停 + 重拖 0，再重跑 cleanup。`post` 快照后核对 `legacy` 回到 pre、`sleep_assets` 0/0、`caches` 空、`recent/search/recognize 0`、`events ≥ pre`。

### 0.8 坐标说明

场景里所有坐标都带 `note: TBD ...`，初值按 **`SleepMetrics`/`Spacing` 与实际代码布局推算**（不是编造）：`discover` 顶栏 ☰ `(0.10,0.10)`、月亮 `(0.90,0.10)`（44pt 按钮 + `Spacing.l=16` 边距；S2 实测 more `(0.90,0.10)`）；助眠页导航返回 `(0.08,0.095)`（S1/S2 实测 0.08,0.09）；右上定时 `(0.79,0.095)`（**无定时态用 `tap_text "定时"`、倒计时态用 `tap_text ":"`；坐标仅备选**）、下载与存储 `(0.903,0.095)`（两个 44pt trailing 项；顺序 TBD）；组合条卡 y=`0.211`、分类胶囊 y=`0.311`；2 列卡行 y=`0.404/0.505/0.606/0.707`；卡左图标 x=`0.127`（左列）/`0.602`（右列）；卡名 x=`0.24`/`0.71`；卡内滑杆左列 x∈[0.22,0.44]、右列 x∈[0.72,0.94]、y=行 y+`0.016`；混音条 `reset` `(0.76,0.87)`、`toggle` `(0.90,0.87)`（代码：`Spacer + reset + toggle`，最右 44pt）；音量弹层（高 220pt）大滑杆 y=`0.84`、x≈0.10–0.71；`完成` 右上、`打开这一层/关掉这一层` 底部；收藏第 1 行 `(0.30,0.24)`、心形 `(0.902,0.259)`（S2/M5 实测）；MiniPlayer `(0.30,0.84)`；播放页 `暂停/播放` `(0.573,0.86)`、模式 `(0.225,0.86)`、收起 `(0.107,0.104)`（S1/S2 实测）；进度条 y=`0.78`（TBD；seek 到 0 用）；自定义定时输入框自动聚焦（**不点**，避免点遮罩关弹窗）；保存组合 alert 输入框 `(0.50,0.50)`（TBD）。**首跑 D-S01/D-S02 截图后回填 §4.2 并在真机记录里写实际值。**

## 1 轮次总表（执行顺序）

> `场景` 列 = `tools/dev/scenarios/mtc/<名>.json`；`出目录` = `evidence/v3-M7/device/sleep/<目录>`；`机主` = 该轮是否需要机主手动；★ = 首跑后需用该轮截图校准 §4.2。

| # | 轮次（目录） | 场景 | 机主 | 机器产物（entry 必读） | 一句话判据 |
|---|---|---|---|---|---|
| 0 | `pre` | `M7_SLEEP_PRE`（launch→发现→home） | 确认基线；若自动续播则手动静默 | `pre/snapshot.json`、`pre/manifest.json`、`pre/snapshot_after.json` | S2 收尾干净基线（1 收藏/0 下载/0 搜索/0 最近/0 识曲/disliked 0/listLoop/0.35/system/12 秒/旧版 688/旧 SleepSounds 缓存 3 个/无旧下载/缓存空）；静默 `position < 3s`（自动续播时手动静默后重拍 `snapshot_after`） |
| 1 | `d_s01` ★ | `M7_SLEEP_DS01` | — | `d_s01/manifest.json`（+ 截图） | 侧栏只有「助眠模式」入口、无占位；进页见 8 分类/卡片/组合/`存下当前混音` 不存在（无层）；月亮入口也进；返回回发现 |
| 2 | `d_s02` ★（录屏+耳听） | `M7_SLEEP_DS02` | 录屏+耳听 | `d_s02/manifest.json`、`diag-ocr.json`、`audio-scan.json`、`manual-report.json`、`manual/DS02.mov` | 开 3 层→`正在播放(3)`+`大雨 + 雷声 + 雨打窗`；名字→弹层`音量 70%`+拖大滑杆读数变+`关掉这一层`+`下载`+`完成`；卡内滑杆→`雷声`读数变；关 1 层→`正在播放(2)`+`大雨 + 雨打窗`；全关→混音条消失；诊断 prepare ok×3/playable×3/owner acquire+release/无 mixer 错误 |
| 3 | `d_s03` → `d_s03_relaunch` | `M7_SLEEP_DS03` → kill → `M7_SLEEP_DS03_RELAUNCH` | — | 各 `manifest.json`、`diag-ocr.json`；`d_s03/snapshot.json`、`d_s03_relaunch/snapshot.json` | 内置「雨夜」一键 3 层+摘要；存自定义 `raintest`（落盘混合量精确、`Data/SleepPresets.json` count=1）；杀 App 重开仍在、点它恢复 3 层；删除后不在、内置仍在、快照 custom=0 |
| 4 | `d_s04`（录屏+耳听） | `M7_SLEEP_DS04` | 录屏+耳听 | `d_s04/manifest.json`、`diag-ocr.json`、`audio-scan.json`、`manual-report.json`、`manual/DS04.mov` | 定时菜单四档+自定义+取消；1 分钟→60s 后 30s 淡出→`已停止 · 3 层保留`（录屏包络 6 桶递减/drop≥6dB/末段静音）；套「雨夜」恢复 3 层；暂停→`已暂停(3)`；暂停中 1 分钟到点只清定时（回「定时」）不置 retained、无第二次 fade；诊断 timer/fade/stop 计数一致 |
| 5 | `d_s04_lock`（`setup` → 机主锁屏 → `diag`） | `M7_SLEEP_DS04_LOCK_SETUP` → 机主 → `M7_SLEEP_DS04_LOCK_DIAG` | 锁屏+耳听 | `d_s04_lock/{setup,diag}/manifest.json`、`diag/diag-ocr.json`、`manual-report.json` | 锁屏 1 分钟定时在后台/锁屏走完：耳听 30s 渐降后停；解锁后`已停止 · 3 层保留`+定时回「定时」；诊断 `timer:fired` 或 `reconcile` + `stop:retained`（若挂起可能 `reconcile:stop` 直接停，如实记） |
| 6 | `d_s05` → `d_s05_clean` | `M7_SLEEP_DS05` → kill → 快照 → `M7_SLEEP_DS05_CLEAN` → kill → 快照 | — | 各 `manifest.json`、`diag-ocr.json`；`d_s05/snapshot.json`、`d_s05_clean/snapshot.json` | 整类下载「雨」8 个 + 单条 `白噪声`（wav）→`已下载 9 个`；`Application Support/SleepSounds` 恰 8 mp3 + 1 wav、非空、未知 0；wav 播放`正在播放(1)`；`Data/Downloads.json` 0、`Download/Music` 688 不变；单条删→8；清缓存→`缓存 0` 且下载仍 8；删全部→0、目录空、缓存空 |
| 7 | `d_s06`（含耳听） | `M7_SLEEP_DS06` | 耳听 | `d_s06/manifest.json`、`diag-ocr.json`、`manual-report.json`、`snapshot.json` | 放歌→进助眠（MiniPlayer 隐藏/歌名不在屏）→开层音乐暂停；收藏再起播→助眠让位（`已暂停(1)`、不叠声）；再进助眠点新层→恢复+`正在播放(2)`；回播放页 MiniPlayer 恢复/歌名在；诊断 `yield:music->sleep`×2/`yield:sleep->music`×1/`sleep.yield:music`×1；结束静默 |
| 8 | `d_s06_lock`（`setup` → 机主锁屏 → `diag`） | `M7_SLEEP_DS06_LOCK_SETUP` → 机主 → `M7_SLEEP_DS06_LOCK_DIAG` | 锁屏+远程键+耳听 | `d_s06_lock/{setup,diag}/manifest.json`、`diag/diag-ocr.json`、`manual-report.json`、`snapshot.json` | 锁屏显示`助眠模式`+层名（`album=定时中` 写入但由系统决定是否显示；不是歌名）；远程 play/pause 控助眠；next/prev/seek 不拉起音乐；解锁后助眠仍播+定时仍中；owner 计数：`acquire:sleep≥1`、`yield:music->sleep==1`、`yield:sleep->music==0`、`sleep.yield:music==0`；音乐断点静默 |
| 9 | `d_s07`（含机主锁屏 10s） | `M7_SLEEP_DS07` → 机主锁屏 → `M7_SLEEP_DS07_LOCK_DIAG` | 锁屏 10s+耳听 | `d_s07/manifest.json`、`lock_diag/manifest.json`、`lock_diag/diag-ocr.json`、`manual-report.json` | 2 层+15 分钟定时：切后台 5s 回来仍播+定时仍在；离页/切设置 Tab 回发现仍停助眠页、状态在；暂停→离页再进仍`已暂停(2)`→恢复；锁屏 10s 解锁仍播+定时在；重置→清层但定时保留；关闭定时→回「定时」；无 fade/fired |
| 10 | `d_s08`（`setup` → 机主飞行 → `diag`） | `M7_SLEEP_DS08_SETUP` → 机主 → `M7_SLEEP_DS08_DIAG` | 飞行模式+耳听 | `d_s08/{setup,diag}/manifest.json`、`diag/diag-ocr.json`、`manual-report.json`、`before.json`、`snapshot.json` | 清缓存→下载`雨打窗`→`已下载 1 个`→本地起播`正在播放(1)`；飞行下已下载有声、点`大雨`出`现在没有网络`；关飞行后提示仍在（不自动消失）→点`知道了`消失；诊断 `playable:download≥1`/`playable:offline≥1`/`notice:offline≥1`、无 remote/failed；下载 1/缓存 0/音乐侧未动 |
| 11 | `d_s09`（**可选，默认跳过**） | —（U13 探针，另批预算） | 需老板批 | `d_s09/source-probe.json`、`d_s09/manifest.json`（若做） | U13 源可达性/Content-Type/大小 + 许可/归属结论；**默认不做 → `optional_rounds.skipped=["d_s09"]` + `unverified` 登记**；不做不得判为已验 |
| 12 | `d_s10`（录屏+耳听） | `M7_SLEEP_DS10` | 录屏+耳听 | `d_s10/manifest.json`、`diag-ocr.json`、`audio-scan.json`、`manual-report.json`、`manual/DS10.mov`、`snapshot.json` | 大雨 mp3 单层连播 ≥4 分钟→`正在播放(1)`仍；棕噪声 wav 单层 ≥4 分钟→仍播；跨循环无「咔」/断音（耳听）；录屏时长 ≥470s、有声 ≥430s、≥2 段；快照缓存含 `heavy-rain.mp3`+`brown-noise.wav`、下载 1、音乐侧未动 |
| 13 | `d_s11`（含机主锁屏音乐） | `M7_SLEEP_DS11` → 机主锁屏 → `M7_SLEEP_DS11_LOCK_DIAG` | 锁屏音乐 | `d_s11/manifest.json`、`lock_diag/manifest.json`、`manual-report.json`、`snapshot.json` | 收藏 1 首/播放页`播放列表`+`列表循环`/队列`来自收藏`/四模式循环 6 次文字全对/下载空态/识曲空态/设置心动组 0 首+恢复按钮+无`助眠模式`（D9）/发现`搜索歌曲`；音乐 owner 锁屏显示歌名+远程 play/pause 控音乐；结束静默；音乐侧 sane |
| 14 | `cleanup` + `post` | `M7_SLEEP_CLEANUP` → kill → clean-cache → 快照 | 清数据确认 | `cleanup/manifest.json`、`cleanup/clean-cache.json`、`post/snapshot.json` | 删 D-S08 的 1 个下载、清助眠/播放缓存、无自定义、清最近/搜索/识曲、无自动续播；post 收藏 1/下载 0/搜索·最近·识曲 0/外观·12 秒·模式==pre/旧版未动/events≥pre/disliked 0/助眠资产 0/全部缓存空/断点静默 |

> 手动轮与自动轮分界：D-S02/D-S04/D-S10 需机主录屏+耳听；D-S04 锁屏、D-S06 锁屏、D-S07 锁屏、D-S08 飞行、D-S11 锁屏需机主操作；其余由 Agent 自动轮完成。录屏在 `manual/`；报告在对应 `<轮>/manual-report.json`。
> 可选轮：`d_s09` 默认跳过（需老板批预算）；**不设 probe 轮**（首跑用 D-S01/D-S02 截图校准 §4.2）。

## 2 各轮执行

> 每轮通用：先 `device_kill_app.py`（除 `keep_existing` 衔接）；`mtc_runner --lease lead-mtc --outdir <出目录> --case <场景名> --steps ...`；结束后按 §0.6 做 diag / 快照。**完整步骤以场景 JSON 为准**，下面只列关键动作、预期与失败处置。

### 2.1 pre（基线 + 静默）

- 命令见 §0.1；期望见 §0.1。**不满足**：按 §0.4 清 v3 数据后重拍；若 `Application Support/SleepSounds` 有旧下载 → 停、先与 lead/老板确认。
- 场景 `M7_SLEEP_PRE` 只做：`launch → 9s → 截图 → expect 发现 → home`（不碰播放页）。`pre/snapshot_after.json` 若 `position ≥ 3`（S2 断点自动续播未被静默）：**不杀 App**，手动进播放页（MiniPlayer）→ 进度拖到最左（0）→ 暂停 → home → kill → **重拍 `pre/snapshot_after.json`**（不重跑 PRE 场景）；手动作记 §8.3。坐标见 §4.2（播放页进度条初值 `y≈0.762/0.778`，双扫；见 §4.2）。
- 机器 check：`pre_baseline`、`pre_sleep_clean`、`pre_quiesced`（`pre/snapshot_after.json` 断点 <3s + `pre-discover` ok）。

### 2.2 d_s01（入口 / 侧栏无占位 / 月亮 / 返回；★ 校准用）

- 场景 `M7_SLEEP_DS01`：`launch` → 发现页 → 点 ☰ `(0.10,0.10)` → 侧栏（`JZ 音乐助手` / `助眠模式` / `84 种环境音 · 定时淡出`；无 `敬请期待`/`更多入口`/`陆续搬进来`）→ 点 `助眠模式` → 助眠页（`助眠`/`搭配组合`/`雨`/`河流`）→ 返回 → 发现（`搜索歌曲`）→ 点月亮 `(0.90,0.10)` → 助眠页（`搭配组合`）→ 返回 → 发现 → `home`。
- 预期/判定（`d_s01_sidebar_entry` / `d_s01_no_placeholder`）：14 条判据全过；侧栏只有 1 个 `sidebar.*.entry`（UI 用例 `testSidebarAndMoonEntryOpenSleepWithoutPlaceholder` 已钉；真机截图人工核对）；返回回发现；无占位文案；助眠页隐藏 MiniPlayer（本轮无音乐，D-S06 另验）。
- 校准（首跑必做）：看 `m7-ds01-03-sleep-page.png`，按 §4.2 回填：卡片行 y、toggle x、卡内滑杆 x/y、`雨` 胶囊 x、右上定时/下载图标顺序与坐标、组合条 y 与横滑到「存下当前混音」的滑动次数；必要时用 `mtc_probe.py ocr --shot <png>` 读控件中心。
- 机器 check：`d_s01_sidebar_entry`、`d_s01_no_placeholder`。

### 2.3 d_s02（三层混音 + 单层音量 + 关一层/全关；录屏+耳听）

- 命令：机主先开始**屏幕录制（含声）** → `device_kill_app.py` → Agent 跑 `M7_SLEEP_DS02`（先在助眠页选中`雨`→点卡左图标开 `大雨`/`雷声`/`雨打窗` 3 层→点`大雨`名字开弹层：`音量 70%`/`关掉这一层`/`下载`/`完成`→拖弹层大滑杆→读数变→`完成`；拖卡内`雷声`滑杆→开`雷声`弹层读数不再 70%→`完成`；关`雷声`→`正在播放(2)`+`大雨 + 雨打窗`；关其余两层→混音条消失 → 进设置→播放诊断→`复制全部`→`home`）→ 机主停录，交 `DS02.mov`。
- 预期/判定（`d_s02_three_layers` / `d_s02_sheet_volume` / `d_s02_close_one_layer` / `d_s02_all_off` / `d_s02_diag` / `d_s02_recording` / `d_s02_manual_ear`）：
  - 3 层同时可闻（耳听/录屏含声）；`正在播放(3)`+`大雨 + 雷声 + 雨打窗`；单层滑杆只改该层（其余不变）→ 耳听 + 弹层读数；关一层计数减 1 其余继续；全关混音条消失；无明显爆音/杂音；
  - 诊断：`prepare:ok` 含 `heavy-rain`/`thunder`/`rain-on-window`、`prepare:failed==0`、`toggle on>=3/off>=3`、`playable.remote>=3`（或 cache/download）、`owner.acquire:sleep>=1`、`owner.release:sleep>=1`、`sleep.mixer.*` 0；`audio-scan` 有声 ≥12s、≥1 段；sha/bytes 与 `manual/DS02.mov` 一致；
  - 手动报告 4 项全 ok：`three_layers_audible`、`per_layer_volume_audible`、`close_one_others_continue`、`no_pops`。
- 失败处置：若 toggle 点空（计数不增）→ 看 `m7-ds02-02-rain-grid.png` 校准 §4.2 行 y/列 x 后重跑（归档 attempt）；若弹层 `音量 70%` 未命中 → 看 `m7-ds02-06-sheet.png` 校准名字点击/弹层区域；若录屏只有画面无音频 → 机主重录（系统录屏需含 App 音频；不通则登记缺口并改外录）。**不调阈值迁就。**

### 2.4 d_s03 + d_s03_relaunch（组合：内置 / 保存 / 重开 / 删除）

- 命令：`device_kill_app.py` → `M7_SLEEP_DS03` → diag（复制全部）→ kill → `--snapshot-json d_s03/snapshot.json` → `M7_SLEEP_DS03_RELAUNCH` → diag → kill → `--snapshot-json d_s03_relaunch/snapshot.json`。
- 场景关键：进助眠页 → 看`雨夜`/`海边` → 点`雨夜`→`正在播放(3)`+`大雨 + 雷声 + 雨打窗` → 组合条左滑 4 次露`存下当前混音`→点它→系统 alert`保存为搭配组合`/`给它起个名字`→**点占位文字`给它起个名字`聚焦输入框**→`type raintest`→`保存`→组合条右滑 4 次见 `raintest` 卡 → 诊断。重开：`raintest` 仍在（最前）→点它→`正在播放(3)`+摘要→点自定义卡右上 ✕ `(0.36,0.19)`→`raintest` 消失、`雨夜`仍在→诊断。
- 预期/判定（`d_s03_builtin` / `d_s03_saved` / `d_s03_persisted_applied` / `d_s03_deleted`）：
  - `d_s03/snapshot.json`：`sleep_presets.count == 1`、`custom_count == 1`、names 小写后 == `["raintest"]`、`mix` = `heavy-rain 0.70 / thunder 0.25 / rain-on-window 0.45`（±0.001）、`valid == true`、`parse_error == null`、`non_custom_ids == []`；诊断 `sleep.preset:save` ≥1；
  - 重开：`raintest` 可见、点它恢复 3 层+摘要；诊断 `sleep.preset:delete` ≥1；删后快照 `custom_count == 0`、`count == 0`、`parse_error == null`；内置 6 套不落盘；
  - `d_s03_builtin`：`prepare:ok` 含 3 个雨夜层、`mixer` 错误 0、`正在播放(3)`+摘要。
- 失败处置：`存下当前混音` 找不到 → 看 `m7-ds03-03-save-card.png` 增加/减少横滑次数（UI 用例 maxSwipes=10；组合条 7 卡）；`raintest` 未出现 → 检 alert 输入是否成功（`d_s03-name-typed`）、保存按钮是否点中；输入时**不要按空格**、输完直接点`保存`；若键盘自动更正把名字改成别的拼写（大小写不同已由小写比较容忍；拼写不同则删掉重输/改名并同步场景与 §8.3，不硬凑）；若首跑 `d_s03` 失败但已存 `raintest` → 先删/覆盖再重跑，归档 attempt。

### 2.5 d_s04（定时 1 分钟 → 30s 淡出 → retained → 套组合恢复 → 暂停到点；录屏+耳听）

- 命令：机主先开始**屏幕录制（含声）** → `device_kill_app.py` → `M7_SLEEP_DS04` → 机主停录 → 交 `DS04.mov` → `--audio-scan-json d_s04/audio-scan.json --video manual/DS04.mov` → diag（复制全部）→ kill（本 round 不要求快照）。
- 场景关键：`雨夜`→`正在播放(3)` → 定时→`自定义…`→输入 `1`→提示`到点后先淡出 30 秒再停`→`开始`→（`0:5x`）→ 再开定时→`关闭定时`→回`定时`（取消，不淡出）→ 再设 1 分钟 → 等 ~60s→`淡出中`→~92s→`已停止`+`3 层保留`、无`正在播放`→点`雨夜`→`正在播放(3)`（旧 2.4.108：定时后套同层组合能出声）→ 暂停→`已暂停(3)`→ 暂停中设 1 分钟→等 66s→仍`已暂停(3)`、无`已停止`、按钮回`定时`（暂停时到点只清定时）→ 诊断。
- 预期/判定（`d_s04_timer_menu_cancel` / `d_s04_recording` / `d_s04_fade_foreground` / `d_s04_retained_recover` / `d_s04_paused_timer` / `d_s04_manual_ear`）：
  - 录屏 `fade`：`ok=true`、`candidate_count>=1`、`drop_db>=6`、`monotonic=true`、`halves_declining=true`、`pre_audible=true`、`post_silent=true`、6 桶递减（`buckets_db` 存档）；`envelope.audible_total_seconds>=55`、`duration>=80`；sha/bytes 与 `DS04.mov` 一致；
  - 诊断：`timer.set`（含 1 分钟）≥2、`timer.cancel>=1`、`timer.fired>=2`、`fade.start==1`、`fade.done==1`、`stop.retained==1`、`stop.idle==0`、`mixer` 错误 0；`d_s04/paused` 等 5 条 manifest 判据 ok；
  - 耳听 3 项：`fade_gradual_30s`、`stop_then_retained`、`paused_timer_no_fade`（若 `paused_timer_no_fade` 只靠 UI/诊断即可确认，可填 true 并写 detail）。
- **淡出判据口径**（`device_sleep_evidence.analyze_fade`）：取「有声→静音」静音段起点为 `fade_end`，回看 30s 按 5s×6 桶求平均能量；要求逐桶不升（容差 3 dB）、首末落差 ≥6 dB、**前后半段各自在降**（`b0−b2`、`b3−b5` 各 ≥2 dB）、淡出前 3s 有声、淡出后 1.2s 静音。突然静音（非淡出）与 10s 淡出均不通过；淡出后恢复播放不影响（取首个达标候选）。
- 失败处置：`fade.ok=false` → 看 `audio-scan.json` 的 `candidates`/`buckets_db`/`envelope` 与录屏：若录进了两次定时（取消那次无淡出，正常）或恢复段在淡出前 → 检查录制起止；若淡出被录成「瞬间停」→ 真机缺陷，判红并记录（不要调 `--min-drop`）；若录屏音频轨为空 → 重录/外录。`timer.fired` 少一次 → 是否第二次定时没点中（看 `ds04b/ds04c` 截图）；`d_s04-retained-visible` 未命中 → 看 `m7-ds04-08-retained.png`。

### 2.6 d_s04_lock（锁屏 1 分钟定时 + 30s 淡出；机主锁屏+耳听）

- **A. setup（自动）**：`device_kill_app.py` → `M7_SLEEP_DS04_LOCK_SETUP`（`雨夜`→3 层→自定义 1 分钟→停在助眠页）→ 机主确认「已设 1 分钟定时、3 层在播」。
- **B. 机主**：按电源键**锁屏** → 耳听：约 60s 后开始 30s 渐降→约 90s 后停；约 100s 后解锁回 App → 告诉 Agent「解锁了」→ 填 `d_s04_lock/manual-report.json`：`lock_fade_gradual_30s`（锁屏后听到 30s 渐降，非瞬间静音）、`lock_ended_stopped`（到点后停止/无声）。
- **C. diag（自动）**：`M7_SLEEP_DS04_LOCK_DIAG`（`launch keep_existing`→截图`已停止`+`3 层保留`+`定时`→返回→设置→诊断→复制全部→home）→ diag 解析 → kill。
- 预期/判定（`d_s04_lock_setup` / `d_s04_lock` / `d_s04_lock_manual`）：setup 判据 ok（`雨夜`→`正在播放(3)`→自定义 1 分钟）；解锁后 `已停止`+`3 层保留`、定时按钮回`定时`；诊断 `stop.retained>=1` 且（`timer.fired>=1` 或 `reconcile.count>=1`）；若出现 `fade.start` 则 `fade.done == fade.start`；`mixer` 错误 0；manual 2 项 ok。
- **口径说明**：锁屏后系统可能挂起 App → 解锁时 `reconcile` 走 `elapsed >= 30s` → `sleep.reconcile:stop` + `finishTimerStop(fadeCompleted:false)` → **无 `fade:start/done`**、直接 `stop:retained`；若音频后台保持运行 → 正常 30s 淡出。两种都算「锁屏定时走完并停止」（`fired || reconcile` + `retained`）；**耳听是淡出是否可闻的主证据**：若锁屏期间 App 被系统挂起导致「瞬间停/无 30s 淡出」，manual `lock_fade_gradual_30s` 必须填 false → `d_s04_lock` 判红，如实记录（不重跑掩盖）。
- 失败处置：解锁后看到 `已暂停` 而非 `已停止`/定时没了 → 检查是否 setup 后 App 被系统杀（`launch` 默认强杀？场景用 keep_existing）；若 `timer:fired`/`reconcile` 均 0 → 诊断是否在解锁后被杀前抓取；必要时归档重跑（先确保 3 层+定时）。

### 2.7 d_s05 + d_s05_clean（下载 / 单条 wav / 清缓存 / 删全部 / 落盘 / 不污染音乐）

- 命令：`device_kill_app.py` → `M7_SLEEP_DS05` → diag（复制全部）→ kill → `--snapshot-json d_s05/snapshot.json` → `M7_SLEEP_DS05_CLEAN` → diag → kill → `--snapshot-json d_s05_clean/snapshot.json`。
- 场景关键（`DS05`）：助眠页→`雨`→右上 **下载与存储** 图标 `(0.903,0.095)`→菜单（`清理播放缓存`、`下载「雨」全部`）→点`下载`（菜单区）→等 ~35s→`已下载 8 个`→分类横滑到`噪声`→点`白噪声`名字→弹层`还没下载`→`下载`→等~9s→`已下载到本地`+`删除`→点`打开这一层`（sheet 自动收起）→`正在播放(1)`→**上滑一点露出页脚**→`已下载 9 个`→诊断。`DS05_CLEAN`：`雨`→`已下载 9 个`→`噪声`→`白噪声`→弹层`删除`→`还没下载`→`完成`→`已下载 8 个`→菜单`清理播放缓存`→`缓存 0`+`已下载 8 个`→菜单`删除全部已下载`→`已下载 0 个`→诊断。
- 预期/判定（`d_s05_download_category` / `d_s05_single_wav_playable` / `d_s05_clean_actions` / `d_s05_no_music_pollution` / `d_s05_clean_no_music_pollution` / `d_s05_clean_deleted_files`）：
  - `d_s05/snapshot.json`：`sleep_assets.downloads.audio_count == 9`、`audio_names` 恰为 8 个雨分类 mp3 + `white-noise.wav`、`extensions == {".mp3": 8, ".wav": 1}`、`unknown_audio == []`、`other_files == []`、`stat_errors == []`、每个文件 `bytes > 500`、`audio_bytes > 0`；**缓存可含旧版遗留/已播缓存文件**（记录实际；`D-S05` 不要求 cache 为 0；`DS05_CLEAN` 清缓存后 0）——旧缓存 3 个在 D-S02/D-S03 被命中，D-S05 下载不会清它们；
  - 诊断：`category.calls` 含 `ok=8,failed=0`、`download.ok_count>=9`、`download.failed==0`、`playable.download>=1`、`playable.failed==0`、`mixer` 错误 0、`toggle.by_sound.white-noise.on>=1`；
  - 音乐侧：`Data/Downloads.json` 0/0、`Download/Music` == pre（688）、收藏/搜索/最近/识曲/旧版/心跳事件与 dislikeds 不变（以 `pre_ref` 为参照；`playback.position < 3s`）、`sleep_presets.custom_count == 0`；
  - `d_s05_clean/snapshot.json`：`downloads` 0/0、`cache` 0/0、未知/其他文件空；`d_s05_clean` 诊断 `cache.cleared>=1`、`downloads_removed>=2`；`已下载 8 个`（清缓存后保留）与`已下载 0 个`（删全部后）均命中；
  - 文件落盘口径：下载 `Library/Application Support/SleepSounds/<id>.<ext>`、缓存 `Library/Caches/SleepSounds/<id>.<ext>`（平铺、无子目录；真实扩展名 `.wav` 三条可播）。
  - **占用对账**：页脚 `本地 X MB`（`ByteText` 四舍五入）与快照 `audio_bytes` 人工对账（记录实际 MB；不单独作硬判据，避免四舍五入/文案差异误判）；`缓存 Y MB` 同理。
- 失败处置：`已下载 8 个` 未出现（下载慢/失败）→ 看 `m7-ds05-03-category-downloaded.png` 与快照；诊断 `category:ok=7,failed=1` 说明某条源失败（如实记录；不重试刷成功；可重跑整类，已下载跳过）；`删除全部已下载` 菜单项不出现 → 菜单只有 `hasDownloads` 才显示（先确认 8 个在）；`缓存 0` 实际文案是 `缓存 0.0 MB`（`ByteText`），判据用前缀`缓存 0`；若清缓存后 `已下载` 变 0 → 真缺陷（只清 cache 不该动 downloads）。

### 2.8 d_s06（双向互斥 + 迷你条显隐 + 再进点新层恢复；耳听）

- 命令：`device_kill_app.py` → `M7_SLEEP_DS06` → diag（复制全部）→ kill → `--snapshot-json d_s06/snapshot.json`。
- 场景关键：收藏→点第 1 行 `你比从前快乐` 起播（`d_s06-music-title` 读 MiniPlayer）→ 发现→月亮→助眠页（**MiniPlayer 隐藏**：`你比从前快乐` 不在屏）→`雨`→开`雨打窗`→`正在播放(1)`（音乐被暂停）→ 返回→收藏→再点第 1 行起播音乐（`你比从前快乐`，MiniPlayer 恢复；助眠让位）→ 发现→月亮→助眠页：`已暂停(1)`→ 点`雷声`（新层）→`正在播放(2)`→ 返回→MiniPlayer→播放页（`播放列表`；音乐已暂停）→ 进度拖 0 → 收起 → home。
- 预期/判定（`d_s06_music_to_sleep` / `d_s06_sleep_to_music` / `d_s06_reenter_paused_resume` / `d_s06_mini_hidden_restored` / `d_s06_manual_no_overlap` / `d_s06_clean_quiet`）：
  - 诊断：`owner.acquire:music>=1`、`owner.acquire:sleep>=2`、`owner.yield:music->sleep>=2`、`owner.yield:sleep->music>=1`、`sleep.yield:music>=1`、`prepare:ok` 含 `rain-on-window`+`thunder`、`playable.total>=2`、`mixer` 错误 0、`stale-release:sleep==0`；
  - 耳听（manual 3 项）：`no_overlap_music_then_sleep`（入页音乐还在响→开层后音乐停、只有雨声）、`no_overlap_sleep_then_music`（起播音乐后雨声停、只有歌；无叠声）、`paused_resume_by_new_layer`（再进助眠点新层恢复保留混音并加层）；
  - 快照：`playback.position < 3s`（静默）、收藏/下载/旧版/不感兴趣未变、`sleep_presets.custom_count==0`、助眠下载 0（缓存可有 2）。
- 说明：音乐起播让位后 `phase = paused` → 底栏 `已暂停(1)`（不是 `已停止 · N 层保留`；`retained` 仅定时停）；`yieldToMusic` 会**取消助眠定时**（旧行为）；点已开层是关闭，点**新层**或播放键才恢复（旧「暂停中点新层先恢复保留混音」；UI 用例 `testSleepPausesMusicAndMusicStopsSleep` 已钉 `已暂停(1)`/`已停止 · 1 层保留` 二者其一）。
- **已知缺口（FR-TRACE 片 3；非 S3-7 承诺，不改 reducer）**：若真机恰遇来电/其他音频中断——音乐播放中来电（暂停、owner 仍 music）→ 中断期间开助眠（owner sleep）→ 通话结束 `interruption(false)` → `PlaybackEngine` 走 `.play` → `acquire(.music)` → 音乐自动恢复、助眠让位（**不叠声，但音乐会盖过刚开的助眠**）。D-S06 如遇按此观察并记 §8.3，**不据此判本片红**；若产品要求「中断恢复不抢 sleep」另开小改。
- 失败处置：`已暂停(1)` 未出现 → 看 `m7-ds06-06-reenter-sleep.png`；若显示`已停止 · 1 层保留`（实现变体）→ 不硬改场景，按实际更新判据并在 §8.3 登记（不改产品）；若 MiniPlayer 未隐藏/恢复 → 看 `m7-ds06-03-sleep-entry.png` 与 `m7-ds06-05-music-resumed.png`；若音乐/雨声叠在一起（耳听）→ 判红，不重跑掩盖。

### 2.9 d_s06_lock（锁屏 owner / 远程键；机主锁屏）

- **A. setup**：`device_kill_app.py` → `M7_SLEEP_DS06_LOCK_SETUP`（收藏第 1 行起播音乐→发现→月亮→`雨`→开`雨打窗`+`雷声`→`正在播放(2)`→定时`15 分钟`→打开定时菜单见`关闭定时`→`取消`→停在助眠页）。**录屏/耳听准备**：机主在旁听。
- **B. 机主**：锁屏 → 看锁屏显示：`助眠模式` + 层名（`雨打窗 + 雷声`）（**不是**`你比从前快乐`）；`album=定时中` 写入 NowPlaying，是否显示由 iOS 决定（平台限制；2026-12-19 裁判裁定不阻断）；按远程 播放/暂停：暂停→无声、再播→有声；按 next/prev/seek：**不**切歌、**不**拉起音乐；结束让助眠保持播放 → 解锁回 App（停在助眠页）→ 填 `d_s06_lock/manual-report.json` 5 项：`lock_shows_sleep_owner`、`remote_playpause_controls_sleep`、`remote_next_prev_seek_ignored`、`no_overlap_sleep_owner`、`old_24110_no_music_restart`。
- **C. diag**：`M7_SLEEP_DS06_LOCK_DIAG`（`launch keep_existing`→`正在播放(2)`+定时菜单`关闭定时`→取消→返回→收藏：MiniPlayer 仍`你比从前快乐`（音乐未启动）→MiniPlayer→播放页`播放列表`→**已是暂停态**→进度拖 0→收起→home）→ 诊断（复制全部）→ kill → `--snapshot-json d_s06_lock/snapshot.json`。
- 预期/判定（`d_s06_lock_owner` / `d_s06_lock_manual`）：setup+diag manifest 全过；诊断 `owner.acquire:sleep>=1`、`yield:music->sleep==1`、`yield:sleep->music==0`、`sleep.yield:music==0`、`mixer` 错误 0、`stale-release:sleep==0`；快照断点静默、收藏/下载/旧版未变、助眠下载 0；manual 5 项全 ok。
- 说明：锁屏副标题/标题由 `SleepEngine.publishNowPlaying` 写 `NowPlayingItem(title: "助眠模式", artist: 层名摘要, album: "定时中"|"整夜循环")`；sleep owner 时 `AudioSessionArbiter` 只路由 play/pause/toggle，忽略 next/prev/seek；`old 2.4.110` 场景（助眠时锁屏显示音乐/远程 play 拉起音乐/叠声）必须通过。
- 失败处置：锁屏未显示「助眠模式」/层名或显示为音乐 → 看 `m7-ds06l-02-setup-lock-ready.png`；若仅未显示 `定时中`，属 iOS 锁屏媒体卡不显示 album（裁判第 1 轮裁定不阻断，见 §8.3 #10）；`yield:sleep->music>0` 或 `sleep.yield:music>0` → **旧 2.4.110 回归**，判红并记录（不重跑掩盖）；若 `launch keep_existing` 仍把 App 杀了（诊断无 sleep/owner）→ 确认手机场景 JSON 的 `keep_existing: true` 生效。

### 2.10 d_s07（离页 / 切 Tab / 后台 / 暂停保留 / 锁屏 10s / 重置保定时 / 取消定时）

- 命令：`device_kill_app.py` → `M7_SLEEP_DS07`（结束停在助眠页，2 层+15 分钟定时+播放中）→ 机主锁屏 10s 解锁 → `M7_SLEEP_DS07_LOCK_DIAG`（`launch keep_existing`→`正在播放(2)`+定时菜单`关闭定时`→`取消`→重置→无`正在播放`/`已暂停`→定时菜单仍`关闭定时`→`关闭定时`→回`定时`→返回→设置→诊断→复制全部→home）→ diag → kill（本 round 不要求快照）。
- 场景关键（`DS07`）：`雨`→开`大雨`+`雷声`→`正在播放(2)`→定时`15 分钟`→home 5s→`launch keep_existing`→`正在播放(2)`+定时菜单`关闭定时`→`取消`→返回发现→切`设置`Tab（`跟随系统`可见）→切`发现`Tab（仍停助眠页：`搭配组合`+`正在播放(2)`+定时菜单`关闭定时`→`取消`）→暂停→`已暂停(2)`→返回→月亮再进→`已暂停(2)`+定时菜单`关闭定时`→`取消`→播放→`正在播放(2)`→结束（等机主锁屏）。
- 预期/判定（`d_s07_leave_tab` / `d_s07_background` / `d_s07_pause_retains` / `d_s07_lock` / `d_s07_reset_keeps_timer` / `d_s07_manual`）：
  - manifest：后台回来/切 Tab 回来/暂停再进均保持状态与定时（`关闭定时`可见）；重置后无`正在播放`/`已暂停`、定时仍在（`关闭定时`可见）；关闭定时后回`定时`；
  - 诊断（同一进程累积）：`toggle.on>=2`、`prepare:ok` 含 `heavy-rain`+`thunder`、`prepare.failed==0`、`playable.failed==0`、`owner.acquire:sleep>=1`、`stale-release:sleep==0`、`timer.set` 含 15、`timer.cancel>=1`、`fade.start==0`、`timer.fired==0`、`mixer` 错误 0；
  - manual 3 项：`background_continues`（home 后仍听到）、`lock_continues`（锁屏 10s 解锁后仍听到/仍播）、`pause_retains`（暂停保留层/音量/定时，回来可继续）。
- 说明：重置清层 + 84 条音量回 0.7 + **定时保留**（旧行为）；重置/全关后 `finishIdle` 释放 owner（`release:sleep` + `session:deactivate` + `stop:idle`）；`sleep.reconcile:noop` 可能出现在解锁/回前台（定时未到点，无副作用）。
- 失败处置：`已暂停(2)` 未出现 → 看 `m7-ds07-05-paused.png`（复位按钮坐标：reset `(0.76,0.87)`、toggle `(0.90,0.87)`）；定时菜单确认失败 → 看 `m7-ds07-*.png` 校准右上定时按钮位置；重置后仍有`已暂停` → 等 3s 再看（包络收尾异步）；若定时被重置清掉 → 真缺陷（旧行为须保留定时），判红。

### 2.11 d_s08（飞行模式离线：已下载可播 + 未下载明确提示 + 提示持续；机主飞行）

- **A. setup**：`device_kill_app.py` → `M7_SLEEP_DS08_SETUP`（`雨`→菜单清缓存→`缓存 0`→点`雨打窗`名字→`还没下载`→`下载`→`已下载到本地`→`完成`→`已下载 1 个`→点`雨打窗`左侧图标起播→`正在播放(1)`；停在助眠页）→ 立即拍 `--snapshot-json d_s08/before.json`（不杀 App）→ 确认 `downloads == ["rain-on-window.mp3"]`、`cache.audio_count == 0`。
- **B. 机主**：开**飞行模式**（等 2s）→ 听`雨打窗`仍有声（已下载）→ 点`大雨`左侧图标（未下载）→ 出现`现在没有网络，先下载才能听`（**不要点知道了**）→ 关飞行模式（等 2s）→ 保持 App 在助眠页、不杀。
- **C. diag**：`M7_SLEEP_DS08_DIAG`（`launch keep_existing`→`现在没有网络`仍在→`正在播放(1)`→点`知道了`→`现在没有网络`消失→返回→设置→诊断→复制全部→home）→ 诊断 → kill → `--snapshot-json d_s08/snapshot.json`。
- 预期/判定（`d_s08_setup` / `d_s08_manual` / `d_s08_diag_offline` / `d_s08_notice_persistent_clean`）：
  - `before`：下载 `rain-on-window.mp3` 1 个、缓存 0；`setup` manifest 全过（含清缓存`缓存 0`）；
  - 诊断：`playable.download>=1`、`playable.offline>=1`、`playable.remote==0`、`playable.failed==0`、`notice.counts.offline>=1`、`download.failed==0`、`mixer` 错误 0；`d_s08-notice-persistent`/`d_s08-notice-dismissed` ok；
  - 快照：下载 1（`rain-on-window.mp3`）、缓存 0、**音乐侧未动**（`recent`/`events` 以 `d_s08/before.json` 为轮前参照——D-S06 播过音乐后已增长；收藏/下载/搜索/识曲/旧版仍对 `pre_ref`）、`playback.position < 3s`、`sleep_presets.custom_count==0`；
  - manual 2 项：`downloaded_audible_in_airplane`、`undownloaded_offline_notice`（提示文案/现象如实记录；若机主截图留档更佳）。
- 说明：离线未下载 → `SleepAssetStore.playableFile` 抛 `.offline`（`sleep.asset:playable:offline`，**不发请求**），`SleepEngine.failPrepare` 记 `sleep.prepare:failed:<id>:offline` + `sleep.notice:offline` + 文案 `FailureCopy.sleepOffline`；提示**不自动消失**（直到「知道了」或重试成功）。
- 失败处置：`现在没有网络` 未出现 → 看 `m7-ds08-05-after-airplane.png`；若飞行模式下 `playable.remote>0` → 离线仍发请求，判红并记录；若提示自动消失（关飞行后看不到）→ 判红（S3-9：不 4s 自动消失）；若 `已下载 1 个` 变 2（残留）→ 先删掉再重跑 setup。

### 2.12 d_s09（可选；U13 源可达性/许可；默认跳过，需老板先批预算）

- **默认不执行**：`optional_rounds.skipped=["d_s09"]`，`manifest.unverified` 登记 U13 未验；**不得**把「源可达」写成已验。
- 若老板批准预算（建议先批 8 类代表各 1 条，或 84 条全量；顺序、1 次/目标、不并发、不重试、遇 429/403 立即停）：只读 GET（保存状态码/Content-Type/字节数/是否音频嗅探），结果写 `d_s09/source-probe.json`：
  ```json
  {"captured_at":"…","network":"Wi-Fi/运营商","probe":[{"id":"heavy-rain","url":"…","status":200,"content_type":"audio/mpeg","bytes":123456,"ok":true}],
   "license":{"checked":true,"conclusion":"…（许可/归属/条款结论与来源）"},"ok":true}
  ```
  并写 `d_s09/manifest.json`（1 条 `d_s09-source-probe` ok + `verdict:"PASS"`）。证据 check `d_s09_source_probe`：`ok==true`、≥8 条且全 `ok`、`license.conclusion` 非空、`network` 非空；`probe[]` 记录 `content_type`——顺带核 **`application/octet-stream` 依赖嗅探**风险（若源给不可嗅探的音频体，`SleepAssetRules.validate` 可能误杀）。
- 若源失败/许可不明：如实写 `ok:false` 与失败清单/结论；**不改源、不重试**；交 lead 拍板（换源只改 `SleepSourceAdapter`）。

### 2.13 d_s10（接缝长播：mp3 4 分钟 + wav 4 分钟；录屏+耳听）

- 命令：机主先开始**屏幕录制（含声）**（约 9 分钟）→ `device_kill_app.py` → `M7_SLEEP_DS10`（`雨`→开`大雨`→`正在播放(1)`→等 250s→仍`正在播放(1)`→关`大雨`→混音条消失→`噪声`→开`棕噪声`→`正在播放(1)`→等 250s→仍`正在播放(1)`→关`棕噪声`→混音条消失→返回→设置→诊断→复制全部→home）→ 机主停录交 `DS10.mov` → `--audio-scan-json d_s10/audio-scan.json --video manual/DS10.mov` → diag → kill → `--snapshot-json d_s10/snapshot.json`。
- 预期/判定（`d_s10_long_play` / `d_s10_seam_ear` / `d_s10_data_sane`）：
  - manifest：`正在播放(1)` 在两层起始与 4 分钟等待后均命中；关层后混音条消失；
  - 快照：`cache.audio_names` 含 `heavy-rain.mp3` + `brown-noise.wav`（≥2）、`downloads` 仍 `rain-on-window.mp3` 1 个、音乐侧未动（`recent`/`events` 对 `d_s08/snapshot.json` 轮前参照；收藏/下载等对 `pre_ref`）、`playback.position < 3s`、`custom==0`；
  - 诊断：`prepare:ok` 含 `heavy-rain`+`brown-noise`、`playable.failed==0`、`mixer` 错误 0；
  - 录屏：时长 ≥470s、有声 ≥430s、≥2 段、sha/bytes 一致；
  - 耳听 4 项：`mp3_loop_no_click`、`wav_loop_no_click`、`no_dropout_or_stop`、`four_min_each`（各层确实连播 ≥4 分钟；跨循环点无「咔」/断音；无明显渐停/杂音）。
- 说明：循环方案先照旧双 `AVAudioFile` 交替（D12）；MP3/AAC padding 接缝由耳听判定（`audio-scan` 能量只作有声/长播辅助；短于 0.4s 的接缝静音被合并，不冒充「接缝已测」）；**若接缝明显 → 判红并登记，必要时升级 `scheduleBuffer(.loops)`（下一段/后续）**。
- 失败处置：录屏长度不足 → 检查是否提前停录/自动锁定（**必须设永不**）；耳听出现明显「咔」→ 记录秒点/位置（`audio-envelope.txt` 可对照）并判红；`brown-noise.wav` 不在缓存 → 看是否点中`噪声`/`棕噪声`（class 横滑）或播放失败（诊断）。

### 2.14 d_s11（相邻回归：音乐/队列/播放页/发现/设置/识曲/心动入口 + 锁屏音乐）

- 命令：`device_kill_app.py` → `M7_SLEEP_DS11`（收藏 1 首→点第 1 行起播→MiniPlayer→播放页`播放列表`/`列表循环`→队列`来自收藏`+`你比从前快乐`→关闭→四模式循环 6 次：单曲→列表→随机→心动→单曲→列表→收起→下载`还没有下载的歌`→识曲`点一下麦克风`/`最近识过`→设置滚到熟悉度：`心动模式`/`不感兴趣`/`0 首`/`恢复被减少推荐的歌`/**无`助眠模式`**→发现`搜索歌曲`→收藏→MiniPlayer→播放页（音乐播放中）→停在播放页等机主锁屏）→ 机主锁屏：看歌名`你比从前快乐`、按播放/暂停验证控音乐、恢复播放后解锁 → `M7_SLEEP_DS11_LOCK_DIAG`（`launch keep_existing`→`播放列表`/`列表循环`→暂停→进度拖 0→收起→home）→ diag（可选，本 round 不要求）→ kill → `--snapshot-json d_s11/snapshot.json`。
- 预期/判定（`d_s11_regression` / `d_s11_data_sane` / `d_s11_lock_diag` / `d_s11_manual`）：
  - 33 条 manifest 判据全过（含 D9：设置页无`助眠模式`、心动组 0 首+恢复按钮）；队列`来自收藏`+当前歌；四模式文字全对；下载空态；识曲空态；发现`搜索歌曲`；播放页 MiniPlayer 恢复；
  - 快照：收藏 1、下载记录 0、搜索 0、识曲 0、旧版未动、disliked 0、`playMode=listLoop`、熟悉度 0.35、`playback.position < 3s`、`heartbeat.events >= pre_ref`、`sleep_presets.custom=0`、助眠下载仍 1、缓存含 heavy-rain/brown-noise；
  - lock_diag：`播放列表`/`列表循环`可见；manual 2 项：`music_owner_lock_shows_song`（音乐 owner 锁屏显示歌名）、`remote_playpause_music_ok`（远程 play/pause 控音乐）。
- 说明：切到「心动模式」会触发一次规划（外部 1–2 轮；属 D-S11 预算）；切换回列表循环结束；**不动设置页 11 组**（D9：清理入口只在助眠页；设置页无`助眠模式`是正确行为）。
- 失败处置：某 Tab 缺项 → 看对应截图；`0 首`/`恢复被减少推荐的歌` 区域偏移 → 校准后重跑；`d_s11_data_sane` 因播放断点未静默 → 检查 lock_diag 的暂停+拖 0；若锁屏显示的不是歌名（音乐 owner 未恢复）→ 旧 2.4.110 类回归，判红。

### 2.15 cleanup + post（复原）

- 命令：`device_kill_app.py` → `M7_SLEEP_CLEANUP`（`雨`→`已下载 1 个`→菜单`删除全部已下载`→`已下载 0 个`→菜单`清理播放缓存`→`缓存 0`→`raintest` 不在、`雨夜`在→返回→设置→`清空播放缓存`→确认；滚到数据→清空 识曲历史/最近播放/搜索历史（各确认）→`0 条`/`0 首`→识曲`点一下麦克风`/`第一次用`→home）→ `device_kill_app.py` → `device_discover_evidence.py --clean-cache --report-json evidence/v3-M7/device/sleep/cleanup/clean-cache.json` → `--snapshot-json post/snapshot.json`。
- 预期/判定（`cleanup_actions` / `cleanup_post_restored`）：29 条清理判据全过；post：收藏 == pre（`你比从前快乐`）、下载 0、搜索/最近/识曲 0、外观/12 秒/模式 == pre、熟悉度 ∈{0.30,0.35}、旧版 sha/记录数/Music/Cover/Lyrics == pre、disliked 0、`events >= pre` 且可解析、`sleep_presets` 0、助眠下载/缓存 0、全部缓存空（discover/images/media/url）、`clean-cache.ok == true`、`playback.position < 3s`。
- 失败处置：收藏多/少 1 → 看 `m7-cleanup-02-sleep-clean.png` 与设置「数据」段；`0 条`/`0 首` 未命中 → 看 `m7-cleanup-05-data-cleared.png`；若 `已下载 0 个` 早已为 0（D-S08 下载被提前删）→ `cleanup-footer-1` 会红：确认 D-S08 后未手动删下载，重跑 D-S08 或按实际调整 §8.3 记录（不改判据放宽）；`post` 事件未涨 → 检查是否删了 `HeartbeatState`（不应删）；`post` 缓存残留 → 是否漏 clean-cache/清播放缓存。

## 3 手动轮命令与机主脚本

> 手动轮统一：Agent 先完成 setup / 把 App 停在指定页并说「开始」；机主按脚本操作后说「好了」；Agent 跑 diag（`launch keep_existing`）→ diag 解析 → kill → 快照（若本 round 有）→ 收录屏 → 跑 `audio-scan` → 与机主一起填 `manual-report.json`。**录屏拉取后不要改原文件**；`manual-report.json` 的 `captured_at` 用实际填写时间（≥ commit_time）。

### 3.1 D-S02 三层混音（录屏 ~40s + 耳听）

1. 机主：控制中心 → 屏幕录制（3s 倒计时，**开麦克风可选、App 内声必须录到**）→ 回到 App（助眠页）。
2. Agent：`M7_SLEEP_DS02`（自动开 3 层、弹层音量、卡内滑杆、关 1 层、全关、诊断）。
3. 机主耳听并记：① 3 层同时可闻；② 拖 `大雨` 弹层大滑杆 → 该层响度变、其余不变；③ 拖 `雷声` 卡内滑杆 → 该层变；④ 关 `雷声` 后 `大雨`+`雨打窗` 继续；⑤ 无明显爆音/杂音。
4. Agent 跑完后机主停录 → 交 `DS02.mov` → `device_sleep_evidence.py --audio-scan-json d_s02/audio-scan.json --video manual/DS02.mov` → 填 `d_s02/manual-report.json`。

### 3.2 D-S04 前台 30s 淡出（录屏 ~110s + 耳听）

1. 机主开始屏幕录制（含声）→ 告诉 Agent。
2. Agent：`M7_SLEEP_DS04`（`雨夜` 3 层 → 取消一次定时 → 再设 1 分钟 → 60s 后 30s 淡出 → 已停止·3 层保留 → 套雨夜恢复 → 暂停 → 暂停中 1 分钟到点 → 诊断）。**全程约 110–130s**（Aha：录制请覆盖到 scenario 结束）。
3. 机主耳听：① 约 60s 后音量在 30s 内**逐渐**降到无声（非瞬间静音）；② 停后看底栏「已停止 · 3 层保留」→ 点「雨夜」后又出声；③ 暂停状态下到点：无淡出、仍「已暂停（3）」、定时按钮回「定时」。
4. 停录 → `--audio-scan-json d_s04/audio-scan.json --video manual/DS04.mov`（自动找 30s 淡出；若录制起止偏移可加 `--fade-start <秒>`，并在 §8 记）→ 填 `d_s04/manual-report.json`。

### 3.3 D-S04 锁屏版（机主锁屏 ~100s + 耳听）

1. Agent 跑 `M7_SLEEP_DS04_LOCK_SETUP`（雨夜 3 层 + 自定义 1 分钟定时），确认停在助眠页、3 层在播。
2. 机主：按电源键锁屏；耳听 60s 后开始 30s 渐降→90s 后停；约 100s 后解锁回 App（停在助眠页）。
3. Agent：`M7_SLEEP_DS04_LOCK_DIAG`（`launch keep_existing`）→ 截图「已停止」+「3 层保留」+「定时」→ 返回→设置→诊断→复制全部→home → 解析诊断 → kill。
4. 填 `d_s04_lock/manual-report.json`（`lock_fade_gradual_30s`、`lock_ended_stopped`）；若锁屏期间没听到渐降（瞬间停/到解锁才停）→ 如实填 false，判红/登记。

### 3.4 D-S06 锁屏 / 远程键 / 旧 2.4.110 场景（机主锁屏 + 耳听）

1. Agent 跑 `M7_SLEEP_DS06_LOCK_SETUP`（音乐起播 → 助眠 2 层 → 15 分钟定时）；确认停在助眠页、`正在播放(2)`、定时菜单有`关闭定时`。
2. 机主：锁屏；核对：锁屏显示`助眠模式` + `雨打窗 + 雷声`（**不是**`你比从前快乐`；album `定时中` 是否显示由系统决定，见 §8.3 #10）；控制中心/锁屏按 暂停 → 无声，再按 播放 → 有声；按 next/prev（或耳机键）→ **不**切歌、**不**拉起音乐；seek 不支持/无效；最后保持助眠播放；解锁。
3. Agent：`M7_SLEEP_DS06_LOCK_DIAG`（`launch keep_existing`→`正在播放(2)`+定时`关闭定时`→取消→返回→收藏→MiniPlayer 仍`你比从前快乐`→播放页（已暂停）→进度拖 0→收起→home）→ 诊断（复制全部）→ kill → 快照。
4. 填 `d_s06_lock/manual-report.json` 5 项（`lock_shows_sleep_owner`、`remote_playpause_controls_sleep`、`remote_next_prev_seek_ignored`、`no_overlap_sleep_owner`、`old_24110_no_music_restart`）。**任何一项 false → 判红并记录**（旧 2.4.110 回归）。

### 3.5 D-S07 锁屏 10s（机主）

1. Agent 跑 `M7_SLEEP_DS07`（2 层 + 15 分钟定时 + 播放中）；确认停在助眠页、`正在播放(2)`。
2. 机主：锁屏约 10s → 解锁（不操作）→ 听是否仍在播。
3. Agent：`M7_SLEEP_DS07_LOCK_DIAG`（`launch keep_existing`→`正在播放(2)`+定时`关闭定时`→取消→重置→无混音条→定时`关闭定时`→`关闭定时`→回`定时`→返回→设置→诊断→复制全部→home）→ 解析 → kill。
4. 填 `d_s07/manual-report.json`（`background_continues`、`lock_continues`、`pause_retains`；background 在 D-S07 自动段 home 5s 时听）。

### 3.6 D-S08 飞行模式离线（机主）

1. Agent 跑 `M7_SLEEP_DS08_SETUP`（清缓存→下载`雨打窗`→本地播放`正在播放(1)`）；拍 `d_s08/before.json`；确认停在助眠页。告诉机主「可以开飞行模式」。
2. 机主：开飞行模式（等 2s）→ 听`雨打窗`仍响（已下载）→ 点`大雨`左侧图标（未下载）→ 看到`现在没有网络，先下载才能听`（**不要点「知道了」**）→ 关飞行模式（等 2s）。**不要杀 App**。
3. Agent：`M7_SLEEP_DS08_DIAG`（`launch keep_existing`→`现在没有网络`仍在→`正在播放(1)`→`知道了`→提示消失→返回→设置→诊断→复制全部→home）→ 解析 → kill → 快照。
4. 填 `d_s08/manual-report.json`（`downloaded_audible_in_airplane`、`undownloaded_offline_notice`）。

### 3.7 D-S10 接缝长播（录屏 ~9 分钟 + 耳听）

1. 机主开始屏幕录制（含声，约 9 分钟；**自动锁定须为「永不」**）→ 告诉 Agent。
2. Agent：`M7_SLEEP_DS10`（`大雨` 4 分钟 → 关 → `棕噪声` 4 分钟 → 关 → 诊断）。**两个 250s 等待期间勿碰手机**；机主耳听跨循环点（每首约 30–90s 一次循环，4 分钟应跨多个循环点）。
3. 机主耳听：mp3 层与 wav 层跨循环点有无「咔」/断音/杂音；是否至少各播满 4 分钟。
4. 停录交 `DS10.mov` → `--audio-scan-json d_s10/audio-scan.json --video manual/DS10.mov` → 填 `d_s10/manual-report.json`（`mp3_loop_no_click`、`wav_loop_no_click`、`no_dropout_or_stop`、`four_min_each`）。

### 3.8 D-S11 锁屏音乐（机主）

1. Agent 跑 `M7_SLEEP_DS11`（回归 + 停在播放页、音乐播放中）。
2. 机主：锁屏 → 看锁屏歌名`你比从前快乐` → 按暂停/播放验证控音乐 → 保持播放 → 解锁。
3. Agent：`M7_SLEEP_DS11_LOCK_DIAG`（`launch keep_existing`→播放页→暂停→进度拖 0→收起→home）→ kill → 快照。
4. 填 `d_s11/manual-report.json`（`music_owner_lock_shows_song`、`remote_playpause_music_ok`）。

### 3.9 `manual-report.json` 模板与填写规则

```json
{
  "ok": true,
  "captured_at": "2026-12-18T21:10:00+08:00",
  "case": "M7-SLEEP-d_s02",
  "operator": "机主（或 Agent 代记：口述者=机主）",
  "checks": [
    {"id": "three_layers_audible", "ok": true, "detail": "三层同时可闻（雨声+雷声+雨打窗）；无爆音"},
    {"id": "per_layer_volume_audible", "ok": true, "detail": "拖大雨弹层滑杆到约 40%：大雨明显变小，雷声/雨打窗不变"}
  ]
}
```
- `checks[].id` 必须与 §5 各 round 的 required 列表一致；少项/`ok!=true` → 对应 check 红（不静默）。
- `captured_at` 用实际填写时间（ISO 8601 带时区；≥ 被验 commit_time）；`operator` 写明谁做的；Agent 代记需在 `detail` 里写「机主口述」。
- 不确定/没做/没听到 → `ok:false` 并在 `detail` 写清；**不写「应该没问题」**；`manual-report` 是证词，裁判可打折，不能替代诊断/快照/录屏。

## 4 标识 / 文案 / 诊断 / Demo 开关 / 坐标 TBD

### 4.1 标识与可见文案（**真机前已对齐落码**：`JZFeatures/Sleep/**`、`Shell/SidebarOverlay.swift`、`RootShellView.swift`、`Discover/Home/DiscoverScreen.swift`、`SleepCopy.swift`、`FailureCopy.swift`、`SleepEngine*.swift`、`SleepUITests.swift`）

| 区域 | identifier | 可见文案/行为（真机 OCR 用） |
|---|---|---|
| 发现页顶栏 | `discover.sidebar.button`（a11y `打开侧边栏`）/ `discover.sleep.button`（a11y `助眠`） | 左 ☰（`line.3.horizontal`）、右月亮（`moon.zzz.fill`）；标题`发现`；`搜索歌曲` |
| 侧栏 | `sidebar.scrim`（全屏按钮 a11y `取消`）/ `sidebar.panel` / `sidebar.brand` / `sidebar.sleep.entry` | 品牌`JZ 音乐助手` + `把夜里的声音调好`；唯一入口`助眠模式` + `84 种环境音 · 定时淡出`；无占位（`敬请期待`/`更多入口`/`陆续搬进来`） |
| 助眠页外壳 | `screen.sleep`（根 ScrollView）、`screen.discover`（返回后） | 导航标题`助眠`；返回系统 chevron；底部五 Tab 保留；进入助眠页隐藏 `player.mini`，离开/切 Tab 恢复 |
| 组合条 | `sleep.preset.strip`、`sleep.preset.<presetID>`、`sleep.preset.save`、`sleep.preset.delete.<presetID>` | 标题`搭配组合` + `点一下整组调出来`；内置 6 套：`雨夜`（`大雨 + 远雷 + 窗上的雨`）/`海边`/`森林夜`/`壁炉`/`旅途`/`深睡`；自定义卡（UUID）在前，右上 ✕（a11y `删除组合「名」`）；`存下当前混音` 仅当有层时出现（无层不显示 → D-S01 不期望它） |
| 分类 | `sleep.category.strip`、`sleep.category.<id>` | 8 个胶囊：`自然`/`雨`/`动物`/`器物`/`场所`/`交通`/`城市`/`噪声`（横滑）；默认`自然`（`河流`/`海浪`/…）；雨 8 条：`细雨`/`大雨`/`雷声`/`雨打窗`/`雨打车顶`/`雨打伞`/`雨打帐篷`/`雨打树叶`；噪声 3 条：`白噪声`/`粉噪声`/`棕噪声`（wav） |
| 声音卡 | `sleep.tile.<id>`、`.toggle`（左图标按钮）、`.name`（点名字开弹层）、`.level`（卡内 Slider）、`.downloaded`（绿勾 `已下载`） | 左图标块 52pt 是开关（a11y `打开/关掉 <名>`）；卡内滑杆始终可调（未开层也能先调）；名字点击**开弹层**（不是直接下载） |
| 混音条 | `sleep.mixbar`、`.title`、`.summary`、`.reset`、`.toggle` | 仅已有层时显示（`safeAreaInset` 底部，TabBar 上方）；标题：`正在播放（N）` / `已暂停（N）` / `已停止 · N 层保留`；摘要=层名 ` + `（目录顺序）；右侧 `reset`（a11y `重置：取消全部勾选并恢复默认音量`）**在左**、`toggle`（a11y `播放`/`暂停`）**最右** |
| 定时 | `sleep.timer.button`（label `定时`/`m:ss`/`淡出中`）、`sleep.timer.custom.{field,confirm,cancel,hint}` | 点`定时`→系统菜单：`定时关闭` + `15/30/60/90 分钟` + `自定义…` +（定时中）`关闭定时` + `取消`；自定义=**自绘弹窗**（居中、顶部对齐、内容区顶 +24pt）（`自定义定时`、`分钟（1–720）`、提示`请输入 1–720 分钟`（非法）/`到点后先淡出 30 秒再停。`（合法）、`取消`/`开始`）；弹窗 `onAppear` 自动聚焦输入框（**点遮罩会关闭**，勿乱点） |
| 下载与存储 | `sleep.library.menu`（a11y `下载与存储`）、`sleep.library.downloadCategory`、`sleep.library.clearCache`、`sleep.library.removeAll` | 右上图标菜单：`下载「<当前分类名>」全部`（如`下载「雨」全部`）、`清理播放缓存`、`删除全部已下载`（仅已下载>0 时出现；destructive、无二次确认） |
| 音量弹层 | `sleep.volume.sheet`（标题=声音名）、`.slider`、`.level`（`音量 N%`）、`.download`、`.remove`、`.toggleLayer`、`.done` | 高 300pt；名字/`音量 N%`/`还没下载，播放时会先缓存` 或 `已下载到本地，飞行模式也能听`/`下载`/`删除`/`打开这一层` 或 `关掉这一层`（点了切层并**自动收起**）/`完成` |
| 提示行 | `sleep.notice`（label=提示文案）、`sleep.notice.dismiss` | 顶部提示行：`现在没有网络，先下载才能听`（离线）/`这个环境音暂时取不到，稍后再试`（源失效）/`声音没能启动，点一下重试`/`「名」没下载成功，检查网络后再试`/`「名」没下载成功，其余已下载`/`组合没保存成功，稍后再试`；按钮`知道了`；**不自动消失** |
| 页脚 | `sleep.footer.downloaded` | `已下载 N 个 · 本地 X MB · 缓存 Y MB`（`ByteText`：0 → `0.0 MB`，故判据用`缓存 0`/`已下载 N 个`前缀）；提示行`点左边图标开一层，拖动卡里的滑杆单独调音量；点名字可调音量/下载。` |
| 播放页/收藏/队列/设置/识曲 | 既有 identifier（S1/S2） | 收藏：`我喜欢的音乐`/`1 首`；播放页：`列表循环`/`单曲循环`/`随机播放`/`心动模式`、`播放列表`、`来自收藏`；设置：`跟随系统`、`清空播放缓存`、`识曲历史`/`最近播放`/`搜索历史` + `清空`/`确认清空`、心动组 `心动模式`/`不感兴趣`/`0 首`/`恢复被减少推荐的歌`；**无`助眠模式`**（D9）；识曲：`点一下麦克风`/`最近识过`/`第一次用`；下载：`还没有下载的歌` |

**与计划 §9.3 的差异核对（以实际落码为准；发现差异列给 lead，不自行改产品）**：见 §4.3（诊断实际字符串）与 §4.5（行为/文案差异）。**无 identifier 缺失**（§9.3 全部覆盖；另加 `sleep.preset.strip`/`sleep.category.strip` 容器 id 供测试）。**未实现项**：锁屏副标题之外无（sleep 锁屏写 `title=助眠模式`、`artist=层名摘要`、`album=整夜循环|定时中`，`NowPlayingItem` 无副标题字段——按现有契约已足够表达）。

### 4.2 坐标 / 区域 TBD（首跑 D-S01/D-S02 截图后回填；场景里带 `note: TBD ...` 的步骤）

| 项 | 当前占位（场景/脚本里） | 用在哪 | 校准方法 |
|---|---|---|---|
| 发现页 ☰ / 月亮 | `(0.10,0.10)` / `(0.90,0.10)` | D-S01/D-S02…/D-S06…/D-S11 | 看 `m7-ds01-01-discover.png`：44pt 按钮 + 左右 16pt 边距；OCR `发现` 标题中心辅助定 y（S2 `更多` 实测 0.90,0.10） |
| 助眠页返回 | `(0.08,0.095)` | 所有离开助眠页的步骤 | 系统 chevron（S1/S2 实测 0.08,0.09）；看 `m7-ds01-03-sleep-page.png` |
| 右上定时 / 下载与存储 | **无定时态**：`tap_text "定时"`（region `[0.62,0.04,0.86,0.15]`）；**倒计时态**：`tap_text ":"` 同 region（OCR 命中 `0:59`/`14:58`；备选坐标 `(0.79,0.095)`）；下载菜单 `(0.903,0.095)` | D-S04/D-S05/D-S06… | 看 `m7-ds01-03-sleep-page.png` 两个 trailing 图标：**顺序以实跑为准**（定时在前、菜单最右的初值）；菜单打开后 `m7-ds05-02-library-menu.png` 定菜单项位置；若倒计时态 OCR 冒号未命中 → 按该截图校准坐标并改场景（记 §8.3） |
| 组合条 y / 横滑 | 卡 y=`0.211`；左滑 `(0.88,0.211)→(0.10,0.211)` ×4；右滑 ×4 | D-S03（保存卡/自定义卡）；点`雨夜`（tap_text） | 看 `m7-ds01-03-sleep-page.png`：`搭配组合` 标题下卡高 78pt；`存下当前混音` 在 7 卡末尾（6 内置 + 保存）；`revealSaveCard` UI 用例最多 10 次横滑 → 必要时加到 5–6 次 |
| 分类胶囊 y / `雨` / `噪声` | y=`0.311`；`雨` 用 `tap_text`（region `[0.0,0.26,1.0,0.36]`）；`噪声` 前横滑 `(0.88,0.311)→(0.10,0.311)` ×2 | D-S02/D-S05/D-S08/D-S10 | 看 `m7-ds01-03-sleep-page.png`：8 胶囊横排（`自然`/`雨` 可见；`噪声` 在最右需横滑）；`tap_text("雨")` 取最短匹配（1 字胶囊） |
| 2 列声音卡行 y | `0.404/0.505/0.606/0.707`（行高 74pt + 12pt 间距；首行 y≈0.40） | 所有 toggle/slider 坐标 | 看 `m7-ds02-02-rain-grid.png`（雨 8 条 4 行）：用 `mtc_probe.py ocr --shot` 读每行名字中心 y；卡内 toggle 与名字同 y |
| 卡左图标 toggle | 左列 `x=0.127`、右列 `x=0.602` | 各轮开/关层 | 由名字 OCR 左边推：`toggle_center_x ≈ name_left_x − (26+8+8)/393`；或直接量 `m7-ds02-02-rain-grid.png` 图标块中心 |
| 卡内滑杆 | 左列 `x∈[0.22,0.44]`、右列 `x∈[0.72,0.94]`、`y=行 y+0.016` | D-S02 `雷声` 卡内滑杆 | 看 `m7-ds02-02-rain-grid.png`：名字下方滑杆（卡宽 174.5pt，图标 52pt 后为滑杆区）；拖 `雷声` 后进弹层看读数不再 70% |
| 混音条 reset / toggle | `reset (0.76,0.87)`、`toggle (0.90,0.87)`；区域 `[0.0,0.80,1.0,0.92]` | D-S04 暂停、D-S06/D-S07 暂停/恢复/重置 | 代码：`Spacer + reset(44) + toggle(44)`，toggle 最右（右 padding 16 → 中心 ≈0.903）；y 在 TabBar 上方（看 `m7-ds02-05-three-layers.png` 量混音条中心） |
| 自定义定时输入框 | 自动聚焦（**不点**）；`开始`/`取消` 用 `tap_text` | D-S04 / D-S04 锁屏 / D-S06 锁屏 | `SleepTimerDialogs` 自绘卡片（居中、顶部对齐、内容区顶 +24pt，maxWidth 320）+ `onAppear focused=true`（键盘弹出不挡）；若真机自动聚焦未生效（`到点后…` 提示不出现）→ 在 `m7-ds04-03`/`m7-ds04a-*` 截图量输入框 y 后改为 `tap` 输入框（勿点遮罩） |
| 保存组合 alert 输入框 | **用 `tap_text "给它起个名字"` 点占位文字聚焦**（备选坐标 `(0.50,0.50)`）；`保存` 用 `tap_text` | D-S03 | 系统 alert 居中（标题/说明/TextField/保存/取消）；alert 不自动弹键盘 → 必须点输入框（占位文字可 OCR 定位）；看 `m7-ds03-04-save-dialog.png`；`d_s03-name-typed` 确认输入成功 |
| 自定义组合删除 ✕ | `(0.36,0.19)`（首卡右上） | D-S03_relaunch | 卡 148×78pt 在 x≈16..164、y≈141..219；✕ 命中区 44pt 在右上 → 中心 ≈(142,163)→(0.36,0.19)；看 `m7-ds03r-01-relaunch-sleep.png` 校准 |
| 音量弹层大滑杆 | `y=0.84`、x≈0.10–0.71；`完成`/`删除`/`下载`/`打开这一层` 用 `tap_text`（region `[0.0,0.73,1.0,1.0]`） | D-S02/D-S05/D-S05_clean | 弹层高 300pt（top≈0.65，2026-12-18 为让 4 行全部可见可点由 220 调至 300）；`音量 N%` 读数在右；看 `m7-ds02-06-sheet.png` 校准 y（约 0.71–0.74） |
| 播放页进度条 | 初值 `y=0.762` 与 `0.778` **各左滑一次**（`(0.55,y)→(0.02,y)`；覆盖滑杆/下沿）；控制行 `PLAY_PAUSE` `y=0.86` | D-S06 / D-S11（seek 0 静默）与 pre 手动静默 | 按 `PlayerScreen`/`ProgressPane` 布局推算：底部栏 `ProgressPane`(slider≈634–662pt→y≈0.744–0.777)+`ControlPane`(56pt, y≈0.86)+队列行，底 padding 16+safe 34；看 `m7-ds06-08-player-paused.png` / `m7-ds11-10-player-playing.png` 校准；**验收看 `m7-ds06-paused-progress0.png` 时间为 `0:00` + 快照 `position < 3`**（双扫后仍 ≥3 → 校准 y 重跑，记 §8.3） |
| 诊断页 | `scroll_to "播放诊断"` → 点 → `tap_text "复制全部"` | 各 diag | 复制成功看 `diag-copy.txt` 非空 + `diag-ocr.json` 事件数；失败再退回截图 OCR |

### 4.3 诊断事件（**实际落码字符串**；真机证据 grep / OCR / 复制全文口径）

> 来源：`SleepEngine*.swift`、`SleepAssetStore.swift`、`SleepMixerLive.swift`、`SleepPresetStore.swift`、`AudioSessionArbiter*.swift`。`device_sleep_evidence.parse_sleep_diag_texts` 已按实际字符串解析（含 `sleep.mixer.*`、`sleep.preset:save:<uuid>` 等；与 §9.3 的差异见 §4.5）。

| 事件 | 含义 | 用在 |
|---|---|---|
| `sleep.start:presets=N,downloaded=N` | 助眠懒启动（读自定义组合 + 扫资产）；入页不 acquire/不联网 | 辅助；`downloaded` 与快照/下载数交叉 |
| `sleep.toggle:<id>:on|off|resume` | 开层/关层；**`resume`** = 定时停 retained 后点任意层恢复保留混音（实际落码新增） | D-S02/D-S04/D-S06/D-S07/D-S08/D-S10；`resume` 在 D-S04 用套组合恢复（不发 toggle）；`retained` 后点层才发 `resume` |
| `sleep.prepare:ok:<id>` / `sleep.prepare:failed:<id>:<reason>` | 冷层取流+装载+起播成功/失败；`reason` ∈ `offline`/`source`/`load`/`start` | D-S02（3 层 ok）、D-S05（wav ok）、D-S08（`failed:heavy-rain:offline`）、D-S10（2 层 ok） |
| `sleep.timer:set:<minutes>` / `sleep.timer:cancel` / `sleep.timer:fired` | 设/取消/到点（淡出开始或暂停到点清定时都记 `fired`） | D-S04（set≥2、cancel≥1、fired≥2）；D-S04 锁屏（fired 或 reconcile）；D-S07（fired==0、cancel≥1） |
| `sleep.fade:start` / `sleep.fade:done` | 30s 淡出开始/正常走完（`reconcile` 直接停/超时停时 `fade:done` 不发） | D-S04 前台（各 1）；D-S07（各 0）；D-S04 锁屏（0 或成对） |
| `sleep.stop:retained|idle` | 定时停保留层（`retainedAfterTimer`）/ 无层收尾（全关、重置、让位无层） | D-S04（retained=1、idle=0）；D-S07（idle=1）；D-S10（idle=1） |
| `sleep.yield:music|recognize` | 助眠被音乐/识曲抢占（旧 owner 让位；停声、取消定时/淡出、保留层/音量） | D-S06（music=1）；D-S06 锁屏（music=0） |
| `sleep.reconcile:<noop|fade|stop|cleared>` | 回前台/解锁按绝对时间校准：未到点 `noop`；到点<30s `fade`；超 30s `stop`（直接停 retained）；暂停/闲置到点 `cleared` | D-S04 锁屏（`fired` 或 `reconcile` ≥1）；D-S07（`noop` 可能） |
| `sleep.preset:save:<uuid>` / `sleep.preset:delete:<uuid>` / `sleep.preset:save:failed:<token>` / `sleep.preset:delete:failed:<token>` / `sleep.preset:recovered:backup` / `sleep.preset:load:failed:<token>`（token 见 `sleepFailureToken`：`offline/timeout/cancelled/noSource/identityRejected/decode/placeholder/encrypted/markup/permission/diskFull/fileMissing/verify/interrupted/cellularBlocked/platform:<x>/http:<code>/unknown[:<code>]`） | 自定义组合保存/删除成功/失败、`.bak` 恢复、双坏 | D-S03（save≥1；重开 delete≥1；failed==0） |
| `sleep.asset:playable:download|cache|remote|offline` / `sleep.asset:playable:failed:<id>:<reason>` | 起播取流命中 downloads / cache / 远程（并写缓存）/ 离线短路（不发请求）/ 远程失败（`SleepAssetFailureReason.token`：`offline`/`timeout`/`cancelled`/`decode`/`verify`/`markup`/`encrypted`/`http<code>`/`file`/`disk`/`permission`/`source`/`size`/`unknown`） | D-S05（download≥1）/ D-S06 / D-S08（download≥1、offline≥1、remote==0、failed==0）/ D-S10 |
| `sleep.asset:download:ok:<id>` / `sleep.asset:download:failed:<id>:<reason>` | 单条下载成功/失败（原因同上；`source`=URL 生成失败、`offline`=离线） | D-S05（ok≥9、failed==0）；D-S08（failed==0） |
| `sleep.asset:category:ok=N,failed=M` | 整类下载汇总（`ok` 含已下载/下载中跳过；`ok+failed == 分类总数`） | D-S05（`ok=8,failed=0`） |
| `sleep.asset:cache:trimmed=N` | cache LRU 淘汰（N>0 才发） | 真机 200MB 不触发；L 测覆盖 |
| `sleep.asset:cache:cleared` / `sleep.asset:downloads:removed` | 清缓存 / 删单条或删全部（`removeAllDownloads` 恒发） | D-S05_clean（cleared≥1、removed≥2） |
| `sleep.asset:refresh:downloaded=N,cacheBytes=N` / `sleep.asset:refresh:failed:<reason>` | 资产刷新（启动/下载后）；失败 | D-S05（downloaded=9）/D-S08（downloaded=1）/辅助 |
| `sleep.notice:<kind>`（`offline`/`sourceunavailable`/`audiounavailable`/`downloadfailed`/`downloadpartial`/`storage`；OCR 小写化） | 设置提示（警告级）；提示不自动消失 | D-S08（`offline`≥1） |
| `sleep.mixer.<load-failed|play-missing-layer|engine-start-failed|unavailable-platform|load-empty>[:id]` | 混音平台错误（`SleepMixerLive`；实际落码新增） | 全部音频轮次要求 `sleep.mixer.* == 0` |
| `sleep.file:<directories-failed|list-failed|list-entry-failed|write-invalid-name|write-failed|touch-failed|remove-failed|remove-all-failed|remove-all-list-failed|backup-exclusion-failed>[:id/area]` | 文件端口错误（`SleepAssetFileLive`；实际落码新增）；正常轮次应为 0 | 音频/资产轮次要求 `sleep.file.* == 0`（`d_s02_diag`/`d_s04`/`d_s05`/`d_s06`/`d_s07`/`d_s08`/`d_s10`） |
| `audio.owner:acquire:<owner>` / `release:<owner>` / `yield:<old>-><new>` / `stale-release:<owner>` | 三 owner 仲裁（acquire 同 owner 幂等也会记；**切换看 yield**）；`release` 仅匹配当前 owner；`stale-release` = 旧 owner 迟到释放（应 0） | D-S02（acquire/release sleep）；D-S06（yield 双向、acquire sleep≥2）；D-S06 锁屏（`yield:music->sleep==1`、`yield:sleep->music==0`、`stale==0`）；D-S07（acquire sleep≥1、stale==0） |
| `audio.session:deactivate` | owner=nil 时撤销会话（release 后） | D-S02/D-S04（retained）/D-S05 等离场；D-S06 锁屏期间不应出现（owner 仍 sleep） |

**OCR/复制口径**（`device_sleep_evidence.py --diag-ocr-json` / `--diag-text-json`）：按时间戳/事件头拼接去重（同 `(time, 事件头)` 且互为前缀只留最长；同秒不同事件不误去重）；输出 `sleep`（start/toggle/prepare/timer/fade/stop/yield/reconcile/preset/playable/download/category/cache/refresh/downloads_removed/notice/mixer）与 `owner`（acquire/release/yield/stale_release/deactivate/sequence）；`picks` 无（非本片）。**计数需与快照/手测交叉核对**（`prepare:ok` 与层数、`download:ok` 与文件数、`yield` 与互斥方向、`timer/fade/stop` 与截图）；漏读/多读 → 优先改复制全文；仍缺 → 如实记录，不静默放宽。

### 4.4 Demo 开关（仅 DEBUG + `JZ_DEMO=1`；**真机不认、不用于本片真机轮次**）

`JZ_SLEEP_OFFLINE=1`（离线；预置 `rain-on-window` 已下载；未下载播放 `.offline` 且零请求）、`JZ_SLEEP_SOURCE_FAIL=1`（未下载取流 `.decodeFailed`）、`JZ_SLEEP_DOWNLOAD_FAIL=1`（下载失败）、`JZ_SLEEP_RESET=1`（启动清 `Data/SleepPresets.json` + `.bak`，仅 demo 测试钩子；UI 用例用）、`JZ_DEMO=1`。`DemoSleep*` 只替换 mixer/asset/scheduler/source，**真实 `SleepEngine`/`SleepCatalog`/`SleepRules`/`AudioSessionArbiter`/`PlaybackEngine` 不换**；`JZ_SLEEP_*` 只在 `ios-v3/App/DemoSleep.swift` 与 `AppContainer+Sleep.swift` 读；产品/Release 不认 → 真机全部走真实 `SleepMixerLive`/`SleepAssetStore`/`SleepAssetFileLive`/`SleepSchedulerLive`/`SleepSourceAdapter`/`AudioSessionArbiter`。源失效/下载失败/离线由 `SleepAssetStoreTests`、`SleepEngineTests`、`SleepUITests.testSourceFailureAndDownloadFailureNotice`（`JZ_SLEEP_SOURCE_FAIL`/`JZ_SLEEP_DOWNLOAD_FAIL`）与 `testOfflineUndownloadedNoticeAndDownloadedStillPlays`（`JZ_SLEEP_OFFLINE`）覆盖；**真机不依赖这些开关**。

### 4.5 与计划 §9.3 的实现差异（列给 lead；不自行改产品，清单/证据已按实际校准）

1. **诊断字符串细化（§9.3 为概要）**：`sleep.toggle:<id>:on|off` 实际多 `resume`（retained 后点层恢复）；`sleep.preset:save|delete|failed` 实际为 `save:<uuid>`/`delete:<uuid>`/`save:failed:<token>`/`delete:failed:<token>`/`recovered:backup`/`load:failed:<token>`；`sleep.asset:playable|download` 实际带 `failed:<id>:<reason>`，另有 `sleep.asset:refresh:failed:<reason>`、`sleep.asset:refresh:downloaded=N,cacheBytes=N`；`sleep.mixer.*`（`load-failed`/`play-missing-layer`/`engine-start-failed`/`unavailable-platform`）为新增平台错误诊断；`sleep.reconcile:<noop|fade|stop|cleared>` 实际取值。→ 证据解析已全部按实际；**lead 已把计划 §9.3 回填为与实际一致**（`sleep.toggle:...:resume`、`sleep.reconcile:*`、`sleep.preset:*`、`sleep.mixer.*`、`sleep.file:*`），FR-TRACE 片 3 缺口同步（见 §4.5 末尾 18/19）。
2. **音乐起播让位的 phase/底栏**：`yieldToMusic` 后 `phase == paused`（`derivePhase`：active 非空、sounding 空）→ 底栏 `已暂停（N）`（不是 `已停止 · N 层保留`）；`retainedAfterTimer` 才显示 `已停止 · N 层保留`。`yieldToMusic` **取消助眠定时/淡出**（旧行为；D3/D5 未要求保留）。→ 证据 `d_s06_reenter_paused_resume` 按 `已暂停（1）` 核；不把 `已停止` 当 let 位预期。
3. **`sleep.timer:fired` 语义**：到点即记（淡出开始）；暂停时到点也记 `fired`（随后只清定时）；`reconcile` 到点也会记 `fired`。→ D-S04 前台 `fired==2`；暂停到点 `fired>=2` 且 `fade.start==1`。
4. **锁屏后台**：锁屏期间若 App 被系统挂起，解锁 `reconcile` 按 `elapsed>=30s` → `sleep.reconcile:stop` + `finishTimerStop(fadeCompleted:false)`（**无 `fade:start/done`**，直接 `stop:retained`）；若音频后台保持运行 → 正常 `fade:start/done`。两种都判「定时走完并停」；淡出是否可闻以机主耳听为准（`lock_fade_gradual_30s`）。
5. **`缓存 0` 文案**：`ByteText.megabytes(0)` = `0.0 MB` → 页脚实际 `缓存 0.0 MB`/`本地 0.0 MB`；§9.3/调研写 `缓存 0 MB`/`本地 X` 作概称。→ 判据用 `缓存 0` 前缀、`已下载 N 个` 精确。
6. **`存下当前混音` 条件**：仅 `layers` 非空时渲染（`canSavePreset`）→ D-S01（无层）不期望它；D-S03 先套 `雨夜` 再横滑找保存卡。
7. **混音条按钮顺序**：文本在左；右侧 `reset`（重置）在**左**、`toggle`（播放/暂停）在**最右**（`Spacer + reset + toggle`）；初版场景按相反猜测已校准（`reset 0.76 / toggle 0.90`）。
8. **自定义定时弹窗**：自绘卡片（非系统 alert；居中、顶部对齐、内容区顶 +24pt，键盘弹出不挡），`onAppear` 自动聚焦输入框；点遮罩会关闭 → 场景不点输入框，直接 `type`（仅 `开始/取消` 用 `tap_text`）。保存组合仍是系统 `.alert`：**不自动弹键盘** → 场景先用 `tap_text "给它起个名字"` 点占位文字聚焦，再 `type`（不要盲点坐标；盲点可能落空/点到别处）。
9. **定时后 `retained` 行为**：点任意层 = 恢复保留混音（不改层集合，`toggle:resume`）；套同层组合也恢复（2.4.108 修复）；重置：清层 + 84 音量回 0.7 + **保留定时** + 取消淡出 + `finishIdle`（`stop:idle`、`release:sleep`、`session:deactivate`）。
10. **`sleep.asset:playable:offline` 不记 `failed`**：离线短路是正常降级（非 failed）；`sleep.asset:playable:failed:<id>:<reason>` 只用于远程取流/校验/写缓存失败。→ D-S08 要求 `failed==0`、`offline>=1`、`remote==0`。
11. **标题/锁屏**：sleep 锁屏写 `title=助眠模式`、`artist=层名摘要`、`album=整夜循环|定时中`；`NowPlayingItem` 无副标题字段（与 S2 同一契约）；D-S06 锁屏按 owner 可见（title/artist）+ 不发音乐核；album 是否显示由系统决定（2026-12-19 裁判口径）。
12. **`sleep.timer` 不持久化**：引擎状态在内存（杀进程不保留混音/定时/自定义以外的状态；D-S03 只验自定义组合持久化）；`Data/SleepPresets.json` 是唯一落盘；无 `SleepState.json`。→ cleanup/post 不要求杀进程后保留混音。
13. **旧 `Library/Caches/SleepSounds` 3 个 legacy 缓存**：D-S05 清缓存会清掉（pre 记录 3 → post 0）；`Application Support/SleepSounds` 无旧下载（pre 断言 0）。若真机 pre 有旧下载 → `pre_sleep_clean` 红，先与 lead/老板确认。
14. **`audio.owner:acquire:<owner>` 同 owner 幂等也记**：诊断计数上 acquire 会大于 1（如 D-S06 多次 toggle/切 owner）；**切换方向只看 `yield:<old>-><new>`**，锁屏/迟到释放看 `yield`/`stale-release`；不把 acquire 精确次数当唯一判据。
15. **`sleep.notice:<kind>` 大小写**：`kind` 为 `SleepNoticeKind.rawValue`（camelCase）；截图 OCR 小写化 → `offline`/`downloadpartial` 等；复制全文保留原大小写，解析统一小写。→ 判据用 `offline`。
16. **自定义组合名 `raintest`**：为避免系统 alert 键盘自动大写/自动更正（UI 用例用 `mix2026`/`keep2026` 同理），场景输入小写 `raintest`；落盘可能是 `raintest` 或首字母大写 `Raintest`（取决于键盘行为）→ 证据按 `.lower()` 比较；`tap_text`/`expect_text` 对大小写不敏感（`mtc_runner` 小写化匹配）；真机 §8.1 记实际写入名。
17. **`sleep.mixer.load-empty` 与 `sleep.file:*`**：`SleepMixerLive` 还有 `load-empty:<id>`；`SleepAssetFileLive` 有 `sleep.file:*`（目录/写/删/备份排除失败）——§9.3 未列；解析已计数，音频/资产轮次要求 0（正常不应出现）。

18. **中断恢复与 sleep owner（FR-TRACE 片 3 诚实缺口；非 S3-7 承诺）**：音乐播放中来电（暂停、owner 仍 music）→ 中断期间开助眠（owner sleep）→ 通话结束 `interruption(false)` → `PlaybackEngine` 走 `.play` → `activateForPlayback` acquire(.music) → 音乐自动恢复、助眠让位（不叠声，但音乐会盖过刚开的助眠）；本片按「只改 `.play`/`.stopAudio`、不动 reducer」保留；D-S06 真机如遇按此观察并记 §8.3，不据此判红；若产品要求「中断恢复不抢 sleep」另开小改。
19. **`application/octet-stream` 依赖嗅探**：源若返回不可嗅探的 `application/octet-stream` 音频体，`SleepAssetRules.validate` 可能误杀；D8 真机不构造源失效；D-S09 探针记录 `content_type` 顺带核（未做则登记未验）。

### 4.6 首跑校准步骤（D-S01 后做，10 分钟）

1. 看 `m7-ds01-03-sleep-page.png`：用 `py -3.14 tools/dev/mtc_probe.py ocr --shot <png>` 读 `雨`/`搭配组合`/`雨夜` 等中心坐标 → 回填 §4.2 分类 y、组合卡 y；
2. 跑 `d_s02` 前先看 `m7-ds02-02-rain-grid.png`：读 `细雨/大雨/雷声/雨打窗` 四行名字中心 y → 回填行 y；由名字左边缘推 toggle x（或量图标块中心）；读混音条在 `m7-ds02-05-three-layers.png` 的中心 y 与 reset/toggle 中心 x；
3. 更新 `gen_sleep_scenarios.py`（或直接改 `M7_SLEEP_*.json`）中的常量后重生成；同时回填本表「实测」列（在真机记录 §8.3 写实际坐标），后续轮次复用；
4. 校准只改坐标/区域，**不改判据/阈值/期望文案**；若发现文案/identifier 与 §4.1 不一致 → 记录并回报 lead（不自行改产品）。

## 5 checks 对照表（`device_sleep_entry`；**61 项**；可选 `d_s09` 另 +1）

| # | check | 判据（机器） | 证据来源 |
|---|---|---|---|
| 1 | `pre_baseline` | pre 基线全字段（1 收藏/0 下载/0 搜索/0 最近/0 识曲/disliked 0/listLoop/0.35/system/12 秒/旧版 sha 64hex+记录>0+Music>0/各段 parse_error null/助眠组合 0） | `pre/snapshot.json` |
| 2 | `pre_sleep_clean` | 自定义组合 0；旧下载目录空（`audio_count==0`）且可读/无 stat 错；缓存可读/无 stat 错（旧版遗留文件名未知也允许，记录）；发现/图片/媒体缓存 0、URL 缓存不存在 | 同上 |
| 3 | `pre_quiesced` | `pre_after` 断点 `position<3s`（或无断点/自然播完）、设置/收藏不变、组合 0、disliked 0；PRE manifest `pre-discover` ok | `pre/snapshot_after.json`、`pre/manifest.json` |
| 4 | `d_s01_sidebar_entry` | 侧栏品牌/入口/副标题 + 进助眠页（`搭配组合`/`助眠`/`雨`/`河流`）+ 返回发现 + 月亮入口 + 再返回（11 判据） | `d_s01/manifest.json` |
| 5 | `d_s01_no_placeholder` | 无 `敬请期待`/`更多入口`/`陆续搬进来`（3 判据） | 同上 |
| 6 | `d_s02_three_layers` | `雨` 分类 + `正在播放(1)/(2)/(3)` + `大雨 + 雷声 + 雨打窗` | `d_s02/manifest.json` |
| 7 | `d_s02_sheet_volume` | 开`大雨`弹层：`音量 70%`/`关掉这一层`/`下载`/`完成`→拖大滑杆→无`音量 70%`→`完成`；开`雷声`弹层：`音量`+无`音量 70%`→`完成`（11 判据） | 同上 |
| 8 | `d_s02_close_one_layer` | 关`雷声`→`正在播放(2)`+`大雨 + 雨打窗` | 同上 |
| 9 | `d_s02_all_off` | 全关后无 `正在播放(` | 同上 |
| 10 | `d_s02_diag` | `prepare:ok` 含 3 层、failed 0；toggle on≥3/off≥3；playable failed 0/total≥3；owner acquire sleep≥1/release sleep≥1；`sleep.mixer` 0 | `d_s02/diag-ocr.json` |
| 11 | `d_s02_recording` | `manual/DS02.mov` 存在 ≥500KB、sha/bytes == audio-scan；有声 ≥12s、≥1 段 | 文件 + `d_s02/audio-scan.json` |
| 12 | `d_s02_manual_ear` | 4 项耳听全 ok（三层可闻/单层音量/关一其余继续/无爆音） | `d_s02/manual-report.json` |
| 13 | `d_s03_builtin` | 内置 `雨夜`/`海边` 可见、应用后 `正在播放(3)`+摘要；`prepare:ok` 3 层；mixer 0 | `d_s03/manifest.json`、diag |
| 14 | `d_s03_saved` | 保存弹窗/输入 `raintest`/`保存`/卡可见；快照 count=1、custom=1、names 小写后 == `["raintest"]`（键盘可能自动大写首字母，按小写比）、mix 3 层音量精确、valid、无 builtin 入盘；diag `preset:save≥1` | `d_s03/*`、`snapshot.json` |
| 15 | `d_s03_persisted_applied` | 重开后 `raintest` 可见→点它→`正在播放(3)`+摘要 | `d_s03_relaunch/manifest.json` |
| 16 | `d_s03_deleted` | 删后 `raintest` 不在、`雨夜` 仍在；快照 custom=0/count=0；diag `preset:delete≥1` | `d_s03_relaunch/*` |
| 17 | `d_s04_timer_menu_cancel` | 定时菜单（`定时关闭`/`15 分钟`/`自定义…`）、自定义弹窗（`自定义定时`/合法提示/`开始`）、`关闭定时`→回`定时`；diag `minutes` 含 1、`cancel≥1` | `d_s04/manifest.json`、diag |
| 18 | `d_s04_recording` | `manual/DS04.mov` ≥500KB、sha/bytes 一致；有声 ≥55s、时长 ≥80s | 文件 + audio-scan |
| 19 | `d_s04_fade_foreground` | manifest：`正在播放(3)`/淡出中/已停止/3 层保留/无正在播放；diag：set≥2、fired≥2、fade 1/1、stop retained≥1、mixer 0；fade 趋势：ok、drop≥6、monotonic、halves、post_silent、pre_audible、candidates≥1 | `d_s04/*` |
| 20 | `d_s04_retained_recover` | 停后套 `雨夜`→`正在播放(3)` | `d_s04/manifest.json` |
| 21 | `d_s04_paused_timer` | 暂停→`已暂停(3)`；暂停中到点仍`已暂停(3)`、无`已停止`、定时回`定时`；diag fired≥2、fade 1/1、retained≥1、idle 0 | 同上 + diag |
| 22 | `d_s04_manual_ear` | 淡出渐降/停后保留/暂停到点不淡出 3 项 ok | `d_s04/manual-report.json` |
| 23 | `d_s04_lock_setup` | `雨夜`→`正在播放(3)`→自定义 1 分钟（提示/开始） | `d_s04_lock/setup/manifest.json` |
| 24 | `d_s04_lock` | 解锁后 `已停止`+`3 层保留`、定时回`定时`；diag `stop:retained≥1` 且（fired≥1 或 reconcile≥1）；fade 0 或 start==done；mixer 0；manual 2 项 ok | `d_s04_lock/{setup,diag}`、diag、manual |
| 25 | `d_s04_lock_manual` | `lock_fade_gradual_30s` + `lock_ended_stopped` | `d_s04_lock/manual-report.json` |
| 26 | `d_s05_download_category` | 菜单可见/下载整类/`已下载 8 个`；快照下载恰 9（8 mp3+`white-noise.wav`）、`.mp3:8/.wav:1`、未知/其他空、每文件 >500B；diag `category ok=8,failed=0`、`download ok≥9`、failed 0、playable failed 0、mixer 0 | `d_s05/*`、snapshot、diag |
| 27 | `d_s05_single_wav_playable` | `噪声`/`白噪声`/`还没下载`/`下载`→`已下载到本地`+`删除`→`打开这一层`→`正在播放(1)`+`已下载 9 个`；快照有 `.wav`；diag `playable:download≥1`、`toggle:white-noise:on≥1` | 同上 |
| 28 | `d_s05_clean_actions` | `已下载 9 个`→单条删→`已下载 8 个`→清缓存`缓存 0`+`已下载 8 个`→删全部`已下载 0 个`+无 9；diag `cache:cleared≥1`、`downloads:removed≥2` | `d_s05_clean/*`、diag |
| 29 | `d_s05_no_music_pollution` | 收藏/下载记录/搜索/最近/识曲/旧版/disliked 不变（对 `pre_ref`）、心跳事件不增、断点静默、组合 0、`Download/Music`==pre、下载记录不含助眠 | `d_s05/snapshot.json` |
| 30 | `d_s05_clean_no_music_pollution` | 同上（clean 后快照） | `d_s05_clean/snapshot.json` |
| 31 | `d_s05_clean_deleted_files` | 下载 0 个/0 字节、缓存 0 个/0 字节、未知音频空 | 同上 |
| 32 | `d_s06_music_to_sleep` | manifest：收藏起播/进助眠/开层`正在播放(1)`；diag acquire music≥1、acquire sleep≥1、yield music->sleep≥1、prepare ok 含 rain-on-window、mixer 0 | `d_s06/manifest.json`、diag |
| 33 | `d_s06_sleep_to_music` | 收藏再起播`你比从前快乐`/MiniPlayer 恢复；diag yield sleep->music≥1、`sleep.yield:music≥1` | 同上 |
| 34 | `d_s06_reenter_paused_resume` | 再进助眠`已暂停(1)`→点`雷声`→`正在播放(2)`；diag yield music->sleep≥2、acquire sleep≥2 | 同上 |
| 35 | `d_s06_mini_hidden_restored` | 助眠页无`你比从前快乐`；恢复后有 | 同上 |
| 36 | `d_s06_manual_no_overlap` | 不叠声 3 项 ok | `d_s06/manual-report.json` |
| 37 | `d_s06_clean_quiet` | stale-release sleep 0；mixer 0；断点静默；收藏/下载/旧版/disliked 不变；组合 0；助眠下载 0 | `d_s06/snapshot.json` |
| 38 | `d_s06_lock_owner` | setup+diag 判据；diag acquire sleep≥1、yield music->sleep==1、yield sleep->music==0、`sleep.yield:music==0`、stale 0、mixer 0；断点静默；音乐侧；manual 5 项 ok | `d_s06_lock/*`、snapshot、manual |
| 39 | `d_s06_lock_manual` | 锁屏/远程键 5 项 ok | `d_s06_lock/manual-report.json` |
| 40 | `d_s07_leave_tab` | 切后台/切设置 Tab 回发现仍停助眠页、`正在播放(2)`、定时菜单`关闭定时`→取消（含 `ds07-cancel-tab`） | `d_s07/manifest.json` |
| 41 | `d_s07_background` | home 5s → `正在播放(2)` + 定时仍在（`关闭定时`→取消） | 同上 |
| 42 | `d_s07_pause_retains` | 暂停→`已暂停(2)`→离页再进`已暂停(2)`→定时仍在→恢复`正在播放(2)` | 同上 |
| 43 | `d_s07_lock` | 锁屏 10s 解锁后`正在播放(2)`+定时仍在；manual 3 项 ok；acquire sleep≥1、stale 0、mixer 0 | `d_s07/lock_diag/*`、diag、manual |
| 44 | `d_s07_reset_keeps_timer` | 重置后无`正在播放`/`已暂停`、定时仍在（`关闭定时`）→`关闭定时`→回`定时`；diag cancel≥1、fade 0、fired 0、prepare failed 0、ok 含 2 层、toggle on≥2、playable failed 0 | 同上 |
| 45 | `d_s07_manual` | 后台/锁屏继续 + 暂停保留 3 项 ok | `d_s07/manual-report.json` |
| 46 | `d_s08_setup` | setup 10 判据（清缓存→`缓存 0`→下载→`已下载到本地`→`已下载 1 个`→`正在播放(1)`）；before：下载 `rain-on-window.mp3` 1 个/缓存 0 | `d_s08/setup/*`、`d_s08/before.json` |
| 47 | `d_s08_manual` | 飞行下已下载有声 + 未下载提示 2 项 ok | `d_s08/manual-report.json` |
| 48 | `d_s08_diag_offline` | 提示持续/仍在播/`知道了`后消失；diag `playable:download≥1`、`offline≥1`、`remote==0`、`failed==0`、`notice.offline≥1`、download failed 0、mixer 0 | `d_s08/diag/*`、diag |
| 49 | `d_s08_notice_persistent_clean` | 提示持久+消除；快照下载 `rain-on-window.mp3` 1 个、缓存 0、音乐侧未动（`recent`/`events` 对 `d_s08/before.json`；收藏/下载等对 `pre_ref`） | `d_s08/snapshot.json`、`d_s08/before.json`、diag |
| 50 | `d_s10_long_play` | manifest 8 判据；快照缓存含 `heavy-rain.mp3`+`brown-noise.wav`、下载 1；diag prepare ok 含 2 层、playable failed 0、mixer 0；录屏 ≥470s/有声 ≥430s/≥2 段/sha 一致 | `d_s10/*`、snapshot、diag、audio-scan |
| 51 | `d_s10_seam_ear` | 耳听 4 项 ok（mp3/wav 无咔、无断、各 4 分钟） | `d_s10/manual-report.json` |
| 52 | `d_s10_data_sane` | 收藏/下载记录/搜索/识曲/旧版不变（对 `pre_ref`）；`recent`/`events` 对 `d_s08/snapshot.json` 不增；断点静默；组合 0 | `d_s10/snapshot.json`、`d_s08/snapshot.json` |
| 53 | `d_s11_regression` | 33 判据全过（收藏/播放页/队列/四模式/下载空态/识曲空态/设置心动组/无助眠入口/发现搜索/播放页回） | `d_s11/manifest.json` |
| 54 | `d_s11_data_sane` | 收藏/下载记录/搜索/识曲/旧版/disliked 不变、断点静默、listLoop、熟悉度 0.35、events≥pre_ref、组合 0、助眠下载 1 | `d_s11/snapshot.json` |
| 55 | `d_s11_lock_diag` | `d_s11l-player-page`（`播放列表`）+ `d_s11l-mode-listloop`（`列表循环`） | `d_s11/lock_diag/manifest.json` |
| 56 | `d_s11_manual` | 音乐 owner 锁屏歌名 + 远程 play/pause 控音乐 | `d_s11/manual-report.json` |
| 57 | `cleanup_actions` | 29 清理判据（删下载/清缓存/无自定义/清播放缓存/清三类历史/识曲空态/`0 条`/`0 首`） | `cleanup/manifest.json` |
| 58 | `cleanup_post_restored` | post==pre（收藏/下载/搜索/最近/识曲/外观/12 秒/模式/旧版/资产 0/缓存空/断点静默/事件≥pre/disliked 0/组合 0/`clean-cache.ok`） | `post/snapshot.json`、`cleanup/clean-cache.json` |
| 59 | `sleep_videos_present` | `manual/{DS02,DS04,DS10}.mov` 均存在 | 文件 |
| 60 | `sleep_video_integrity` | 三个录屏 sha/bytes 与对应 audio-scan 一致、≥最小字节（DS02/DS04 ≥500KB、DS10 ≥1MB） | audio-scan + 文件 |
| 61 | `sleep_shots_present` | `device/sleep/**/*.png` ≥60 张（场景共 125 个 `shot` 步骤 + 手动静默/校准补充；下限保守取 60） | 文件 |
| 可选 +1 | `d_s09_source_probe` | 仅当 `d_s09` 做了才出现：`source-probe.ok==true`、≥8 条且全 ok、许可结论非空、network 非空 | `d_s09/source-probe.json`、`d_s09/manifest.json` |

**entry 之外（`evidence_v3.py main()` 的 criteria）**：
- `g26-g27-sleep-drill.log`：本机 WSL `python3 tools/dev/g26_g27_sleep_drill.py --log evidence/v3-M7/g26-g27-sleep-drill.log`；必需行：`## G26`、`## G27`、`✔ M1`..`✔ M4`（G26/G27 各 4 条）、`真实仓库 G26：exit=0`、`真实仓库 G27：exit=0`、`G26/G27 变异演练通过`（HEAD 为演练时 HEAD，不硬判 == 被验 commit）。**仅 `want("sleep")`（`--device-slices sleep` 或空）才收**：日志缺失 → **追加红占位**（`ok=false`，reason 含「待生成」）；S1/S2 切片（`recognize`/`heartbeat`）与 `none` 预设备不追加（即使日志存在，已由 S3 selftest 钉住）；g24/g25 旧日志仍按 S1/S2 既有逻辑「存在即追加」，会出现在 sleep manifest（非本片 device 证据，未改 S1/S2 语义）。
- **S3 未跑 / 缺 `device/sleep`**：`--device-slices sleep`（或空）时 `device/sleep` 缺目录 → **红占位**（`ok=false`，reason 含「未跑/待生成」）→ **不得假绿**；S1/S2 切片（`--device-slices recognize` / `heartbeat`）不追加 `g26-g27` / `device/sleep`。`--device-slices pre`（真机前预设备）：不含 `g26-g27` / `device/sleep` → **7 条**（base 5 + g24 + g25），仅供施工核对，不用于判决。
- 最终 manifest 需含（顺序）：`local-verify.txt`、`gates.txt`、`swift-test.txt`、`build/a1-drill-result.log`、`build/v3-uitest.log`、`g24-recognize-drill.log`、`g25-heartbeat-drill.log`、`g26-g27-sleep-drill.log`、`device/sleep`（`criteria[2]` 仍是 `swift-test.txt`，`executed/failures` 回填）。

## 6 诚实限制（真机前预填；真机后口径变更与实测缺口见 §8.3/§8.4）

1. **U13 源可达性/许可未验（D-S09 默认不做）**：本轮不联网、不真机探针；84 条 `moodist.mvze.net` 源是否可达、Content-Type/大小、许可/归属**全部未验**；真机只验「已下载/缓存离线可播 + 未下载离线提示」；源可达性待老板批预算后 D-S09（单列）或 M9；`unverified` 已登记。**不得把「源可达」写成已验。**
2. **源失效/下载失败真机不构造**：按 D8 不碰真实源；4xx/5xx/超时/HTML/空/非音频/加密包/超限由 `SleepAssetStoreTests` 假 transport 与 `SleepUITests.testSourceFailureAndDownloadFailureNotice`（`JZ_SLEEP_SOURCE_FAIL`/`JZ_SLEEP_DOWNLOAD_FAIL`）覆盖；真机 D-S08 只验离线；`unverified` 登记。
3. **出声/混音/单层音量/淡出/接缝**：L/U 只验状态与文案；三层可闻、单层响度、30s 渐降、跨循环接缝、无爆音必须真机 D-S02/S04/S10；**耳听是主证据**，录屏音频包络只做辅助趋势/有声/时长；机器无法分离「哪一层」在响（三层可闻/单层变化靠耳听 + 状态 + 诊断 + 录屏声）。`unverified` 记「若录屏不含 App 内声/外录缺失，以耳听为主」。
4. **锁屏/后台/远程键**：定时在锁屏/后台走完、锁屏显示、远程键、双向不叠声、旧 2.4.110 必须真机 D-S04 锁屏/D-S06 锁屏/D-S07；锁屏后系统录屏会停 → 锁屏淡出靠耳听 + 诊断（`fired`/`reconcile` + `stop:retained`）+ 解锁截图；**若系统挂起 App 导致瞬间停/无淡出，按耳听如实判红**（不当 PASS）。远程 next/prev/seek 无法自动注入（iPhone 解锁需机主）→ 机主手动 + owner 诊断（`yield:sleep->music==0`）+ 音乐快照未启动 + 耳听互证。
5. **真实文件落盘/占用**：D-S05 用 `--snapshot-json` 只读核对 `Application Support/SleepSounds` 与 `Caches/SleepSounds` 文件名/大小/扩展名、`Data/Downloads.json`、`Download/Music` 计数；不拉取音频内容（不核音频字节）；真实下载走真实源（若某条失败 → 如实记录失败清单，不重试刷成功）。
6. **旧版遗留缓存/下载**：`Library/Caches/SleepSounds` 的 3 个 legacy 缓存（pre 记录）在 D-S05「清理播放缓存」时被清掉（缓存可丢；post 0）；若 `Application Support/SleepSounds` 有旧版已下载文件 → `pre_sleep_clean` 红，先与 lead/老板确认保留口径（D2 沿用旧目录；「删除全部已下载」会一并删除）；不默认迁移旧 `UserDefaults sleep.customPresets.v1`（D11）。
7. **整夜/长时/极端**：D-S10 仅 1 层 mp3 + 1 层 wav 各 4 分钟跨循环；不验整夜循环、低电量/来电/多任务/耗电内存曲线（M9/长测）；`unverified` 登记。
8. **杀进程不保留混音/定时**：引擎状态在内存（无 `SleepState.json`）；D-S03 只验自定义组合持久化；不要求杀进程恢复混音/定时；`Data/SleepPresets.json` 是唯一落盘。
9. **旧自定义组合不迁移**：按 D11 不读旧 key；升级后旧组合丢失（M9 再议）；`Data/SleepPresets.json` 只存自定义；内置 6 套不落盘。
10. **`sleep.timer` 仅内存**：杀进程/重启后定时不保留（引擎重建）；`reconcile` 只在同进程回前台/解锁时按绝对时间处理；不验跨进程定时。
11. **Demo/UI 覆盖而非真机**：源失效、下载失败、离线、`JZ_SLEEP_RESET` 等仅 DEBUG + `JZ_DEMO=1`；真机 Release 不认；`SleepAssetStore` LRU 200MB、单文件 200MB、`SLEEP_OFFLINE` 等由单测/UI 覆盖（真机 200MB 不触发淘汰）。
12. **坐标/OCR 首跑 TBD**：卡左图标/卡内滑杆/混音条 reset+toggle/右上图标/组合条横滑等坐标为按 `SleepMetrics` 推算的初值；首跑 D-S01/D-S02 截图后回填 §4.2；若多轮失败，按 §0.7 归档重跑（`recognition` 同样经验：OCR 折行/漏读 → 优先诊断页「复制全部」）。
13. **诊断 OCR 漏行/折行**：`sleep.prepare:failed:heavy-rain:offline`、`sleep.toggle:...:resume` 等长行易折行；**优先「复制全部」精确文本**（`--diag-text-json`）；复制失败再截图 OCR（按事件头拼接去重）；漏读 → 补截图/重跑 OCR，不改判据；仍缺 → 如实记录。
14. **`manual-report` 为证词**：耳听/锁屏/飞行由机主确认；裁判可打折，不能替代诊断/快照/录屏；反之机器判据也不能替代「真实出声/耳听淡出/接缝」；任一 `manual` 项 false → 对应 check 红。
15. **旧 `SleepSounds` 缓存清掉后 pre≠post**：`pre_sleep_clean` 允许旧缓存 3 个（记录实际）；`post` 要求助眠缓存 0；这是预期差异（缓存可删），不是「未复原」；`manifest.pre`/`post` 已分别记录并以 check 明确。
16. **`Data/HeartbeatState.json` 事件不随 cleanup 清空**：无清事件入口；post 只要求 `disliked 0`、可解析、`events >= pre`（`pre_ref` 为纯助眠轮次参照：PRE auto-resume 可能 +1；D-S06/D-S11 音乐播放会再涨）；睡眠本身不写心跳事件/最近播放/收藏/搜索/识曲/音乐下载。
17. **D-S09 探针不由 `device_sleep_evidence.py` 发起**：工具**不联网**；若老板批准，探针在工具之外按预算执行并写 `source-probe.json`；默认不做，登记 `unverified`。
18. **本轮不跑真机**：本清单/场景/工具/entry/selftest 为「真机前就绪」；`evidence/v3-M7/device/sleep/**`、`manifest.json`、`judge-s3.md` 由下一段生成；`manifest.json` 未冻结。
19. **中断恢复可能抢 sleep owner**（FR-TRACE 片 3 缺口）：见 §4.5-18；不在 S3-7 必验范围，D-S06 如遇按此观察登记，不据此判红；`manifest.unverified` 已登记。
20. **`application/octet-stream` 嗅探**（FR-TRACE 片 3 缺口）：源 Content-Type 不可嗅探时可能误杀；D-S09 顺带记录 `content_type`；未做则 `unverified` 登记。

## 7 交付状态（2026-12-18 真机前）

| 项 | 状态 | 证据 |
|---|---|---|
| 本清单 | **v1.0 真机前定稿**：21 个 `M7_SLEEP_*.json` 场景（**334** 个唯一 step id；`device/sleep` **61** 项 checks 逐项核）、pre/D-S01..D-S11/cleanup/post、手动轮/录屏/文件核对/预算/缺口/§8 回填模板；标识/文案/诊断已对齐落码与 `SleepUITests` | 本文件、`tools/dev/scenarios/mtc/M7_SLEEP_*.json` |
| 取证工具 | `tools/dev/device_sleep_evidence.py`：`--snapshot-json`、`--diag-ocr-json --shots`、`--diag-text-json --diag-text`、`--audio-scan-json --video`（30s 淡出趋势 + 能量/分段）、`--cleanup`、`--selftest`（**43 PASS**；含假 HouseArrest 端到端快照烟测 + `sleep.file:*` 解析）；只读、不联网。另已用合成 wav 实测 `--audio-scan-json`：① 42s 单次淡出 → `fade.ok=True`、`drop_db=17.91`、6 桶递减 `[-23.53,-25.19,-27.28,-30.03,-34.05,-41.44]`、`halves_declining=True`；② **按 D-S04 录制时间线**（19s 静音+110s 有声+30s 淡出+4s 静音+10s 恢复+~96s 静音，240s）→ `fade.ok=True`、`start=99.2/end=129.2`、`drop_db=17.91`、`candidates=2` 取淡出、`audible=120.2s/2 段`；`--diag-text-json`/`--cleanup` 实跑 | 工具自测输出 + 合成 wav 烟测 |
| evidence entry | `tools/dev/evidence_v3.py`：`device_sleep_entry`（**61 checks**；`--device-slices sleep`；缺 `device/sleep`/缺 `g26-g27` 日志 → **红占位**，不假绿；S1/S2 entry 未动） | `m7_s3_evidence_selftest.py` |
| entry 自测 | `tools/dev/m7_s3_evidence_selftest.py`：**97 PASS**（合成全绿 / 坏例必红 **61 组** + 时间链 2 项 + 场景一致性 2 项 + 可选 D-S09 3 项 / main 合成与 `--device-slices none` 7 条预设备（S3 实际用 `pre`：历史 g24/g25 免当前 commit 时间链，见 `evidence_v3.py`） / g26-g27 位（仅 sleep 切片；S1/S2 切片不混）/ S3 未跑红占位 / 真实 M6·S1·S2 entry 回归 / 工具自测） | 自测输出 |
| G26/G27 演练 | `evidence/v3-M7/g26-g27-sleep-drill.log`（12,603 B；sha256 `CFF3CD4F…`；2026-12-19 **01:19 +0800 在被验 commit `08b03f32` 上复跑**；HEAD=`08b03f32`（=被验 commit））：G26 M1–M4 + G27 M1–M4 预期红；真实仓库 G26/G27 0 命中（350 Swift 文件）；**23.4s**；本机 `gates.txt`（01:19）**23 道闸 + 23 场考试（46 项）全绿 177.9s**、`pbxproj` 120 对象/3 target、`swift test` **1375/0/0**、`verify.sh` 判据全过（`local-verify.txt` 01:19） | 日志（`g26_g27_sleep_drill.py`）、`gates.txt`、`swift-test.txt`、`local-verify.txt` |
| 裁判模板 / 请求 / 索引 | `tools/dev/judge-v3.md`「M7 片 3 助眠」段（追加；不写结论）；`evidence/v3-M7/judge-s3-request.md`（预设备）；`evidence/v3-M7/S3-EVIDENCE-INDEX.md`（草稿） | 本段文件 |
| 真机前停止线（本段完成） | 本机 verify 01:19（23+23 / 1375/0/0 / pbxproj 120）；G26/G27 01:19（08b03f32，23.4s，CFF3CD4F…）；CI run #76（id 50347047445，attempt 3）四 job 全绿：UI 107/0/0（Sleep 12/12，4452.5s）、IPA `JZ-Music-v2.5.0-08b03f3-r76-ios-unsigned.ipa`（4,997,206 B / `565E973A…`）；预设备 `manifest-pre-device-08b03f32.json`（7/7）；证据提交在 `08b03f32` 之后；`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 空 | `ci/`、`simulator/build/v3-uitest.log`、`ipa/`、`manifest-pre-device-08b03f32.json` |
| 真机段（下一段） | 真机轮次（D-S01..D-S11）、`device/sleep/**`、S3 成品 `manifest.json`、`judge-s3.md`、坐标校准/attempt 归档、U13 预算；CI sleep 模拟器截图未导出（workflow 精确匹配；非判据，真机截图为主） | — |

## 8 真机执行结果与新增发现（2026-12-19；真机段已回填）

> 被验代码 **`08b03f32`**（`commit_time=2026-12-19 01:14:13 +0800`）在真机阶段未改；`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 为空（证据/工具/文档提交均在其后）。真机执行 2026-12-19 11:40–15:20（+0800）。按老板 12-19 指示，执行顺序改为**先完成全部自动轮、后做需要人工配合的轮次**：pre → D-S01 → D-S03(+relaunch) → D-S05(+clean) → D-S02 → D-S04(+lock) → D-S06(+lock) → D-S07(+lock) → D-S08 → D-S10 → D-S11(+lock) → cleanup/post。
>
> `evidence/v3-M7/manifest.json`（生成 15:43 +0800）：**9 criteria 全 ok**（local-verify/gates/swift-test/a1/v3-uitest/g24/g25/g26-g27/device-sleep + ci）；`device/sleep` **61 checks 全 true**、`issues=[]`、**21 runs 全 PASS**；`optional_rounds={"ran":[],"skipped":["d_s09"]}`；`unverified` **19 条**（含过程缺口，与 §8.4 同序）；`first_captured_at=2026-12-19T03:40:08+00:00`（11:40:08+08）、`last_captured_at=2026-12-19T07:20:36+00:00`（15:20:36+08），均 ≥ `commit_time`；`device/sleep` 截图 568 张（manifest 顶层 3599 张，含历史/失败 attempt）；录屏 3 个：`manual/DS02.mov`（36,933,222 B；sha256 `5BA421D7…`）、`manual/DS04.mov`（57,179,638 B；sha256 `7E6247C6…`）、`manual/DS10.mov`（82,965,266 B；sha256 `380C9A39…`），sha/bytes 均与对应 `audio-scan.json` 一致。独立裁判结论见 §8.5。

### 8.1 已跑轮次（按实际执行顺序）

| 轮次 | 结果（passed/total） | captured_at（+08） | 关键事实 |
|---|---|---|---|
| pre | 快照 + **1/1** | 11:40:42 | 按老板批准清过旧助眠下载后：收藏 1 `你比从前快乐` / 下载 0 / 搜索 0 / 最近 0 / 识曲 0 / 订阅 0；listLoop / 0.35 / system / 12 秒；旧版 688 / sha `cd482791…`；SleepSounds 旧缓存 3 个（brown/pink/white-noise.mp3）；发现/图片/媒体/URL 缓存空；position=0；events=92（pre 阶段实际值） |
| d_s01 | **14/14** | 11:42:10 | 侧栏唯一入口、无占位、月亮入口、返回发现；8 分类/卡片/组合/无“存下当前混音”；坐标实测见 §8.3 |
| d_s05 | **17/17** | 12:16:09 | 整类下载“雨”8 个 mp3 + 单条 `white-noise.wav` → 9 个文件（8 mp3 + 1 wav，未知 0、other 0、stat_errors 0）；wav 起播 `正在播放(1)`；`Data/Downloads.json` 仍 0、旧版 688 不动 |
| d_s05_clean | **20/20** | 12:18:11 | 单条删除→8；清缓存→缓存 0 且下载仍 8；删除全部→0、目录空；诊断 `cache.cleared=1`、`downloads_removed=2` |
| d_s03 | **16/16** | 12:12:16 | 雨夜→3 层；保存自定义 `raintest`（mix heavy-rain 0.70 / thunder 0.25 / rain-on-window 0.45，落盘精确） |
| d_s03_relaunch | **10/10** | 12:13:37 | 杀进程重开仍在→应用→删除；custom 1→0；内置 6 套仍在 |
| d_s02 | **23/23** | 12:38:16 | 三层→音量弹层 70%→14%→卡内滑杆→关雷声→全关；诊断 prepare ok×3、playable cache×3、acquire sleep 3 / release 1、mixer 0；录屏 192.1s，有声 73.3s/1 段；耳听 4 项均 ok |
| d_s04 | **44/44** | 13:07:07 | 定时菜单/自定义 1 分钟/取消再设/60s 后 30s 淡出/已停止·3 层保留/套雨夜恢复/暂停→暂停中到点只清定时；diag set=3(分钟 [1,1,1])、cancel=1、fired=2、fade 1→1、stop retained=1、idle=0、mixer 0；录屏 409.7s，30s 淡出 `drop=16.73 dB`、6 桶递减、halves=true；耳听 3 项 ok |
| d_s04_lock/setup | **10/10** | 13:13:38 | 雨夜 3 层 + 自定义 1 分钟；停在助眠页 |
| d_s04_lock/diag | **7/7** | 13:16:32 | 解锁后“已停止·3 层保留”+“定时”；diag timer fired=1、fade 1→1、stop retained=1、reconcile 2、mixer 0；耳听 2 项 ok |
| d_s06 | **20/20** | 13:23:51 | 音乐↔助眠互斥、MiniPlayer 隐藏/恢复、再进点雷声恢复；owner acquire music/sleep=2/2、yield music→sleep=2 / sleep→music=1、sleep.yield:music=1；position=0；耳听 3 项 ok |
| d_s06_lock/setup | **11/11** | 13:52:11 | 第二次锁屏会话（第一次因 21 分钟才解锁导致 15 分钟定时走完；attempt 归档）；音乐+雨打窗+雷声 2 层+15 分钟定时 |
| d_s06_lock/diag | **11/11** | 13:55:51 | 解锁后“正在播放(2)”+“关闭定时”仍在；owner acquire sleep=2、yield music→sleep=1、yield sleep→music=0、sleep.yield:music=0、stale 0、mixer 0；position=0；手动 5 项（含“定时中”未显示披露）见 §8.3 #10 |
| d_s07 | **22/22** | 14:16:37 | 后台 5s / 切设置再回发现仍停助眠页 / 暂停再进保留 / 恢复；补听重跑 22/22；耳听 3 项 ok |
| d_s07/lock_diag | **14/14** | 14:19:24 | 锁屏 10s 解锁后仍“正在播放(2)”+定时在；重置清层且保留定时；取消定时回“定时”；diag toggle on=2、prepare ok×2、timer set=1 分钟 15 / cancel=1 / fired=0、fade 0、stop idle=1、owner acquire sleep=3、stale 0、mixer 0 |
| d_s08/setup | **10/10** | 14:22:07 | 清缓存→缓存 0→下载雨打窗→已下载 1 个→本地起播；before 下载仅 `rain-on-window.mp3`、缓存 0 |
| d_s08/diag | **8/8** | 14:25:43 | 飞行模式录屏（43.7s）+ diag：提示仍在→点“知道了”消失；`playable download=1/offline=1/remote=0/failed=0`；`notice.offline=1`；下载 1、缓存 0、recent/events 未变；录屏音轨 43.8s 连续有声 |
| d_s10 | **12/12** | 14:38:44 | 大雨 mp3 250s→仍“正在播放(1)”→关；棕噪声 wav 250s→仍播→关；缓存含 `heavy-rain.mp3`+`brown-noise.wav`，下载 1；录屏 673.4s、有声 525.3s/2 段（263.4s/261.9s）、耳听 4 项 ok |
| d_s11 | **33/33** | 14:50:25 | 收藏 1/播放页/队列来自收藏/四模式循环/下载空态/识曲空态/设置心动组 0 首+恢复按钮/无“助眠模式”/发现搜索；模式顺序按产品固定顺序校验；结束停在播放页 |
| d_s11/lock_diag | **2/2** | 15:17:45 | 解锁后播放页+列表循环；暂停+进度拖 0；Settings.playMode=listLoop（PlaybackSnapshot.mode 仍为 repeatAll，pre/post 同）、position=0、助眠下载 1、缓存 heavy-rain/brown-noise；耳听 2 项 ok |
| cleanup | **29/29** | 15:20:27 | 删除 D-S08 的 1 个下载、清助眠/播放缓存、无自定义、清识曲/最近/搜索历史、0 条/0 首、识曲空态；随后 `device_discover_evidence.py --clean-cache`；post 快照见 §8.2 |
| d_s09 | skipped | — | 未验（U13；需老板另批预算）；已进 `optional_rounds.skipped` 与 `manifest.unverified` |
| 预算 | 约 35–40 轮（估算，上限 60） | — | 含失败尝试/空跑/重录；未遇 429/403/验证码；D-S09 不在预算内 |

### 8.2 当前停点 / 交付状态

- **真机完成、数据复原**：post 快照（15:20 +0800）：收藏 1 `你比从前快乐` / 下载 0 / 搜索 0 / 最近 0 / 识曲 0 / 外观 system / 12 秒 / listLoop / 熟悉度 0.35 / 不感兴趣 0；旧版 688、`downloads.json` sha `cd482791…` 与 pre 一致；`Download/Music|Cover|Lyrics = 688/688/671` 未动；助眠下载 0、缓存 0、自定义组合 0；发现/图片/媒体/URL 缓存空；`PlaybackSnapshot.position=0`；`HeartbeatState` events 100（pre 92→post 100，为 D-S06/D-S11 播放音乐事件，允许增长）。
- **被验代码后产品零改动**：`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` = 空。真机阶段只改 `tools/dev/**`、场景 JSON、`docs/**`、`evidence/**`。
- **manifest**：`tools/dev/evidence_v3.py --round v3-M7 --code-sha 08b03f32 --device-slices sleep --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json` → 9 criteria 全 ok，`device/sleep` 61/61 checks true、issues=[]；`unverified=19`（含过程缺口与“锁屏定时中显示”平台差异，与 §8.4 同序）。`first_captured_at` 定义为 manifest entry 引用的轮次/必选快照/诊断/手动报告/audio-scan/录屏 mtime 的最早 `captured_at`；不含 `pre/snapshot_before_cleanup.json` 等附档与失败 attempt（附档 captured_at 为 03:32:35Z，仍 > commit）。
- **历史 g24/g25 口径**：两者是 S1/S2 历史演练日志（mtime 12-17），非本片证据；`--device-slices sleep` 与 `pre` 一样按历史演练处理（不套 S3 commit 时间链，保留 `historical_drill` 说明），使成品 9 criteria 全 ok；S1/S2 切片语义未改。
- **独立裁判**：第 1 轮 FAIL（`judge-s3-attempt1-FAIL.md`；仅 unverified 清单不对齐、证据包未提交冻结、D-S11 快照/时间链/预算等口径问题；产品判据 61/61、21 runs、9 criteria 全 ok 且裁判确认）。已按 MUST_FIX 修正并送复审，第 2 轮 `judge-s3.md` **PASS（MUST_FIX 无）**；判据全过 + 裁判 PASS，交付完毕。
- **回填文档**：`evidence/v3-M7/S3-EVIDENCE-INDEX.md`、`docs/dev/v3-M7-plan.md`（S3 状态/§9.7）、`docs/requirements/FR-TRACE.md`（M7-S3 状态）同步本清单 §8。S1/S2 索引、judge 文件、原始证据未动。

### 8.3 真机发现 / 判据校正（不改产品代码）

| # | 现象（真机） | 处置（工具/场景/判据） | 依据（截图/快照/诊断/录屏） |
|---|---|---|---|
| 1 | pre 不干净：`Application Support/SleepSounds` 有 **84 个 2026-11-25 旧助眠下载**（108,129,987 B）；`Caches/SleepSounds` 3 个旧缓存为 brown/pink/white-noise.mp3（与清单假定的 light-rain/heavy-rain/thunder 不同名）；发现/图片/媒体缓存非空、最近播放 1 条 | **经老板 12-19 明确批准 A**，走 App“助眠→下载与存储→删除全部已下载”删 84 个旧下载（不动 688 首旧音乐）；再按 §0.4 清 v3 缓存/最近并重拍 pre；清前快照与 UI 截图留档。D-S05 清缓存时旧缓存 3 个随之清除，属预期 | `pre/snapshot_before_cleanup.json`、`pre/snapshot.json`、`pre/pre-legacy-01..03-*.png`、`pre/clean-cache.json` |
| 2 | D-S02 首跑：OCR 读不出单字“雨”分类胶囊，实际没切到雨分类，三下点成 海浪/篝火/风；后续“大雨”又点到预设字幕，音量弹层未开 | 9 个场景的 `tap_text "雨"` 全部改为坐标 `(0.314,0.310)` + `expect_text "大雨"`（保留原 check id）；D-S02 首跑归档 `d_s02-attempt1`；空跑 23/23 后正式重跑 23/23 | `d_s02-attempt1/`、`d_s02/manifest.json`、`d_s02/m7-ds02-*.png` |
| 3 | D-S03 首跑：系统 alert 占位“给它起个名字”OCR 读成“给起个名学”，2 条判据误红；实际 raintest 已保存 | 定位区域用 OCR 可读的“起个名”作 needle（保留完整占位截图）；归档 `d_s03-attempt1`；先用 DS03_RELAUNCH 清掉旧自定义，再重跑 16/16 + relaunch 10/10 | `d_s03-attempt1/`、`d_s03/m7-ds03-04-save-dialog.png` |
| 4 | 真机“自定义定时”输入框**不自动聚焦**，`type 1` 落空、弹窗停在“请输入 1–720 分钟”；倒计时态 OCR 读不出 `:` | D-S04/D-S04_LOCK_SETUP 在输入前加 tap `(0.5,0.229)`；倒计时按钮改为 tap `(0.79,0.095)` + expect “关闭定时”（保留原 check id）；D-S04 空跑 44/44 后正式 44/44 | `d_s04/m7-ds04a-custom-timer.png`、`d_s04/manifest.json` |
| 5 | D-S02 音量弹层大滑杆初值 y=0.84 落在“关掉这一层”按钮上，一拖就关层并收起弹层；完成按钮在 y≈0.703 而 region 从 0.73 开始 | 实测弹层大滑杆 y=0.766（x 0.52→0.22）；“完成”region 改 `[0,0.62,1,1]`；不调任何阈值 | `d_s02/m7-ds02-06-sheet.png`、`m7-ds02-07-sheet-volume-changed.png` |
| 6 | 播放页进度条从轨道起始的滑动手势无效，必须从滑块拇指处开始拖；初版 D-S06/D-S11 lock_diag 的进度拖 0 会失败 | 改为右→左 22 个起点扫描（x=0.90→0.06，步长 0.04，y=0.767，终点 x=0.01），任一起点命中拇指即归零；D-S06/S11 快照 position=0 | D-S06 dry run 快照、`d_s06/snapshot.json`、`d_s11/snapshot.json` |
| 7 | D-S07 首轮空跑：脚本先点返回清掉发现栈路径，又期望切设置 Tab 回来仍停在助眠页，自相矛盾；现象并非产品丢状态 | 删除“先返回”的冲突步骤，改为在助眠页直接切设置→切回发现（路径恢复实测 2s 内）；再跑 22/22；后来暂停后从发现页月亮再进的步骤仍保留 | `.tmp_phone/d_s07_nav_probe`、`d_s07/m7-ds07-04-back-to-sleep.png`、`d_s07/manifest.json` |
| 8 | D-S11 首轮模式判据全红：产品固定顺序是 repeatOne→repeatAll→shuffle→heartbeat，起始是列表循环，脚本却按“单曲→列表→随机→心动”断言 | 在第一处模式断言前补 2 次不带判据的点击；6 个原 check id/期望文字不变，最终回到列表循环；重跑 33/33。**过程缺口：第一次失败运行未单独归档 attempt，被随后重跑覆盖，仅在此如实记录** | `d_s11/m7-ds11-05-mode-listloop.png`、`d_s11/manifest.json` |
| 9 | D-S06 锁屏首跑（setup 13:26:25）因机主约 21 分钟后才解锁，15 分钟定时已到点，解锁抓状态变成“已停止”而不是“正在播放(2)” | 归档整个 `d_s06_lock-attempt1`；第二次 setup 后机主锁屏 10s 即解锁，setup 11/11、diag 11/11；手动报告中的远程键/叠音证词与截图来自第一次会话，激活态诊断来自第二次（已在报告 detail 与本节披露） | `d_s06_lock-attempt1/`、`d_s06_lock/lockscreen-session1.jpg`、`d_s06_lock/setup|diag/manifest.json` |
| 10 | **D-S06 锁屏媒体卡未显示“定时中”**：截图实际显示“助眠模式 / 雨打窗 + 雷声”，不是歌曲；应用写 `MPMediaItemPropertyAlbumTitle=定时中`，但 iOS 26/27 锁屏媒体卡不显示 album 行 | 如实写入 `d_s06_lock/manual-report.json` 的 `lock_shows_sleep_owner` detail（owner 显示通过、定时中未显示）；加入 `manifest.unverified`（第 9 条）；**裁判第 1 轮裁定：不构成 S3 阻断，接受为平台显示限制、无需改产品/重出包**；本片口径改为「写入 album，是否显示由系统决定」，若老板坚持必须可见则另立产品变更并重出包重跑；不改代码、不伪造“已显示” | `d_s06_lock/lockscreen-session1.jpg`、`d_s06_lock/setup/m7-ds06l-02-setup-lock-ready.png`、`d_s06_lock/diag/diag-ocr.json` |
| 11 | D-S08 机主未口述听感，改为发 43.7s 录屏；手机 DCIM 最新录屏停在 12-17，群内录屏为 12-19 消息 | 用群录屏归档 `manual/DS08.mov` 并做音频扫描（43.8s 连续有声）；手动报告 operator 记“机主录屏（Agent 核对）”，不冒充口述；diag 8/8 | `manual/DS08.mov`、`d_s08/audio-scan.json`、`d_s08/manual-report.json`、`d_s08/diag/manifest.json` |
| 12 | g24/g25 历史演练日志（12-17）被 S3 成品 sleep 切片按 12-19 的代码时间链判红，manifest 出现 2 条历史红项 | `evidence_v3.py` 对 `--device-slices sleep` 的 g24/g25 采用与预设备相同的历史演练口径（移除 log_mtime、标 `historical_drill`），S1/S2 切片语义不变；manifest 9 criteria 全 ok；check 由 `m7_s3_evidence_selftest` 与重生成 manifest 复核 | `manifest.json` criteria[5]/[6]、`tools/dev/evidence_v3.py` |
| 13 | 录屏来源：D-S02/D-S04/D-S10 均由机主发到 IPA 发布群（12:40:47 / 13:09:14 / 14:41:09），手机相册最新仍在 12-17 | 从群取回原始文件、不转码，存入 `manual/DS0x.mov`；sha/bytes 与 `audio-scan.json` 互证 | `manual/DS02.mov`、`manual/DS04.mov`、`manual/DS10.mov` 及各自 audio-scan |

### 8.4 诚实缺口（与 `manifest.unverified` 19 条同序同标题）

> 以下与 `manifest.criteria[id=device/sleep].unverified` **同序、同标题**（判据要求“对齐”的单一清单）；括号内的过程事件按已发生事实记录，不据此单独判红，但不得写成已验。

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

### 8.5 证据包与裁判

- **manifest**（生成 2026-12-19 15:43 +0800）：`evidence/v3-M7/manifest.json`，9 criteria 全 ok；`device/sleep` 61 checks 全 true、runs 21 全 PASS、issues=[]；`optional_rounds={"ran":[],"skipped":["d_s09"]}`；`unverified` 19 条（与 §8.4 同序）；`first_captured_at/last_captured_at` 均晚于 commit（定义见 §8.2）；截图 568 张（本 entry）；3 个录屏 sha/bytes 互证。
- **check 定位**：`path` 键为 `device/sleep`；`checks` 61 项逐一对应 §5；`runs` 见 §8.1；`reports`/`manual_videos` 见 entry；`g24/g25` 历史演练标记 `historical_drill`。
- **被验代码零改动核对**：`git diff --name-only 08b03f32..HEAD -- ios-v3/ ios/` 为空。
- **独立裁判**：第 1 轮 **FAIL**（`judge-s3-attempt1-FAIL.md`）——确认 61/61 checks、21 runs、9 criteria 全 ok，但要求把 unverified 清单对齐、提交冻结证据、修正 D-S06 口径/D-S11 快照/`first_captured_at` 定义/预算说明等；已逐项修正并提交冻结，`judge-s3.md` 第 2 轮 **PASS（MUST_FIX 无）**。判据全过 + 裁判 PASS，交付完毕。
- **未判前不写 PASS**；交付状态以裁判结论为准。

### 8.6 复跑/交接提示（下一段）

- 被验 commit `08b03f32`；证据/工具/文档提交见后续 `git log`。真机测试后设备已复原（post，见 §8.2）。
- 若需重跑：先 `device_kill_app.py`；按 §8.1 顺序；D-S05/D-S08/D-S10 会重建下载/缓存，之后必须 cleanup + `--clean-cache` + post；D-S06/D-S11 后确保进度拖 0+暂停（脚本已做 22 起点扫描）。
- 工具：`device_sleep_evidence.py --selftest` 43 PASS；`m7_s3_evidence_selftest.py` 全 PASS（`scenarios=21 ids=334`）；场景已按 §8.3 校准（雨分类坐标、自定义输入框、倒计时按钮、弹层滑杆、进度扫描、D-S07/D-S11 断言顺序），不要回退这些修正。
- 清单 §4.2 的坐标初值可由 §8.3 的实测值覆盖；事件/缓存以快照为准。D-S06 “定时中”已按裁判第 1 轮裁定为平台显示限制，口径更新保留在 `manifest.unverified` 第 9 条。

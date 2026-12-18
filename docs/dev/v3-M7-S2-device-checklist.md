# M7 片 2 真机走查清单（心动模式：切模式/理由/五路信号/滑杆两端/不感兴趣/队列/锁屏接续/断网降级/冷启动/回归）

> 状态：**v1.1 真机段完成（2026-12-18 20:46；被验代码 `0ce2b1c2` 未改）**。本清单是「真机前停止线」交付物：把**必须真机**的判据（`docs/dev/v3-M7-plan.md` §0.2 T1–T11、§1.1 S2-1~S2-14、§8 契约/标识/缺口/停止线）拆成可直接照跑的轮次、场景、快照、录屏与机器判据；`tools/dev/evidence_v3.py` 的 `device/heartbeat` entry 逐项核本清单 §5 的 checks（**53 项**；真机前 56 项，去掉 h5_gap_normal/h5_manual_titles/h5_diag 三项，见 §8.3）。**真机执行结果见 §8**：`evidence/v3-M7/manifest.json` 8 criteria 全 ok、`device/heartbeat` 53 checks 全 true；真机口径/缺口见 §8.3/§8.4；独立裁判：三轮盲审后 **PASS（MUST_FIX 无）**（`judge-s2.md`；前两轮 FAIL 存档 `judge-s2-attempt1-FAIL.md`/`judge-s2-attempt2-FAIL.md`）。
> 目标：按 `docs/dev/v3-M7-plan.md` §1.1 S2-1~S2-14，用一台真机把心动全链逐条取证（FR-HB-001~008、FR-PLAY-005/007、FR-SET-008、D-06；相邻面：四模式/队列/播放/搜索/收藏/下载/设置/识曲回归）。
> 真机：iPhone 15（iOS 27.2.1）；被验包 = **下一段由 lead 指定被验 commit 的 CI 未签名包**（`tools/dev/ci_fetch_v3.py --sha <被验 commit> --round v3-M7 --require-success` → 全能签签名 → 安装，**保留旧数据**；包版本预计仍 2.5.0(1)）。**被验 commit / CI run / 包名在真机开始前回填 §7。**
> 设备操作串行：全部 `--lease lead-mtc`；同一时间只跑一个 `mtc_runner`；每轮先 `device_kill_app.py`（除本清单明确写「不杀 App」的 h7 衔接与机主手动段）。
> **证据目录**：`evidence/v3-M7/device/heartbeat/<轮>/`（下表轮次名即目录名）；手动录屏 `evidence/v3-M7/device/heartbeat/manual/{H5,H6}.mov`。`manifest.json` 的 `criteria` 含 `device/heartbeat`（`--device-slices heartbeat` 只收本片 + 本片 `g25` 演练位，不混 recognize/discover）。
> **时间链铁律**：代码 commit/push → CI 四 job 绿 → 取包签名装真机 → 跑轮次；**所有轮次/快照/诊断 OCR/手动报告/gap/清理报告的 `captured_at` 必须 ≥ 被验代码 `git.commit_time`**。`device_heartbeat_entry` 把全部 `captured_at`（含手动录屏 mtime）的最早时间挂到 `log_mtime`，由 `evidence_v3.main()` 的时间顺序铁律强制（早于 commit → 整条 `device/heartbeat` 判红）；`manifest` 同时输出 `first_captured_at` / `last_captured_at` 供裁判核对。证据提交在代码之后。
> **真机 vs 模拟器分工**：真机按本清单（真实五路数据、真实平台召回/取流、真实锁屏/后台、真实飞行模式、真实冷启动）。**Demo 开关**（`JZ_DEMO=1` + `JZ_HEARTBEAT_SIGNALS=seeded|cold`、`JZ_HEARTBEAT_PLAN=ok|fail`、`JZ_HEARTBEAT_FAST=1`、`JZ_HEARTBEAT_RESET=1`；仅 DEBUG + `JZ_DEMO=1` 生效，真机 Release 包不认）**不用于真机**；`JZ_HEARTBEAT_PLAN=fail` 的降级/规划失败提示由 `HeartbeatUITests.testPlanFailureShowsNoticeWithoutSpinning` + `swift test`（`HeartbeatEngineTests`）覆盖，作为真机的互补证据（见 §6、`judge-v3.md`）。
> **请求预算（红线）**：本片**不耗识曲通道**（无麦克风/无识曲请求）；按「外部网络请求轮次」计，**顺序执行、不并发、不重试刷成功**；遇 429/403/验证码/风控立即停并如实记录（不换方法重试）。详见 §0.6。

## 0 准备（真机阶段；USB 在线）

### 0.1 取包 / 签名 / 装包 / pre 基线快照

```powershell
# 0) 取被验包（CI 四 job 全绿；<sha> 由 lead 指定）→ 签名 → 安装（保留旧数据）
py -3.14 tools/dev/ci_fetch_v3.py --sha <被验 commit> --round v3-M7 --require-success
py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M7/ipa/<ipa 文件名>" --out build/signed

# 1) 杀 App（确保无内存诊断残留）→ pre 基线快照
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_heartbeat_evidence.py --snapshot-json evidence/v3-M7/device/heartbeat/pre/snapshot.json
```

**pre 基线必须满足**（不满足先按 §0.5 清/记录后重拍；`pre_baseline` 会核；期望值来自 S1 收尾状态）：
- `settings.values.playMode == "listLoop"`、`heartbeatOldShare ≈ 1/3`（|Δ| ≤ 0.002）、`recognizeSeconds == 12`、`appearance == "system"`；
- `favorites` 恰为 `["你比从前快乐"]`（1 首）；`downloads.completed_count == 0`（v3 `Data/Downloads.json` 无/空）；`search_history.count == 0`；`recent_plays.count == 0`；`recognize_history.count == 0`；`imports.count == 0`；
- `heartbeat.events_count == 0`、`disliked_songs_count == 0`（`Data/HeartbeatState.json` 不存在或空）；
- `legacy.downloads_sha256` 为 64 位 hex 且 `legacy_record_count > 0`、`file_counts["Download/Music"] > 0`（旧版 688 首原样；记实际值）；
- `audio_files.present == false`、`unexpected == []`、`recording_only_in_known == []`、`scan_errors == []`；
- 各段 `parse_error == null`（`settings/heartbeat/favorites/downloads/search_history/recent_plays/recognize_history/imports/playback_snapshot/legacy`）。

> 工具只读（HouseArrest `listdir`/`stat`/`pull`）；清理/复原只走 App 设置页与既有工具（`M7_HB_CLEANUP.json` + `device_discover_evidence.py --clean-cache`）。
> **若基线不干净**（例如上次走查残留了收藏/搜索/最近/下载/不感兴趣）：按 §0.5「清数据」把 v3 数据清到 pre 目标再拍 `pre`；**不要**卸载 App（会连旧版 688 首一起删）、不要删容器文件。

### 0.2 勿扰 / 音量 / 自动锁定 / 外部声源

- **外部声源：不需要**。本片全部走 App 自身播放（与 S1 识曲不同）；无需麦克风、无需 PC 放歌。
- **勿扰**：开「勿扰模式」（或至少关闭横幅/声音通知），避免通知横幅盖住播放页/队列弹层/诊断页 OCR。
- **媒体音量**：≥ 50%（h5 录屏靠系统内录；音量过低会让音频能量门槛误判）；不要静音。
- **自动锁定**：建议临时设为「5 分钟」或「永不」（h7/h4/h5 等有 ≥15 秒无触屏等待；h5 由机主手动锁屏，不受影响）；跑完恢复。
- **系统外观**：保持「跟随系统」；若设备处于深色，`跟随系统` 渲染为深色（S1 同况）——OCR 文案判据与深浅无关，截图留档即可。
- **网络**：Wi-Fi 稳定（或用手机热点，但 USB 走线不能断）；h6 需要机主手动切飞行模式（开飞行会断 USB，属预期）。
- **录屏**：机主用系统「屏幕录制」（控制中心）录 h5（约 22–28 分钟）与 h6（约 4–5 分钟：2 首预取 + 等末首自然播完）；录屏产物需能落到本机 `manual/`（`phone_latest_recording.py` 拉取，或机主发群后 `tools/notify/lark_fetch_media.py` 取）。**h6 录屏不要开麦克风**（只录 App 内录音频；若系统提示麦克风权限可拒绝）。

### 0.3 机主手动清单（只有这 4 类；其余自动轮由 Agent 跑）

| # | 哪一轮 | 机主做什么 | 备注 |
|---|---|---|---|
| 1 | h5 | **锁屏 + 录屏**：Agent 把 App 停在播放页（心动模式、有 upcoming）并说「开始」→ 机主开始屏幕录制 → 锁屏 → 等约 22–28 分钟（让 6 首以上自动播完）→ 解锁 → 停止录屏 → 把录屏交给 Agent | 期间尽量不碰手机；建议接电源；不要暂停/切歌 |
| 2 | h6 | **飞行模式 + 录屏**：Agent 把 App 停在播放页（心动模式、2 首预取就绪）→ 机主开始录屏 → 开飞行模式 → 等 2 秒 → **点「下一首」2 次**（间隔约 5 秒；切到 2 首预取歌）→ **停手，等第 2 首预取自然播完**（约 3–4 分钟）→ 结束约 10 秒内（现场算 ≤8s；若恰逢规划在途最坏 ≤18s）出现「暂时没有新歌了，已停在最后一首」→ 停 3 秒 → 停止录屏 → 关飞行模式 → 把录屏交给 Agent | 全程保持 App 在前台播放页；**不要按 Home/锁屏**；「下一首」是播放页底部右侧 ⏭；**不要在第 2 首播完后去点 UI 的下一首**（队尾且无 upcoming/非规划中时 `player.next` 是 disabled；`fallbackAtEnd` 由自然播完/锁屏 next/耳机 next 触发，见 §6-21） |
| 3 | h7 / prep / h3 / cleanup 前 | **清数据确认**：按清单确认当前 v3 数据状态（无收藏/无下载/无搜索/无最近/无播放事件/无不感兴趣/滑杆档位/模式）；按 §0.5 的说明**只走 App 设置与既有工具清除**，**不卸载、不删旧版** | h7 在 prep 之前（见 §0.5），由 Agent 自动轮完成；机主只需确认/知悉「设备上 v3 数据会被清」 |
| 4 | 数据准备（prep） | **可选协助**：6 首搜索/收藏/下载由 `M7_HB_PREP1..6` 自动轮完成；若某步因网络/UI 失败，机主可在 App 里手动补（搜 2 词、播 4 首、收藏 5 首、下载 3 首），以 `prep/snapshot.json` 的 `prep_data_ready`/`prep_old_pool` 为准 | 选歌见 §0.4；**避开 h7 已播曲目** |

### 0.4 数据准备（prep；真实五路数据；导入通道缺口登记）

**目标**：让 h4b（0.6）与 h1/h5 有真实信号——收藏 ≥3（本清单做 5）、下载 ≥2（做 3）、搜索 ≥2（做 6，带日期）、播放 ≥4（h7 已产生 ≥5 条已关闭事件）；导入歌单（第五路）IMP 未落地 → `Data/ImportedPlaylists.json` 不存在，**登记缺口**（`imports.count == 0`，`HeartbeatImportSignal` 通道由单测/Demo fixture 覆盖）。

**默认选歌（6 首、6 位不同主歌手；收藏 5 + 下载 3；下载 ⊂ 收藏）：**

| 搜索关键词（= prep 轮次） | 收藏？ | 下载？ | 主歌手（预期） |
|---|---|---|---|
| 你比从前快乐（恢复 pre 基线收藏；必须） | ✅ | — | 程小实 |
| 晴天 | ✅ | ✅ | 周杰伦 |
| 光年之外 | ✅ | — | 邓紫棋 |
| 江南 | ✅ | — | 林俊杰 |
| 十年 | ✅ | ✅ | 陈奕迅 |
| 演员 | — | ✅ | 薛之谦 |

- **结果**：favorites（新→旧）=`[十年, 江南, 光年之外, 晴天, 你比从前快乐]`；downloads（已完成）=`[晴天, 十年, 演员]`；old-love 候选并集 = 6 首 / 6 位歌手（`演员` 仅下载）；search history = 6 条、均带 `recorded_at`。
- **⚠ 选歌规则（必须遵守）**：**避开 h7 已播曲目**（h7 的 seed + p1..p5 = `h7_cold/snapshot.json` 的 `recent_plays.titles`）。原因：旧爱池新鲜度 48h（`HeartbeatRanker.isEligibleForOldLove`）会把近 48h 播过的曲目排除；h7 若已播过某首 prep 歌，该曲就不再是 eligible old candidate。h7 快照里出现过的歌：**从备选表换同歌手另一首**（如 周杰伦→稻香/七里香；邓紫棋→泡沫；林俊杰→修炼爱情；陈奕迅→浮夸/富士山下；薛之谦→丑八怪）。**`你比从前快乐` 必须保留**（pre 基线收藏，cleanup 要回到它）。
- **备选表**（换歌时同步改 `M7_HB_PREPn.json` 的搜索文本与 `prep{N}-favorited-visible` 的 `expect_text`；`prep{N}-row1-title` 自动记录实际标题）：
  `稻香`(周杰伦)、`七里香`(周杰伦)、`泡沫`(邓紫棋)、`修炼爱情`(林俊杰)、`浮夸`(陈奕迅)、`丑八怪`(薛之谦)、`体面`(于文文)、`后来`(刘若英)、`平凡之路`(朴树)。
- **硬门槛**（`prep_data_ready`/`prep_old_pool`/`prep_search_dated` 核）：favorites ≥5；favorites 主歌手 ≥4；downloads 已完成 ≥2；search ≥6 且全部带 `recorded_at`、≥5 个不同关键词；recent ≥4；已关闭播放事件 ≥4；**eligible old-love 候选 ≥5 且主歌手 ≥5**（= 收藏∪下载 − 近 48h 已播）。
- **不要动旧版**：不碰 `Documents/downloads.json`、旧版 `Download/{Music,Cover,Lyrics}` 既有文件。v3 下载文件名是 `歌手 - 歌名.ext`（无旧版 `[平台/后端]` 后缀），不会覆盖旧版文件；cleanup 删 v3 下载后 `Download/Music` 计数回到 pre。
- **prep 幂等性（失败处理）**：`heart` 是 toggle（重复点会取消收藏）；download 重复会去重/已存在。某 `PREPn` 失败时：先拍 `prep/snapshot.json` 看已成功项；**只补缺的项**（已收藏的别再点心形）；必要时用机主手动补；不要整批重跑 `PREP1..6`。

### 0.5 清数据冷启动怎么做（且不误删旧版）

**执行顺序（与任务给的列表不同，已论证）**：`pre → h7_cold → prep → h4/b → h4/a → h1 → h1/relaunch → h2 → h3 → h3/{restart,restore,restart2} → h5 → h6 → h8 → cleanup → post`。

**为什么 h7 在 prep 之前**：冷启动判定（`HeartbeatColdStart.isColdStart`）= 无收藏/下载/导入/有效搜索 **且已关闭播放事件 < 3**。App 没有「清空心动播放事件」的入口（`Data/HeartbeatState.json` 是唯一写者，只有不感兴趣恢复有 UI，事件不会清）；若要「prep 后冷启动」，只能删/改容器文件——违反本片「不删文件、清理走 App 设置/既有工具」纪律，且可能误伤旧版。→ 把 **h7 放在 prep 之前**：pre 之后设备上 v3 数据只有 1 条收藏（`你比从前快乐`）、0 下载、0 搜索、0 最近、0 事件、0 不感兴趣；h7a 只做两件事：**取消这 1 条收藏** + **从发现页榜单点一首起播**（不搜索/不收藏/不下载）。此时心跳冷启动前提天然成立（既无收藏/下载/导入/搜索，已关闭播放事件 ≤2——最多自动续播旧收藏 1 条 + 无）。
**不误删旧版**：全程不卸载 App、不删旧版 688 首与 `downloads.json`；cleanup 只删 v3 prep 产生的 3 个下载与 4 个额外收藏，最后 `legacy.downloads_sha256` 与 `file_counts` 必须回到 pre（`cleanup_post_restored` 核）。
**h3/h7/cleanup 的「清数据」动作**：
- 取消收藏：收藏页第 1 行心形（0.902, 0.259；TBD 校准）连点（h7a 点 1 次；cleanup 点 4 次，保留最后 1 首 `你比从前快乐`）；
- 不感兴趣：h3 内点「恢复被减少推荐的歌」→ `0 首`；h3/restart2 复核仍 `0 首`；
- 搜索/最近/识曲：设置 → 数据 → 各点「清空」→「确认清空」（cleanup）；
- 播放缓存：设置 → 清空播放缓存 → 确认（h6 前与 cleanup 各一次）；
- 发现页缓存：`device_discover_evidence.py --clean-cache`（cleanup 后；只删 `Library/Caches/{Discover,Images}` 与 URL 缓存，不碰 `Documents/Data` 与旧版）；
- **保留不动**：`Data/HeartbeatState.json` 的播放事件（App 自身行为日志；pre 0 条 → post ≥10 条属正常增长，`cleanup_post_restored` 要求 `disliked == []`、`events ≥ pre+10`、可解析）、`Data/PlaybackSnapshot.json`（cleanup 起始先暂停，断点保留）、旧版全部。

### 0.6 请求预算（整片；顺序、不并发、不重试刷成功）

**计数单位 = 「外部请求轮次」**（一次逻辑外发动作；App 内部同轮的平台并发不计为我们并发）：
- 搜索 1 轮 = 1 次 `SearchEngine.search`（4 平台并发 HTTP）；发现页首次加载 = 1 轮（7 个 section 并发）；热榜拉取 = 1 轮（缓存命中 = 0）；取流/预取 = 1 轮/首（含整首缓存落盘）；下载 = 1 轮/首（解析+下载）；召回规划 = 1 轮/次 `makePick`（内部最多 3 个查询 = 3 次搜索）；锁屏/后台自动接续同规则。

| 轮次 | 预计轮次 | 说明 |
|---|---|---|
| h7a | 2（发现页 1 + 取流 1） | 发现页首次加载；点榜单行起播（队列=整列榜单；`section-kuwoHot` 落缓存） |
| h7 | 2–4（召回 0–2 + 取流 5–6） | 热榜复用发现页缓存（0 轮）；第 5 首起非冷启动 → 召回 1–2 轮 |
| prep（p1..p6） | 9（6 搜索 + 3 下载） | 每次搜索 1 轮；下载 3 首 |
| h4b | 1 + 6 + 6 ≈ 13（搜索钢琴 1 + 6 召回 + 6 取流） | 0.6：pos1/3/6 新（recall），pos2/4/5 oldLove（不搜索） |
| h4a | 1 + 6 + 6 ≈ 13 | 0：6 首 recall + 取流（搜索历史 chip「钢琴」= 1 轮） |
| h1 | 1 + 7 + 7 ≈ 15 | 6 首 recall（+1 upcoming）+ 取流；搜索历史 chip 1 轮 |
| h2 | 2–3（1 召回 + 1–2 取流） | 收藏起播（取流 1）+ upcoming 1 首 |
| h3 | 4–6（2 召回 + 3 取流） | 3 次不感兴趣各换一首 |
| h5 | 12–14（6 召回 + 6–7 取流） | 锁屏连听 6 首；每首 1 召回 + 1 取流 |
| h6 | 4–6（2 召回 + 2 预取 + 取流） | 清缓存后：当前曲 + 2 预取；飞行后无请求 |
| h8 | 2–3 | 收藏行起播 + 1 首 upcoming |
| **合计** | **≈ 80–100 轮**（搜索类 ~35–45 轮；取流/预取/下载 ~40–45；发现页 1–2；热榜 0–1） | 上限：**整片 ≤120 轮**；可用 `prep` 后快照/登录平台限流现象判断 |

**红线**：① 顺序不并发（同一时刻只跑一个真机动作/脚本；`--lease lead-mtc`）；② 不重试刷成功——召回/取流失败按 App 降级语义如实记录（h6 的降级是判据，不是失败）；③ 遇 429/403/验证码/风控：**立即停、记录现象与平台、如实报**，不换平台/不换方法重试；④ 只允许「UI/坐标/OCR/截图失败」重跑该轮（重跑计入预算）；⑤ 本片不触发识曲通道（不点麦克风）。

### 0.7 每轮前后固定动作（Agent）

```powershell
# 自动轮通用（h7a/h7 衔接与 h5/h6 setup→机主段例外，见 §2）：
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/heartbeat/<轮> `
  --case <M7_HB_xxx> --lease lead-mtc --steps tools/dev/scenarios/mtc/<M7_HB_xxx>.json
# 诊断 OCR（本机；截图按从上到下顺序；必须在杀 App 前截完）：
py -3.14 tools/dev/device_heartbeat_evidence.py --diag-ocr-json evidence/v3-M7/device/heartbeat/<轮>/diag-ocr.json `
  --shots evidence/v3-M7/device/heartbeat/<轮>/m7-<tag>-diag-1.png,...（按顺序逗号分隔）
# 杀 App → 快照（快照名见 §1/§2）
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_heartbeat_evidence.py --snapshot-json evidence/v3-M7/device/heartbeat/<轮>/snapshot.json
```

- **诊断截图要点**：`diagnostics` 是内存 ring（`记录最近 200 条`，新的在上）；**必须在杀 App 前**跑到 设置 → 播放诊断 → `scroll_to "heartbeat.pick"` 截图。`--diag-ocr-json` 按「时间戳/事件签名」拼接去重；`picks` 输出为「截图顺序」= **新→旧**（证据侧翻成时间顺序）；建议 4–6 张连续向下截图覆盖全部 `heartbeat.pick`。若 `picks_total` 少于预期（OCR 漏读）→ 重截 1–2 张（不杀 App、不重跑轮次）。
- **h7a→h7 衔接**：h7a 结束 `home`（App 后台继续播 seed）→ **不要杀 App** → 拍 `h7_cold/before.json` → 直接跑 h7（`launch` 回前台）→ h7 结束再杀 App 拍 `h7_cold/snapshot.json`。
- **h5/h6**：`setup` 结束**不杀 App**，拍 `h5/setup/snapshot.json` / `h6/before.json`（h6 需 `caches.media.file_count ≥ 3`，不足则等 20–30s 重拍 before，仍不足见 §9 处理）→ 机主录屏 → `*_DIAG` 轮 → 诊断 OCR → 杀 App → 拍 `h5/snapshot.json` / `h6/snapshot.json` → 取录屏 → 手动报告 → gap 报告。
- **`h5/gap-report.json` / `h6/gap-report.json`** 的 `video_sha256` 必须等于 `manual/H*.mov` 真实 sha（`manual_video_integrity` 会重算）；`manual-report.video_bytes` 若存在须等于文件大小。**录屏拉取后不要再改/转码原文件**。

### 0.8 首跑 PROBE 校准与重跑规则

- 本片**不单设 probe 轮**（`optional_rounds.skipped = ["probe"]`）：h7a/h7 是第一批真实轮次，同时产出 **播放页（含理由条）/队列弹层（即将播放）/诊断页/收藏页/搜索页** 截图，用它们回填 §4.2 的 TBD（标题/歌手 y 带、理由条区域、即将播放行区、✕ 坐标、设置心动组计数区/滑杆 y）。
- **首跑顺序建议**：`pre` → `h7a` → `h7` → 看 `m7-h7-02..16` 截图 + `diag-1..5` 校准 §4.2 → `diag-ocr` 验 h7 的 `picks_total/coldstart` → 再往下跑 `prep`。
- **重跑规则**：
  - `h7_cold` **只能跑一次**（冷启动窗口唯一；重跑会因已有已关闭事件/旧爱池变化破坏冷启动）。**真机实际**：h7 首跑失败后经老板 13:59:44 批准 A 做了状态重置（清最近/搜索+删 HeartbeatState 主+.bak+单曲收藏 seed）并重跑一次（最终窗口只跑一次）；见 §8.3 #14。h7 首次若因坐标/OCR 判据红：**先修场景坐标**，若必须重跑，则需把设备 v3 数据手工清回 pre（取消收藏、清空搜索/最近/下载、**事件无法清**）→ 实际上**不可重跑**；因此 h7 的坐标尽量沿用 S1 实测值（0.225/0.766/0.30,0.84/0.107,0.104/0.90,0.10），并在 h7a 后立刻看一张截图确认。
  - `prep` 可单轮补跑（见 §0.4 幂等性）。
  - `h4/b`、`h4/a`、`h1`、`h2`、`h3`、`h5`、`h6`、`h8`、`cleanup` 可按轮次重跑；但 `h4/b` 依赖旧爱池（每重跑一次消耗 eligible old 候选），**若 h4b 重跑导致 oldLove 不足，需先补 prep 收藏（新的不同歌手歌）再跑**；`h5` 若录屏不足 6 首/缺曲，可重录（计预算，另起一段录屏）。
  - 任何重跑：保留失败尝试（`<轮>/attempt*/` 或改名归档），manifest 只认最终 `manifest.json`；失败原因写 §8。
- **结束后**：`h8` 结束 App 已暂停并保存断点（`playback_snapshot.position ≥ 3`，`h8_data_sane` 核）；`cleanup` 起手先暂停（auto-resume 会播）；若 `h8` 暂停未生效导致 `cleanup` 第一下点空：先手动暂停（MiniPlayer）再重跑 `cleanup`（`cleanup_actions` 会红）。

### 0.9 坐标说明

场景里所有坐标都带 `note: TBD ...`，并按 **S1 真机实测 / r8 截图 / M6 截图**给出初值（不是编造）：`0.225,0.86` 模式按钮、`0.766,0.86` 下一首、`0.397,0.86` 上一首、`0.573,0.86` 播放/暂停、`0.30,0.84` MiniPlayer、`0.107,0.104` 播放页收起、`0.08,0.09` 导航返回、`0.055,0.098` 搜索返回、`0.902,0.259` 收藏页第 1 行心形、`0.30,0.24` 收藏第 1 行标题、`0.90,0.10` 更多、`0.902,0.315` 搜索结果第 1 行心形、`0.25,0.31` 搜索结果第 1 行标题。**新增/拿不准的**（理由条区域、标题/歌手 y 带、即将播放行区与 ✕、设置心动组计数区/滑杆 y/滑杆端点、MoreMenu 不感兴趣行、下载页删除行 y）在 §4.2 列为 TBD，首跑后按截图回填。

## 1 轮次总表（执行顺序）

> `场景` 列 = `tools/dev/scenarios/mtc/<名>.json`；`出目录` = `evidence/v3-M7/device/heartbeat/<目录>`；`机主` = 该轮是否需要机主手动（h5/h6 为机主录屏轮，其余自动）；★ = 首跑后需用该轮截图校准 §4.2。

| # | 轮次（目录） | 场景 | 机主 | 机器产物（entry 必读） | 一句话判据 |
|---|---|---|---|---|---|
| 0 | `pre` | —（仅快照） | 确认基线 | `pre/snapshot.json` | S1 收尾干净基线（1 收藏/0 下载/0 搜索/0 最近/0 事件/列表循环/1/3） |
| 1 | `h7_cold`（+`h7_cold/prep`）★ | `M7_HB_H7A` → `M7_HB_H7` | 清数据确认 | `h7_cold/prep/manifest.json`、`h7_cold/before.json`、`h7_cold/manifest.json`、`h7_cold/diag-ocr.json`、`h7_cold/snapshot.json` | 冷启动：无收藏/下载/导入/搜索且事件<3 → 首两首 `热歌榜第 N 名` → 连听第 5 首前接管 → 无 fallback |
| 2 | `prep`（`prep/p1..p6`） | `M7_HB_PREP1..6` | 可选协助 | `prep/p{1..6}/manifest.json`、`prep/snapshot.json` | 真实数据：收藏 5 / 下载 3 / 搜索 6 带日期 / 事件≥4 / eligible old 候选≥5 不同歌手 |
| 3 | `h4/b` | `M7_HB_H4B` | — | `h4/b/manifest.json`、`h4/b/diag-ocr.json`、`h4/b/snapshot.json` | 滑杆 0.6：6 首里 **3 首 oldLove**、第 1 首新、无 fallback、6 首不重复/不连 3 同歌手 |
| 4 | `h4/a` | `M7_HB_H4A` | — | `h4/a/manifest.json`、`h4/a/diag-ocr.json`、`h4/a/snapshot.json` | 滑杆 0：6 首 **oldLove = 0**（全来自新通道）、无 fallback、6 首不重复 |
| 5 | `h1` + `h1/relaunch` | `M7_HB_H1` → kill → `M7_HB_H1_RELAUNCH` | — | `h1/manifest.json`、`h1/diag-ocr.json`、`h1/snapshot.json`、`h1/relaunch/manifest.json`、`h1/relaunch/snapshot.json` | 切心动：每首有理由、6 首不重复/不连 3 同歌手；杀进程重开仍「心动模式」+理由条；切回列表循环 |
| 6 | `h2` | `M7_HB_H2` | — | `h2/manifest.json`、`h2/snapshot.json`（诊断截图留档，不单独 OCR） | 队列=收藏整列只追加；弹层「即将播放 · 心动模式」+ 已播行；点 upcoming「播放」生效；上一首回队列前一项 |
| 7 | `h3` + `restart` + `restore` + `restart2` | `M7_HB_H3` → kill → `H3_RESTART` → kill → `H3_RESTORE` → kill → `H3_RESTART2` | — | 各 `manifest.json` + `h3/{restart,restore,restart2}/snapshot.json` + `h3/snapshot.json` | 三入口不感兴趣（理由条/更多/即将播放 ✕）→ 计数 `3 首` → 重启仍 `3 首` → 恢复 `0 首` → 重启仍 `0 首`；被点歌曲 ID 入库、当前曲不被 ✕ 打断 |
| 8 | `h5`（`h5/setup`、`h5/diag`、`manual/H5.mov`） | `M7_HB_H5_SETUP` → **机主锁屏录屏** → `M7_HB_H5_DIAG` | **锁屏+录屏** | `h5/setup/manifest.json`+`snapshot.json`、`h5/diag/manifest.json`、`h5/diag-ocr.json`、`h5/snapshot.json`、`h5/manual-report.json`、`h5/gap-report.json`、`manual/H5.mov` | 锁屏连听 6 首：音频 gap ≤2s（≥5 个 gap、≥6 段）、歌名 OCR 命中 ≥4/6、事件/最近 +6、队列只追加、诊断无 fallback |
| 9 | `h6`（`h6/setup`、`h6/diag`、`manual/H6.mov`） | `M7_HB_H6_SETUP` → **机主飞行+录屏** → `M7_HB_H6_DIAG` | **飞行模式+录屏** | `h6/setup/manifest.json`、`h6/before.json`、`h6/diag/manifest.json`、`h6/diag-ocr.json`、`h6/snapshot.json`、`h6/manual-report.json`、`h6/gap-report.json`、`manual/H6.mov` | 预取缓存就绪（≥3）→ 飞行下 2 首预取照播 → 末尾不回绕 + 提示 `暂时没有新歌了，已停在最后一首` → 诊断 `fallback:end`、无 list/replay/none |
| 10 | `h8` | `M7_HB_H8` | — | `h8/manifest.json`、`h8/snapshot.json` | 五 Tab/四模式/收藏 5 首/下载 3 首/搜索历史/设置 0 首/识曲空态/数据不污染；结束暂停+列表循环 |
| 11 | `cleanup` + `post` | `M7_HB_CLEANUP` → kill → clean-cache → 快照 | 清数据确认 | `cleanup/manifest.json`、`cleanup/clean-cache.json`、`post/snapshot.json` | 收藏回 1（你比从前快乐）、下载 0、搜索/最近/识曲 0、外观 system、滑杆 0.35（约 3 首里 1 首旧）、缓存空、旧版未动、不感兴趣清空 |

> 手动轮与自动轮分界：**只有 h5/h6 的录屏操作（锁屏/飞行/下一首/停录）与清数据确认是机主手动**；其余由 Agent 自动轮完成。录屏在 `manual/`；对应报告在 `h5/`、`h6/`。
> 可选轮：`probe` 跳过（`optional_rounds = {"ran": [], "skipped": ["probe"]}`）；`dark` 不做（S2 无深色专项，回归里跟随系统；登记 skipped/限制）；`d16` 不适用。

## 2 各轮执行

> 每轮通用：先 `device_kill_app.py`（除 h7 衔接 / h5·h6 setup→机主段）；`mtc_runner --lease lead-mtc --outdir <出目录> --case <场景名> --steps ...`；结束后按 §0.7 做 diag-ocr / 快照。**完整步骤以场景 JSON 为准**，下面只列关键动作、预期与失败处置。

### 2.1 pre（基线）

- 命令见 §0.1；期望值见 §0.1 清单。**不满足**：按 §0.5 清 v3 数据（收藏/搜索/最近/下载/不感兴趣；滑杆回「约 3 首里 1 首旧」；外观 system；模式列表循环）后重拍；无法清的事件（>0）则登记并在真机前换机/回滚。
- 机器 check：`pre_baseline`、`pre_no_audio_files`。

### 2.2 h7_cold（冷启动；★ 首跑截图校准用）

**h7a（`M7_HB_H7A` → `h7_cold/prep/`）**：`launch` → 收藏 → 取消第 1 行收藏（唯一 1 首）→ 期望 `还没有收藏` → 发现 → 滚到「酷我热歌榜」→ 滑一下 → `tap_row` 第 5 行起播（`seed`；队列=整列榜单、origin=chart；`section-kuwoHot` 进发现页缓存）→ `expect_var seed`（MiniPlayer）→ `home`。
- **不杀 App** → `--snapshot-json h7_cold/before.json`。**`before.json` 必须满足**（`h7_cold_precondition`/`h7_hot_cache_ready`）：favorites 0、downloads 0、search 0、imports 0、`heartbeat.events_count ≤ 2`、disliked 0、recent ≥1、`caches.discover.files` 含 `section-kuwoHot.json`、`audio_files` 干净；`h7_cold/prep/manifest.json` PASS（`h7a-tap-row`/`h7a-mini`/`h7a-favorites-empty` ok）。
- 若 `before.events_count > 2`（例如自动续播反复重播）：冷启动会被破坏 → 记录并停（不要硬跑 h7）。

**h7（`M7_HB_H7` → `h7_cold/`）**：`launch`（回前台，seed 仍在播）→ 点 MiniPlayer 进播放页 → 期望 `列表循环` → 点模式 → `随机播放` → 点模式 → `心动模式`（激活；`plannedCount=0`）→ 期望理由条 `不感兴趣` 可见 → 开「播放列表」→ 期望 `即将播放 · 心动模式` 与 `热歌榜第`（upcoming 第 1 行理由）→ 记 `h7up1` → 关 → **下一首 ×5**：每首记 标题/歌手/理由 + 截图；第 1、2 首期望 `热歌榜第`；第 5 首期望 **无** `热歌榜第`（接管）→ 收起播放页 → 设置 → 播放诊断 → `scroll_to "heartbeat.pick"` → 5 张截图（向下滚）→ 返回设置 → MiniPlayer 进播放页 → 点模式到 `单曲循环`（退出心动，防止 prep 期间后台推进队列）→ `home`。
- 随后：`--diag-ocr-json h7_cold/diag-ocr.json --shots m7-h7-diag-1..5.png` → `device_kill_app.py` → `--snapshot-json h7_cold/snapshot.json`。
- 预期/判定（`h7_hot_first`/`h7_takeover`/`h7_no_fallback`/`h7_tracks_unique_diverse`）：
  - 冷启动时已关闭事件数 `E0 ∈ {0,1,2}`（自动续播旧收藏 0 或 1 条 + seed 开事件）；p1、p2 必为热榜（冷启动仍成立）；p5 必已接管（非热榜）；哪几首是热榜取决于 E0 → **只硬判 p1/p2 热、p5 非热**；诊断 `coldstart.on ≥2`、`coldstart.off ≥1`、`hot ≥2`、`picks_total ≥5`、`fallback_total == 0`；
  - 5 首 pick（`recent_plays` 前 5）TrackID 不重复、无连续 3 首同主歌手；`h7-title-1..5` OCR 非空；
  - 理由条 OCR：`h7-reason-1/2` 含「热歌榜第」；`h7-reason-5` 非空、不含热榜、不含降级/规划文案。
- 若 `h7` 首跑因坐标红（例如标题/理由区域）：**先看 h7a/h7 截图修 §4.2 与场景**；h7 冷启动窗口不可重跑（见 §0.8）→ 如已破坏冷启动，登记缺口并在 §8 如实记录（不伪造）。
- 诊断 OCR 若 `picks_total < 5`：先多截 2 张补（不杀 App、不重跑）；仍不足 → 记录 `diag` 漏读情况（可重跑 h7 不可行 → 评估 h7 判红/缺口）。

### 2.3 prep（数据准备；`prep/p1..p6`）

- 每轮：`device_kill_app.py` → `mtc_runner --outdir .../prep/pN --case M7_HB_PREPn --steps .../M7_HB_PREPn.json`。
- 每轮步骤（`PREP1/3/4` 收藏；`PREP2/5` 收藏+下载；`PREP6` 仅下载）：`launch` → 发现 → `搜索歌曲` → 点「搜歌名」聚焦 → `type <关键词>` → `搜索` → 等待结果（`合并` 状态行）→ 记录第 1 行标题 →（下载：**长按第 1 行标题** → 菜单「下载」→ 底部面板「标准」→ 等约 30s → `下载完成` → `关闭`）→（收藏：点**搜索结果第 1 行心形**（0.902, 0.315）→ 切「收藏」tab → 期望该关键词出现在收藏列表）→ `home`。
- 全部 6 轮后：`device_kill_app.py` → `--snapshot-json prep/snapshot.json`。
- 预期/判定（`prep_runs`/`prep_data_ready`/`prep_search_dated`/`prep_old_pool`）：见 §0.4 硬门槛；`prep_runs` = 6 轮 manifest 均 PASS。
- 失败处置：见 §0.4「prep 幂等性」。下载若 30s 未完成：等 15s 看面板是否 `下载完成`（`expect_text` 只判一次；若超时该轮红 → 看截图/快照后只补该首，别重点心形）。
- 记住：h7 已播歌若与选歌重叠 → 换备选（§0.4）；`prep_old_pool` 会红并列出 eligible 候选。

### 2.4 h4b（滑杆 0.6 → 3 首 oldLove）

- 命令：`device_kill_app.py` → `mtc_runner --outdir .../h4/b --case M7_HB_H4B --steps .../M7_HB_H4B.json`（结束后做 diag-ocr → kill → 快照 `h4/b/snapshot.json`）。
- 场景关键：`launch`（模式=单曲循环，来自 h7 退出；App 可能 idle 或自动续播——不依赖）→ 设置 → `scroll_to 熟悉度 target_y=0.42` → **滑杆拖到最右** → 期望 `约 2 首里 1 首旧`（截图）→ 发现 → `搜索歌曲` → 输入 `钢琴` → 搜索 → 记第 1 行标题 → 点第 1 行起播（队列=搜索结果；模式仍单曲循环）→ MiniPlayer 进播放页 → 期望 `单曲循环` → 点模式 → `列表循环` → 点 → `随机播放` → 点 → `心动模式`（激活；`plannedCount=0`）→ 期望 `不感兴趣` → **下一首 ×6**（每首记 标题/歌手/理由+截图）→ 收起 → 设置 → 播放诊断 → `scroll_to "heartbeat.pick"` → 5 张截图 → 返回 → MiniPlayer → 点模式 ×2 回 `列表循环` → `home`。
- 预期/判定（`h4b_slider_right`/`h4b_old_love_three`/`h4b_six_unique_diverse`/`h4b_no_fallback`）：
  - 快照 `heartbeatOldShare == 0.6`（±0.005）；OCR `约 2 首里 1 首旧`；
  - 诊断（翻转成时间顺序后；`picks_total` 通常 6–8，前 6 条 = 已播）：**前 6 首里 `oldLove == 3`**、**第 1 首 ≠ oldLove**、全部 pick 的 reason 可识别（8 类内）；`picks_total - 6 ≤ 2`（多出为未播预取）；
  - 3 首 oldLove 的 OCR 理由条以 `你下载过`/`你收藏过`（或导入）开头（pos2/4/5）；新 pick 理由无降级文案；
  - `recent_plays` 前 6 首 ID 互不重复、无连续 3 首同主歌手；无 fallback；退出到列表循环。
- **`picks_total` 口径（重要）**：`lookahead=2`；6 次「下一首」期间每次起播都会补 1 首预取 → 6 次 next 后诊断通常有 **6–8 条 `heartbeat.pick`**（前 6 条 = 已播的 p1..p6；多出的 0–2 条 = 未播的 upcoming 预取；第 7 位（0.6 图案）本身是 old 位，所以多出的 p7 可能也是 oldLove）。**比例只按前 6 首（已播）判**：`h4b_old_love_three` 数 `picks[:6]` 的 `oldLove == 3` 且第 1 首非 oldLove；`h4a_no_old_love` 数 `picks[:6]` 的 `oldLove == 0`；`picks_total` 记实际（6–8；`upcoming_planned = picks_total-6 ≤2`）。若 `picks_total < 6`（规划没跟上/OCR 漏读）或 `>8` → 先补截图/核对 `recent` 前 6 与诊断，不静默放宽。
- 失败处置：若 oldLove 只有 2：看诊断里第 5 首 channel 是什么（recall → 旧爱池不足/被 recall 抢先；`prep_old_pool` 是否 ≥5；h4b 前是否旧爱池被别的轮次消耗——h4b 是 prep 后第一轮，正常不会）。修复方式：补 prep 收藏（新歌手）后重跑 h4b（计预算）；**不要**改判据放宽到 2。

### 2.5 h4a（滑杆 0 → oldLove = 0）

- 命令：`device_kill_app.py` → `M7_HB_H4A` → diag-ocr → kill → `h4/a/snapshot.json`。
- 场景关键：`launch`（列表循环）→ 设置 → `scroll_to 熟悉度` → **滑杆拖到最左** → 期望 `全是新歌`（截图）→ 发现 → `搜索歌曲` → 点**搜索历史 chip「钢琴」**（`chooseHistory` 直接提交；不重新输入）→ 等待结果 → 记第 1 行 → 点第 1 行起播 → MiniPlayer → 期望 `列表循环` → 点 → `随机播放` → 点 → `心动模式` → 期望 `不感兴趣` → **下一首 ×6**（记 标题/歌手/理由+截图）→ 收起 → 诊断截图 5 张 → 返回 → MiniPlayer → 点 ×2 回 `列表循环` → `home`。
- 预期/判定（`h4a_slider_left`/`h4a_no_old_love`/`h4a_six_unique_diverse`/`h4a_modes`）：快照 `heartbeatOldShare == 0.0`；OCR `全是新歌`；诊断 `picks_total` 6–8（前 6 已播 + 0–2 未播预取）、**前 6 首 `oldLove == 0`**、所有 pick reason 可识别、`fallback_total == 0`；前 6 首 ID 不重复、无连续 3 首同主歌手；模式链路完整。
- 失败处置：若出现 oldLove：说明 recall 候选为空导致回退到 oldLove（网络/搜索异常）→ 看截图/诊断；重跑 h4a（计预算）；若因旧爱池里有「未播过」的 old 候选且 recall 正常，`oldLove` 不应出现（new 位置先 recall）。

### 2.6 h1（切模式 + 理由 + 连听 6 首 + 重启保留）

- 命令：`device_kill_app.py` → `M7_HB_H1` → diag-ocr → kill → `h1/snapshot.json` → `M7_HB_H1_RELAUNCH` → kill → `h1/relaunch/snapshot.json`。
- 场景关键：h1（列表循环、滑杆沿用 0）→ 发现 → 搜索历史 chip「钢琴」→ 结果 → 第 1 行起播 → 播放页 → 期望 `列表循环` → 模式 → `随机播放` → 模式 → `心动模式` → 期望 `不感兴趣` → **下一首 ×6**（每首记 标题/歌手/理由 + 截图）→ 收起 → 诊断 5 张 → 返回 → MiniPlayer → 播放页（仍 `心动模式`）→ **暂停**（保存断点位置 >3s）→ `home` → kill → 快照 `h1/snapshot.json`（`playMode=heartbeat`、`playback.position ≥3`、`mode=heartbeat`）。
- relaunch：`launch`（应自动恢复播放：`position≥3` 且剩余 ≥8）→ MiniPlayer → 播放页 → 期望 `心动模式`、`不感兴趣`、`播放列表` → 点模式 → `单曲循环` → 点 → `列表循环` → 收起 → `home` → kill → 快照 `h1/relaunch/snapshot.json`（`playMode=listLoop`）。
- 预期/判定（`h1_mode_and_reason`/`h1_six_unique_diverse`/`h1_mode_persisted`）：
  - 6 首每首 OCR 理由非空、无降级/规划文案；诊断 `picks_total ≥6`（通常 7–8：前 6 已播 + 1–2 未播预取）、reason 全识别、`fallback_total == 0`；
  - `recent_plays` 前 6 = 6 个不同 TrackID；无连续 3 首同主歌手；`h1-title-1..6` 与 `recent` 标题宽松匹配（`_titles_match`）；
  - 模式持久化：h1 快照 `playMode=heartbeat`、`playback.mode=heartbeat`、`position ≥3`；relaunch manifest 三项 ok；relaunch 快照 `playMode=listLoop`。
- 说明：h1 在滑杆 0 档运行（`h4a` 之后沿用），**默认 1/3 比例由单测/UI 测试钉住**（`HeartbeatMixTests`、`HeartbeatEngineTests`、`SettingsUITests.testHeartbeatFamiliaritySliderAndDislikeCount`）；真机只判两端（0 / 0.6）+ h1 记录实际 channel（不硬判默认比例）。见 §6。
- 失败处置：`h1r` 未自动恢复（无 MiniPlayer/未播）：多为 h1 暂停未点到或 position<3（`h1_mode_persisted` 会红）→ 看 `m7-h1-16-paused.png`；重跑 h1+relaunch（计预算）。`h1-title` 匹配失败多因 OCR 截断（`…`）：`_titles_match` 已做双向包含；若仍失败，看标题区域（§4.2）后重跑。

### 2.7 h2（队列：已播+即将播放 / 点播 / 上一首 / 只追加）

- 命令：`device_kill_app.py` → `M7_HB_H2` →（诊断截图 `m7-h2-diag-1..4.png` 留档；`h2/diag-ocr.json` 非必需）→ kill → `h2/snapshot.json`。
- 场景关键：`launch`（列表循环；可能自动续播 h1 的 p6）→ 收藏 → 记第 1 行 `fav0`（=十年）→ 点第 1 行起播（队列=收藏整列 `[十年, 江南, 光年之外, 晴天, 你比从前快乐]`，origin=来自收藏）→ MiniPlayer → 播放页 → `列表循环` → 模式 → `随机播放` → 模式 → `心动模式` → 开 `播放列表` → 期望 `即将播放 · 心动模式`、`来自收藏`、`fav0` 在队列列表（已播/当前行）、`播放` 可见 → 记 upcoming 第 1 行 `up1` → 点该行 `播放` → 5.5s 后期望播放页标题 = `up1` → 再开队列 → 期望 `即将播放 · 心动模式`、`fav0` 与 `up1` 都在队列列表 → 关 → 点 `上一首` → 5s 后期望 `心动模式`，记 `prevtitle` → 收起 → 诊断 4 张 → 返回 → MiniPlayer → 点 ×2 回 `列表循环` → `home` → kill → 快照。
- 预期/判定（`h2_queue_view`/`h2_previous`/`h2_append_only`/`h2_data_sane`）：
  - 弹层：`即将播放 · 心动模式` / `来自收藏` / `播放` 可见；`fav0` 在弹层；点 `播放` 后当前= `up1`；再开弹层 `fav0`、`up1` 仍在队列；
  - 上一首：`prevtitle` 匹配收藏中某首、≠ `up1`，且快照 `playback_snapshot.index == 4`（= 收藏第 5 项 = 你比从前快乐）→ 队列前一项；
  - 只追加：`playback_snapshot.titles` 前 5 == `favorites.titles`（新→旧），长度 ≥6，`titles[5]` == `up1`；`origin == "favorites"`，`mode == "heartbeat"`（h2 结束切回 `listLoop` 的快照里 `mode` 记 listLoop；`origin`/`titles` 保持）；
  - 数据：收藏/下载/旧版不变；`playMode=listLoop`。
- 说明：**「末尾不回」不在 h2 判**（在线心动始终补位，不会到末尾）：真机由 **h6 末尾停住**（`h6_tail_no_wrap`：`index=count-1`、`position≈duration`、末曲≠首曲）+ 单测 `testHeartbeatStopsAtEndInsteadOfWrapping` / `HeartbeatEngineTests` + UI 覆盖；h2 的「已播」= 队列保留已播行、`上一首` 回前一项。
- 失败处置：`prevtitle` 不符：看 `m7-h2-10/11.png`；若 `上一首` 点到播放/暂停（坐标偏移）→ 校准 `0.397,0.86` 后重跑 h2（计预算）。`up1` 点播后当前未变：看 `m7-h2-07/08.png`（`播放` 区域/是否点到别处）→ 校准 `UPCOMING_PLAY`。

### 2.8 h3（不感兴趣三入口 + 计数/恢复/重启保留）

- 命令：`device_kill_app.py` → `M7_HB_H3` → kill → `h3/snapshot.json` → `M7_HB_H3_RESTART` → kill → `h3/restart/snapshot.json` → `M7_HB_H3_RESTORE` → kill → `h3/restore/snapshot.json` → `M7_HB_H3_RESTART2` → kill → `h3/restart2/snapshot.json`。
- 场景关键（`M7_HB_H3`）：`launch`（列表循环，应自动续播 h2 的 `你比从前快乐`；若未恢复见失败处置）→ 点 MiniPlayer → 播放页 → `列表循环` → 模式 → `随机播放` → 模式 → `心动模式`（种子=当前曲；`plannedCount=0`）→ 期望 `心动模式`/`不感兴趣` → 记当前 `t0` → **点理由条「不感兴趣」** → 5s → 记 `t1`（应≠t0）→ 期望 `不感兴趣` 仍在 → **点右上「更多」** → 期望 `更多`、`不感兴趣`（弹层底部行）→ **点弹层「不感兴趣」** → 5s → 记 `t2`（应≠t1）→ 开 `播放列表` → 期望 `即将播放 · 心动模式`、记 upcoming 第 1 行 `u0`、期望 `播放` → **点第 1 行 ✕**（0.883,0.155 TBD）→ 3.2s → 期望 `即将播放 · 心动模式` 仍在、记新第 1 行 `u1`（应≠u0）→ 关 → 期望当前仍 = `t2`（`expect_var t2`）、`不感兴趣` → 收起 → 设置 → `scroll_to 熟悉度` → 期望 `心动模式`、`不感兴趣`、**`3 首`**（心动组计数区）、`恢复被减少推荐的歌` → `home`。
- `H3_RESTART`：`launch` → 设置 → 滚到熟悉度 → 期望 `3 首` + 恢复按钮可见 + `不感兴趣` → `home`。
- `H3_RESTORE`：`launch` → 设置 → 滚 → 期望 `3 首` → 点 `恢复被减少推荐的歌` → 期望 `0 首` → `home`。
- `H3_RESTART2`：`launch` → 设置 → 滚 → 期望 `0 首` → `home`。
- 预期/判定（`h3_strip_dislike`/`h3_more_menu_dislike`/`h3_upcoming_dislike`/`h3_disliked_songs_match`/`h3_artists_penalized`/`h3_state_deltas`/`h3_settings_count`/`h3_restart_keeps`/`h3_restore_clears`/`h3_restart_after_restore`）：
  - t0/t1/t2 两两不同；u0≠u1；`t2` 在点 ✕ 后仍在播放页（当前不被 ✕ 打断）；`3 首` OCR；
  - 快照：`disliked_songs` 恰 3 个（含 t0、t1 的 TrackID；t2 不在；第 3 个 = u0）；`disliked_artists ≥2`；`events +2`、`recent +2`（✕ 不新增播放）；重启后 `disliked_songs/artists` 与 h3 一致；恢复后清空；恢复后重启仍清空。
  - 不感兴趣歌手 ×0.15 的「同类减少」在真机只做**被点曲不再出现 + 计数/恢复**；「×0.15 降权 / 同歌手连点」由单测（`HeartbeatRankTests.testDislikedArtistPenalized`、`HeartbeatEngineTests`）覆盖；真机 h3 记录 3 个被点歌手但不硬判「后续同类变少」（结构上：不感兴趣歌手只降权、不硬排除；硬排除的是被点歌曲；且「连点同歌手」在不连 3 同歌手硬规则下天然难构造）→ 见 §6。
- 失败处置：h3 起始未自动续播（无 MiniPlayer）→ h2 结束时 `playback.position` 可能 <3（`h2` 在 `prev` 后 5s 才收起+诊断+切模式，正常 ≥10s）；若未续播：改为先点收藏第 1 行起播再进心动（需改场景，或手动重跑 h2 末尾后重跑 h3）；`t0` 若≠你比从前快乐但仍有 3 个不同/计数正确，不影响判据（`t0` 只用于 ID 映射，必须出现在 recent 里；若 t0 未在 recent → `h3_disliked_songs_match` 红）。`3 首` 未命中多因计数区 y 偏移 → 看 `m7-h3-10-settings-heartbeat.png` 校准 `HEARTBEAT_COUNT_REGION` 后重跑 h3+后续（计预算；或只重跑 h3 与三重启轮）。

### 2.9 h5（锁屏连听 6 首；机主录屏；长等待）

> **真机实际未按本节录屏执行**：iPhone 锁屏后系统录屏停止 → 老板 2026-12-18 选 B/A：h5 不录屏、无 H5_DIAG，锁屏连听（约 47 分钟，实际新增 11 条已关闭事件/11 个不同 TrackID）用 App 状态取证（`h5_events_and_append`/`h5_data_sane`）；gap/歌名 OCR/诊断环登记为未验。以下为原设计留档。

**A. setup（自动；`M7_HB_H5_SETUP` → `h5/setup/`）**：`launch`（若 h3 收尾停在中途，App 可能 idle 或自动续播；不依赖）→ 收藏 → 记收藏第 1 行 `fav0`（=十年）→ 点起播（队列=收藏整列，orign=来自收藏；模式=心动（h3 后持久化）→ 自动激活 `plannedCount=0`）→ 11s → 期望 MiniPlayer 标题 `fav0` → MiniPlayer → 播放页 → 期望 `心动模式`、`不感兴趣` → 等 7s（规划+预取）→ 开 `播放列表` → 期望 `即将播放 · 心动模式`、`播放`、记第 1 行 `up1` → 关 → 保持在播放页（**不要 home、不要杀 App**）。
- 随后：`--snapshot-json h5/setup/snapshot.json`（**开始录屏前**拍；`h5_events_and_append` 以它为前值）。确认 `playback_snapshot.mode == "heartbeat"`、`origin == "favorites"`、`index == 0`、`item_count == 5`。
- **B. 机主（手动；锁屏+录屏）**：见 §3.1；Agent 说「开始」→ 机主操作 → 完成后告诉 Agent。
- **C. diag（自动；`M7_HB_H5_DIAG` → `h5/diag/`）**：`launch`（回前台）→ 收起播放页（`0.107,0.104`）→ 设置 → 播放诊断 → `scroll_to "heartbeat.pick"` → 6 张截图（向下滚）→ `home`。
- **D. 收尾**：`--diag-ocr-json h5/diag-ocr.json --shots m7-h5-diag-1..6.png` → `device_kill_app.py` → `--snapshot-json h5/snapshot.json` → 拉录屏 → `discover_manual_verify.py`（见 §3.1）→ `--gap-json h5/gap-report.json --video manual/H5.mov --envelope-txt h5/audio-envelope.txt`（可选包络留档）。
- 预期/判定（`h5_gap_normal`/`h5_manual_titles`/`h5_events_and_append`/`h5_diag`/`h5_data_sane`）：
  - gap：`gaps_count ≥5`、`max_gap_seconds ≤ 2.0`、`audible_segments ≥6`、`audible_total_seconds ≥120`、`duration_seconds ≥180`；**正常路径**任一 gap >2s → 判红（如实记录，不调阈值迁就；先看 `gaps[]` 与 `audio-envelope.txt`/录屏帧确认是否曲内静音段误判：若确为曲内安静段，登记并在 §8 说明，再决定是否重录；不改 `--audible-dbfs` 来「过」）。
  - 手动报告：`expect` 键 ≥5、命中 ≥4/6 首（锁屏歌名 OCR；框选/深色不影响；题名可被截断 → 命中 4 首即可，实际记录命中数）；`duration_sec ≥180`。
  - 事件/队列：`events` 增量 ≥6（其中 completed ≥5）、`recent` 增量 ≥6、`playback.index` 增量 ≥6、队列前缀不变且长度 ≥前值+6、mode 仍 heartbeat、origin 不变；收藏/下载/旧版不变。
  - 诊断：`picks_total ≥6`、`fallback_total == 0`、reason 全识别、`coldstart.off ≥1`、无 `fallback:end`。
  - 数据：`heartbeatOldShare == 0`、收藏 5、下载 3、旧版不变。
- 失败处置：录屏不足 6 首（`events` 增量 <6 或 gap <5）：重录（等更久，如 30–35 分钟）；计预算。锁屏歌名 OCR 命中 <4：看 `h5/frames` 与录屏确认锁屏是否显示 Now Playing；若设备不显示歌名（系统行为）→ 登记限制，可改用「手动报告 expect=心动模式/歌词…」不可行 → 以 `h5_manual_titles` 红或重录（保持诚实）。gap 超 2s：先查是否曲内静音；若确为接续慢，判红并记录（不重试掩盖；重录一次确认是否偶发，写入 §8）。`picks_total` 漏读：多截 2 张再 OCR（不杀 App）。

### 2.10 h6（飞行模式：已预取可接 + 末尾提示不装死；机主录屏）

**A. setup（自动；`M7_HB_H6_SETUP` → `h6/setup/`）**：`launch`（模式=心动，idle/可能自动续播）→ 设置 → 滚到 `清空播放缓存` → 点 → `确认清空`（清掉之前轮次的 MediaCache，保证「只有当前曲 + 本次 2 首预取」在缓存里，离线降级才可判定）→ 收藏 → 记第 1 行 `fav0`（=十年）→ 点起播（队列=收藏整列；模式=心动 → 激活 `plannedCount=0`）→ 11s → MiniPlayer → 播放页 → 期望 `心动模式`、`不感兴趣` → 等 8s → 开 `播放列表` → 期望 `即将播放 · 心动模式`、`播放`、记第 1 行 `up1`、第 2 行 `up2` → 关 → 保持在播放页。
- 随后：`--snapshot-json h6/before.json`。**必须满足**（`h6_prefetch_ready`）：`caches.media.file_count ≥ 3`（当前曲 1 + 预取 2；清缓存后）、`playback_snapshot.origin == "favorites"`、`mode == "heartbeat"`、`index == 0`、`item_count == 5`、upcoming 2 行已记且不同、`h6/setup/manifest.json` 对应判据 ok。
  - 若 `media.file_count < 3`：**不杀 App、不切歌**，等 20–30 秒重拍 `h6/before.json`；仍 <3 → 预取未全部落盘（网络慢）→ 再等；若始终不足 3 → 说明预取落盘异常，h6 判红并登记（不要带病去飞）；或重跑 h6 setup（先清缓存重来，计预算）。
- **B. 机主（手动；飞行模式+录屏）**：见 §3.2。
- **C. diag（自动；`M7_HB_H6_DIAG` → `h6/diag/`）**：`launch`（回前台；此时应停在播放页、末尾停住 + 提示）→ 收起播放页 → 设置 → 播放诊断 → `scroll_to "heartbeat.pick"` → 5 张截图 → `home`。
- **D. 收尾**：`--diag-ocr-json h6/diag-ocr.json --shots m7-h6-diag-1..5.png` → `device_kill_app.py` → `--snapshot-json h6/snapshot.json` → 拉录屏 → `discover_manual_verify.py`（§3.2）→ `--gap-json h6/gap-report.json --video manual/H6.mov`。
- 预期/判定（`h6_prefetch_ready`/`h6_manual_fallback_notice`/`h6_offline_prefetch_played`/`h6_tail_no_wrap`/`h6_diag_fallback`/`h6_gap_audible`/`h6_data_sane`）：
  - 手动报告 `ok=true`：expect `暂时没有新歌了`、`已停在最后一首`、`心动模式` 全命中；forbid `暂无新歌`、`暂时选不出下一首`、`先按列表继续` 0 命中（证明走的是尾端 `fallback:end`，不是列表/重播/无源，且不静默）；
  - 离线播放：`recent` 新增含 `up1`、`up2`；`events` 新增 ≥2（含 `up1`；`up2` 自然播完时通常 **+3** 且含 `completed=true` 的 `up2` 事件）；`recent` 增量 ≥2；
  - 末尾不回：`playback_snapshot`：`mode=heartbeat`、`origin=favorites`、`item_count = 前值+2`、`index == item_count-1`、`position ≥ duration-0.6`、`titles` 前缀不变、末曲=`up2` 且≠首曲（未回绕）；
  - 诊断：`picks_total ≥2`、`heartbeat.fallback:end ≥1`、`list == 0`、`replay == 0`、`none == 0`、reason 全识别；
  - gap：`audible_segments ≥3`（当前曲尾段 + 2 首预取）、`audible_total_seconds ≥10`（辅助证据；h6 的 gap 含机主按键时延，不做 ≤2s 判）；
  - 数据：收藏 5、下载 3、旧版不变、`heartbeatOldShare == 0`。
- 失败处置：观测到 `暂无新歌，先按列表继续`（`fallback:list`）：说明当时队列不是末尾（例如点 ✕/换队列/预取只有 1 首）→ 看 `h6/before.json` 的 `item_count`/`index` 与 `h6/setup` 截图；重跑 h6（先清缓存重来，计预算）。飞行下预取曲未播（`recent` 无 `up1`）：多为缓存未落盘（before media <3 或预取文件被系统回收）→ 按上面重拍/重跑。`up1`/`up2` 只播了 1 首（机主只点了一次下一首）：重录（按 §3.2「下一首 ×2 + 等末首自然播完」）。`fallback:none` 出现：说明有 `.failed` 路径（如离线解析失败被当无源）→ 记录并判红（这是「不装死」的另一种但非尾端分支），不静默放过。**若「下一首」点不动**：检查是否已经在队尾且无 upcoming/非规划中（UI `player.next` disabled；此时应等末首自然播完，而不是连点 UI 下一首）。

### 2.11 h8（回归）

- 命令：`device_kill_app.py` → `M7_HB_H8` → kill → `h8/snapshot.json`。
- 场景关键：`launch` → 发现（`搜索歌曲` 可见）→ 收藏（`我喜欢的音乐`、`5 首`；记第 1 行）→ 点第 1 行起播（模式=心动 → 激活）→ MiniPlayer → 播放页（`播放列表`、`心动模式`、`不感兴趣`）→ 模式循环：`单曲循环`→`列表循环`→`随机播放`→`心动模式`（截图）→`单曲循环`→`列表循环`（留在列表循环）→ 等 2.5s → **暂停**（保存断点）→ 收起 → 下载（`已完成`）→ 识曲（`点一下麦克风`、`最近识过`）→ 发现 → `搜索歌曲`（`搜索`、历史 chip `钢琴` 可见；不提交新搜索，避免外发）→ 返回 → 设置 → 滚到熟悉度（`心动模式`、`不感兴趣`、`0 首`、`恢复被减少推荐的歌`、`全是新歌`）→ `home` → kill → 快照。
- 预期/判定（`h8_regression`/`h8_data_sane`）：上述 22 个判据全 ok；快照 `playMode=listLoop`、`oldShare == 0`、`appearance=system`、收藏 5、下载 3、识曲 0、`playback.mode=listLoop`、`playback.position ≥3`（暂停保存，供 cleanup 自动恢复后先暂停）、旧版不变。
- 失败处置：某 Tab 缺项 → 看对应截图（`m7-h8-0x-*.png`）；`5 首`/`0 首` 区域偏移 → 校准 `FAV_COUNT_REGION`/`HEARTBEAT_COUNT_REGION` 后重跑 h8（计预算）。`h8` 结束若 `position <3`：cleanup 不会自动恢复 → cleanup 起手「暂停」会点空；重跑 h8 并确认 `m7-h8-06-paused-listloop.png`。

### 2.12 cleanup + post

- 命令：`device_kill_app.py` → `M7_HB_CLEANUP` → `device_kill_app.py` → `py -3.14 tools/dev/device_discover_evidence.py --clean-cache --report-json evidence/v3-M7/device/heartbeat/cleanup/clean-cache.json` → `--snapshot-json post/snapshot.json`。
- 场景关键：`launch`（应自动恢复播放列表循环的断点；**第一步暂停** MiniPlayer `0.765,0.855`）→ 收藏（确认 `你比从前快乐` 在；心形 ×4 取消 prep 多加的 4 首）→ 期望 `你比从前快乐` + `1 首` → 下载（`已完成`；左滑第 1 行 → `删除` ×3）→ 期望 `还没有下载的歌` → 设置 → `跟随系统` → 清空播放缓存→确认 → `scroll_to 熟悉度` → **滑杆拖到 0.55 归一（0.35 档）** → 期望 `约 3 首里 1 首旧` + `0 首` + 恢复按钮可见 → 滚到数据 → 清空 识曲历史/最近播放/搜索历史（各 清空→确认清空）→ 期望 `0 条`、`0 首` → 识曲 tab（`点一下麦克风`、`第一次用`）→ `home`。
- 预期/判定（`cleanup_actions`/`cleanup_post_restored`）：25 个清理判据 ok；post：收藏 == pre（`["你比从前快乐"]`）、下载 0、搜索/最近/识曲 0、外观/识曲秒数/模式 == pre、滑杆 ∈ {0.30, 0.35}（=「约 3 首里 1 首旧」最近可达档；`cleanup-slider-default-text` ok）、`disliked_songs/artists == []`、`heartbeat` 可解析且 `events ≥ pre+10`、旧版 `downloads_sha256`/记录数/`file_counts` 与 pre 相同、音频无新增、发现/图片/URL 缓存不存在、`media.file_count == 0`、`clean-cache.ok == true`。
- 失败处置：收藏多/少 1：看 `m7-cleanup-02/03.png`（心形 0.902,0.259 是否点到行内）；下载行 y 偏移 → 看 `m7-cleanup-04/05-*.png` 校准 0.365 后重跑 cleanup（可重跑；已删项跳过：重跑时若收藏已是 1、下载已空，场景的 4 次心形/3 次删除会点空/报错 → **先拍快照看剩多少，再按需改场景或手动补删**；最稳：cleanup 失败后先拍 `cleanup/snapshot.json` 看清状态，再处理）。滑杆落点不对（例如 `约 2 首里 1 首旧` 或 `全是新歌`）→ 编译 `SLIDER_Y`/端点后重跑（只重跑 settings 段或整轮；已清数据保持）。`cleanup` 起手若没自动恢复播（MiniPlayer 不显示）：第一下 `0.765,0.855` 可能点到发现页内容 → 看 `m7-cleanup-01-launch.png`；此时重跑 clean-up 前先确保无播放/或手动暂停（若已播）。
- post 快照后：核对 `legacy.file_counts["Download/Music"]` 回到 pre 值；`Data/Downloads.json` 为 `[]`（present may be true）；`Data/HeartbeatState.json` events 为整片累计（正常，不清）。

## 3 手动轮命令与机主脚本

### 3.1 h5 锁屏连听 6 首（机主录屏；约 22–28 分钟）

> **真机实际未执行本节录屏脚本**（见 §8.3 #4/#5；老板选 B/A）。以下为原设计留档。

**Agent（录屏前）**：完成 `M7_HB_H5_SETUP` → 拍 `h5/setup/snapshot.json` → 确认 App 停在播放页、`心动模式`、理由条/`不感兴趣` 可见、队列 upcoming ≥1（`h5/setup/manifest.json` 的 `h5-upcoming-header` 等 ok）→ 告诉机主「开始录屏并锁屏」。
**机主**：
1. 从屏幕右上角下滑打开控制中心 → 点「屏幕录制」（3 秒倒计时）→ 回到播放页（若被控制中心遮住）→ **立刻按侧边电源键锁屏**（锁屏后录屏继续；锁屏界面应显示正在播放的歌名/歌手）。
2. 保持锁屏、不碰手机，等待 **约 22–28 分钟**（6 首 ≈ 3–4 分钟/首；宁多勿少；建议接电源）。
3. 解锁 → 在控制中心点「停止录屏」→ 录屏自动存相册 → 告诉 Agent「录完了」。
**Agent（录屏后）**：
```powershell
# 1) 解锁后先做诊断截图（App 仍在播放页、未杀）：
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/heartbeat/h5/diag `
  --case M7_HB_H5_DIAG --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_HB_H5_DIAG.json
py -3.14 tools/dev/device_heartbeat_evidence.py --diag-ocr-json evidence/v3-M7/device/heartbeat/h5/diag-ocr.json `
  --shots evidence/v3-M7/device/heartbeat/h5/diag/m7-h5-diag-1.png,evidence/v3-M7/device/heartbeat/h5/diag/m7-h5-diag-2.png,evidence/v3-M7/device/heartbeat/h5/diag/m7-h5-diag-3.png,evidence/v3-M7/device/heartbeat/h5/diag/m7-h5-diag-4.png,evidence/v3-M7/device/heartbeat/h5/diag/m7-h5-diag-5.png,evidence/v3-M7/device/heartbeat/h5/diag/m7-h5-diag-6.png
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_heartbeat_evidence.py --snapshot-json evidence/v3-M7/device/heartbeat/h5/snapshot.json

# 2) 拉录屏（最新一条 >1MB 的 MOV）→ 另存为 manual/H5.mov（不改原文件内容；不要转码）
mkdir evidence/v3-M7/device/heartbeat/manual -Force | Out-Null
py -3.14 tools/dev/phone_latest_recording.py evidence/v3-M7/device/heartbeat/manual/_pull
# 若拉取目录里文件名非 H5.mov：Move-Item 到 manual/H5.mov；也可机主发群后：
#   py -3.14 tools/notify/lark_fetch_media.py <消息/媒体参数> evidence/v3-M7/device/heartbeat/manual
Move-Item evidence/v3-M7/device/heartbeat/manual/_pull/*.MOV evidence/v3-M7/device/heartbeat/manual/H5.mov -Force

# 3) 锁屏歌名 OCR（6 首新曲标题来自 h5 snapshots；6s/帧、最多 400 帧 ≈ 40 分钟）
$b = Get-Content evidence/v3-M7/device/heartbeat/h5/setup/snapshot.json -Raw | ConvertFrom-Json
$a = Get-Content evidence/v3-M7/device/heartbeat/h5/snapshot.json -Raw | ConvertFrom-Json
$titles = @($a.recent_plays.titles | Where-Object { $b.recent_plays.titles -notcontains $_ } | Select-Object -First 6)
$titles
$expectArgs = @(); foreach ($t in $titles) { $expectArgs += @('--expect', $t) }
py -3.14 tools/dev/discover_manual_verify.py --video evidence/v3-M7/device/heartbeat/manual/H5.mov `
  --outdir evidence/v3-M7/device/heartbeat/h5 `
  --report-json evidence/v3-M7/device/heartbeat/h5/manual-report.json `
  --manifest-json evidence/v3-M7/device/heartbeat/h5/manual-manifest.json `
  --case M7_HB_H5 --step 6.0 --max-frames 400 @expectArgs

# 4) 音频能量 gap（正常 ≤2s；静音段 ≥0.4s 计 gap；-55 dBFS 为有声阈值）
py -3.14 tools/dev/device_heartbeat_evidence.py --gap-json evidence/v3-M7/device/heartbeat/h5/gap-report.json `
  --video evidence/v3-M7/device/heartbeat/manual/H5.mov `
  --envelope-txt evidence/v3-M7/device/heartbeat/h5/audio-envelope.txt
```
- 预期：`manual-report.json` 的 `expect` 6 个歌名命中 ≥4；`gap-report.json`：`gaps_count ≥5`、`max_gap_seconds ≤ 2.0`、`audible_segments ≥6`；`h5/snapshot.json` 相对 `h5/setup/snapshot.json`：`events +≥6`、`recent +≥6`、`playback.index +≥6`、队列只追加；`diag-ocr`：`picks_total ≥6`、`fallback_total == 0`。
- **h5 不要求 `manual-report.ok=true`**：个别歌名 OCR 未命中会让 `manual-report.ok=false`、`manual-manifest.json` verdict=FAIL（`discover_manual_verify` 的 ok = 全部 expect 命中）；`h5` 的 `manual-manifest` **不纳入 `runs`**（留档）；`h5_manual_titles` 只按 expect 键 ≥5、命中 ≥4/6、时长 ≥180s 判；命中 <4 才红（重录或登记 §8 限制）。**h6 要求 `manual-report.ok=true`**（expect 全中 + forbid 0 命中）。
- 录屏帧与磁盘：`h5/frames` 约 200–400 帧（约 100–300MB）+ 录屏约 0.3–1.5GB；`--step 6.0` 对 3 分钟/首的歌足够；若某首很短（<45s 不可能；候选 ≥45s）不会漏。
- 若 `phone_latest_recording.py` 不可用/拉错：机主把录屏发群 → `tools/notify/lark_fetch_media.py`（参见 S1 用法/脚本帮助）落 `manual/H5.mov`，并在 §8 记路径来源。

### 3.2 h6 飞行模式（机主录屏；约 4–5 分钟，含等末首自然播完）

**Agent（录屏前）**：完成 `M7_HB_H6_SETUP` → 拍 `h6/before.json` 并确认 `caches.media.file_count ≥ 3`、upcoming 2 行、`心动模式`/`不感兴趣` 可见 → 告诉机主「开始录屏」。
**机主**：
1. 在播放页（`心动模式`、有理由条）→ 控制中心 → 点屏幕录制（3 秒倒计时）→ 回到播放页。
2. 控制中心 → 点**飞行模式**（等待约 2 秒；若弹出提示忽略）→ 回到播放页。
3. 点播放页右下角「下一首」⏭ **2 次**，每次间隔约 **5 秒**：第 1 次切到预取歌 1（`up1`）；第 2 次切到预取歌 2（`up2`，队尾）。**之后不要再点 UI 下一首**（队尾且无 upcoming/非规划中时 `player.next` 是 disabled；`fallbackAtEnd` 由自然播完/锁屏 next/耳机 next 触发）。
4. **停手等待**：让 `up2` 自然播完（约 3–4 分钟；期间保持前台播放页）→ 播完后约 **1–10 秒**内（`resolveNextTrack` 现场算 ≤8s；若恰逢规划在途，最坏 = 等规划 ≤10s + 现场算 ≤8s = 18s）理由条下方出现「**暂时没有新歌了，已停在最后一首**」，播放停在最后一首（不自动跳回第一首、不转圈）。
5. 看到提示后停 **3 秒** → 控制中心停止录屏 → 关闭飞行模式 → 把录屏交给 Agent。
**Agent（录屏后）**：
```powershell
py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M7/device/heartbeat/h6/diag `
  --case M7_HB_H6_DIAG --lease lead-mtc --steps tools/dev/scenarios/mtc/M7_HB_H6_DIAG.json
py -3.14 tools/dev/device_heartbeat_evidence.py --diag-ocr-json evidence/v3-M7/device/heartbeat/h6/diag-ocr.json `
  --shots evidence/v3-M7/device/heartbeat/h6/diag/m7-h6-diag-1.png,evidence/v3-M7/device/heartbeat/h6/diag/m7-h6-diag-2.png,evidence/v3-M7/device/heartbeat/h6/diag/m7-h6-diag-3.png,evidence/v3-M7/device/heartbeat/h6/diag/m7-h6-diag-4.png,evidence/v3-M7/device/heartbeat/h6/diag/m7-h6-diag-5.png
py -3.14 tools/dev/device_kill_app.py
py -3.14 tools/dev/device_heartbeat_evidence.py --snapshot-json evidence/v3-M7/device/heartbeat/h6/snapshot.json
# 拉录屏 → manual/H6.mov（同 3.1）
py -3.14 tools/dev/phone_latest_recording.py evidence/v3-M7/device/heartbeat/manual/_pull
Move-Item evidence/v3-M7/device/heartbeat/manual/_pull/*.MOV evidence/v3-M7/device/heartbeat/manual/H6.mov -Force
py -3.14 tools/dev/discover_manual_verify.py --video evidence/v3-M7/device/heartbeat/manual/H6.mov `
  --outdir evidence/v3-M7/device/heartbeat/h6 `
  --report-json evidence/v3-M7/device/heartbeat/h6/manual-report.json `
  --manifest-json evidence/v3-M7/device/heartbeat/h6/manual-manifest.json `
  --case M7_HB_H6 --step 2.0 --max-frames 240 `
  --expect 暂时没有新歌了 --expect 已停在最后一首 --expect 心动模式 `
  --forbid 暂无新歌 --forbid 暂时选不出下一首 --forbid 先按列表继续
py -3.14 tools/dev/device_heartbeat_evidence.py --gap-json evidence/v3-M7/device/heartbeat/h6/gap-report.json `
  --video evidence/v3-M7/device/heartbeat/manual/H6.mov
```
- 预期：手动报告 `ok=true`（3 expect 命中、3 forbid 0 命中）；`gap-report`：`audible_segments ≥3`、`audible_total_seconds ≥10`（录屏约 4–5 分钟：当前曲尾段 + up1 + up2）；`h6/snapshot.json`：`recent` 新增 `up1`/`up2`、`events +2`（up2 自然播完 → 通常 **+3** 且含 `completed=true` 的 up2 事件）、`playback.index == item_count-1`、`position ≈ duration`、队列末曲=`up2` ≠ 首曲；`diag-ocr`：`fallback:end ≥1`、`list/replay/none == 0`、`picks_total ≥2`。
- 注意：飞行模式会断 USB（`mtc_runner` 在录屏前已跑完；机主操作期间无需 USB）；恢复飞行后先等 2–3 秒再跑 diag。录屏 4–5 分钟、约 150 帧（`--step 2.0`）；手动验证最多 240 帧 ≈ 8 分钟。
- 若 up2 播完后超过 25 秒仍无提示：看录屏是否停在最后一首/是否出现别的提示（如 list）；确认是否真的在队尾（`h6/before.json` 的 `item_count=5`、`index=0`，up1/up2 追加后 index=6=count-1）；重录 h6，计预算。**不要靠 UI 连点下一首触发**（disabled 时点了无效；见 §6-21）。

## 4 标识 / 文案 / 诊断 / Demo 开关 / 坐标 TBD

### 4.1 标识与可见文案（**真机前已对齐 hb-ui 实际落地代码**：`HeartbeatStrip.swift`、`QueueSheet.swift`、`MoreMenu.swift`、`SettingsSectionPlayback.swift`、`SettingsModel.swift`、`HeartbeatCopy.swift`、`HeartbeatEngine*.swift`）

| 区域 | identifier | 可见文案/行为（真机 OCR 用） |
|---|---|---|
| 播放页顶栏 | `player.mode`（a11y） | 模式名：`单曲循环`/`列表循环`/`随机播放`/`心动模式`（居中；图标 `player.mode` 为 sparkles 仅在代码/UI 测试可判，OCR 不可读） |
| 理由条 | `player.heartbeat.strip` / `.reason` / `.notice` / `.planning` / `.dislike` | 顶栏下圆角卡：sparkles 图标 + 理由（`HeartbeatCopy.reasonText` 8 类：`你下载过 X 的歌`/`你收藏过 X`/`来自你导入的《X》`/`搜过「X」`/`因为你常听 X`/`和《X》同风格`/`为你探索`/`热歌榜第 N 名`；无理由且规划中=`正在按你的口味选歌…`；否则=`心动模式`）＋右侧 **图标+可见文字 `不感兴趣`**（整条可点）；notice 仅非空时渲染第二行 |
| 更多菜单 | `player.more`（右上 ellipsis，a11y「更多」）/ `sheet.more` / `sheet.more.dislike` | 弹层标题 `更多`；行：`分享`/`下载`/`音源详情`/`查看歌手`/`重新解析` +（仅心动且有当前曲）**底部 `不感兴趣`**（destructive） |
| 队列弹层 | `sheet.queue` / `.close` / `.row.N` / `sheet.queue.upcoming` / `.row.N` / `.play.N` / `.dislike.N` / `.empty` | 标题 `播放列表` + 来源（`来自收藏`/`来自搜索`/`来自榜单`/`来自心动`…）+ `关闭`；心动时头部下方 **`即将播放 · 心动模式`** 段（空且规划中=`正在为你准备下一首…`）；每行：歌名 + 理由（第二行）+ 右侧可见 **`播放`**（图标+文字）+ 最右 **✕ 纯图标**（a11y「不感兴趣：<歌名>」；OCR 不可读 → 用 TBD 坐标点）；点 ✕ 后该曲从 upcoming 消失、当前曲不变、引擎可立即补位（断言「被点的歌名不再出现在 upcoming」比断言行数稳） |
| 设置·心动组 | `settings.section.heartbeat` / `.familiarity` / `.slider` / `.dislikedCount` / `.restore` / `.note` | 第 5/11 组，标题 `心动模式`；`熟悉度` + 值（`全是新歌`（0）/`约 2 首里 1 首旧`（≥0.55–0.6）/`约 3 首里 1 首旧`（≈0.30–0.35））+ 滑杆（range 0…0.6、step 0.05、默认 1/3）；`不感兴趣` + `N 首`；按钮 `恢复被减少推荐的歌`（0 首 disabled）；note `向左更多没听过的新歌，向右更多收藏/下载过的歌；也会参考你导入的歌单、搜索与播放记录。播放页切到心动模式后生效。` |
| 搜索页 | `search.field` / `.clear` / `.submit` / `search.result.row` / `search.result.favorite` | 占位 `搜歌名、歌手、专辑`；`搜索` 按钮；结果行右侧心形；长按行 → 上下文菜单 `下载`；历史 chip（如 `钢琴`） |
| 收藏/下载/识曲 | `screen.favorites` / `favorites.row` / `player.mini` / `player.mini.toggle`（a11y） | 收藏：`我喜欢的音乐`、`N 首`、`播放全部`、`随机`、`定位`、空态 `还没有收藏`；下载：`下载`、`已完成`、`已下载 N 首`、空态 `还没有下载的歌`；识曲：`点一下麦克风`、`最近识过`、空态 `第一次用` |
| 播放控制 | `player.prev` / `player.playpause` / `player.next` / `player.showQueue` / `player.close` / `player.favorite` / `player.title` / `player.artist` | 底部控制行：模式图标 `(0.225,0.86)`、上一首 `(0.397,0.86)`、播放/暂停 `(0.573,0.86)`、下一首 `(0.766,0.86)`；胶囊 `播放列表`(左) / `下载`(右)；`收起`(左上)；标题/歌手在封面下方 |

**与计划 §8.3 的差异核对**：`settings.heartbeat.dislikedCount/restore`、`settings.heartbeat.note/slider/familiarity`、`player.heartbeat.strip/reason/notice/dislike`、`sheet.more.dislike`、`sheet.queue.upcoming(.row/.play/.dislike)` **全部按 hb-ui 落地代码对齐**；`settings.heartbeat.restore` 与 `settings.heartbeat.dislike` 的实际 identifier 以代码为准（`restore`；`player.heartbeat.dislike`）；无差异需要产品改码。**未实现项**：锁屏副标题「心动模式」（`NowPlayingItem` 无副标题字段；lead 已拍板按诚实缺口 A 处理，见 §6）。

### 4.2 坐标 / 区域 TBD（PROBE / 首跑截图后回填；场景里带 `note: TBD ...` 的步骤）

| 项 | 当前占位（场景里） | 用在哪 | 校准方法 |
|---|---|---|---|
| 理由条文字区 | `STRIP_REASON = [0.12, 0.135, 0.70, 0.20]` | h7/h4b/h4a/h1 每首记理由 | 看 `m7-h7-03/05..10.png`：strip 位于顶栏下（约 y 0.13–0.20）；文字在左、`不感兴趣` 在右（约 x≥0.72）；用 `mtc_probe.py ocr --shot` 找理由行 y，回填 region |
| 理由条「不感兴趣」 | `STRIP_DISLIKE = [0.68, 0.11, 1.0, 0.21]` | h3 点理由条不感兴趣 | 看 `m7-h3-03-heartbeat.png`：`不感兴趣` 文字中心；整条可点（也可点更大区域） |
| 标题/歌手 y 带 | `TITLE_REGION = [0.12, 0.60, 0.88, 0.72]`（rows[0]=标题，rows[1]=歌手） | 每首记标题/歌手；h2/h3 `expect_var` | 看 `m7-h7-02-player-seed.png`：strip 插入后封面 320pt 下移，标题预计 y≈0.64–0.66、歌手≈0.69–0.70（若实际不同，按截图取 y 带；**避开封面文字与进度条**） |
| 即将播放第 1/2 行标题 | `UPCOMING_TITLE_1=[0.06,0.128,0.68,0.172]`、`_2=[0.06,0.19,0.68,0.25]` | h7/h2/h3/h5/h6 记 upcoming 标题 | 看 `m7-h7-04-queue-upcoming.png`/`m7-h3-07-queue.png`：段标题 `即将播放 · 心动模式` 之下第 1/2 行；**region 上沿避开段标题** |
| 即将播放「播放」按钮 | `UPCOMING_PLAY = [0.68, 0.13, 0.82, 0.20]` | h2 点 upcoming 播放 | 看 `m7-h2-06-queue.png`：`播放` 在行右侧（x≈0.72–0.78）；区域可稍宽（0.66–0.84） |
| 即将播放 ✕ | `(0.883, 0.155)` | h3 点第 1 行 ✕ | 看 `m7-h3-07-queue.png`：✕ 在行最右（x≈0.87–0.90，y≈行中心）；纯图标无 OCR，按截图校正；命中区 44pt 容错尚可 |
| 设置心动组计数区 | `HEARTBEAT_COUNT_REGION = [0.70, 0.46, 1.0, 0.57]` | h3/h8/cleanup 的 `N 首` | `scroll_to 熟悉度 target_y=0.42` 后看 `m7-h3-10-settings-heartbeat.png`：`不感兴趣` 行右值 `N 首`；回填 y/x |
| 设置滑杆 y 与端点 | `SLIDER_Y = 0.46`；拖动：h4b `0.55→0.95`、h4a `0.90→0.04`、cleanup `0.08→0.57` | 滑杆 0.6/0/0.35 | 看 `m7-h4b-02/03`、`m7-h4a-02/03`、`m7-cleanup-08/09`：滑杆在 `熟悉度` 行下方（约 y 0.44–0.48）；轨道 x≈0.11–0.89；**拖到最右/最左用越界点**；cleanup 落点 0.57（归一）→ 0.30/0.35 |
| MoreMenu「不感兴趣」行 | `MORE_DISLIKE_REGION = [0.0, 0.32, 1.0, 0.75]` | h3 更多菜单 | 看 `m7-h3-05-more-menu.png`：弹层底部 destructive 行（y≈0.42–0.48）；回填 region（保持避开 `重新解析`/`查看歌手` 文本中不含「不感兴趣」即可） |
| 更多按钮 | `(0.90, 0.10)` | h3 打开 MoreMenu | 看 `m7-h7-02`：右上 ellipsis；topBar 位置不受 strip 影响；容错 ±0.02 |
| 下载删除行 y | `0.365`（左滑起/止 x 0.85→0.15） | cleanup 删 3 个下载 | 看 `m7-cleanup-04-downloads.png`：`已完成` 组第 1 行（预计 y≈0.36–0.38）；删除后下一行上移同 y；若行高不同回填（或改用「编辑」批量删） |
| 收藏行 | `(0.902, 0.259)` 心形、`(0.30, 0.24)` 标题；`FAV_ROW0_REGION=[0.03,0.21,0.72,0.30]`；`FAV_COUNT_REGION=[0.80,0.05,1.0,0.14]` | h7a/cleanup 取消收藏；h2/h5/h6/h8 起播；计数 | S1/M5 真机实测（`你比从前快乐` 行 y≈0.247、心形 x≈0.902）；新 build 复看 `m7-h7a-02-favorites.png` |
| 搜索结果行 | 第 1 行标题 `(0.25,0.31)`、心形 `(0.902,0.315)`、标题区 `[0.03,0.28,0.75,0.36]` | prep 收藏/下载；h4b/h4a/h1 起播 | D10 真机截图（标题 y≈0.31）；若键盘收起/不同结果数，看 `m7-prep*-04-results.png` 微调 |
| 搜索页清除按钮 | 未用（prep 拆成 6 次独立启动，避免清输入框；输入框仅首次为空） | — | 若合并 prep 运行才需要（不采用） |
| 诊断页 | `scroll_to "heartbeat.pick"` → 5–6 张向下滚截图 | 所有 diag-ocr 轮 | S1 实测：诊断页可 OCR；`heartbeat.pick` 行较长会折行，`--diag-ocr-json` 做去空白拼接；截图覆盖全部 picks（`picks_total` 交叉核对） |

### 4.3 诊断事件（真机证据 grep / OCR 口径；来自 `HeartbeatEngine*.swift`）

| 事件 | 含义 | 用在 |
|---|---|---|
| `heartbeat.pick:channel=<recall|oldLove|playlist|hot|library>,reason=<8 类>,score=<n>,track=<platform>_<raw>` | 每次规划/现场算产出一首（`HeartbeatEngine+Plan.recordPick`） | h4b/h4a/h1/h7 通道比例与理由；h3/h5/h6 计数 |
| `heartbeat.plan:start|done|empty` | 一轮 lookahead 规划起/止/空 | h5/h6（`empty` 说明离线规划失败） |
| `heartbeat.prefetch:ok|failed` | 候选试流/整首缓存成功/失败 | 辅助 |
| `heartbeat.fallback:list|end|replay|none` | 接续回退分支（列表下一项 / 末尾停 / 重播当前 / 无源） | h6 必须 `end ≥1` 且 `list/replay/none == 0`；h5/h7 必须 0 |
| `heartbeat.coldstart:on|off` | 本次规划是否冷启动 | h7 `on≥2 && off≥1`；h1/h4/h5/h6 `off≥1` |
| `heartbeat.mode:on|off` | 进入/退出心动 | 辅助 |
| `heartbeat.dislike:track=<id.key>` | 不感兴趣写入 | h3（辅助） |
| `heartbeat.restore:count=<n>` | 启动读取不感兴趣数量 | h3 重启轮辅助 |

**OCR 解析口径**（`device_heartbeat_evidence.py --diag-ocr-json`）：诊断页「新的在上」；截图按从上到下顺序 → 输出 `picks` 为「新→旧」（`picks_order` 字段）；证据侧翻成时间顺序；`pick_counts` 以 channel 规范名（`oldLove` 大小写归一）；`--diag-ocr-json` 按「时间戳 + 事件签名」拼接相邻屏去重，不重叠的 picks 按 `track` 区分。`picks_total` 必须与场景/快照的预期交叉核对；OCR 漏读 → 补截图重跑 `--diag-ocr-json`，不改判据。

### 4.4 Demo 开关（仅 DEBUG + `JZ_DEMO=1`；**真机不认、不用于本片真机轮次**）

`JZ_HEARTBEAT_SIGNALS=seeded|cold`、`JZ_HEARTBEAT_PLAN=ok|fail`、`JZ_HEARTBEAT_FAST=1`、`JZ_HEARTBEAT_RESET=1`（**UI 用例专用**：`startHeartbeatTasks` 清不感兴趣 + 模式回列表循环，供跨用例/跨套件清理；真机不设、不依赖）、`JZ_DEMO=1`。真机 Release 包不读取 → 真机全部走真实 `HeartbeatSignalCollector`/`SearchEngine`/`DiscoverRepository`/`StreamEngine`。`PLAN=fail` 的降级提示由 `HeartbeatUITests.testPlanFailureShowsNoticeWithoutSpinning` 与 `HeartbeatEngineTests`（`fallbackWait` 上界/现场算/回列表/末尾/重播）覆盖；`SIGNALS=cold` 由 `HeartbeatUITests.testColdStartShowsHotReason` 覆盖；`RESET=1` 只清 UI 套件残留（真机不认）。

## 5 checks 对照表（`device_heartbeat_entry`；**53 项**；真机后口径见 §8.3）

| # | check | 判据（机器） | 证据来源 |
|---|---|---|---|
| 1 | `pre_baseline` | pre 基线全字段（1 收藏/0 下载/0 搜索/0 最近/0 事件/列表循环/1/3/12 秒/system/旧版 sha 64hex/旧版记录>0） | `pre/snapshot.json` |
| 2 | `pre_no_audio_files` | pre 音频扫描干净（`present=false`、无意外/录音扩展/扫描错误） | 同上 |
| 3 | `h7_cold_precondition` | before：无收藏/下载/搜索/导入、事件 ≤2、disliked 0、recent ≥1；after：仍无收藏/下载/搜索 | `h7_cold/before.json`、`snapshot.json` |
| 4 | `h7_hot_cache_ready` | before 的发现页缓存含 `section-kuwoHot.json`；h7a 判据 ok | `h7_cold/prep/manifest.json`、`before.json` |
| 5 | `h7_hot_first` | upcoming 段出现 `热歌榜第`；第 1/2 首理由条含 `热歌榜第`；`h7-remember-upcoming` ok | h7 manifest + diag |
| 6 | `h7_takeover` | 第 5 首无热榜、理由非降级/规划；`coldstart.on ≥2`、`off ≥1`、`hot ≥2`、`picks ≥5` | h7 manifest + diag |
| 7 | `h7_no_fallback` | 诊断 `fallback_total == 0`；模式/理由条判据 ok | h7 manifest + diag |
| 8 | `h7_tracks_unique_diverse` | 前 5 首 TrackID 不重复、无连续 3 首同主歌手、标题 OCR 非空、新事件 ≥4 | `h7_cold/snapshot.json` |
| 9 | `prep_runs` | 6 个 prep manifest 全 PASS | `prep/p1..p6` |
| 10 | `prep_data_ready` | 收藏 ≥5、收藏歌手 ≥4、下载完成 ≥2、搜索 ≥6、最近 ≥4、事件 ≥4、健康 | `prep/snapshot.json` |
| 11 | `prep_search_dated` | 搜索 ≥6 条且全部带 `recorded_at`、≥5 个不同关键词 | 同上 |
| 12 | `prep_old_pool` | eligible old 候选 ≥5 且主歌手 ≥5（= 收藏∪下载 − 近 48h 已播） | 同上（`events.started_at` ISO；`started_at_epoch` 是 Cocoa 纪元 2001 起，不直接用） |
| 13 | `h4b_slider_right` | `heartbeatOldShare ≈ 0.6`；OCR `约 2 首里 1 首旧` | `h4/b/snapshot.json` + manifest |
| 14 | `h4b_old_love_three` | 诊断前 6 首（已播）里 `oldLove == 3`、第 1 首非 oldLove、全部 pick reason 可识别、pos2/4/5 OCR 理由以下载/收藏/导入开头、无降级文案；`picks_total` 6–8（多出 0–2 首为未播预取） | `h4/b/diag-ocr.json` + manifest |
| 15 | `h4b_six_unique_diverse` | 前 6 首 ID 不重复、无连续 3 首同主歌手 | `h4/b/snapshot.json` |
| 16 | `h4b_no_fallback` | `fallback_total == 0`；模式/理由条/退出到列表循环 ok | diag + manifest |
| 17 | `h4a_slider_left` | `heartbeatOldShare ≈ 0.0`；OCR `全是新歌` | `h4/a/snapshot.json` + manifest |
| 18 | `h4a_no_old_love` | 前 6 首（已播）`oldLove == 0`、全部 reason 可识别、无 fallback；`picks_total` 6–8 | `h4/a/diag-ocr.json` |
| 19 | `h4a_six_unique_diverse` | 前 6 首 ID 不重复、无连续 3 首同主歌手 | `h4/a/snapshot.json` |
| 20 | `h4a_modes` | 列表循环→随机→心动→退出列表循环判据 ok | `h4/a/manifest.json` |
| 21 | `h1_mode_and_reason` | 模式链路 ok、理由条 ok、picks ≥6（前 6 已播，多出为未播预取）、reason 全识别、无 fallback；6 首理由 OCR 非空且无降级/规划 | h1 manifest + diag |
| 22 | `h1_six_unique_diverse` | 前 6 首 ID 不重复、无连续 3 首同主歌手、标题 OCR 与 recent 匹配 | `h1/snapshot.json` |
| 23 | `h1_mode_persisted` | h1：`playMode=heartbeat`、`playback.mode=heartbeat`、`position ≥3`；relaunch：心动/理由条/播放页 ok；relaunch `playMode=listLoop` | h1 + relaunch |
| 24 | `h2_queue_view` | 弹层/来源/已播行/upcoming/`播放`/点播当前/再开弹层两行 | h2 manifest |
| 25 | `h2_previous` | `prevtitle` 匹配收藏且 ≠ up1；`playback.index == 4`；模式仍心动 | h2 manifest + snapshot |
| 26 | `h2_append_only` | 队列前 5 == 收藏（新→旧）、长度 ≥6、第 6 首 = up1、origin=favorites | `h2/snapshot.json` |
| 27 | `h2_data_sane` | 收藏/下载/旧版不变、旧爱文件健康、`playMode=listLoop` | 同上 |
| 28 | `h3_strip_dislike` | t0≠t1；理由条不感兴趣 ok | `h3/manifest.json` |
| 29 | `h3_more_menu_dislike` | 更多弹层 `不感兴趣` 可见并点中；t1/t2 与 t0 两两不同 | 同上 |
| 30 | `h3_upcoming_dislike` | upcoming 第 1 行 ✕ 点后 `u0≠u1`、`即将播放` 仍在、`t2` 仍当前、disliked = 3 | h3 manifest + snapshot |
| 31 | `h3_disliked_songs_match` | `disliked_songs` 恰 3 个 = {t0, t1, 第 3 个}；含 t0/t1 的 ID、不含 t2；两两不同 | `h3/snapshot.json` |
| 32 | `h3_artists_penalized` | `disliked_artists ≥2`；最近 3 首主歌手 ≥2 种 | 同上（×0.15 由单测覆盖） |
| 33 | `h3_state_deltas` | 相对 h2：新增关闭事件 ≥2 且含 t1、不含 u0；recent 含 t0/t1/t2（不要求条数 +2） | h2 vs h3 snapshot |
| 34 | `h3_settings_count` | 设置心动组：`心动模式`/`不感兴趣`/`3 首`/恢复按钮可见 | `h3/manifest.json` |
| 35 | `h3_restart_keeps` | 重启后设置仍 `3 首`、恢复按钮在；`disliked_songs/artists` 与 h3 完全一致 | `h3/restart/*` |
| 36 | `h3_restore_clears` | 恢复前 `3 首`、点恢复、后 `0 首`；快照 disliked 0/0 | `h3/restore/*` |
| 37 | `h3_restart_after_restore` | 再重启仍 `0 首`；快照 0/0 | `h3/restart2/*` |
| 38 | `h5_events_and_append` | 事件 +≥6（completed ≥5、6 个不同 TrackID）；最近覆盖 6 首新曲（RecentPlays 按 TrackID 去重）；队列前缀不变且 ≥+6；index +≥6；mode=heartbeat；origin 不变；收藏/下载/旧版不变 | `h5/setup/snapshot.json` vs `h5/snapshot.json` |
| 39 | `h5_data_sane` | 收藏 5、下载 3、`oldShare=0`、旧版不变、健康/音频 | `h5/snapshot.json` |
| 40 | `h6_prefetch_ready` | 清缓存后 `media.file_count ≥3`；upcoming 2 行（不同）；模式/来源/起点正确；h6 setup 判据 ok | `h6/before.json` + manifest |
| 41 | `h6_manual_fallback_notice` | 录屏 ok；expect `暂时没有新歌了`/`已停在最后一首`/`心动模式`；forbid `暂无新歌`/`暂时选不出下一首`/`先按列表继续` | `h6/manual-report.json` |
| 42 | `h6_offline_prefetch_played` | recent 新增含队列末两首（up1/up2）；events 新增≥2（含 up1；up2 自然播完时通常 +3 且含 completed）；recent 增量≥2；OCR 标题 1 字容错（up1/up2 仍须与队列新增末两首对应）；音频/健康 | `h6/before.json` vs `h6/snapshot.json` |
| 43 | `h6_tail_no_wrap` | `index == item_count-1`、`position ≥ duration-0.6`、`titles` 前缀不变、末曲=up2（OCR 1 字容错）≠首曲、mode=heartbeat、origin=favorites | `h6/snapshot.json` |
| 44 | `h6_diag_fallback` | `picks_total ≥2`、`fallback:end ≥1`、`list/replay/none == 0`、reason 全识别 | `h6/diag-ocr.json` |
| 45 | `h6_gap_audible` | 录音有声段 ≥3、有声总时长 ≥10s | `h6/gap-report.json` |
| 46 | `h6_data_sane` | 收藏 5、下载数 == before 且 ∈{2,3}（临时删《演员》造无离线旧爱前提）、`oldShare=0`、旧版不变（`legacy_music_ok`：Music=pre 基数+已完成下载数）、健康 | `h6/snapshot.json` |
| 47 | `h8_regression` | 5 Tab/四模式/收藏 5 首/下载已完成/搜索历史 chip/设置 0 首+恢复按钮+`全是新歌`/识曲空态 共 22 判据 ok | `h8/manifest.json` |
| 48 | `h8_data_sane` | `playMode=listLoop`、`oldShare=0`、system、收藏 5、下载 3、识曲 0、`playback.mode == pre 的 repeatAll`（PlaybackMode.rawValue；settings.playMode 才是 listLoop）、`position ≥3`、旧版不变 | `h8/snapshot.json` |
| 49 | `cleanup_actions` | 25 个清理判据 ok（收藏回 1/删 3 下载/外观/清缓存/滑杆 0.35/数据清空/识曲空态） | `cleanup/manifest.json` |
| 50 | `cleanup_post_restored` | post==pre（收藏/下载/搜索/最近/识曲/外观/12 秒/模式/旧版/音频/缓存空）；滑杆 ∈{0.30,0.35}；disliked 0；events ≥pre+10；`clean-cache.ok` | `post/snapshot.json`、`cleanup/clean-cache.json` |
| 51 | `manual_videos_present` | `manual/H6.mov` 存在且 ≥1MB（h5 不录屏） | 文件 |
| 52 | `manual_video_integrity` | gap 的 `video_sha256` == 录屏真实 sha256；`manual-report.video_bytes`（若有）== 文件大小 | gap + report + 文件 |
| 53 | `heartbeat_shots_present` | `device/heartbeat/**/*.png` ≥120 张 | 文件 |

**entry 之外（`evidence_v3.py main()` 的 criteria）**：
- `g25-heartbeat-drill.log`：本机 WSL `python3 tools/dev/g25_heartbeat_drill.py --log evidence/v3-M7/g25-heartbeat-drill.log`；必需行 `✔ M1`..`✔ M4` + `G25 变异演练通过`。`--device-slices heartbeat`（或空切片）且 `device/heartbeat` 存在时：**日志缺失 → 追加一条 `ok=false` 红占位（reason 含「待生成」）**；不污染 S1/M6 切片（`--device-slices recognize` 不追加 g25）。
- 最终 manifest 需含（顺序）：`local-verify.txt`、`gates.txt`、`swift-test.txt`、`build/a1-drill-result.log`、`build/v3-uitest.log`、`g24-recognize-drill.log`、`g25-heartbeat-drill.log`、`device/heartbeat`（`criteria[2]` 仍是 `swift-test.txt`，`executed/failures` 回填）。

## 6 诚实限制（真机前预填；真机后口径变更与实测缺口见 §8.3/§8.4）

> 真机段口径变更：**h5 不录屏、无 H5_DIAG**（老板 2026-12-18 选 B/A）→ 下列 13/14 条「h5 录屏/帧/歌名 OCR」已不适用（登记为未验缺口，见 §8.4）；其余条目真机实测符合。

1. **锁屏副标题「心动模式」未实现（已拍板 A）**：`NowPlayingItem`（`JZDomain/Ports.swift`）无副标题/模式字段，`NowPlayingSystem.apply` 只写 title/artist/album；`PlaybackEngine.pushNowPlaying()` 不传 mode。FR-HB-001/FR-PLAY-009 原文不要求锁屏显示模式名 → **h5 不验副标题**，改验「锁屏歌名/歌手随 6 首切换（OCR 命中 ≥4/6）+ 音频 gap ≤2s + 6 条已关闭事件 + 队列只追加 + 重开 App 顶栏=心动模式 + `Settings.playMode=heartbeat`」；计划 §8.6/§1.1 已登记缺口。
2. **滑杆步进 0.05 无法精确回到默认 1/3**：默认 `heartbeatOldShare=1/3`；拖动后只能落 0.30/0.35/…；cleanup 拖到 0.35（文案「约 3 首里 1 首旧」、前 12 首新旧图案与 1/3 相同：3/6/9/12 旧）；`post.heartbeatOldShare` 记实际 0.30 或 0.35（`cleanup_post_restored` 接受两者）。无「恢复默认滑杆」入口（未改产品；登记）。
3. **默认 1/3 的新旧比例真机不硬判**：真机只验两端（0 → oldLove=0；0.6 → oldLove=3/6 + 第 1 首新）；默认 1/3（及 0.35）的 0/2/6 图案由 `HeartbeatMixTests`/`HeartbeatEngineTests`/`HeartbeatUITests`/`SettingsUITests` 钉；h1 在 0 档运行（旧爱池 48h 新鲜度在 h4b 已消耗），记录实际 channel 不作比例判据。
4. **旧爱池 48h 新鲜度 + 每轮消耗**：`isEligibleForOldLove(lastPlayed)` 会把近 48h 播过的收藏/下载排除；h4b（3 首 oldLove）是 prep 后第一轮，`prep_old_pool` 保证 eligible ≥5 不同歌手（h7 若播过 prep 曲目会少 1 → 换备选）。h4a/h1/h2/h3/h5/h6/h8 的「新通道 pick」由 recall 返回（线上正常时 oldLove 不参与 new 位）；h2/h3/h5/h6/h8 在滑杆 0 档运行（h4a 设置后沿用）。
5. **不感兴趣「点 2 次同歌手/同类 → 后续变少」真机不硬判**：结构上「不连 3 首同主歌手」硬规则使连续同歌手难构造；不感兴趣歌手只 ×0.15 降权（不硬排除），被点歌曲硬排除。真机验三入口、被点歌曲 ID 入库且不再被选、t2 不在 disliked、计数/恢复/重启保留；×0.15 与同歌手惩罚由 `HeartbeatRankTests`/`HeartbeatEngineTests` 覆盖。
6. **「末尾不回」由 h6 覆盖**：在线心动始终补位，不会自然到末尾；h2 只验队列/点播/上一首/只追加；末尾停住 + 提示 + 不回绕由 h6（飞行模式、无新 pick 且队列到末）真机取证 + `testHeartbeatStopsAtEndInsteadOfWrapping`/UI 覆盖；`fallbackListOrder`/`fallbackReplayCurrent`/`fallbackNoSource` 三个分支真机不逐一构造（分别需「无预取且队列有未播尾巴/单曲队列/无源」；h6 走 `fallback:end`），由 `HeartbeatEngineTests`/`HeartbeatUITests` 覆盖（demo `JZ_HEARTBEAT_PLAN=fail` 也覆盖规划失败提示，不用于真机）。
7. **导入歌单（第五路）缺口**：IMP 未落地，`Data/ImportedPlaylists.json` 不存在 → `imports.count == 0`；理由「来自你导入的《…》」与导入权重/半衰期由单测 + demo fixture（`DemoHeartbeatSignals`）覆盖；真机不验导入通道。
8. **搜索历史日期**：v3 的 `Data/SearchHistory.json` 为 `[SearchHistoryEntry{keyword, recordedAt}]`；`prep_search_dated` 核 6 条均带日期；旧 `[String]` 回填兼容由单测覆盖。
9. **冷启动的 `E0` 可变**：h7 前后已关闭事件可能为 0–2（自动续播旧收藏 0/1 条 + seed 开事件）；故热榜只硬判 p1、p2，接管硬判 p5；`coldstart:on/off` 计数记录实际。
10. **旧版 `Download/Music` 计数**：v3 下载写 `歌手 - 歌名.ext`（无旧版 `[平台/后端]` 后缀）→ 不覆盖旧版；prep 下载 3 首使 `Download/Music` +3，cleanup 删除后回 pre；`legacy.downloads_sha256`（旧 `downloads.json`）全程不变。
11. **`Data/HeartbeatState.json` 事件不随 cleanup 清空**：App 无清事件入口；post 只要求 `disliked 0`、可解析、`events ≥ pre+10`；播放事件是 App 自身行为日志（保留）。**真机实际**：h7 与 h4b 重跑前各经老板批准清过一次 `Data/HeartbeatState.json`（主+.bak；见 §8.3 #14/#15）→ 事件并非全程累计；post.events=89 是 h4b 重跑后的累计。
12. **自动续播依赖保存位置**：`PlaybackRestoreRules.shouldResume(position ≥3, remaining ≥8)`；h1/h2/h3 依赖上一轮暂停/切模式保存的位置；h7 的自动续播可选（E0 影响热榜首数，已容忍）；h4b/h4a/h1 明确从列表/搜索行起播并重新进入心动（`plannedCount=0`），不依赖自动续播。
13. **h5 为长等待轮（约 22–28 分钟）**；录屏 ~0.3–1.5GB、`h5/frames` ~200–400 帧；录屏期间设备锁屏、勿触；若中途来电/通知/低电量会打断（重录，计预算）。
14. **h5 歌名 OCR**：锁屏 Now Playing 字体大、对比度高，但个别长标题/符号可能漏认；`h5_manual_titles` 要求 ≥4/6；不命中项记 §8；若设备锁屏不显示歌名（系统行为）→ 以 gap + 事件 + 诊断为主证据并登记限制（不伪造歌名命中）。
15. **诊断 OCR 可能漏行**：`heartbeat.pick` 行较长且折行；`--diag-ocr-json` 拼接去重后按 `track` 区分；`picks_total/pick_counts` 需与快照/场景交叉核对；漏读 → 补截图重跑 OCR（不改判据）；若仍漏读，记录实际并评估判据（不静默放宽）。
16. **识别（S1）与助眠（S3）不在本片**：不点识曲麦克风（0 识曲请求）；h8 只冒烟识曲空态；旧识曲历史/证据不混入本片。
17. **`dark` 不做**：S2 无深色专项；跟随系统（设备当前深色时回归截图即深色）；浅色由既有模拟器/UI 覆盖。
18. **G25 演练日志**：本机 WSL 跑；真机前/收尾必须生成 `evidence/v3-M7/g25-heartbeat-drill.log`（含 `✔ M1..M4` + `G25 变异演练通过`）；缺失时 `main()` 留红占位（待生成），最终 manifest 不得带红。
19. **Demo/UI 覆盖而非真机**：`JZ_HEARTBEAT_PLAN=fail`、`JZ_HEARTBEAT_SIGNALS=cold`、`JZ_HEARTBEAT_RESET=1`、`JZ_HEARTBEAT_FAST=1` 仅 DEBUG + `JZ_DEMO=1`；真机 Release 不认。
20. **本轮不跑真机**：本清单/场景/工具/entry/selftest 为「真机前就绪」；`evidence/v3-M7/device/heartbeat/**`、`manifest.json`、`judge-s2.md` 由下一段生成；`manifest.json` 未冻结。

21. **UI `player.next` 在队尾且无 upcoming/非规划中时 disabled**（`PlayerModel.hasNext` 心动口径 = `index < count-1 || upcoming 非空 || isPlanning`；hb-ui 实跑确认）：`fallbackAtEnd` 只能由**自然播完 / 锁屏 next / 耳机 next（remote next 不走 `hasNext` 门）**触发，不能靠 UI 连点下一首；h6 因此用「下一首 ×2 → 等末首自然播完」触发（录屏约 4–5 分钟）；`demo JZ_HEARTBEAT_PLAN=fail` 下点 next 是回列表下一首 + `fallbackListOrder` 提示，亦不用于真机。
22. **`JZ_HEARTBEAT_RESET=1` 是 UI 用例专用**（仅 DEBUG + `JZ_DEMO=1`；`startHeartbeatTasks` 里清不感兴趣 + 模式回列表循环，用于跨用例/跨套件清理）：**真机不设此变量、不依赖它**；真机从「0 不感兴趣 + 列表循环」开始靠 h3/restore 恢复 + 模式按钮切回列表循环 + prep 数据（pre 基线自带列表循环）。
23. **模式进心动不自动切歌**（hb-ui 实跑确认）：切到心动后先显示「心动模式」/「正在按你的口味选歌…」，第 1 首推荐在点「下一首」/曲终/锁屏 next 后才成为当前曲；h7/h4b/h4a/h1 均先开队列看 upcoming 或直接下一首后再记理由（不把切模式瞬间当成理由出现）。
## 7 交付状态（2026-12-18 真机段后）

| 项 | 状态 | 证据 |
|---|---|---|
| 被验代码 / CI / IPA | **被验代码 `0ce2b1c2`**（`9ee0b97e` 产品代码 + 仅 workflow 截图导出；commit_time 2026-12-18 00:37:12 +0800）；CI run **#71**（id `50103250900`）**四 job 全绿**：gates / logic / simulator（91.3min）/ ipa；IPA `JZ-Music-v2.5.0-0ce2b1c-r71-ios-unsigned.ipa`（4,511,112 B；sha256 `1A18D838…C9E286`） | `ci/run.json`、`ci/jobs.json`、`ipa/` |
| 本机判据 | 21 闸 + 21 考试全绿；`swift test` **1093 / 0 failures**（基线 1093，0 skip）；UI 95 tests / 0 failures / 0 skipped / TEST SUCCEEDED；pbxproj 114 对象/3 target | `local-verify.txt`、`gates.txt`、`swift-test.txt`、`simulator/build/v3-uitest.log` |
| G25 演练 | `g25-heartbeat-drill.log`：HEAD=`0ce2b1c2`；M1–M4 预期红 +「G25 变异演练通过」 | `evidence/v3-M7/g25-heartbeat-drill.log` |
| 真机前就绪（历史） | checklist v1.0；23 个 `M7_HB_*.json`；`device_heartbeat_evidence.py`（`--selftest` 29 PASS）；`evidence_v3.py` `device/heartbeat`（真机前 56 checks → 真机后 **53 checks**）；`m7_s2_evidence_selftest.py`（真机后 62 PASS） | 本段文件 |
| 真机证据 / manifest | **已完成**：真机轮次 **22 个 runs** 全 PASS（h7_cold/prep 7/7、h7_cold 33/33、prep p1..p6、h4/b 41/41、h4/a 38/38、h1 34/34、h1/relaunch 5/5、h2 29/29、h3 27/27、h3/restart 6/6、h3/restore 5/5、h3/restart2 6/6、h5/setup 11/11、h6/setup 17/17、h6/diag 7/7、h8 31/31、cleanup 36/36）；`manifest.json` **8 criteria 全 ok**、`device/heartbeat` ok=true（**53 checks 全 true**、issues=[]）；device/heartbeat 截图 864 张（manifest 顶层 screenshots 3031 张含旧 S1/M6 与失败 attempt 2167 张，非本片）；录屏 `manual/H6.mov`（15,447,245 B，sha256 `a4b6f66b…`）；`first_captured_at=2026-12-18T13:48:51+08:00 ≥ commit_time` | `evidence/v3-M7/manifest.json`、`device/heartbeat/**` |
| 独立裁判 | `evidence/v3-M7/judge-s2.md`（盲审；结论见 §8.5） | `judge-s2.md` |
| 交接 | M7 片 2 心动：三轮盲审 PASS（`judge-s2.md`；无 MUST_FIX）→ 交付完毕；下一片 M7 片 3 助眠（未开始） | `docs/dev/v3-M7-plan.md` |

## 8 真机执行结果与新增发现（2026-12-18 真机段回填）

> 被验代码 `0ce2b1c2` 未改；真机执行 2026-12-18 13:48–20:46（+0800）；`git diff --name-only 0ce2b1c2..HEAD -- ios-v3/ ios/` 为空（证据提交仅 `tools/dev/**`、`docs/**`、`evidence/**`）。证据包 `evidence/v3-M7/manifest.json`：8 criteria 全 ok；`device/heartbeat` **53 checks 全 true**、issues=[]；device/heartbeat 截图 864 张（manifest 顶层 screenshots 3031 张含旧 S1/M6 与失败 attempt 2167 张，非本片）；录屏 `manual/H6.mov` 15,447,245 B sha256 `a4b6f66b3d479f6d85b912d541ad75110f46a604793b271142eed5d63f190933`。

### 8.1 已跑轮次（按实际执行顺序；被验代码 `0ce2b1c2` 未改）

| 轮次 | 结果（passed/total） | captured_at | 关键事实（picks/channel/理由/gap/提示） |
|---|---|---|---|
| pre | 快照（无 manifest） | 13:48:51 | 1 收藏 `你比从前快乐` / 0 下载 / 0 搜索 / 0 最近 / 0 事件 / listLoop / 1/3 / 12 秒 / system；旧版 688 首 / sha `cd482791…` / Download/Music 688 |
| h7_cold/prep + h7_cold | 7/7 + 33/33 | 14:09 / 14:12 | before events=0（E0=0）；热榜 p1 慌啥子嘛（`热歌榜第1名`）、p2 你有没有真的爱过我（`热歌榜第 2名`）；p4 三暝三日（`因为你常听吴宗宪`）、p5 又是冷冷的寒冬（`因为你常听阿图表妹`）；picks_total=6（hot 3 / recall 3）、coldstart on 3 / off 4；无 fallback |
| prep/p1..p6 | 8/8, 13/13, 8/8, 8/8, 13/13, 11/11 | 14:19–14:32 | 收藏 5（十年/江南/光年之外/晴天/你比从前快乐）；下载 3（晴天/十年/演员）；搜索 6 条全带日期；eligible old **5 首 5 歌手**（十年/江南/光年之外/晴天/演员；6 − 已播《你比从前快乐》）；recent 6；events 18 |
| h4/b | 41/41 | 15:03 | oldShare=0.6；picks_total=7；前 6 已播 channel recall,oldLove,recall,oldLove,oldLove,recall → oldLove=3（第 1 首 recall）；理由条 OCR：因为你常听陈奕迅/你下载过 陈奕迅的歌/因为你常听周杰伦/你下载过 周杰伦的歌/你下载过 薛之谦 的歌/因为你常听薛之谦；无 fallback |
| h4/a | 38/38 | 15:40 | oldShare=0.0；picks_total=8；前 6 全 recall（oldLove=0）；无 fallback |
| h1 + h1/relaunch | 34/34 + 5/5 | 15:44 / 15:45 | picks_total=8；前 6 6 首位不重复、无连续 3 同歌手；理由 OCR：因为你常听周杰伦 ×2 / 为你探索 ×3 / 因为你常听薛之谦；relaunch 心动/理由条/播放页 ok，relaunch 后列表循环 |
| h2 | 29/29 | 15:58 | fav0=十年；up1=`Try (Kung Fu Panda 3 Official …)`；prev=你比从前快乐；index=4；队列=收藏 5 + up1（origin=favorites，只追加） |
| h3 + restart + restore + restart2 | 27/27, 6/6, 5/5, 6/6 | 16:00–18:00 | t0=你比从前快乐、t1=轨迹、t2=珊瑚海；u0=葡萄成熟时、u1=我好像在哪见过你；disliked songs 3 个（轨迹/你比从前快乐/葡萄成熟时）、artists 3 个（吴宗宪/周杰伦/陈奕迅）；计数 3→3（重启）→0（恢复）→0（重启）；t2 未被 ✕ 打断 |
| h5/setup + 锁屏连听（状态证据） | 11/11（setup）；h5 无 manifest（不录屏） | 18:18 | 锁屏约 47 分钟；events +11（completed 11；11 个不同 TrackID、10 个标题，珊瑚海 kugou/kuwo 各一）；队列 5→16 只追加；recent 26→26（按 TrackID 去重/封顶）；判据硬判前 6 个互异 TrackID + recent 覆盖前 6 新事件标题（`new_event_titles` 只列前 6）；h5 解锁后诊断环为空（进程重启；老板选 A：h5_diag 未验） |
| h6/setup + h6/diag + 录屏 | 17/17 + 7/7 | 20:11 / 20:22 | 清缓存后 media 4 文件（当前曲 十年 + 2 首预取）；up1=窗外、up2=屋顶；队列 5→7；录屏 419.7s/210 帧：expect 全中（提示 35 帧、心动模式 208 帧）、forbid 0；gap ok（3 段有声 344.8s，2 个 gap 1.4s/1.1s）；diag picks_total=2（recall×2）、fallback end=1、list/replay/none=0；结束 index=6/7、position=duration=322.66s；events +3（十年[切歌] + 窗外 + 屋顶[completed]；三暝三日 completed 已在 before 的 event 85） |
| h8 | 31/31 | 20:34 | 22 判据全过（实跑 31 steps）；暂停 position=40.755；playMode=listLoop、oldShare=0、appearance=system；收藏 5、下载 3、识曲 0 |
| cleanup + post | 36/36（续跑 `M7_HB_CLEANUP_CONT`） | 20:46 | 收藏=1（你比从前快乐）、下载清 0、搜索/最近/识曲 0；外观 system、滑杆 0.35（`约 3 首里 1 首旧`）、playMode=listLoop、recognizeSeconds=12；events 89（≥pre+10）；旧版 sha/记录数/Cover/Lyrics 回 pre（Music=688）；media/discover/images/url 缓存空；`clean-cache.ok=true`（removed 73） |
| 预算 | 未逐轮精确计数；估算 ≈ 计划（~90–110 轮 + 重跑） | — | 外部调用顺序、不并发；未遇 429/403/验证码；h7 重跑 1 次、h6 3 次 setup/3 次录屏/2 次 diag、cleanup 首跑失败后续跑（全归档） |

### 8.2 当前停点 / 交付状态

- `manifest.json`：`py -3.14 tools/dev/evidence_v3.py --round v3-M7 --code-sha 0ce2b1c2 --device-slices heartbeat --ci-run-json evidence/v3-M7/ci/run.json --ci-jobs-json evidence/v3-M7/ci/jobs.json` → **8 criteria 全 ok**；`device/heartbeat` ok=true（**53 checks 全 true**、issues=[]、runs **22 个**全 PASS、device/heartbeat 截图 864 张（manifest 顶层 screenshots 3031 张含旧 S1/M6 与失败 attempt 2167 张，非本片））；`g25-heartbeat-drill.log` ok；`ci` ok；`first_captured_at=2026-12-18T13:48:51+08:00 ≥ commit_time=2026-12-18T00:37:12+08:00`。
- 被验 commit 真机后无产品改动核对：`git diff --name-only 0ce2b1c2..HEAD -- ios-v3/ ios/` 为空（证据提交只在 tools/dev、docs、evidence）。
- 独立裁判 `evidence/v3-M7/judge-s2.md`：见 §8.5。

### 8.3 真机发现 / 判据校正（不改产品代码）

| # | 现象（真机） | 处置（工具/场景/判据） | 依据（截图/快照/诊断） |
|---|---|---|---|
| 1 | h7 原场景「整列热榜起播」与 T4「已在队列硬排除」冲突：热榜整列为队列后所有热榜候选被排除 | seed 改单曲收藏队列；h7 重跑一次，旧 attempt 归档 `device/h7_cold-attempt1-chart-seed/`（老板 2026-12-18 拍板） | `device/heartbeat/h7_cold/` |
| 2 | 安装工具自动续播写入事件，pre 前 HeartbeatState 非空 | pre 前只删 v3 `Data/HeartbeatState.json` 主文件 +.bak（不改产品/旧版；老板批准）；pre 事件=0 | `pre/snapshot.json` |
| 3 | 重启续播给同一首 t0 多记一条事件；RecentPlays 按 TrackID 去重 | `h3_state_deltas` 改状态口径：新增关闭事件 ≥2 含 t1 不含 u0；recent 含 t0/t1/t2（不要求 +2） | h2/h3 快照 |
| 4 | iPhone 锁屏后系统录屏停止 → h5 无法录屏（原 gap/歌名 OCR 设计不可行） | 老板 2026-12-18 选 B：h5 只锁屏连听 + App 状态验证（事件/最近/队列只追加；实测 11 条已关闭事件）；删 h5_gap_normal/h5_manual_titles 检查与 H5 录屏，gap/歌名登记未验 | `h5/setup/`、`h5/snapshot.json` |
| 5 | h5 锁屏 ~47 分钟后进程重启，内存诊断环清空（解锁后 0 条） | 老板选 A：H5_DIAG 4/5 FAIL 归档 `device/h5-diag-attempt1-empty-ring/`，去掉 h5_diag 检查与 H5_DIAG 轮，h5 诊断未验（写入 manifest.unverified） | 同上 |
| 6 | 诊断 OCR 折行漏读（如 `recognize.early.kugou:skip-` 折行） | H4A/H1/H5/H6 诊断改「复制全部」精确文本（`--diag-text-json` + `phone_tool clipboard-get`）；H7/H4B 仍截图 OCR + 去重修复 | h1/h4a/h6 `diag-copy.txt` |
| 7 | 中文输入法（拼音候选）、熟悉度滑杆 y=0.423、更多菜单 (0.903,0.102)、即将播放 ✕ (0.883,0.192)、upcoming 标题区 [0.04,0.168,0.68,0.200]、H4B 搜索后切设置 Tab 收键盘 | 校准场景坐标/输入 | 各轮 manifest |
| 8 | H6 首跑（19:26 录屏）飞行后仍切到下载歌《演员》（本地即可播）→ 无 fallback（原前提「飞行后只剩 2 首预取」不成立） | 老板批 A：临时删《演员》下载（3→2）、h6 后补回（h8 前 prep6 重下）；`h6_data_sane` 改为下载数不变且 ∈{2,3}；旧 attempt 归档 `device/h6-attempt1-download-continued/` | 19:26 录屏 `H6.mov`、旧 `h6/before.json` |
| 9 | RapidOCR 1 字误读：h7 的 `h7-title-4` 把《三暝三日》读成「三嘎三日」（h6 的 up1/up2=窗外/屋顶 OCR 正常） | 判据加 1 字 OCR 容错 `_hb_ocr_titles_match`（h6 up1/up2 仍必须与队列新增末两首一致，功能不放松）；`h6_prefetch_events_ok` 用队列新增末两首 + 新事件/recent 派生 | `h7_cold/manifest.json` `h7-title-4`；h6 diag/setup 截图 |
| 10 | H6 第二跑（19:46 录屏）：诊断场景 `launch` 默认 `--kill-existing` 把还活着的 App 强杀重开 → 内存诊断环清空，`h6_diag_fallback` 无证据（非产品崩溃；App 文案「上次启动未正常退出」= 被强杀） | `phone_driver._cli_action` 支持 `keep_existing`→`--no-kill-existing`；`M7_HB_H6_DIAG` 改仅回前台 + 加守卫 `expect_no_text 记录条数 0 条` / `expect_text 已复制`；归档 `device/h6-attempt3-diag-restarted-by-launch/`；重录第三次成功 | 归档目录、`h6/diag/manifest.json`（7/7） |
| 11 | `h8_data_sane` 期望 `playback_snapshot.mode == listLoop`，实际快照存 `PlaybackMode.rawValue`（列表循环=repeatAll；settings.playMode 才是 listLoop） | 判据改 `h8_pb.mode == pre.pb.mode`（pre=repeatAll）；selftest 夹具同步改为真实 rawValue（并给 pre 补 playback 快照） | `pre/snapshot.json`、`h8/snapshot.json` |
| 12 | 旧版校验把 `Download/Music` 计数当不变：v3 下载与旧版 688 首共用该目录（pre 688 → prep/h8 691、h6 690、post 688）→ 5 条 data_sane 判据误红 | `legacy_key` 去掉 Music 计数；新增 `legacy_music_ok`（Music == pre 基数 + 当前 v3 已完成下载数）；DB sha / 记录数 / Cover / Lyrics 仍须不变；selftest 夹具同步 | `pre`/`prep`/`h2`/`h5`/`h6`/`h8`/`post` 快照 |
| 13 | cleanup 首跑：下载行 y=0.365 落在「已完成」分段标题（新布局行 y≈0.43，滑不出删除）；清缓存后 `scroll_to 熟悉度` 只会向下滚（熟悉度在缓存上方）→ 找不到，后续全挂（12/36） | 归档 `device/cleanup-attempt1-scroll-and-swipe-coords/`；场景滑删 y 改 0.43；顺序改「先滑杆→再清缓存」；写续跑场景 `M7_HB_CLEANUP_CONT`（收藏已 1/外观已 system/缓存已清，补删 3 首下载+滑杆+清三类历史）36/36 PASS | `device/heartbeat/cleanup/manifest.json` |
| 14 | h7 首跑 30/33（整列热榜 seed 与 T4 已在队列硬排除冲突）后，重跑前做过 v3 状态重置 | 老板 2026-12-18 **13:59:44 选 A**：改单曲收藏 seed（不改产品）；用 App 界面恢复 1 首收藏（搜回并收藏《你比从前快乐》）、清空最近播放/搜索历史（设置→数据）、模式回列表循环；并授权删一次 v3 `Data/HeartbeatState.json` 主+.bak（14:07 / 14:09 两次文件删除）→ 最终 h7 窗口从 14:09 的单曲队列起（before events=0/recent=1/favorites=0）；attempt1 归档 `h7_cold-attempt1-chart-seed/`（events=6/recent=7/chart 26 首）；已写入 `manifest.unverified`「h7 冷启动窗口（真机重置偏差，老板批准）」 | 会话记录（13:59:44 owner 选 A 原文含「清最近/搜索…需再授权删一次 v3 心跳主文件+.bak」）；`h7_cold-attempt1-chart-seed/`、`h7_cold/before.json` |
| 15 | h4b 首跑 41/41 但诊断 18 屏漏 2 条 pick（App 已杀，诊断环丢失）→ 重跑前清空心跳状态 | 老板 2026-12-18 **14:48:05 选 A**：清 v3 `Data/HeartbeatState.json` 主+.bak（14:49 起 events 17 从 0 计；滑杆复位）后重跑 h4b；中间失败中试 `h4b-attempt2-wrong-start-mode`（首屏 14:49:45、manifest 14:54:55、41 步 20 项 FAIL：mode 5 项错位、diag 12 屏未找到 heartbeat.pick）的 events[0..1]=聊表心意（14:49:37）、events[2..11]=梦中的婚礼（14:50:47–15:00:05）被主轮快照继承（仅 events[12..16] 为主轮 picks 写入；这些曲目不在收藏∪下载池，不影响 oldLove=3/6）。后果：attempt1 刚播的 十年/晴天/演员 重新进入 oldLove 池 → h4b 的 oldLove=3/6 是「重置后旧爱池」口径，**不等同于 48h 新鲜度窗口下的首次规划（不作干净 PASS 背书）**；attempt1 归档 `h4b-attempt1-diag-miss/`（events=26）；已写入 `manifest.unverified`「h4b 旧爱池 48h 新鲜度（真机重置偏差，老板批准）」 | 会话记录（14:48:05 owner 选 A「再清一次 v3 HeartbeatState 主+.bak，重跑 h4b」）；`h4b-attempt1-diag-miss/snapshot.json`（events 26）vs `h4/b/snapshot.json`（events 17，自 06:49:37Z 起） |
| 16 | 证据侧 `_hb_eligible_old_candidates` 用 `started_at_epoch`（Cocoa 纪元 2001-01-01）当 Unix 纪元 → 48h 资格预检把「已播过」全判成没播过 → prep eligible 误含 06:09 播过的《你比从前快乐》（6 首），与 §5 #12 公式不符 | 改优先解析 ISO `started_at`、缺省时 Apple 纪元 +978307200 转 Unix；重算 prep eligible = 十年/江南/光年之外/晴天/演员（**5 首 5 歌手**，仍过 `prep_old_pool`），`manifest.prep.eligible_old_candidates` 同步更新；selftest 仍 0 失败；manifest 重生成 | `prep/snapshot.json`（events 0/1 为 06:09:33Z 的《你比从前快乐》）；`manifest.prep` |

### 8.4 诚实缺口（截至 2026-12-18 20:46）

- **h5 gap ≤2s + 锁屏歌名 OCR**：未验（iPhone 锁屏停录；老板选 B）。影响：T2「正常路径 ≤2s」只有单测 + 事件/队列状态证据，无音频 gap 实测；接受理由：平台限制 + 老板拍板；`manifest.unverified` 已登记。
- **h5 诊断环（picks/fallback/coldstart）**：未验（锁屏 47 分钟后 App 进程重启，内存环清空；老板选 A）。影响：h5 的 picks/fallback 计数由 h1/h4a/h6 等轮次与单测覆盖；已登记 `manifest.unverified`。
- **probe / dark** 跳过（`optional_rounds.skipped=["probe"]`；S2 无深色专项）。
- **导入歌单第五通道**：IMP 未落地，imports=0，单测/demo fixture 覆盖。
- **旧心动数据迁移 / 搜索历史日期回填 / 播放事件近似 / 首曲理由 / 曲终接续 gap**：计划 §8.6 已登记，不变。
- **锁屏副标题「心动模式」**：未实现（M3 契约不改），h5 只验歌名/事件/队列；已登记。
- **默认 1/3 比例、不感兴趣 ×0.15、fallback list/replay/none**：真机不硬判（由单测/UI/demo 覆盖）；已登记。
- **H6 临时删《演员》下载**：为造「飞行后无其他离线可播」前提（老板批 A）；h6 前后 2 首、h8 前已补回 3 首（`h6_data_sane` 允许 2/3）。
- **h7 冷启动窗口依赖老板批准的状态重置**（13:59:44 选 A；见 §8.3 #14）：最终 before（events=0/recent=1/favorites=0/单曲队列）是重置后的单窗口；旧 attempt 归档；写入 `manifest.unverified`。不再以「事件无法清 / 不可重跑」背书。
- **h4b 旧爱池 48h 新鲜度被老板批准的重置覆盖**（14:48:05 选 A；见 §8.3 #15）：h4b oldLove=3/6 是重置后旧爱池口径（attempt1 已播曲目重入池），不作为 48h 干净窗口背书；写入 `manifest.unverified`。
- **h5 实际新增 11 条已关闭事件**（不是 6 首）：11 个不同 TrackID、10 个标题（珊瑚海 kugou/kuwo 各一）；判据硬判前 6 个互异 TrackID + recent 覆盖前 6 新事件标题；`new_event_titles` 只列前 6；recent 计数 26→26（按 TrackID 去重/封顶，recent_delta=0）。
- **环境波折**：h7 重跑 1 次（含老板批准的状态重置）、h6 3 次 setup/3 次录屏/2 次 diag、cleanup 首跑失败后续跑、h5 两次 setup（首次被机主杀）；全部归档在 `evidence/v3-M7/device/*-attempt*/` 与 `h6-*`、`h5-*`、`cleanup-attempt1-*`（保留未删）。

### 8.5 证据包与裁判

- manifest：`evidence/v3-M7/manifest.json`（生成命令见 §8.2）；criteria 8 条全 ok；`device/heartbeat.checks` **53 项全 true**；`runs` **22 个**全 PASS；`unverified` **4 条**（h5 gap/歌名、h5 诊断环、h7 冷启动窗口重置偏差、h4b 旧爱池 48h 重置偏差）；device/heartbeat 截图 864 张（manifest 顶层 screenshots 3031 张另含旧 S1/M6 与失败 attempt 等 2167 张，不属本片 checks）；录屏 `manual/H6.mov`（15,447,245 B，sha256 `a4b6f66b…`，与 `h6/gap-report.json.video_sha256` 一致）；`first_captured_at` = 2026-12-18T13:48:51+08:00 ≥ commit_time 2026-12-18T00:37:12+08:00。
- `judge-s2-request.md` 已按真机事实回填。独立裁判三轮盲审：**第一轮 FAIL**（`judge-s2-attempt1-FAIL.md`：3 阻断——h4b 事件链/48h 口径未登记、h7 冷启动窗口重置未登记、文档先写「裁判 PASS」；另 7 条数字/归因）→ 修正；**第二轮 FAIL**（`judge-s2-attempt2-FAIL.md`：仅 5 条文档一致性 MUST_FIX；无证据/判据阻断）→ 修正；**第三轮 PASS（MUST_FIX 无）**（`judge-s2.md`）。
- 交付状态：**判据全过 + 裁判 PASS**（M7 片 2 心动交付完毕；被验代码 `0ce2b1c2` 未改）。

### 8.6 复跑/交接提示（下一段）

- 被验 commit 仍 `0ce2b1c2`（无产品改动）；证据/工具/文档提交见 `git log`（证据提交在代码之后）。
- 真机当前状态（cleanup+post 后）：收藏 1（你比从前快乐）/下载 0/搜索 0/最近 0/识曲 0/外观 system/滑杆 0.35/模式 listLoop；不感兴趣 0；post 已核。
- 若需重跑：h7 冷启动窗口唯一（真机曾因首跑失败 + 老板批准状态重置后有且仅有一次重跑；最终窗口只跑一次，见 §8.3 #14）；其余轮次可重跑，但重跑会改变数据状态，需按清单 §0.8 先拍照/归档；H6 重跑需用修好的 `M7_HB_H6_DIAG`（keep_existing）。
- 工具状态：`M7_HB_CLEANUP.json`（已修正顺序/坐标）+ `M7_HB_CLEANUP_CONT.json`（本次续跑用）已留仓；`phone_driver.py` launch 支持 `keep_existing`。

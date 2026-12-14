# M5 片 4 真机走查清单（设置页 11 组 / 外观 / 缓存 / 数据清理 / 诊断 / 导出 / 备份 / 保存位置）

> 目标：用一台真机把 §1.7 判据表里「必须真机」的条目逐条取证。每轮 = 一个 mtc 场景 JSON + 截图 + 机器判据 + 只读拉回核对。
> 真机：iPhone 15（iOS 27.2.1）；被验包 = 最终代码 commit 的 CI 未签名包（`evidence/v3-M5/ipa/`）。
> 走查轮次顺序固定 **PROBE → A → B1 → B2 → C1 → C2 → D1 → D2 → D3 → E1 → E2 → F1 → F2 → F3 → cleanup**（B2 依赖 B1 的深色、C2 依赖 C1 落的缓存、D2 依赖 D1 的开关、E2 依赖 E1 的收藏/导出、F2/F3 依赖上一轮退出方式）。
> 设备操作串行：全部用 `--lease lead-mtc` 排队；同一时间只跑一个 mtc_runner。

## 0 准备

```powershell
# 0) 取 CI 产物（run #51 的最终代码），装包（杀 App→签→装→拉起；保留旧数据）
py -3.14 tools/dev/ci_fetch_v3.py --sha f9bfe50a --round v3-M5
py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M5/ipa/<r51 未签名包>.ipa"

# 1) 走查前快照（设置/启动阶段/数据计数/收藏/缓存/诊断导出）
py -3.14 tools/dev/device_settings_evidence.py --snapshot-json evidence/v3-M5/device/settings/pre/snapshot.json
```

> 测试数据基线（S3 清理后）：`Download/Music` 689 首（旧版 688 + 真实下载《你比从前快乐》1）、`Download/Cover` 688、`Download/Lyrics` 671；旧记录 688、新记录 1。
> 走查只碰 v3 的 `Data/*.json` 与 `Library/Caches/Media`、`诊断/favorites-*.json`；不动旧版 688 首与旧 `downloads.json`。
> 若 `pre/snapshot.json` 里 `favorites.titles` 已含《你比从前快乐》或已有其它收藏，E1 的「点 mini 心形」步要按现场改（见 E 轮备注）。

## 1 各轮

| 轮 | 判据（FR） | 场景 | 机器判据 | 只读拉回 / 证据 |
|---|---|---|---|---|
| **PROBE** | 校准设置页坐标（不记判据） | `M5_SET_PROBE.json` | 截图 7 张（顶/中/底） | 用 OCR 定位 Toggle 右侧、滑杆 y、数据行「清空」x |
| **A 11 组总览** | SET-001/012/014：11 组齐全、歌单说明、无 9 项下线项、关于页（版本/版权/留存规则/诊断条数） | `M5_SET_A.json` | 11 组标题 + 歌单说明 + 9 项下线短语 `expect_no_text` + 关于页 4 项；`2.5.0`、`数据只在本机` 等 | `a/*.png` 5+ 张；`a/snapshot.json`（默认设置） |
| **B1 外观立即生效** | SET-002：三档切换立即生效（浅/深/跟随系统） | `M5_SET_B1.json` | 3 张截图（浅→深→跟随系统），页面元素仍在；最后切回深色并 home | `b1/snapshot.json`：`settings.values.appearance == "dark"`、`launch_state.payload.cleanExit == true` |
| **B2 重启保留 + 深色五 Tab** | SET-002、NFR-UI-003：重启仍是深色；深色下发现/收藏/识曲/下载/设置可读可点 | `M5_SET_B2.json` | 重启首屏深色截图；五 Tab 各 1 张 + 文案；恢复「跟随系统」 | `b2/snapshot.json`：`appearance == "system"` |
| **C1 在线播歌落缓存** | SET-004 + PLAY-011：搜索《晴天》→ 点行在线播放 → 打开歌词（加载词源）→ 回设置看播放缓存已缓存数字 | `M5_SET_C1.json` | 播放缓存组截图（`已缓存 N 首 · X MB`）；搜索/播放/歌词 UI 正常 | `c1/snapshot.json`：`playback_cache.files` 至少有 1 音频 + 1 侧车；`lyrics_cache.count >= 1`（晴天有词）；`favorites` 不变；截图 c00–c06 |
| **C2 字号同步 + 清空缓存** | SET-003/004 + LYR-011：设置改字号「特大」→ 播放页 `字号 · 特大`；播放页点字号→设置页回到「跟随系统」；清空歌词/播放缓存二次确认→0 首 | `M5_SET_C2.json` | 确认弹层（`确认清空`）、`已缓存0首`、`0.0MB`、`特大`/`跟随系统` | `c2/snapshot.json`：`playback_cache.files == []`、`lyrics_cache.count == 0`、`settings.values.lyric_font == "system"`；截图 c10–c21 |
| **D1 开关/时长/保存位置** | SET-005/006/008：车载关、仅 Wi-Fi 关、后台下载关、识曲 20 秒、保存位置 sheet 打开/关闭、心动默认文案 | `M5_SET_D1.json` | 保存位置 sheet（恢复默认/新建文件夹/关闭）；20 秒选中；关闭 sheet 回设置 | `d1/snapshot.json`：`car_auto_play=false`、`wifi_only=false`、`bg_download=false`、`rec_seconds=20` |
| **D2 重启保留 + 恢复默认** | SET-005/006/008：重启后开关仍关、识曲仍 20 秒（截图+设置值）；恢复车载开/Wi-Fi 开/后台开/12 秒 | `M5_SET_D2.json` | 重启截图（开关关、20 秒选中）；恢复后截图 | `d2/snapshot.json`：`car_auto_play=true`、`wifi_only=true`、`bg_download=true`、`rec_seconds=12` |
| **D3 数据清理** | SET-007：搜索历史/最近播放/识曲历史条数、二次确认（取消不改）、确认后 0；最近播放页空态；搜索页无历史胶囊 | `M5_SET_D3.json` | 确认弹层、取消后 `expect_no_text 确认清空`、`0条`/`0首`、`还没有播放记录` | `d3/snapshot.json`：`search_history.count=0`、`recent_plays.count=0`、`recognize_history.count=0`；截图 d20–d30 |
| **E1 iCloud 读回 + 导出收藏** | SET-010：开关 ON → 读回「随 iCloud 备份」+「已开启」；OFF → 读回「不随…」+「已关闭」；导出收藏提示「已导出到…」 | `M5_SET_E1.json` | 两次读回文案 + 后果文案；`已导出到` | `e1/snapshot.json`（`icloud_backup=false`、`favorites.count`、`exports` 列表、`settings.values.icloud_backup=false`）；`e1/export-proof.json`（导出文件与 `Data/Favorites.json` 逐字节相等） |
| **E2 取消收藏复原** | 清理：把 E1 临时收藏的《你比从前快乐》取消（恢复走查前收藏状态） | `M5_SET_E2.json` | 取消后截图 | `e2/snapshot.json`：`favorites` 回到 `pre` 的值 |
| **F1 播放诊断** | SET-009/APP-011：记录条数、上次启动停在、最近 200 条说明、复制全部→「已复制」；结束后 home（正常切后台） | `M5_SET_F1.json` | `记录最近`/`记录条数`/`上次启动停在`/`已复制` | `f1/snapshot.json`：`launch_state.payload.cleanExit == true`、`stage=ready`；截图 f00–f03 |
| **F2 正常切后台** | SET-009：重启后诊断页显示「正常切后台」 | `M5_SET_F2.json` | `上次启动停在` + `正常切后台` | 截图 f10；结束后**强杀 App**（`py -3.14 tools/dev/device_kill_app.py`） |
| **F3 未正常退出** | SET-009：强杀后重启，诊断页显示「未正常退出」 | `M5_SET_F3.json` | `上次启动停在` + `未正常退出` | 截图 f20；结束 home 留干净状态 |

> 每轮命令模板：
> ```powershell
> py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M5/device/settings/<轮> ``
>   --case M5_SET_<轮> --lease lead-mtc --steps tools/dev/scenarios/mtc/M5_SET_<轮>.json
> ```
> 快照/导出核对命令模板：
> ```powershell
> py -3.14 tools/dev/device_settings_evidence.py --snapshot-json evidence/v3-M5/device/settings/<轮>/snapshot.json
> py -3.14 tools/dev/device_settings_evidence.py --export-proof-json evidence/v3-M5/device/settings/e1/export-proof.json `
>   --export-name "<从 e1 snapshot.exports 取到的 favorites-*.json>"
> ```

## 2 设置项 / 文案对账（真机 OCR 关注）

- 根页无导航栏标题，顶部大字「设置」；分组：外观 / 播放 / 存储 / 歌单 / 心动模式 / 歌词 / 播放缓存 / 识曲 / 下载 / 数据 / 关于。
- 歌单组：`导入歌单`（纯文本不可点）+ `歌单导入功能上线后可用`。
- 存储组：`iCloud 备份`、`已开启：…`/`已关闭（默认）：…`、`当前状态：下载与导入的音乐不随 iCloud 备份` / `…随 iCloud 备份` / `当前状态：尚未生效`、`导出收藏数据（排查用）`。
- 歌词组：`歌词字号`（跟随系统/大/特大）、`可缓存歌曲数量` + `200 首`、`已缓存 N 首`、`清空歌词缓存`。
- 播放缓存组：`可缓存歌曲数量` + `50 首`、`已缓存 N 首 · X MB`、`清空播放缓存`。
- 数据组：`搜索历史` / `最近播放` / `识曲历史` + `N 条/首` + `清空`；`清空后不可恢复。`。
- 确认弹层：标题「清空 N 首歌词缓存？」等，按钮「取消」「确认清空」（点背景也取消）。
- 保存位置：自定义 sheet（`保存位置` / `恢复默认` / `新建文件夹` / `关闭`），复用下载页同一 `DownloadSaveLocationSheet` 与同一 `DownloadModel`。
- 关于页：`版本 2.5.0 (1)`、`数据保留规则` 三句、`诊断记录 N 条`、版权声明；**无导出诊断文件按钮**（留 M8）。
- 播放诊断页：`记录最近 200 条：…`、`记录条数 N 条`、`上次启动停在：…`、`复制全部`/`已复制`、`最近记录（新的在上）`。

## 3 清理（走查结束）

```powershell
# 1) 删除本次导出的收藏数据（只删 诊断/favorites-*.json；报告落盘）
py -3.14 tools/dev/device_settings_evidence.py --clean-exports evidence/v3-M5/device/settings/cleanup/removed-exports.json
# 2) 最终快照（对照 pre：设置恢复默认、收藏复原、搜索/最近/识曲历史 0、缓存 0、导出已删）
py -3.14 tools/dev/device_settings_evidence.py --snapshot-json evidence/v3-M5/device/settings/post/snapshot.json
```

- 设置恢复默认：外观=跟随系统、歌词字号=跟随系统、识曲=12 秒、仅 Wi-Fi=开、后台下载=开、车载=开、iCloud 备份=关、歌词缓存上限=200、播放缓存上限=50。
- 心动熟悉度：滑杆拖动后无法精确回到默认 1/3（步进 0.05）；现场按最接近 1/3 的值（0.35 或 0.30，文案仍是「约 3 首里 1 首旧」）并记录在 `post/snapshot.json` 的 `heartbeat_old_share`。
- 走查产生的数据：`Data/SearchHistory.json`、`Data/RecentPlays.json`、`Data/RecognizeHistory.json` 已被 D3 清空；`Data/Favorites.json` 按 E2 复原；`Library/Caches/Media`（播放缓存）与 `Data/LyricsCache.json` 已被 C2 清空；`Data/LaunchState.json` 保留最后一轮；`Data/Settings.json` 保留恢复后的默认值。
- 不碰旧版 688 首音频/旧 `downloads.json`；不动旧版旁车（本轮无需旁车操作）。

## 4 诚实登记（未覆盖 / 已知限制）

- 歌单组只做说明行，无导入入口（IMP 后续片，老板拍板）。
- 心动「不感兴趣」计数/恢复未做（M7）。
- 识曲聆听时长只落盘，倒计时消费在 M7；车载自动播放只落盘，车载续播在 M8。
- iCloud 备份开关的「真实排除」以 App 读回（`URLResourceValues.isExcludedFromBackup`）+ `Settings.json` 双证据；未做整机 iCloud 备份恢复演练。
- 完整一键导出诊断 / 关于页四项留 M8；本片只验「导出收藏数据」。
- FR-PLAY-011 飞行模式播已缓存的真机验证留 M9；本片验证「在线播放→播放缓存写入→设置页统计→清空」。
- 播放缓存整首下载在后台进行：播完/播中会有一次额外整首流量（FR-PLAY-011 语义），失败只记诊断不打断播放；真机观察点：播《晴天》约 8–15 秒后播放缓存出现 1 首。

# M6 片 1 真机走查清单（发现页内核 + 酷我/本地纵切 + 图片管线）

> 目标：按 `docs/dev/v3-M6-plan.md` §1 的 S1-1~S1-14 判据，用一台真机把必须真机的条目逐条取证。
> 真机：iPhone 15（iOS 27.2.1）；被验包 = 最终代码 `<code-sha>` 的 CI 未签名包（`evidence/v3-M6/ipa/`），全能签签名后 `build/signed/`。
> 设备操作串行：全部 `--lease lead-mtc`；同一时间只跑一个 mtc_runner。
> **实测约束（2026-12-15）**：本机 iPhone 一开飞行模式就断 USB（usbmux `[]`），离线轮无法由 Agent 经 HID 驱动。
> **手动离线轮操作要点（D1 首轮踩坑后订正）**：
> 1. 开飞行模式后**等 10 秒**再开 App（首轮 13:43:57 切飞行、13:44:00 开 App、13:44:01 就写入了今日缓存——无线电还没断干净，内容是真联网取的，不是产品 bug）；
> 2. 录屏前**不要在线打开 App**（否则今日缓存已写好）；
> 3. 每轮开始前由 Agent 在 USB 在线时清缓存/改 day 并确认 App 已退出；
> 4. **HTTP 缓存第二源（已修，必须在新包复验）**：真机发现 `Library/Caches/com.jz.musichelper/Cache.db` 会把酷我接口响应/图片存进 URLCache（14:02 实测有 `ksong.s`、`artistInfo` 条目），会造成「无本地缓存+断网/跨天重取」时回放旧响应。`URLSessionHTTPClient` 已结构性禁用（默认 ephemeral + `urlCache=nil` + 请求强制 `reloadIgnoringLocalCacheData`）。**首轮真机包 f5837e5d 不含此改动**（14:1x 才改、未提交未出包），因此首轮真机证据不能作为最终证据；全部真机轮次必须用含此改动的最终包重跑。新包验证点：D2 在线首载后快照 `url_cache.exists == false`（App 不再写 `Cache.db`）。
> 5. **走查期间打开勿扰/专注模式并临时关闭通知横幅**（2026-12-15 15:17 演练时一条 10086 短信横幅盖住队列顶部「来自歌单」，造成一次 OCR 误判；真机轮次同样可能被任何通知打断）。
> 因此离线轮 **D1 / D3B / D4B / D5-offline 由机主手动操作+录屏**（走查时通知机主具体步骤），Agent 负责
> USB 在线时的状态准备/快照/录屏抽帧 OCR 核对（`tools/dev/discover_manual_verify.py`）；其余轮 Agent 用
> `mtc_runner` 自动跑。手动轮顺序：**Agent 准备（清缓存/改 day/拍快照）→ 机主开飞行模式操作并录屏 → 关飞行 → Agent 拍快照+抽帧核对**。

## 0 准备

```powershell
# 0) 取 CI 产物（run 四 job 全绿）、全能签签名并装包（杀 App→签→装→拉起；保留旧数据）
py -3.14 tools/dev/ci_fetch_v3.py --sha <code-sha> --round v3-M6 --require-success
py -3.14 tools/dev/qn_sign.py pipeline "evidence/v3-M6/ipa/<ipa 文件名>" --out build/signed

# 1) 走查前快照（确认无 Discover 缓存；记录收藏/最近/搜索/旧数据基线）
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/pre/snapshot.json
# 若 pre 里 discover_cache.exists == true（上次残留）：先清测试缓存再拍一次
# （删 Library/Caches/Discover、Images，以及 URLSession 的 Cache.db*/fsCachedData）
py -3.14 tools/dev/device_discover_evidence.py --clean-cache --report-json evidence/v3-M6/device/discover/pre/clean-cache.json
py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/pre/snapshot.json
```

> 基线（沿用 M5 片 4 收尾）：`favorites = ["你比从前快乐"]`、最近播放 0、搜索历史 0、识曲历史 0、外观 system、旧版 `downloads.json` 与 `Download/Music` 688 首（或既有基线）不变。走查只碰 `Library/Caches/Discover`、`Library/Caches/Images`、最近播放、搜索历史、外观；**不动收藏、不动旧版 688 首与旧 `downloads.json`**。
> 现场坐标：播放器收起按钮 ~`(0.107, 0.104)`（M5 实测）；其余（返回按钮、下拉刷新手势、模块滚动停靠）在 PROBE 轮用截图校准后写进场景。
> 场景文件：`tools/dev/scenarios/mtc/M6_DISC_*.json`；每轮输出 `evidence/v3-M6/device/discover/<轮>/`（`manifest.json` + 截图/录屏）。

## 1 各轮

| 轮 | 判据（S1/FR） | 场景 | 机器判据（OCR） | 快照 / 只读 / 对照 |
|---|---|---|---|---|
| **D1 断网无缓存**（机主手动录屏） | S1-2/3/14：无缓存失败行+重试、无假列表、最近隐藏、未实现模块不出现 | 机主手动（**录前别在线开 App**）：开飞行模式 → **等 10 秒**让蜂窝/Wi-Fi 完全断掉 → 开始录屏 → 冷启 App → 等 8s → 慢滑到底 → 回顶 → 停止录屏 → 关飞行 → 录屏发群 | `discover_manual_verify.py`：`发现`、`搜索歌曲`、`网络不可用`、`重试` 命中；`猜你喜欢`、`编辑精选`、`Bilibili`、`网易热歌`、`我的歌单`、`酷我热歌榜`、`最新单曲`、`歌手大全`、`歌单广场` 0 命中；**注意**：最近播放若含之前播过的 Demo 歌（本地记录），不算远端假数据（D-15），核对时按此判 | `d1/snapshot.json`：`discover_cache.exists == false`、`images_cache.exists == false`、`url_cache.exists == false`、数据/旧版与 pre 一致；`d1/manual-report.json`；帧 PNG |
| **D2 在线首次加载** | S1-1/3/6/7/9/11/13/14：真实数据与来源、图片可加载、顺序、无未实现模块 | `M6_DISC_D2.json` | `歌手大全`、`酷我歌手`、`最新单曲`、`酷我每日新歌`、`酷我热歌榜`、`酷我官方榜`、`歌单广场`、`酷我歌单`、`查看全部`；`expect_no_text`：`猜你喜欢`、`Bilibili`、`网易热歌`、`我的歌单` | `d2/snapshot.json`：4 个 section 存在且 `day == today`；`kuwoHot.count == 100`、`newReleases.count == 100`、`artists.count == 30`、`playlistSquare.count == 30`；`images_cache.file_count > 0`；**`url_cache.exists == false`（新代码不再写 HTTP 缓存）**；旧版/收藏未动；截图（顶/中/底） |
| **D3 同日第二启（在线）** | S1-5：缓存命中首帧有内容；同日零请求（缓存文件不被重写） | `M6_DISC_D3.json`（先 kill；`rec_start`→`launch`→sleep→`rec_stop`） | 启动后 `歌手大全` 很快出现（首帧内容）；`rec` 录屏抽帧证明首帧无骨架/无失败行 | `d3/snapshot.json`：4 个 section 的 `sha256` 与 D2 **逐一相等**（同日没取网/没重写）；`saved_at` 不变；截图 |
| **D3B 同日第二启（离线，机主手动录屏）** | S1-5：离线也直接显示缓存内容、不报失败 | 机主手动：飞行模式开→App 切掉重开→等 5s→滑到热歌/歌单→录屏 `manual/D3B.mp4` | `discover_manual_verify.py`：`歌手大全`、`酷我热歌榜`、`歌单广场` 命中；`网络不可用`、`刚才没刷新成功` 0 命中 | `d3b/snapshot.json`：section `sha256` 与 D2 相等；`d3b/manual-report.json`；帧 PNG |
| **D4 下拉刷新（在线成功）** | S1-4/5：下拉强制重取、刷新中不闪白不清空 | `M6_DISC_D4.json` | 下拉前后 `歌手大全` 都在；`酷我热歌榜` 仍在 | `d4/before.json`、`d4/after.json`：4 个 section 的 `saved_at` 均变化（重写过）；`count` 仍 100/100/30/30；截图 |
| **D4B 下拉刷新（离线失败，机主手动录屏）** | S1-2/4：旧内容保留 + 行内提示 + 重试；失败不写缓存 | 机主手动：App 停在发现页顶→开飞行→下拉刷新→等 8s→看提示行→滑到热歌再看→录屏 `manual/D4B.mp4` | `discover_manual_verify.py`：`刚才没刷新成功`、`歌手大全`、`酷我热歌榜` 命中；`网络不可用` 0 命中 | `d4b/snapshot.json`：section `sha256` 与 D4-after **相等**（失败不重写缓存）；`d4b/manual-report.json`；帧 PNG |
| **D5 跨天（冻结/重取）** | S1-5：旧日缓存先显示旧内容+提示；在线重取后 day 回到今天 | Agent：`--rewrite-cache-day <昨天>`；机主手动：飞行模式开→冷启→等 6s→看提示+旧内容→录屏 `manual/D5-offline.mp4`→关飞行；Agent 恢复 USB 后 `M6_DISC_D5_ONLINE.json` | 离线录屏：`刚才没刷新成功`、`歌手大全` 命中，`网络不可用` 0 命中；在线：`歌手大全`、`expect_no_text 刚才没刷新成功` | `d5/rewrite.json`（改 day 报告）、`d5_offline/snapshot.json`（section day == 昨天、sha 未变）、`d5_online/snapshot.json`（section day == today、saved_at/sha 变化）、`d5_offline/manual-report.json`；帧 PNG |
| **PROBE** | 校准（不记判据；放在 D5 后，此时缓存已热、可顺手点一行） | `M6_DISC_PROBE.json` | 无（只拍顶/中/底、歌单整页、歌手整页、播放器/队列；校准 mini 条 (0.30,0.84)、播放器关闭 (0.107,0.104)、返回 (0.055,0.098)、下拉手势） | 截图；校准记录写进 `probe/NOTES.md`（PROBE 会点一行播放，给 D10 留一条最近播放） |
| **D6 榜单名次 + 点第 5 行整列队列** | S1-6/8（FR-HOME-006/007）：官方顺序 1–100；点第 5 行 = 当前第 5、队列=21；实际出声 | `M6_DISC_D6.json` | 模块点第 5 行（`tap_row` 记 `row5`）→ 播放页 `expect_var row5`；`播放列表`→`来自榜单`；整页 `screen.chart`/`共 100 首`/`酷我官方榜`；`expect_no_text`：`网络不可用` | `d6/source-compare-kuwoHot.json`（源快照 vs 缓存顺序逐项相等）；`d6/cache-section-kuwoHot.json`；截图（模块 21 行、第 5 行播放页、队列、整页 100、搜索后 rank）；播放进度前进截图 |
| **D7 最新单曲排序 + 模块点卡队列 12** | S1-7/8（FR-HOME-008/007）：发行日倒序/同日/缺日期最后；点卡=12 首 | `M6_DISC_D7.json` | 模块 `最新单曲`、`酷我每日新歌`、`查看全部`；点第 1 张卡（`新单曲` 角标）→ 播放页 `expect_var new1`；`播放列表`→`来自发现`；整页 `screen.newSongs`/`共 100 首` | `d7/source-compare-latest.json`（源顺序按 FR-HOME-008 重算 vs 缓存顺序相等）；`d7/cache-section-newReleases.json`；截图 |
| **D8 歌单广场 + 歌单详情** | S1-9/10（FR-HOME-010）：热门/最新、30/页、滚动继续加载；详情头图/创建者/播放量/已载入说明/播放全部/随机/本页搜索/定位 | `M6_DISC_D8.json` | `歌单广场`；切 `最新`；慢滑 10 次后 `expect_new_rows`（出现新行）+ 截图；点卡→`screen.playlist` 标题、`次播放`、`首`、`播放全部`、`随机`；定位 → 提示或高亮；播放全部 → 播放页 → 队列 `来自歌单`；本页搜索输入 `zzzx` → `没有匹配` + 计数行 `筛选后`（OCR 常把 0 读成全角，断 `筛选后` 稳）；`expect_no_text`：`曲风`。**「没有更多了」真机不可达**（酷我最新 total 9095、30/页 ≈ 304 页）→ 由模拟器夹具 `DiscoverUITests.testSquareSwitchSortAndLoadToEnd`（total=75）验证；见 §3 | `d8/snapshot.json`：`section-playlistSquare`、`square-new-p1.json`、`playlist-*.json` 存在且 day==today；截图（热门/最新/滚动后/详情/定位/播放页/队列/搜索无匹配/返回） |
| **D9 歌手大全 + 歌手页** | S1-11/12（FR-HOME-011）：7 分类、A–Z 真实传参、三列、分页；歌手页头像/粉丝/歌曲/播放全部/显示更多 | `M6_DISC_D9.json` | `screen.artists`；切 `华语`/`欧美`/`组合`/`日韩男`/`日韩女` 各出卡片；`全部`+`热门` 点开第一行歌手→`screen.artist` → `播放全部`/`随机`/`定位`/`显示更多`/`已显示`（进度）→ 播全部 → 队列 `来自歌手`；返回列表→字母行横滑到底**坐标点选 `Z`（胶囊文字 OCR 不可读；选中后橙色高亮见截图）**→ 卡片全为 Z 拼音/Zyboy → 点开 Z 歌手页 | `d9/snapshot.json`：`artists-*-p1.json`、`artists-all-Z-p1.json`、`artist-*-p1.json` 存在且 day==today；`z-prefix-check.json`（Z 缓存 30 个名字全为 Z 拼音首字母/Zyboy）；截图（分类、Z 高亮、歌手页、显示更多前后） |
| **D10 最近播放 + 搜索入口 + 相邻面** | S1-13/15（FR-HOME-013、搜索/键盘相邻回归）：播过的歌进最近模块；清空后整块消失；搜索入口与键盘正常；既有 Tab/收藏/设置可达 | `M6_DISC_D10.json` | `最近播放`、`recent.entry`；进最近页 `清空`→确认→`还没有播放记录`；返回发现页 `expect_no_text`：`最近播放`；点搜索入口→键盘在→点键输入 `love`→`搜索`→状态行/失败提示；`expect_no_text`：`猜你喜欢` | `d10/snapshot.json`：`recent_plays.count == 0`、`search_history.count == 1`（'love'）；截图（最近模块/最近页/空态/搜索页/键盘/结果） |
| **D11 深色 + 五 Tab 相邻回归** | S1-15：深色可读、五 Tab 可达、设置页/收藏页/播放页未回归 | `M6_DISC_D11.json` | 设置→`外观`→`深色`；回发现页 `发现`、`歌手大全`、`酷我热歌榜` 可读；`收藏`/`识曲`/`下载`/`设置`/`发现` 五个 Tab 标题可见；恢复 `跟随系统` | `d11/snapshot.json`：`appearance == "system"`；截图（深色发现页顶/中、五个 Tab、恢复设置） |
| **CLEANUP** | 复原：清发现缓存 + 图片缓存；清搜索历史；确认收藏/旧版未动 | `M6_DISC_CLEANUP.json` + `--clean-cache` | 设置→数据→`清空` 搜索历史→确认（`0 条`）；回发现页；退出到桌面 | `cleanup/clean-cache.json`；`post/snapshot.json`：`discover_cache.exists == false`、`images_cache.exists == false`、`recent_plays.count == 0`、`search_history.count == 0`、`favorites == pre`、`legacy` 与 pre 一致、`appearance == "system"` |

> 每轮命令模板（**每轮先 kill App 再跑场景**；快照在场景前/后按表拍）：
> ```powershell
> py -3.14 tools/dev/device_kill_app.py
> py -3.14 tools/dev/mtc_runner.py --outdir evidence/v3-M6/device/discover/<轮> `
>   --case M6_DISC_<轮> --lease lead-mtc --steps tools/dev/scenarios/mtc/M6_DISC_<轮>.json
> py -3.14 tools/dev/device_discover_evidence.py --snapshot-json evidence/v3-M6/device/discover/<轮>/snapshot.json
> ```
> D1 前：`pre/snapshot.json` 确认无缓存 →（机主开飞行模式）→ kill → D1。
> D4：kill → 拍 `d4/before.json` → 跑 D4 场景 → 拍 `d4/after.json`。
> D4B：机主开飞行模式 → kill → 跑 D4B 场景 → 拍 `d4b/snapshot.json` → 机关飞行。
> D5：`--rewrite-cache-day <昨天> --report-json d5/rewrite.json` → 开飞行 → kill → 跑 D5_OFFLINE → 拍 `d5_offline/snapshot.json` → 关飞行 → kill → 跑 D5_ONLINE → 拍 `d5_online/snapshot.json`。
> D6/D7 前：`discover_source_snapshot.py --outdir .../source`（顺序 2 请求）；跑完 D6/D7 后 `device_app_files.py ... cat` 拉缓存做 `--order-compare-json`。
> D9：真实分类/字母都会落缓存（`artists-all-Z-p1.json`、`artists-<cat>-hot-p1.json`×≥5、`artist-<id>-p1.json`），由 `d9/snapshot.json` 核对。
> D10/D11 后：`cleanup/clean-cache.json` + `post/snapshot.json`（先 CLEANUP 场景清搜索历史、`--clean-cache` 清缓存，再拍 post）。
> 源快照（D6/D7 前各 1 次只读请求，顺序、不并发；记录时间/sha）：
> ```powershell
> py -3.14 tools/dev/discover_source_snapshot.py --outdir evidence/v3-M6/device/discover/source
> ```
> 顺序对照（本机）：
> ```powershell
> py -3.14 tools/dev/device_app_files.py com.jz.musichelper cat Library/Caches/Discover/section-kuwoHot.json > evidence/v3-M6/device/discover/d6/cache-section-kuwoHot.json
> py -3.14 tools/dev/device_discover_evidence.py --order-compare-json evidence/v3-M6/device/discover/d6/source-compare-kuwoHot.json `
>   --kind kuwoHot --source-raw evidence/v3-M6/device/discover/source/kuwoHot-raw.json --cache-file evidence/v3-M6/device/discover/d6/cache-section-kuwoHot.json
> ```

## 2 走查口径

- **无缓存断网**必须是「安装后首次启动之前」：pre 快照确认 `discover_cache.exists == false`、`images_cache.exists == false`、`url_cache.exists == false`；飞行模式由机主在 D1 前打开并确认（状态栏无 Wi-Fi/蜂窝，热点也关闭），D1 结束后关闭。
- **已知坑（2026-12-15，已修、新包复验）**：首轮包 `URLSessionHTTPClient` 用 `URLSession.shared`，CFNetwork 会在 `Library/Caches/com.jz.musichelper/Cache.db` 保存接口响应；只清 `Library/Caches/Discover` 不够，断网首启仍可能从 HTTP 缓存回放数据并重新写出 Discover 缓存。现已改为 ephemeral + 无 URLCache + 请求 `reloadIgnoringLocalCacheData`。`--clean-cache` 仍会连同 `Cache.db*` 与 `fsCachedData/*` 一起清（照顾旧包残留）；新包的验证看 D2 快照 `url_cache.exists == false` 与 D1 无缓存断网结果。
- **同日零请求**：D3 与 D2 的 section `sha256`/`saved_at` 逐一相等（缓存文件没被重写、没新增 Images？图片可能补缓存，不作硬判；section 硬判相等）。D3 录屏用 `rec_start`/`rec_stop` + `tools/dev/extract_frames.py` 抽启动首帧。
- **今日/昨日**：`today = 运行日（Asia/Shanghai）`；D5 用 `--rewrite-cache-day <昨天>` 只改 `section-*.json` 的 `day`，不改 payload；D5 在线重取后 `day` 必须回到 today。
- **榜单/最新对照**：`discover_source_snapshot.py` 各取 1 次原始响应（酷我 `ksong.s` 与 `playListInfo pid=1082685104`），保存原始字节 + sha + 获取时间；`--order-compare-json` 逐项比较（酷我榜：原始 `musiclist[].id` 顺序；最新：按 `releaseDate` 倒序、同日保源序、缺日期最后、同 rid 去重）必须 `order_equal == true`。只读 2 次、顺序执行；不重放/不并发。
- **队列 21 行**：真机 OCR 验证「点第 5 行 → 播放页标题 = 第 5 行 + 队列来自榜单 + 队列多行截图 + 出声/进度前进」；精确 21 行由模拟器 `DiscoverUITests`（XCUITest 数 `sheet.queue.row.*`）与解析/引擎单测（模块取前 21、整页 100）钉住，真机不伪造数量。
- **已载入/共 N 首**：真机歌单详情 `discover.playlist.loaded` 文案（OCR）；若该歌单总曲数 ≤100 则显示「共 N 首」，按现场数据记录。
- **图片**：D2 起截图观察封面/头像/歌单图占位或真图；`images_cache.file_count > 0` 证明图片缓存确实写盘；单张图失败只显示占位、不崩（不专门造坏图）。
- **飞行模式切换**：由机主操作；每轮开始/结束以快照 `captured_at` 与场景 manifest 时间为序，不并发跑两条设备命令。
- **不改用户数据**：不删/不改 `Data/Favorites.json`；不碰旧版 `downloads.json` 与旧 688 首；D10 清空的只是本次走查新产生的最近播放/搜索历史；CLEANUP 只删发现页/图片测试缓存。

## 3 诚实缺口 / 限制（走查后回填）

- 网易热歌/网易歌单/Banner/B 站榜/我的歌单不在本片（S2；`FR-HOME-012`「导入后出现」依赖 IMP，S1 只验未导入隐藏）。
- 播放页/MiniPlayer 封面仍为占位（`CoverPane`/`MiniPlayerBar` 未接图片管线；S2 接 B 站封面身份时一起接）。
- 深色只走发现页 + 五个 Tab 文案；AX5/VoiceOver 全量走查留 M9 矩阵。
- 「刷新失败提示」为每块行内提示（可能多行相同文案）；真机 OCR 以至少一处命中 + 截图逐块核对为准。
- 跨天用改缓存 day 注入（不改系统时间）；设备系统日期未改。
- **歌单广场「没有更多了」真机未取证**：酷我最新总数约 9095 张、30 张/页，要翻约 304 页才到绝对末尾，真机 10 次滑动只验证「滚动后继续加载出新行」（`expect_new_rows` + 截图）；到底文案由模拟器夹具（`DiscoverUITests.testSquareSwitchSortAndLoadToEnd`，total=75）与分页单测（`DiscoverSquarePagingTests`）覆盖。
- **「已载入 100 首 / 共 N 首」真机未直接出现**：现场打开的酷我歌单总曲数 ≤100（如 23 首），页面显示「共 23 首·酷我歌单·…」；超过 100 首时的「已载入 100 首 / 共 N 首」由模拟器 `DiscoverUITests.testPlaylistDetailShowsLoadedCountAndActions`（夹具 total=120）与单测 `DiscoverPoliciesTests`（loaded=100,total=653）覆盖。
- **首轮证据包作废重跑**：首轮真机走查包为 `f5837e5d`（不含 `URLSessionHTTPClient` 禁 URLCache 改动）；该改动提交并出新包后，D1–D11 与 CLEANUP 全部重跑，最终证据只取新包轮次（旧轮次与演练轮次移到 `work/` 仅作历史）。
- **歌手页每页实际 20 首**：酷我 `artistMusic` 请求 `rn=50`，真机实测每页返回 20 首（进度 20/1223 → 显示更多 → 40/1223）；需求 FR-HOME-011 只要求分页加载；计划里「50/页」是请求值，真机条数以 20 为准（已改计划 §5）。
- **D9 字母胶囊 OCR 不可读**：A–Z 胶囊的字很小，整屏/裁剪 OCR 都认不出；脚本横滑字母行 6 次到底后按坐标 (0.902,0.249) 点选 `Z`，截图可见 Z 变橙色高亮；判据用 `artists-all-Z-p1.json` 的 30 个名字核对（周/张/郑/卓/甄/曾/张… 拼音首字母 Z + Zyboy忠宇），并故意设在「热门歌手页—显示更多—播放/队列」之后，避免 Z 歌手歌少导致没有「显示更多」。
- **OCR 易错字**：`0` 常被读成全角 `０`（D8 计数行改用 `筛选后`）；`M0 骨架` 常读成 `MO 骨架`（D11 立判据改用 `骨架`）。
- **最终被验包**：`6f5251e4`（CI run #56 四 job 全绿，53 条 UI 用例 0 失败）；签名包 `JZ 音乐_2.5.0_20261215155532.ipa`。旧包 f5837e5d 的首轮轮次已移到 `work/m6-archive/`，不作最终证据。
- **手动轮也给 manifest**：`discover_manual_verify.py` 现在会把录像/expect/forbid 结果写成与 mtc_runner 同结构的 `<轮>/manifest.json`（D1 14 条、D3B 6 条、D4B 5 条、D5 离线 5 条），证据检查器一视同仁。
- **发现（非本片判据，登记）**：① 自动补搜污染搜索历史：`SearchRescue` 复用带 history 的 `SearchEngine`，播放取流兜底会把「歌名 歌手」写进搜索历史（本轮实测「如愿 王菲」，16:30:45；`notes/auto-rescue-search-history.txt`），D10 前已清；② 播放后 `Cache.db` 再出现，但只有 NowPlayingCenter 的 3 条专辑封面（`URLSession.shared`），不含发现接口（`notes/cache-db-after-playback.txt`）；发现页网络层 D2 快照 `url_cache.exists=false` 已验证不写 HTTP 缓存。
- **最终轮结果**：pre 快照三类缓存全空；D1–D11 + CLEANUP 16 轮全 PASS；d6/d7 `order_equal` 100/100；D2 四块今日 30/100/100/30、images=32、`url_cache=false`；跨天后 day 改昨日→离线保持→在线回今日（savedAt/sha 全变）；post 快照缓存全空、收藏/旧版未动、外观 system、最近/搜索 0。

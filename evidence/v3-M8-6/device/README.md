# v3-M8-6 真机走查记录（2026-12-21）

> 设备：iPhone 15（`iPhone15,4`，iOS 27.2.1，UDID `00008120-0014286E36C2601E`），App `com.jz.musichelper`。
> 本轮真机包：r103 `78c41ae9`（核心闭环 + A/B）→ r105 `97b2c690`（N1/N2 复验，暴露顶栏回归）→ **r106 `7526070c`**（`JZ-Music-v2.5.3-7526070-r106-ios-unsigned.ipa`，6,594,301 B，sha256 `55F6DE9D21688187B7537B9FAABE1A6C42C6E6E94AFDC98FE3F0B4E25C424388`，audit 16/16；最终真机包）。
> 安装：全能签 `qn_sign.py pipeline`（16:11 首次；A/B 对照 r102 后 16:42:50 重新装回），**保留用户数据**。
> 对照：旧版 `2.4.223` 截图（`evidence/2.4.223/device/01-home.png`）与基线 `v2.5.2(4)` r102（`evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`，本机重装后截 `shots/72-ab-r102.png`）。
> 纪律：真机操作串行占用屏幕；所有结论只写截图/容器 JSON/哈希/日志里真实看到的东西；没做的一律写「未验」。
> **时点说明（重要）**：`§1–§7` 是 r103/r104 当时的走查记录（其中「N1/N2/taoge/gcid/删除等未验」「老板 18:11 豁免」「测试数据未清理」均为当时状态）；**`§8` 为 r106 状态**：20:44 老板重新接手机后，r105 真机确认 N1/N2 并暴露顶栏回归 → r106 修复并**真机复验 N1/N2/M1/M2/M4/M6 全项 + 完成清理**；**`§9` 为最新状态**（2026-12-22 11:44–11:55 r113 真机复验，见 `r113/README.md`）。与 §9 冲突的旧表述以 §9 为准。
> **复用说明**：r107–r113 仅改 UITests/测试/工具/文档（产品 `Sources` 零改动；r113 IPA 主程序 `JZMusicHelper` sha256 `D78A8ADDF877752D6DF7590C49594122A2E55454597B9A5DD92EFCB9D953CE9C` 与 r106 完全相同），真机与清理证据以 r106 为准并复用到 r113。

## 0 预设备份（`pre/data-snapshot.json`）

| 旧文件 | 大小 | 计数 | sha256（前后一致见 §6） |
|---|---:|---:|---|
| `Documents/downloads.json` | 1,005,858 | 688 首 | `cd482791…` |
| `Documents/favorites.json` | 60,273 | 252 首 | `3ea294fd…` |
| `Documents/recent_songs.json` | 14,286 | 50 首 | `30bbcca3…` |
| `Documents/my_playlists.json` | 170,585 | 1 个歌单 / 733 首 | `72e8e9dd…` |
| `Documents/search_history.json` | 325 | 20 条 | `3f15545c…` |
| `Download/Music` | 27,376,596,023 B | 688 个文件 | 只计数，未逐个哈希 |
| `ImportStaging` | — | 0 | — |
| `Data/ImportedPlaylists.json` | — | 尚不存在 | 迁移前 |

## 1 与 r102 的 A/B（重要发现）

`shots/72-ab-r102.png`（基线 r102）→ `shots/73-current.png` / `90-discover-top.png`（本包）同机对照：

| 项 | r102 | 本包 | 结论 |
|---|---|---|---|
| 发现页右上角 | 有月亮 | **无月亮** | 本轮「只保留侧栏入口」生效 |
| 发现页「最近播放」封面 | 3 个里 2 个占位 | **3 个全有图** | 统一封面兜底生效 |
| 发现页网易热歌《两难》 | —（先前审计：无封面） | 有封面（`03-home-scroll2.png`） | 兜底生效 |
| MiniPlayer 封面 | 占位音符 | 有图 | 兜底生效 |
| 底部 TabBar | 内容末行 2417/2556 | 内容末行 2417/2556 | **像素剖面核对：两者一致**（`124`/`72`/旧 `2.4.223` 的 `last_content_row` 均 2417，底部 139px=约 46pt 为 Home Indicator 安全区）；早先目测“下方留黑”是误读，**不存在 TabBar 留黑/没铺满问题** |

> 说明：`72-ab-r102.png` 与旧 `2.4.223/device/01-home.png` 的 TabBar 视觉高度经像素剖面一致；**播放页“没占满屏幕”的真因是 `PlayerBackdrop` 挂在 `page.background` 只铺安全区**（见 §7 循环修复），不是 TabBar。

## 2 逐项结果（对照 `docs/dev/v3-M8-6-device-checklist.md`）

### L 列表 / 反馈 / 心形

| ID | 结果 | 证据 | 说明 |
|---|---|---|---|
| L1 收藏行 | 已验（1 行样本） | `113-favorites.png`、`114-after-heart-tap.png` | 1 首时：封面 52、标题/副行、短平台名「酷狗」、时长、心形 16、行高观感与旧版相当；未做像素级 80pt 测量 |
| L2 歌手页 | 未验 | — | 真机未进歌手页量行高 |
| L3 发现首页 | 已验 | `02-home-scroll1.png`、`03-home-scroll2.png`、`84-home-mine.png`、`90-discover-top.png` | 最新单曲 3 叠放头像 + play 三角 + 模糊底；酷我榜 01–03；网易榜《两难》有封面；B 站榜保留热度/三角、无平台胶囊；行首 46 槽不塌 |
| L4 整行反馈 | 部分已验 | `85-playlist-detail.png` → `86-play-detail-row.png`；`113` → `114` | 点行整行进入播放页、点心形只切收藏不播行不跳页（行为已验）；**亮带是否铺满整行、0.3s 扩散/60fps 录屏未取证** → 未验，依赖 CI UI 断言/代码 |
| L5 队列/下载/详情 | 已验（主体） | `85-playlist-detail.png`、`87-queue.png`、`111-downloads-imported.png` | 队列：序号、44 封面、15/12、时长/正在播放、来源「来自我的歌单」；下载行：右列两行（状态点+时长 / 本地·FLAC·0.1 MB）、状态行「下载完成」独立、无「下载完成 ·」前缀；歌单详情：播放全部/随机/搜索/定位/心形/行内平台短名 |
| L6 心形尺寸 | 部分已验 | `113`（列表 16 观感）、`86`（播放页 20 观感） | 命中 ≥44 未用 AX/像素实测；代码/UI 断言见 CI |
| L7 搜索/详情/整页 | 部分已验 | `93-search-results.png`、`85-playlist-detail.png` | 搜索行 80 观感、短平台名、时长/心形；歌单详情计数不重复；**最新单曲整页、B 站整页未逐个真机验** |
| L8 旧版并排 | 部分已验 | `72-ab-r102.png`、`evidence/2.4.223/device/01-home.png` | 发现页并排；列表宽窄未逐屏并排；底部 TabBar 差异见 §1 |

### S 搜索联想 / 历史 / 收键盘

| ID | 结果 | 证据 | 说明 |
|---|---|---|---|
| S1 联想 | 已验 | `92-search-suggest.png` | 输入 `qing` 后出现联想 4 条（标题+歌手副行）：2026美加墨世界杯/Qing、晴/汪苏泷、Qing/黎叔 Doizsy 小丁 文安、Pure Intention/Aoi Yamamoto；浮层覆盖历史/结果；未测 `q` 单字与 300ms 精确阈值（代码/单测） |
| S2 提交收键盘 | 已验（按钮提交） | `92` → `93-search-results.png` | 点「搜索」后键盘立即收起、结果一屏多行；**点联想条目提交**未单独真机点（代码同路径）；编辑再联想未复测 |
| S3 历史紧凑 | 已验 | `91-search-history.png` | 3 个胶囊 `qing tian` / `hello` / `晴天`，8pt 紧凑流式，无 3 列大空隙；长词换行未造 |
| S4 状态行 | 已验 | `93-search-results.png` | `QQ 20 · 网易 20 · 酷我 20 · 酷狗 20`，无「合并/去重」，四家短名；失败/空态未造 |
| S5 回归 | 未验 | — | 范围切换/定位/翻页/清空/清空历史未在真机逐个走 |

### Z 助眠入口 / 首播 / 预热

| ID | 结果 | 证据 | 说明 |
|---|---|---|---|
| Z1 入口 | 已验 | `01-launch.png`、`90-discover-top.png`、`05-sidebar.png` | 发现页无月亮；侧栏「助眠模式」可进；侧栏行内月亮与「定时」月亮图标保留 |
| Z2 冷缓存单层 | 部分已验 | `13-sleep-on-900.png`（点大雨后 0.9s：`正在加载（1）大雨` + spinner）、`14-sleep-on-2400.png`（2.4s 已变「正在播放」）、`15-sleep-on-5400.png`；缓存 35 MB（`08-sleep-loading-350.png` 底部） | **UI 在 2.4s 从「正在加载」变「正在播放」**（900ms 仍加载，2400ms 已显示播放态）；**首声未录音核验**，不能当作“2.4s 出声”（M2 修复后首层就绪即启动淡入；真机补验因老板 18:11 豁免不做）；未产出 `timing.json`、未测 P50/P95、未验预热曲线；`08–11` 是早先点偏未生效的重复帧，不当作结果 |
| Z3 暖缓存/离线 | 未验 | — | 未杀进程复点、未飞行模式 |
| Z4 组合层 | 未验 | — | 未点「雨夜/海边」测并发与首声 |
| Z5 失败/取消/双击 | 未验 | — | 真机未造；依赖单测/UI |
| Z6 预热不变量 | 部分已验 | `08-sleep-loading-350.png` 底部「已下载 0 个 · 本地 0.0 MB · 缓存 35 MB」 | 缓存增长可见、未标下载；未测「未进助眠 0 请求」与缓存-only 行为（单测覆盖） |

### I 本地导入 / 下载页（老板第 5 条）

| ID | 结果 | 证据 | 说明 |
|---|---|---|---|
| I1 选择器导入 | **已验（核心闭环）** | `95`–`110`、`import/import.log`、`import/Data-Downloads.json` | Files 选择器确实打开（`我的 iPhone`）；在 `JZ 音乐` 内用搜索选中 `M86测试/M86-test-01.mp3` 与 `M86-test-02.flac`（`106`/`107`），**只点一次「打开」**：选择器收起，1.6s 内显示「导入结果：导入 2 首」（`108`/`110`）；`import.log`：`picker.callback 2 → picker.outcome picked 2 → acquire.ok ×2 → import.acquire.done files=2 fail=0 → import.done imported=2 dup=0 fail=0`；`Download/Music` 688→690；`Data/Downloads.json` 2 条；`ImportStaging` 0。**限制**：选的是 App 自己 `JZ 音乐/M86测试` 与根目录文件，不是第三方 App/iCloud 目录（`M86测试` 文件夹在系统选择器里点不进，改用搜索选中）；真外部 security-scope 由单测/代码覆盖，真机未验 |
| I2 App 目录认领 | 未验（只验到 UI 前半） | `115`–`120` | 列表显示 `App 内已有音乐（692 首待认领）`、搜索 `M86` 出 4 条、可勾选 2 首（`119`，底部「认领所选 2 首」）；点击后回到未选中列表（`120`，仍 692 待认领），**未确认认领成功/不复制不改名** → 不写 PASS |
| I3 重名保护 | 未验 | — | 未造同名冲突 |
| I4 150 首批量 | 未验 | — | 未造 |
| I5 错误类型 | 未验 | — | ape/ogg/超大/损坏/取消均未真机造 |
| I6 下载页 | 部分已验 | `94-downloads.png`（空态）、`111-downloads-imported.png`（非空态） | 非空态头部「导入」可见；右列两行；状态行独立；**路径显示 `保存位置 > JZ 音乐 > Downloa…` 被截断**（原 PM 项是去重，重复已去，但视觉不完整）；空态「导入本地音乐」CTA 可见可点 |
| I6b 空下载态 | 已验 | `94-downloads.png`、`95-import-sheet.png` | 真机 `Data/Downloads.json` 为空（旧 688 是 legacy，不在此列），空态 CTA 直接打开 ImportSheet；**未清任何旧数据** |
| I7 导入后链路 | 部分已验 | `111-downloads-imported.png`、`108-picker-after-open-1.png` | 两首在下载列表出现，标签读取正确：`导入测试一 / 测试歌手甲 · 导入专辑 / 本地 · MP3 · 0.0 MB / 00:03`、`无损测试一 / 测试歌手丁 · 无损专辑 / 本地 · FLAC · 0.1 MB / 00:03`，状态行「下载完成」；**未点导入行实际播放/离线播放/封面歌词** → 未验；测试夹具封面为空，行显示音符占位 |
| I8 旧数据边界 | **已验** | `pre/data-snapshot.json` ↔ `post/post-snapshot.json` | 5 个旧 JSON sha256 全部不变（见 §6）；`Download/Music` 688→690（只 +2 导入）；`ImportStaging` 0；旧 `my_playlists.json` 未改 |
| I9 UI 用例 | 待 CI | `ci/` | 149 条（旧 136 + 新 13）；真机不替代 |

### P 歌单导入 / 我的歌单

| ID | 结果 | 证据 | 说明 |
|---|---|---|---|
| P0 迁移 | 已验 | `76-import-screen.png`、`84-home-mine.png`、`post/Data-ImportedPlaylists.json`、`pre/data-snapshot.json` | 旧 `my_playlists.json`（733 首/`72e8e9dd…`）→ `Data/ImportedPlaylists.json`（`netease/7547299268`，733 首，`importedAt=1796179281.48`）；发现页「我的歌单 4 个」、设置「已导入 4 个」、卡片/详情计数 733 正确；旧文件未改 |
| P1 QQ 导入 | **已验** | `27`–`30-import-result.png`、`76-import-screen.png`、`85-playlist-detail.png` | QQ 分享链接导入成功：`2001-2010` / 102 首 / QQ 音乐 / Roma；出现于发现模块、列表、详情；详情点行整列播放（`85`→`86`，`NUNA` 属酷狗列表）与队列来源看 P6 |
| P2 四平台 | **3/4 已验** | QQ `30`；酷我 `48-kuwo-result.png`；酷狗 `51-kugou-result.png`；网易旧歌单 `76`/`post` | 酷我 `1082685104`《每日最新单曲推荐》329 首；酷狗 `5988470`《2022年9月抖音热歌盘点》83 首；**网易新链接真机导入未完成**：多次尝试截图可见输入被 HID 虚拟键盘丢字符（`https://music.63.com/...`、`https://63.com/...`、酷我缺首位 `1` 后改 `46-kuwo-url-fixed.png` 才成功），非 App 报错；以 `81-163-result.png` 为证（键入含 163，界面显示 63）。网易解析/分页由单测 + 夹具覆盖，旧网易歌单 733 首迁移已验。**短链 302 真机未验** |
| P3 重复/删除/清空 | 未验 | — | 未重复导入同链接、未删除单歌单、未清空；*待清理测试歌单时若有空再补* |
| P4 >1000 截断 | 未验 | — | 未造 |
| P5 失败样例 | 部分已验 | `79-netease-result.png`、`81-163-result.png` | 错链显示「没认出这是哪家的歌单链接（支持 QQ / 网易云 / 酷我 / 酷狗）」，4 个已导入歌单未被覆盖；私密/失效/断网/单曲分享/专辑页未验 |
| P6 详情交互 | 部分已验 | `85-playlist-detail.png` → `86-play-detail-row.png`、`87-queue.png` | 点行整列播放并打开播放页；队列来源「来自我的歌单」；`NUNA`（酷狗）实际出声；播放全部/随机/本页搜索/定位/收藏/删除未逐个真机点 |
| P7 心动第五路/回归 | 待 CI/单测 | `ci/` | 真机未验心动；单测/闸见 CI |

### F 封面兜底

| ID | 结果 | 证据 | 说明 |
|---|---|---|---|
| F1 最近/搜索/播放/Mini | 已验（抽样） | `73-current.png`、`90-discover-top.png`、`03-home-scroll2.png`、`86-play-detail-row.png`、`93-search-results.png` | 最近 3 首封面全有（对比 r102 两首占位）；网易《两难》有封面；播放页《NUNA》封面正常；搜索行大多有封面（1 行为占位，未确认是否无图/仍在解析）；MiniPlayer 有图 |
| F2 首页/歌单/搜索 | 已验（抽样） | `02-home-scroll1.png`、`84-home-mine.png`、`85-playlist-detail.png` | 最新单曲封面、我的歌单卡（首曲封面）、详情首曲封面；B 站行只认榜单图（无平台胶囊） |
| F3 离线/缓存命中 | 未验 | — | 未清图缓存/断网/统计请求数 |
| F4 锁屏/旁车 | 未验 | — | 未锁屏取证；未验下载写旁车离线；导入夹具无内嵌封面 |

### G PM 未点名项

| ID | 结果 | 证据 | 说明 |
|---|---|---|---|
| G1 提交收键盘 | 已验 | `92` → `93` | 点「搜索」后键盘收起、一屏多行 |
| G3 空下载 CTA | 已验 | `94-downloads.png`、`95-import-sheet.png` | 「导入本地音乐」直达 ImportSheet |
| G4 保存位置 | 部分 | `94`、`111` | 单面包屑 `JZ 音乐 › Downloa…`，无重复；**视觉被截断**（未改布局，记为残留差异） |
| G6 计数不打架 | 部分 | `85-playlist-detail.png` | 歌单详情 header `83 首` 与列表无重复 countRow；歌手页/网易榜未验 |
| G7 下载行 | 已验 | `111-downloads-imported.png` | 右列两行、整行由 `DownloadRow` 承载、完成态无「下载完成 ·」 |
| G8 搜索状态行 | 已验 | `93-search-results.png` | 四家短名+条数，无合并/去重 |
| G10 最新单曲 | 已验 | `02-home-scroll1.png`、`84-home-mine.png` | 3 叠放圆头像、右下 play、模糊底深色可读、meta「每日更新」 |
| S2/S3/S6 | 已验（抽样） | `21c-settings-tab.png`、`90-discover-top.png`、`91-search-history.png` | 设置外观无重复标题；发现「四家一起找」强调色；历史层级/紧凑流式 |

## 3 未验 / 缺口（不写 PASS）

1. 真机未验：L2 歌手页测行高、L4 亮带整行/60fps 录屏、L6 心形命中区实测、L7 最新单曲/B 站整页、L8 逐屏并排。
2. 搜索：点联想条目提交、编辑再联想、失败/空态、范围/定位/翻页/清空历史。
3. 助眠：暖缓存/离线首声、组合层并发、失败/取消/快速双击、预热时间曲线与 `timing.json`。
4. 导入：App 目录认领成功闭环、重名、150 首批量、不支持/损坏/超大/取消、导入行播放/离线/内嵌封面、第三方 App/iCloud 真外部 security scope。
5. 歌单：网易新链接真机导入、短链 302、重复导入/删除单个/清空、>1000 截断、私密/失效/断网、详情内搜索/定位/随机/收藏/删除、心动第五路。
6. 封面：离线/清缓存命中/请求数、锁屏、下载旁车、本地内嵌封面。
7. 真机 VoiceOver/AX5/Reduce Motion；明暗主题全屏；旧 688 下载/252 收藏/50 最近仅做「未动」哈希核对（迁移本身留 M9）。
8. **已知残留差异/新发现**：① 下载页保存位置被截断（r104 已修：代码+闸+单测；**真机复验因老板 18:11 豁免不做**）；② 播放页背景只铺安全区（r104 已修：根层整屏；真机复验同上）；③ 导入 App 内认领未闭环；④ 网易新导入/QQ taoge/短链/酷狗 gcid/删除清空等未真机验；⑤ 录音/录屏未产出（L4/Z2/I1 仅有截图与日志）；⑥ 搜索/歌单行未做“原唱/翻唱”徽标（旧 2.4.227 有；本轮未纳入计划，登记为残留）；⑦ 真机测试数据未清理（老板豁免，见 `post/cleanup.md`）。

## 4 旧数据边界（前后哈希）

| 文件 | 前（pre） | 后（post） | 结论 |
|---|---|---|---|
| `Documents/downloads.json` | `cd482791…` / 688 | `cd482791…` / 688 | 未改 |
| `Documents/favorites.json` | `3ea294fd…` / 252 | `3ea294fd…` / 252 | 未改 |
| `Documents/recent_songs.json` | `30bbcca3…` / 50 | `30bbcca3…` / 50 | 未改 |
| `Documents/my_playlists.json` | `72e8e9dd…` | `72e8e9dd…` | 未改 |
| `Documents/search_history.json` | `3f15545c…` | `3f15545c…` | 未改 |
| `Download/Music` | 688 文件 | 690 文件 | 只 +2 测试导入 |
| `ImportStaging` | 0 | 0 | 无残留 |
| `Data/ImportedPlaylists.json` | 不存在 | 4 个（迁移 1 + 测试导入 3） | 迁移 + 测试 |
| `Data/Downloads.json` | 0 | 2（测试导入） | 测试数据 |
| `Data/Favorites.json` | 0 | 0（曾收藏 1 次又取消，回到 0） | 测试后归零 |

`post/post-snapshot.json` 为完整机器可读记录；`import/import.log` 为导入链路日志；`import/Data-Downloads.json` 为 2 条导入记录；`post/Data-ImportedPlaylists.json` 为 4 个歌单。

## 5 现场状态

- App 最终停在「发现」首页，**已暂停**（`125-paused-home.png`）；测试歌单与测试导入文件为**测试数据**，**未清理**（老板 18:11 豁免真机，手机已取走）；逐项清单见 `post/cleanup.md`。
- 测试夹具：`Documents/M86测试/M86-test-01.mp3`（36,797 B）、`M86-test-02.flac`（54,433 B）；根目录另有两份同名副本（用于选择器搜索）。未动旧 `Download/Music` 688 个文件。
- 误触的一次「导出收藏数据（排查用）」生成 `Documents/诊断/favorites-2026-12-21T08-23-47Z.json`（只读导出，未损坏数据）。

## 6 诚实声明

- 本记录只覆盖 2026-12-21 16:11–17:10 这一次真机走查；未做的项已在 §3 列清，不用「应该没事」代替。
- 截图里的 `52–64`、`77–82` 是 HID 输入丢字符的尝试记录（可见 `music.63.com` / `63.com`），不是「网易不支持」的证据；真正判断以 `81-163-result.png` 的输入/显示对照为准。
- 底部 TabBar/内容末行经像素剖面核对与旧 `2.4.223` 一致（2417/2556，安全区正常），早先“留黑”判断是目测误读，已在 §1 更正。
- 播放页“没占满整屏”的真因是 `PlayerBackdrop` 挂在 `page.background` 只铺安全区（状态栏 y≈100 采样为纯黑，旧版同位置是模糊封面）；修复见 §7。
- **老板豁免（2026-12-21 18:11）**：新包真机复验（N1/N2、QQ taoge、网易新链、酷狗 gcid、短链、删除清空等）本轮不补；老板原话选项「不方便，先用模拟器/代码/单测证据，真机这轮不补」。因此本文件所有 r104 新修复均不写“真机已验”，改为模拟器 + 代码/单测/闸证据，未验项如实保留。

## 7 真机回访后的循环修复（2026-12-21 17:15–17:45，待新包复验）

> 老板 12-21 17:15 指示：测试会暴露新问题，要进入循环优化修复，例如“播放页恢复成旧版 9 成样子，但没有占满整个屏幕”。以下是本轮真机走查/像素核对新发现的两个问题及修复；**旧包未含修复**，新包复验后再回填截图。

| # | 新问题 | 证据（本轮） | 根因 | 修复 | 回归判据 | 复验状态 |
|---|---|---|---|---|---|---|
| N1 | 播放页背景没有铺满整屏：状态栏/Home Indicator 区域露黑底（旧版是全屏模糊封面） | 当前 `86-play-detail-row.png` 顶部 y≈100 采样 `(0,0,0)`；旧 `2.4.227/shots/06-player.png` 同位置 `(90,80,75)` 为模糊封面；当前 y≈1500 后基本黑，旧版整屏可见模糊图 | `PlayerBackdrop` 挂在 `page.background` 上，只铺满安全区内页面；旧版是 `canvas` 根层 `backdrop.ignoresSafeArea()` | `PlayerScreen.root` 改为 ZStack 根层 `PlayerBackdrop(...).ignoresSafeArea()`（保留歌词态双击回封面） | G33 R9（根层 + `ignoresSafeArea`，禁 `.background { PlayerBackdrop`）；r104 模拟器 player 截图 + 新包真机（**老板豁免真机**） | 已修（r104）；模拟器/代码证据，真机未复验（老板 18:11 豁免） |
| N2 | 下载页保存位置被截成 `JZ 音乐 › Downloa…`（默认路径 `JZ 音乐 › Download/Music` 不完整） | `111-downloads-imported.png` 路径行 | 路径与「保存位置/导入/编辑」同排，空间不足且无最小缩放 | `locationRow` 间距 8→4、按钮内边距 12→8，路径加 `minimumScaleFactor(0.85)`+`layoutPriority(1)` | G33 R9（两个 token）+ 红样本；**无视觉截图**（CI 导出关键截图不含下载页）；真机老板豁免 | 已修（r104，代码+G33）；无视觉图；真机未复验（老板 18:11 豁免） |

> 说明：本轮同时用像素剖面核对了 TabBar——当前 `124`、r102 `72` 与旧 `2.4.223` 内容末行均 2417/2556，**不存在底部留黑/没铺满**；此前判断已撤回。
> r104（commit `d7e1fb37`）已提交并出包；老板 18:11 明确选择「先用模拟器/代码/单测证据，真机这轮不补」，故 N1/N2 的**真机**复验（`player-backdrop-fill.png` / `downloads-path-full.png`）本轮不补，改以新 CI 模拟器截图 + G33 R9 + 代码/单测为准；证据与豁免记录见 `../../verdict.md`。


## 8 r106 真机复验 + r105 回归修复 + 清理（2026-12-21 20:44–22:03；老板重新接手机）

> r105（`97b2c690`）真机复验确认 N1/N2 成立，但暴露 r105 新回归；r106（`7526070c`）修复后真机全项通过并完成清理。证据：`shots_r105/`、`shots_r106/`。

### 8.1 r105 真机：N1/N2 成立 + 新回归

| 项 | 结果 | 证据 |
|---|---|---|
| N1 播放页整屏 | **真机成立**：顶部 y=100 `(53,81,115)` vs r103 `(0,0,0)`；底部 y=2480 `(20,27,35)` vs `(0,0,0)`；背景铺到状态栏/Home Indicator | `shots_r105/02-player.png` vs `18-r103-player.png`（A/B） |
| N2 下载路径 | **真机成立**：`保存位置 › JZ 音乐 › Download/Music` 完整，导入/编辑同排 | `shots_r105/14-downloads.png` |
| **回归：播放页顶栏/快捷行两侧按钮消失** | 顶栏 chevron/更多、快捷行收藏/音源**不可见/不可点**（居中标题、下载、歌词、播放键正常）；r103 同位置正常 | `shots_r105/02-player.png`、`07/10/11/13`（点击无反应）vs `shots_r105/18-r103-player.png` |
| 根因 | r105 的 N1 把 `PlayerBackdrop` 放进根层 `ZStack` 作为 `GeometryReader` 兄弟；真机封面加载后撑大页面宽度（居中元素看似正常、两侧出屏）；模拟器背景黑/封面不参与布局故未暴露（r105 `player-cover.png` 四键齐全） | 代码 + 真机截图；`docs/ios/REPEAT-OFFENSES.md` 41 |

### 8.2 r106 真机复验（`shots_r106/`；commit `7526070c`，IPA 6,594,301 B / sha256 `55F6DE9D…`）

| 项 | 结果 | 证据 |
|---|---|---|
| N1 整屏 + 按钮恢复 | 顶栏 chevron/更多、快捷行收藏/下载/歌词/音源、底栏随机/循环/列表全部可见；顶部 y=100 `(76,62,88)`、底部 y=2480 `(16,14,28)` 非纯黑；chevron 点按可关闭回发现页 | `02-player.png`、`03-after-chevron.png`；像素采样 |
| N2 下载路径 | `保存位置 › JZ 音乐 › Download/Music` 完整 + 导入/编辑同排 | `04-downloads.png` |
| M4 下载行亮带 | 录屏 `rowflash.mp4` 逐帧：亮带由主行中心向两侧展开，最终覆盖 `x≈35..835`、`y≈1340..1546`（整行宽）；状态条文字位于 `y≈1500..1539`，被亮带罩住（差分 27–37）；点状态条进入播放页（延迟动作） | `26-row-flash-full.png`（f18 定格）、`27-row-flash-expanding.png`（f13）、`07-status-flash-b.png`、`rowflash.mp4` |
| M1 QQ `taoge.html` | 剪贴板粘贴 `https://i.y.qq.com/n2/m/share/details/taoge.html?id=8887675900` → 导入 **《2001-2010》102 首**；替换同 id 旧列表并置顶（导入前 4 个 → 仍 4 个） | `15-pasted-ok.png`、`18-taoge-result.png` |
| M2 助眠组合首层 | 点「雨夜」预设后 ~0.35s 即显示「正在播放（3） 大雨 + 雷声 + 雨打窗」；无长等待（本次三层均快速就绪；慢层先响由 `SleepEngineTests` 首层 mixer 音量断言覆盖；**首声未录音**） | `30-preset-035.png`、`preset.mp4`；`SleepEngineTests` |
| M6 酷狗 gcid | 粘贴 `https://m.kugou.com/songlist/gcid_3z9vj1svz2yz0c4/?src_cid=3z9vj1svz2yz0c4` → 导入 **《2026伤感情歌大全：爱情，他不讲道理》418 首**（gcid 落地解析） | `20-gcid-pasted.png`、`22-gcid-result.png` |
| M6 删除/替换 | 逐条垃圾桶删除：QQ 102（`23`→`24`）、gcid 418、酷狗 83、酷我 329；确认弹窗文案正确；删除后旧网易 733 保留；QQ 同 id 重导替换并置顶 | `23-delete-confirm.png`、`24-after-delete.png`、`41`–`44` |
| 清理 | 见 `post/cleanup.md`：测试歌单 5→1（仅旧网易 733）；测试下载 2→0；`JZ-test.ipa`/`M86测试`/`诊断`/`Cache`/test Data 全删；旧 5 JSON 哈希与 pre 全同、`Download/Music` 688；重启后无 mini player、发现页干净（`50-clean-home.png`） | `44`、`48`、`50`、`post-cleanup-snapshot.json` |

> 注：M1 时导入前列表为 4 个（QQ 102 已在其中），taoge 导入替换同 id → 仍 4 个；之后 gcid 新增 → 5 个；`18-taoge-result.png` 显示 4 个/102 首正确。剪贴板读取触发系统「允许粘贴」弹窗，点允许后正常（iOS 27 正常行为）。
> 未真机验（如实登记）：短链（无真实 token）、网易新链接、App 目录认领、清空全部歌单（保留 733 未按）、锁屏/离线/组合慢层录屏/P50-P95、AX5/VoiceOver/Reduce Motion。

## 9 r113 真机复验（2026-12-22 11:44–11:55；老板重新接手机）

> 完整记录见 `r113/README.md`。r107–r113 只改 UITests/测试/工具/文档（产品 `Sources` 零改动；r113 IPA 主程序 `JZMusicHelper` sha256 `D78A8ADD…` 与 r106 完全相同），真机与清理证据以 r106 为准并复用到 r113。

- **安装**：r113 未签名 IPA（6,594,321 B / `EE31E165…`）经全能签 `pipeline` 签名安装（11:44:43 `Installation succeed.` + launched）；装后版本 2.5.3 (5)。
- **数据保留**：旧 5 JSON 哈希前后全同（downloads 688 / favorites 252 / recent 50 / my_playlists 1×733 / search_history 20）；`Download/Music` 887 文件 / 35,035,237,569 B 前后不变（含用户真实新增 199）；本次测试新增的状态文件已删；差异仅 `LaunchState.json`（启动）与 `ImportedPlaylists.json`（savedAt 时间戳；payload 733 首逐首相同）。
- **复验通过项**：点歌单行整行亮带（含心形列）后进播放页（`r113/10-rowtap2.mp4` 帧 205–240）；心形只切收藏不播行不跳页（`13`/`14`）；歌手页行高像素量测（封面 52pt、行距≈80pt，`17-artist.png`）；最新单曲整页（`19`）、B 站整页无平台胶囊/保留热度（`22`）；搜索 `qing` 联想→点联想提交→收键盘、酷我失败显式（`24`/`25`）；网易新链接 `music.163.com/playlist?id=3778678` 导入《热歌榜》200 首成功（`29`/`30`、容器 JSON），随后删除测试歌单恢复 1 个/733（`32`/`33`）；清理后重启发现首屏干净、无 mini player（`34`）。
- **未验**（r113 后）：短链（无真实 token）、App 目录认领、重名/150 批/错误/取消、助眠离线/组合慢层/P50-P95/首声录音、锁屏/离线封面、L4 0.30s 精确时延/60fps 逐帧、心形命中区 44pt 实测、清空全部歌单/重复导入（保留 733 未按）、详情内搜索/定位/随机/删除、心动第五路、AX5/VoiceOver/Reduce Motion、明暗主题全屏、>1000 截断、私密/失效/断网歌单。

## 10 r114 最终包真机安装确认（2026-12-22 13:20–13:22）

> 完整记录见 `r114/README.md`。r113→r114 只改 `SleepUITests` 的 `JZ_SLEEP_DELAY_MS`（产品 `Sources` 零改动；r114 IPA 主程序 sha256 `D78A8ADD…` 同 r113/r106）。

- **安装**：r114 未签名 IPA（`JZ-Music-v2.5.3-5f783a0-r114-ios-unsigned.ipa`，6,594,301 B；sha256 `c8800fca…`；md5 `5860738B17DF5D777D5DE91C07030C5B`；audit 16/16）经全能签 `pipeline` 签名安装（13:21:16 `Installation succeed.` + launched）；装后版本 2.5.3 (5)。
- **数据保留**：旧 5 JSON 哈希前后全同（downloads 688 / favorites 252 / recent 50 / my_playlists 1×733 / search_history 20；favorite_fingerprints/resolved_songs 同）；`Download/Music` 887 文件 / 35,035,237,569 B 未动；Data 仅 `LaunchState.json`（启动即写）变化；无新增状态文件。
- **启动**：发现首屏正常、无 mini player、我的歌单 1 个/733（`r114/01-launch.png`）。
- **真机行为证据**：沿用 r113 真机复验（`r113/README.md`）与 r106 全项（本文件 §8/§9）；r114 与 r113 产品二进制相同。
- **r114 补验**：心形命中区（中心下 15pt/20pt 命中、30pt 越界；代码 44×44）与详情内搜索（`qing` → 0 首 + 空态；匹配行与 HID 首几笔丢失如实留未验）见 `r114/README.md` §2；补验后清理状态文件，旧 5 JSON 哈希同、Music 887 未动、Data 仅 `LaunchState.json` 变；重启停在发现首屏（`r114/14-final-launch.png`）。

## 11 r115 最终包真机安装确认（2026-12-22 15:55）

> 完整记录见 `r115/README.md`。约 15:50 手机短暂断开后重新接上；r115 只改 `DiscoverUITests.openBilibiliPage`（UI 测试辅助；产品 `Sources` 零改动；主程序 sha256 `D78A8ADD…` 同 r114/r113/r106）。

- **安装**：r115 未签名 IPA（`JZ-Music-v2.5.3-50493f6-r115-ios-unsigned.ipa`，6,594,331 B；sha256 `4824ae19…`；md5 `09A939FFDA11511BE855107D45F95E48`；audit 16/16）经全能签 `pipeline` 签名安装（15:55:43 `Installation succeed.` + launched）；装后版本 2.5.3 (5)。
- **数据保留**：旧 5 JSON 哈希前后全同（downloads 688 / favorites 252 / recent 50 / my_playlists 1×733 / search_history 20；favorite_fingerprints/resolved_songs 同）；`Download/Music` 887 文件 / 35,035,237,569 B 未动；Data 仅 `LaunchState.json`（启动即写）变化；无新增状态文件。
- **启动**：发现首屏正常、无 mini player、我的歌单 1 个/733（`r115/01-launch.png`）。
- **真机行为证据**：沿用 r113 真机复验、r114 安装确认与补验和 r106 全项；r115 与它们产品二进制相同。

## 12 r116 最终包（未再装真机）

- r116 只改 `ios-v3/UITests/DiscoverUITests.swift`（首页懒加载滚动辅助 `scrollToHomeElement` 扫到目标后统一再滚 2 小步 + 停 1.2s，新增 `homeElement` 回顶重扫）；产品 `Sources` 零改动，IPA 主程序 sha256 与 r115/r114/r113/r106 相同（`D78A8ADD…`）。
- 老板确认后可断开手机；r116 出包前手机已断开（USB/局域网均不可见），r116 未再安装。设备上保留 r115 最终包（2026-12-22 15:55:43 安装成功、版本 2.5.3 (5)、旧数据保留，见 §11 与 `r115/README.md`）；r116/r115/r114/r113/r106 应用代码相同，真机证据继续适用。

# 40 · 视觉证据与新旧对照图（任务 4）

> 口径：`docs/dev/ui-align-research/00-brief.md`。本文件是**只读证据清点 + 对照图**，只写本文件与 `shots/`；不改 `evidence/` 原文件、不改代码、不联网、不构建。
> 时间窗：旧版 2026-12-11 ~ 12-12（v2.4.223~2.4.232 取证），v3 2026-12-13 ~ 12-20（M4~M8，2.5.0）。清点日：2026-12-20。
> 方法：`read_image` 目视（含 5 列联系表逐张看）+ 证据目录/`manifest.json`/`walker-*.md`/`manual-report.md`/`S*EVIDENCE-INDEX.md` 交叉核对；**不凭文件名猜屏幕**。所有对照图只做等比缩放、并排、标注，未裁切/未改截图内容。

---

## 0 先看结论（TL;DR）

1. **旧版视觉基准（v2.4.227~2.4.231）已足够覆盖核心 8 屏**：发现、搜索、播放页封面/歌词、收藏、下载、识曲、设置、助眠、详情/榜单、队列/更多菜单、关于（设置内一段）都有真机或取证截图；**旧版真机主力在 `.tmp_shots/walker-a/b/c/d`（2.4.229，iPhone 15 真机 1179×2556，深色系统）**，浅色主力在 `evidence/2.4.227/shots`、`evidence/2.4.228/shots`（1206×2622，自动化/模拟器取证图）。
2. **v3 视觉证据也基本齐全，但模式分布不均**：v3 **真机** 12-14~12-15（M5）是**浅色**，12-15~12-20（M6/M7/M8）几乎全是**深色系统**；v3 **浅色完整屏** 大量依赖 **模拟器**（`evidence/v3-M8/simulator/evidence-v3-shots`、`v3-M7/.../simulator`、`v3-M6/.../simulator`，12-19/12-20）。**v3 浅色真机缺** 发现/识曲/助眠/歌词/最新关于页/完整设置（M5 设置缺 M8 开关）。
3. **★ 命名坑：`evidence/ci-simulator/latest` 是旧版（2.4.232，12-12）而不是 v3**。里面 44 张全部是旧版浅色模拟器截图（含搜索骨架、歌词、歌单详情、播放列表等），是旧版很好的补充证据；不要当 v3 用。
4. **旧版缺截图的页面**：导入歌单、我的歌单/歌单详情（导入后的）、编辑歌曲信息、批量写回、存储自检、去重、保存位置选择页、旧版下载音质弹层、旧版识曲结果/失败/无权限、旧版助眠定时/混音弹层、旧版浅色助眠；**旧版有代码/入口但取证未覆盖**（见 §8）。
5. **v3 缺截图的页面/状态**：开屏/启动瞬间（一张都没有）、v3 深色歌词页、v3 音源详情页、v3 搜索联想/骨架、v3 播放页加载态、v3 浅色真机最新“关于”页、v3 浅色真机发现/识曲/助眠/播放页真封面。**v3 开屏/图标/动效目前无任何视觉证据**（与上一轮老板反馈“开屏动画没有”一致）。
6. **过期截图**：M4 全组（12-13）过期（发现页占位、播放页无爱心/下载/更多、搜索页顶栏不同）；M5 的发现/识曲是占位（“发现页 M6 实现”“M0 骨架”），M5 设置缺 M8 的“下载完成通知”开关，M5 关于页是旧版式；M6 发现页顶栏（无 ☰/月亮）与 M8 不同。
7. **拍屏质量差**：M8 真机 `d_i/`、`d_n/` 多张带转场鬼影/上下屏叠加（如 `m8-i-07-recognize-cold`、`m8-i-09-foreground-search`、`m8-i-10-playing-search`、`m8-n-00-default-off`、`m8-n-02-app-toggle-on`、`m8-n-03-foreground-banner`、`m8-n-06-denied-notice`）；M5 多张设置/导入图带自动化**白色触点圆标**；M7 `m7-r8-04-recognize-light.png` 实际是深色（系统仍为深色），文件名不可信。

---

## 1 覆盖面、方法与未覆盖

### 1.1 实际目视清点过的内容

| 集合 | 文件数 | 方式 | 结论 |
|---|---|---|---|
| `evidence/2.4.223`~`2.4.226`（device+shots） | 11 png | 全部目视（联系表） | 均可识别（发现/设置/启动后首屏），无开屏瞬间 |
| `evidence/2.4.227/shots` | 34 png | 全部目视 | 旧版最完整浅色一轮（发现/搜索/播放/歌词/收藏/设置/侧栏/迷你条） |
| `evidence/2.4.228/shots` + `device` | 41 png + 2 | 全部目视 | 旧版浅色 + 30 张 UUID 附件（含搜索骨架/无结果/播放加载/暂停/歌词/网易热歌榜）；`device/` 两张封面 crop |
| `.tmp_shots/walker-a` | 41 png | 全部目视 | 2.4.229 真机深色：启动图、5 Tab、侧栏、发现、歌手大全/详情、搜索、识曲、设置 |
| `.tmp_shots/walker-b` | 93 png | 目视 25 张代表 + `evidence/2.4.229-device/walker-b.md` 全表 | 播放页/歌词/队列/音源/下载确认/更多菜单/迷你条 |
| `.tmp_shots/walker-c` | 57 png | 目视 17 张代表 + `walker-c.md` 全表 | 歌单广场/歌单详情/搜索/随机/播放全部 |
| `.tmp_shots/walker-d` | 52 png | 目视 25 张代表 + `walker-d.md` 全表 | 设置全页/外观三态/播放诊断/下载页/识曲/助眠/侧栏 |
| `.tmp_shots/v231`（2.4.231） | 19 png | 全部目视 | 收藏本页搜索/键盘/迷你条；`s0_current` 是 App Store 已签名列表（非 App 界面） |
| `evidence/ci-simulator/latest` | 44 png | 全部目视 | **旧版 2.4.232 模拟器**（非 v3！） |
| `docs/ios/mockups` | 15 png | 全部目视 | 旧版**预演图**（非真机），且部分与最终旧版不同 |
| `docs/images/screens` + `docs/images` | 13 图 | 全部目视 | **更早一代**旧 UI（6 Tab），不是 2.4.227+ 基准 |
| `docs/design/2026-12-12-原型/shots` | 16 手机图 | 全部目视（iPad 4 张未逐张） | 原型 v1（12-12 草案，待评审），非旧版非 v3 |
| `evidence/v3-M4/device/lyrics` + 3 张 sim | 20 + 3 | 全部目视 | 搜索/播放/歌词（普通+逐字）/seek；**整体已过期** |
| `evidence/v3-M5`（favorites/downloads/import/settings/xc） | 731 png（不含录屏抽帧） | 目视约 110 张（含 xc 37 张全看） | 浅色真机主力 + 模拟器干净浅色；发现/识曲为占位 |
| `evidence/v3-M6`（device discover + sim） | 658 png（+292 抽帧） | 目视约 65 张（d8/d9/d10/d11/d13a/d13b/d14a/d16/d17/d18 + sim 关键） | 深色真机：发现/详情/榜单/歌手/歌单/搜索；浅色仅模拟器小图（644×1400） |
| `evidence/v3-M7`（recognize/sleep/heartbeat + sim） | 3227 png（+372 抽帧） | 目视约 60 张（r2/r8/r6a/r5/r3a/r4/d_s01/d_s02/d_s04/d_s11/h4a + sim） | 深色真机：识曲/助眠/心动模式；`r8-04` 名为 light 实为 dark |
| `evidence/v3-M8/device/system` + 其他 | 139 png | 目视约 50 张（pre/about/export/share/deeplink/d_i/d_n/d_w/d_c） | 12-20 最新：深色真机；`d_i`/`d_n` 部分有转场鬼影 |
| `evidence/v3-M8/simulator/evidence-v3-shots` | 66 png | 目视约 30 张 | 12-20 浅色模拟器：发现/识曲/助眠/心动/关于/歌手搜索 + 播放页占位 |
| `.tmp_shots/mtc`（872 png）、`.tmp_shots/m4probe` 等 | 1000+ png | **未逐张**（只看目录与 walker 笔记引用） | 多为旧版 MTC 过程图/反复调试图；不作为代表图 |

### 1.2 未覆盖 / 局限

- **未逐张**：`.tmp_shots/mtc/**`（旧版 12-12 MTC 过程图，多为重复/调试/坐标校准）、`evidence/v3-M7/device` 的 `*-attempt*` 失败重试目录、各 `probe` 图（`M*_probe_*.png` 为自动化坐标校准，不是 UI 证据）、`frames/`（录屏抽帧）。这些目录已登记在 §7/文件地图，但不逐张识别。
- **未看视频内容**：录屏只列路径/大小/日期（§7）；未逐帧核对。
- **未看 tools/notify/inbox 全部录屏**：只登记与旧/新版本日期对应的文件，未逐条识别画面。
- **旧版 2.4.227/2.4.228 的“真机 vs 模拟器”**：两张均为 1206×2622、非 walker 的 1179×2556。2.4.228 manifest 的 `ci-ui` 写明“CI run 477 job 模拟器截图（证据）”，且 30 张为 UUID 附件 → **按模拟器/CI 附件记**；2.4.227 同一分辨率、同类 MTC 命名（`02-tab-tab-*`）→ 记“取证图（1206×2622，模拟器/自动化，非 iPhone 15 真机）”。真机以 `.tmp_shots/walker-*`（1179×2556）与 `2.4.228/device`、`2.4.223/device` 为准。

---

## 2 文件地图（视觉证据）

```
旧版（v2.4.223 ~ v2.4.232，2026-12-11~12-12）
├─ evidence/2.4.223/{device,shots}        真机(1179×2556) 2 张 + 模拟器 2 张 + 录屏
├─ evidence/2.4.224~2.4.226/shots         发现页/首屏（1206×2622）+ 录屏
├─ evidence/2.4.227/shots                 34 张浅色取证图（核心屏最全）
├─ evidence/2.4.228/shots                 41 张浅色（含 30 张 UUID）+ device/ 封面 2 张
├─ evidence/2.4.229-device/walker-*.md     四路真机走查文字记录（对应 .tmp_shots/walker-*）
├─ evidence/ci-simulator/latest            44 张旧版 2.4.232 模拟器（★不是 v3）
├─ .tmp_shots/walker-a|b|c|d              2.4.229 真机 1179×2556 深色（41/93/57/52 张）
├─ .tmp_shots/v230, v231                  2.4.230/2.4.231 真机（v231 19 张）
├─ .tmp_shots/{a01_coldstart,a02_tabs,d01_player,...}.mp4  旧版真机录屏
├─ .tmp_shots/mtc/**                      旧版 MTC 过程图（未逐张）
├─ docs/ios/mockups/*.png                 旧版**预演图**（非真机）：5 屏 mockup + 动效/按压缩放/开屏/歌手
├─ docs/images/screens/ios-*.jpg          更早一代旧 UI（6 Tab；非 2.4.227+ 基准）
├─ tools/notify/inbox/*.mov|mp4           老板群反馈录屏（11-19~12-19；旧版与 v3 都有）
└─ docs/design/2026-12-12-原型/shots/      原型 v1 草案（非旧版、非 v3）

v3（ios-v3 2.5.0，M4~M8，2026-12-13~12-20）
├─ evidence/v3-M4/device/lyrics/          12-13 真机 20 张（浅色；已过期为主）
├─ evidence/v3-M5/device/{favorites,downloads,import,settings}/  12-14~15 真机（浅色）
├─ evidence/v3-M5/simulator/evidence-v3-shots/xc/  37 张模拟器浅色（干净设置/导入/下载/存储/关于）
├─ evidence/v3-M6/device/discover/d*/      12-15~16 真机（**深色**）：发现/详情/榜单/歌手/歌单/搜索
├─ evidence/v3-M6/simulator/evidence-v3-shots/  12-15 模拟器浅色小图（644×1400）
├─ evidence/v3-M7/device/{recognize,sleep,heartbeat}/  12-17~19 真机（深色）
├─ evidence/v3-M7/simulator/evidence-v3-shots/  12-19 模拟器浅色（识曲）
├─ evidence/v3-M8/device/system/**         12-19~20 真机（深色）：pre/about/export/share/deeplink/d_i/d_n/d_w/d_c
├─ evidence/v3-M8/simulator/evidence-v3-shots/  12-20 模拟器浅色（发现/识曲/助眠/心动/系统/关于）
└─ 录屏：v3-M5/M6/M7 device 下 28 个 mp4/mov（见 §7）
```

---

## 3 旧版真实截图清点（逐张识别）

> 下表中“浅/深”指拍摄时系统外观；“真机”= 1179×2556（iPhone 15）；“取证图”= 1206×2622（模拟器/自动化，非 walker 真机）。

### 3.1 `evidence/2.4.223`~`2.4.226`（11 张，全部目视）

| 文件 | 识别结果 |
|---|---|
| `2.4.223/device/01-home.png` | 真机深色 · 发现页（banner + 最近播放卡 + 右上悬浮小图？），是启动后首屏，不是开屏 |
| `2.4.223/device/02-settings.png` | 真机深色 · 设置顶部（外观/播放/存储/歌单） |
| `2.4.223/shots/03-ci-launch.png` | 取证图浅色 · 发现页（banner 华语速爆新歌；**已是发现页，非开屏**） |
| `2.4.223/shots/04-ci-home.png` | 取证图浅色 · 发现页（一周欧美上新） |
| `2.4.224/shots/01-launch.png` | 取证图浅色 · 发现页（一周韩语上新） |
| `2.4.224/shots/02-home.png` | 取证图浅色 · 发现页（一周日语上新） |
| `2.4.225/shots/01-launch.png` | 取证图浅色 · 发现页（一周韩语上新） |
| `2.4.225/shots/02-home.png` | 取证图浅色 · 发现页（一周日语上新） |
| `2.4.226/shots/01-launch.png` | 取证图浅色 · 发现页（一周韩语上新） |
| `2.4.226/shots/02-home.png` | 取证图浅色 · 发现页（一周日语上新） |
| `2.4.226/shots/6DAAD8CA-….png` | 取证图浅色 · 发现页（华语速爆新歌） |

→ 这几轮 `01-launch` **全部是发现页**；旧版**开屏真机瞬间**只有 `.tmp_shots/walker-a/a01_t0.png`（2.4.229）。

### 3.2 `evidence/2.4.227/shots`（34 张，浅色，全部目视）

| 文件 | 识别结果 |
|---|---|
| `01-launch.png` | 发现页（banner 一周日语上新；非开屏） |
| `02-tab-tab-discover.png` | 发现页（一周欧美上新） |
| `02-tab-tab-downloads.png` | 下载页 **空态**（“还没有下载任务 / 导入本地音乐”） |
| `02-tab-tab-favorites.png` | 我的收藏 **空态**（“还没有收藏的歌”） |
| `02-tab-tab-recognize.png` | 识曲 **空闲态**（“点一下麦克风，开始听 / 最近识过”） |
| `02-tab-tab-settings.png` | 设置顶部（外观/播放/存储/歌单…） |
| `03-scroll-tab-discover.png` | 发现页滚动到 **歌单广场**（双列卡片 + 首数），上方可见最新单曲/酷我热歌榜尾部 |
| `03-scroll-tab-downloads.png` | 下载空态（滚动后） |
| `03-scroll-tab-favorites.png` | 收藏空态（滚动后） |
| `03-scroll-tab-recognize.png` | 识曲空闲态（滚动后） |
| `03-scroll-tab-settings.png` | 设置中段（存储/识曲/下载/数据/关于…） |
| `04-empty-search.png` | 搜索 **无结果**（“没有找到「晴天」…改用综合搜索”） |
| `04b-suggest.png` | 搜索输入 `qing` → **联想面板**（歌名/歌手，含“晴”多行） |
| `05-search-results.png` | 搜索结果 **综合**（晴天；平台行 `QQ 19 网易 10 酷我 7 酷狗 17`；行=歌名/歌手+平台/时长/爱心） |
| `06-player.png` | 播放页 **封面 + 播放中**（晴天；封面深色底、4 操作=收藏/下载/歌词/音源、进度条、播放列表） |
| `07-paused.png` | 播放页 **暂停**（另一首“雨天”；按钮变播放） |
| `08-next.png` | 下一首后播放页（画面叠加“播放列表 45 首”，当前行 晴天） |
| `08b-queue.png` | **播放列表弹层**（45 首·列表循环·约 158 分钟；当前行高亮“正在播放”） |
| `08c-lyrics.png` | 歌词页（晴天；**深色底**；`30 行 · 酷我 · 0.9s` + 「对齐」；慢一点/归零/快一点；逐行高亮；底部 列表循环/上一首/暂停/下一首/播放列表） |
| `09-player-closed.png` | 播放页收起 → 搜索结果页 + 迷你条（晴天 0:02） |
| `10-favorited.png` | 播放页 **已收藏**（爱心实心+“已收藏”；进度 0:03） |
| `11-favorites-tab.png` | 我的收藏（**有歌**：大卡片“我喜欢的音乐 · 1 首 · 收藏即得” + 播放全部/随机 + 行 + 迷你条） |
| `12-unfavorited.png` | 我的收藏 **空态**（取消后） |
| `13-settings.png` | 设置顶部（外观：跟随系统/浅色/深色；播放；存储；歌单） |
| `14-dark.png` | 设置 · **深色**（“深色”选中） |
| `15-light.png` | 设置 · **浅色**（“浅色”选中） |
| `15-system.png` | 设置 · **跟随系统**（系统深色 → 深色） |
| `15b-toggle.png` | 设置 · 切回跟随系统（浅色外观，跟随系统选中） |
| `16-rapid-tabs.png` | 快速切 Tab 后停在发现页 |
| `17-resume.png` | 回发现页（内容在，最近播放有内容） |
| `18-sidebar.png` | **侧栏**（“JZ 音乐助手 / 把夜里的声音调好”；“助眠模式 · 八十四种环境音，可叠加”） |
| `18b-sidebar-closed.png` | 侧栏关闭 → 发现页 |
| `19-mini-player.png` | 搜索结果 + **迷你条**（晴天；封面/歌名/歌手/爱心/上一首/暂停/下一首） |
| `20-player-from-mini.png` | 点迷你条 → 播放页（晴天；4 操作 + 队列 + 进度） |

### 3.3 `evidence/2.4.228/shots`（41 张，浅色，全部目视）+ `device`

| 文件 | 识别结果 |
|---|---|
| `01-launch.png` / `02-home.png` | 发现页（一周欧美上新 / 一周日语上新；**非开屏**） |
| `0029577C-….png` | 搜索 **加载骨架**（搜索框 `x` + 灰色占位行） |
| `08CB7477-….png` | 播放页 晴天 · **播放中**（`FLAC 1647 kbps · 缓存 · 320k 档`，0:01） |
| `1441A094-….png` | 播放页 我不难过 · **加载/缓冲态**（0:00 + 转圈；音质“音质待测”） |
| `3FCB16B0-….png` | 播放页 晴天 · 播放中（0:10；按钮暂停） |
| `490A5E2E-….png` | 播放页 晴天 · **暂停**（0:01；按钮播放） |
| `888FE1AC-….png` | 播放页 晴天 · 播放中（0:04） |
| `E823A236-….png` | **歌词页**（晴天；深色底；`30 行 · 酷我 · 1.6s` + 「对齐」；慢一点/归零/快一点；与 `08c-lyrics` 同版式，取词耗时不同） |
| `096609AE` / `267B7707` / `6BF15F04` | 设置顶部（外观/播放/存储/歌单；浅色） |
| `1D9D677D-….png` | 设置滚动段（可缓存歌曲数量 50 / 已缓存 0 / 清空播放缓存 / 识曲 12·15·20 秒） |
| `53A40ABB-….png` | 设置滚动段（歌词缓存/识曲/下载：仅 Wi-Fi·后台·已下载·保存位置；数据：清空搜索历史/最近播放/识曲历史） |
| `91ECFB04-….png` | 设置 **深色**（深色选中） |
| `B712D896` / `E15EAC4C` | 设置顶部（浅色，跟随系统/浅色） |
| `12626682` / `7B95D9D9` / `956A260D` | 我的收藏 **空态** |
| `742E4B18-….png` | 我的收藏 **1 首**（大卡片“我喜欢的音乐” + 播放全部/随机 + 行 + 迷你条） |
| `139C0FAB` / `D1AB2C4F` | 搜索结果 **综合**（晴天；QQ 19 网易 10 酷我 7 酷狗 17；行 + 爱心） |
| `3C5104CE-….png` | 搜索结果 **“歌手”范围**（晴天；行=晴天/王俊凯等） |
| `75F1AF56-….png` | 搜索 **联想**（晴；晴(2025…)、晴(暗的间奏是仙品)…） |
| `7FA2F34B-….png` | 搜索 **输入中**（`x`，键盘弹起，“输入完按「搜索」”） |
| `D623D868-….png` | 搜索 **无结果**（没有找到「晴天」） |
| `2B21D90E-….png` | **网易热歌榜详情**（浅色；热歌榜 100 首；播放全部/随机/本页搜索/定位；排名+封面+歌名+平台+时长+爱心） |
| `3E8977DF-….png` / `DAF59DF0-….png` | 发现页（华语速爆新歌 / 一周日语上新） |
| `707571F1` / `7378626E` | 发现页滚动（最新单曲/酷我热歌榜/网易热歌榜…） |
| `BBBFDB00` / `C5AA6562` | 发现页 **歌单广场** 双列卡片 |
| `D01B29A2-….png` | 发现页 |
| `B704E740` / `D9E57F3B` | 识曲 **空闲**（听 12 秒；点麦克风开始听；最近识过） |
| `568612DE` / `A09553A9` | 下载 **空态** |
| `A6A1A8D4-….png` | **播放列表弹层**（43 首；当前 晴天） |
| `B4EB300B-….png` | **侧栏**（JZ 音乐助手 + 助眠模式） |
| `device/player-cover.png` (640×640) | 《雨爱》播放页封面（杨丞琳专辑封面） |
| `device/bili-row-cover.png` (480×540) | 《雨爱》B 站二创榜行封面（MV 舞台剧照） |

> `device/` 两张 + `recording-analysis.md` 是“同一首歌行封面与播放页封面不一致”的对照证据（12-12 老板群录屏 147.5s），不是 UI 设计证据。

### 3.4 2.4.229 四路真机走查（`.tmp_shots/walker-a/b/c/d`，1179×2556，深色系统）

配套文字：`evidence/2.4.229-device/walker-a.md`~`walker-d.md`（注意笔记里截图目录写的是 `.tmp_shots/walker-*`，不在 `evidence/` 下；`.tmp_shots` 是临时目录，**清理风险自担**）。

**walker-a（41 张，全看；A/B/C 部分）**

| 文件 | 识别结果 |
|---|---|
| `a01_t0.png` | **开屏/启动瞬间**：白底 + 黑色耳机 logo（系统深色下“先白后黑”FAIL 证据） |
| `a01_t1.png` / `a01_t3.png` | 启动后 1s/3s：发现页（深色；banner 一周欧美上新） |
| `a02_disc/dl/fav/rec/set.png` | 5 个 Tab：发现、下载（687 首头部）、收藏（我喜欢的音乐 254 首）、识曲（空闲，听 15 秒）、设置顶部 |
| `a03_open/closed/closed2/closed3.png` | 侧栏（JZ 音乐助手 + 助眠模式）；点空白关闭的两次尝试（并发/点击位置问题，notes 未算 PASS） |
| `a04_end.png` | 发现页滚动到歌单广场（快速切 Tab 后） |
| `b01_discover.png` | 发现页（banner 一周欧美上新） |
| `b02_artists`/`b02_artists2`/`b02_scroll`/`b02_scroll2` | **歌手大全**（暂无筛选行? 顶部搜索+全部/华语/欧美/组合/日韩男/日韩女；字母索引；圆形头像+名字+粉丝数） |
| `b03_artist`/`b03_artist2`/`b03_back`/`b03_back2` | **歌手详情**（周杰伦：头像/粉丝/播放全部/随机/本页搜索/热门歌曲列表） |
| `b04_playing`/`b04b_playing`/`b04_queue`/`b04b_queue`/`b04b_ready` | 播放页《熄灭》TC（封面取色背景；播放中/暂停）；`b04b_queue` 为同页 |
| `b12_after`/`b12_refresh` | 发现页下拉刷新前后 |
| `c01_search.png` | **搜索页**（返回发现、搜索框、综合/歌名/歌手/专辑、**最近搜索 chips**、键盘） |
| `c02_cand.png` | 搜索联想（输入 `qing`：love9 / 情(是永远着迷) / 晴 …） |
| `cs0.png`、`map1/2/3.png`、`p0.png` | 发现页滚动（最新单曲/酷我热歌榜/网易热歌榜/B站榜/歌单广场）；`p0` 为搜索输入中 |

**walker-b（目视 25 张代表 + 笔记全表；D/E/F 组）**

| 文件 | 识别结果 |
|---|---|
| `c0_launch.png`、`h1_discover.png`、`h0_launch.png` | 发现页（深色） |
| `c1_fav.png`、`h2_fav.png`、`f01_fav.png`、`f02_favpage.png`、`f07_swipe.png` | 收藏页（有歌/空/左滑；`f07` 实际是歌手错误态“歌手的歌暂时取不到”） |
| `c2_player.png`、`d01_player.png`、`h3_player.png`、`m_player.png`、`p1_player.png` | 播放页（`d01`=Hong Kong/王菲；封面取色渐变深底；4 操作；切歌/暂停/随机等） |
| `c3_next`/`c4_prev`/`d02_paused`/`d03_next`/`d03_prev`/`d04_seek*` | 切歌/暂停/进度拖动（D04 拖动 FAIL 记录） |
| `c6_lyrics.png`、`e01c_lyrics.png`、`e02c_12s.png`、`e03c_slow/reset.png`、`e05c_scroll/resume.png`、`e06c_bottom.png`、`e07c_cover.png` | **歌词页**（`c6`=恋人 61 行·QQ 官方·0.2s；`e01c`=探-o-値 53 行·网易云官方·0.1s，封面同色底；慢一点/归零/快一点；「回到当前」；封面/歌词切换） |
| `d06_fav/unfav*.png` | 收藏爱心切换（实心/空心，“已收藏/收藏”） |
| `d07_sheet.png`、`d07_sheet3.png` | **下载确认弹层**（本地已有 `fuzzy wuzzy +3 · 无损 FLAC 50.9MB` → 仍要下载/覆盖本地/取消） |
| `d09_source.png`、`d09_panel4.png` | **音源详情**（匹配身份：同一条录音；后端：网易官方；真实码率 320 kbps；容器 MP3；解析方式：按平台 ID 直连；体积 8.7 MB） |
| `d10_queue.png` | **播放列表弹层**（252 首 · 随机播放 · 约 1033 分钟；当前“回到过去”高亮“正在播放”） |
| `d12_menu.png` | **更多/播放模式菜单**（单曲循环/列表循环/随机播放/心动模式 + 音源详情/播放列表/下载/分享） |
| `d13_mini.png`、`d13_reopen.png`、`d13_mini2/3` | 收藏页 + **迷你条**（封面/歌名/歌手/爱心/上一首/暂停/下一首）；点开回播放页 |
| `k0_afterclose.png`、`m0/m1.png`、`n0/n1.png`、`q1_jump.png` | 播放页关闭回列表；跳播；等 |

**walker-c（目视 17 张代表 + 笔记全表；G/H/I 组）**

| 文件 | 识别结果 |
|---|---|
| `a01_launch.png`、`a02_discover.png`、`a03_mid.png`、`a04_bottom.png`、`d_root.png` | 发现页（含顶部/中段/底部） |
| `sq_hot.png`、`sq_new.png`、`i2_sq.png`、`i3_new.png`、`c_sq.png`、`e_sq.png` | **歌单广场**（酷我/网易来源切换；热门/最新 chips；双列卡片=封面+播放量+标题+首数；1,757 张→9,095 张） |
| `home0.png`、`i4_04.png`、`i5_19.png`、`l0_clear.png`、`f2.png` | **歌单详情**（标题/创建者/首数/播放量/更新时间；播放全部/随机/定位/本页搜索；行=歌名/歌手/平台/时长/爱心） |
| `g0_detail.png`、`g1_playall.png`、`l1_random.png`、`l2_playall.png` | 搜索页（`gind`）/搜索结果（情是永远着迷；QQ20 网易20 酷我0 酷狗20）/随机起播/播放全部进播放页 |
| `k2_kb.png`、`k3_typed.png` | 歌单本页搜索：键盘弹起→输入 1 字符后键盘收起（R19，已记录） |

**walker-d（目视 25 张代表 + 笔记全表；K/L/M/J 组）**

| 文件 | 识别结果 |
|---|---|
| `l01.png`、`l01_s1`~`l01_s5.png`、`r1_root.png`、`s_store.png` | 设置滚动全页：外观 / 播放（车载自动播放+说明、播放诊断）/ 存储（iCloud 备份、导出收藏数据）/ 歌单（导入歌单）/ 心动模式（熟悉度、不感兴趣、恢复）/ 歌词（字号、可缓存歌曲数量、已缓存、清空歌词缓存）/ 播放缓存 / 识曲（12/15/20 秒）/ 下载（仅 Wi-Fi、后台、已下载、保存位置+容器路径）/ 数据（清空搜索历史/最近播放/识曲历史）/ 关于（应用/版本/第三方接口声明） |
| `l02_light.png`、`l02_dark.png`、`l02_follow.png` | 设置 · 外观三态（浅色→深色→跟随系统；系统深色） |
| `l03_off.png`、`l03_on.png` | 设置 · 车载自动播放开关（L03 证据作废说明见 notes） |
| `l04_diag.png`、`l04_diag2.png` | **播放诊断**（记录 26 条；上次启动停在 `discover-load-done` 未正常退出；歌单详情接口 0 次请求；复制全部/清空记录；最近记录时间戳+前台/后台） |
| `k_list.png`、`k_list2.png` | **下载页**（我的下载：687 首 · 45 小时 59 分 · 27.32 GB · 已显示 80；筛选 chips 全部 687/周杰伦 78/林俊杰 39/薛之谦 34…；行=封面+歌名+歌手+FLAC 大小+时长；底部用量/路径） |
| `k10_filter.png` | 下载页筛选“周杰伦 78”（头部变 周杰伦·78 首·5 小时 36 分·2.5 GB） |
| `k07_player.png` | 已下载行《老人と海》→ 播放页（`FLAC · 本地 · 本地播放 · 已下载`） |
| `m_sidebar.png`、`m01b.png`、`m_page2.png`、`m02/m03/m04.png` | **侧栏**（JZ 音乐助手/助眠模式）；**助眠页**（搭配组合：雨夜/海边/森林夜；分类：自然/雨/动物/器物/场所；环境音网格=图标+名称+音量条；`m_page2/m02/m03/m04` 字节相同 → 当时点击无响应） |
| `j01.png`、`j02_start.png`、`j02_rec.png`、`j03_stop.png`、`j04_menu.png` | **识曲**：空闲（听 15 秒）/ 聆听中（环形波纹+还能听 9 秒）/ 取消 / 时长菜单（12/15/20） |

### 3.5 2.4.230~2.4.232

- `.tmp_shots/v230/`（12-12 16:54~16:59）：收藏本页搜索/键盘/输入/清空过程（`v1_x`、`v2_fav`、`v3_collapsed`、`v4_home`、`v7_clear` 等），多为交互取证。
- `.tmp_shots/v231/`（2.4.231，19 张全看）：`a_launch` 发现页；`b_fav` 收藏（252 首）；`c_kb`/`h1_kb`/`h2_kb` 收藏本页搜索+键盘+迷你条；`d_x`/`e_xy` 输入 `x`/`xy` 无结果（“没有匹配「xy」的歌”+“清除搜索”）；`f1_x`/`f2_xy` 播放页《甲乙丙丁》（FLAC 本地播放 已下载）；`g0_back` 收藏；`i1_x`/`i2_xy` 输入；`j1_f`/`j2_fu` 输入 `f`/`fu`；`k0_searchtab`/`k1_searchfield` 发现→搜索（最近搜索 chips）；`l1_a`/`l2_ab` 搜索输入；`s0_current.png` 是 **App Store 已签名列表**（非 App 界面）。
- **`evidence/ci-simulator/latest`（12-12 19:32，44 张全看）**：**旧版 2.4.232 模拟器浅色**，不是 v3。
  - `01-launch.png` 发现（华语速爆新歌）；`02-home.png` 发现（一周欧美上新）。
  - UUID：搜索骨架、发现（一周日语上新/华语速爆新歌）、下载空态、识曲空闲、设置（顶部/中段/深色）、搜索结果、搜索联想、收藏空态/1 首、播放页（我不难过 加载/播放、晴天 播放/暂停）、播放列表（41 首）、侧栏、歌单详情、网易热歌榜、最新单曲页、歌词页、播放页 4 操作等。**是旧版除 2.4.227/228 外最完整的一轮，尤其补了“发现→最新单曲→播放列表”“歌单详情（从发现内嵌卡片进）”。**

### 3.6 旧版预演图 `docs/ios/mockups`（15 张，**预演图，非真机**）

| 文件 | 内容 | 与最终旧版的关系 |
|---|---|---|
| `00-overview.png` (1600×666) | 5 屏总览（发现/搜索/播放/识曲/下载） | 设计总览板；非真机 |
| `01-discover.png` | 发现：编辑精选/最近播放/猜你喜欢（3 列封面卡） | **与 2.4.227+ 实机不同**（实机是 banner/歌手大全/最近播放/最新单曲/酷我热歌榜/歌单广场；无编辑精选/猜你喜欢） |
| `02-search.png` | 搜索：范围 tabs（综合/歌名/歌手/专辑）+ 结果行（酷我/QQ/网易 chip）+ 合并状态行 | 与实机接近（实机顶部是“发现”标题+搜索框，不是搜索页大标题） |
| `03-player.png` | 播放页：封面卡/标题/爱心/进度/循环-上一首-播放-下一首-下载；底部“正在解析音源” | 与实机不同（实机 4 操作=收藏/下载/歌词/音源 + 队列；无“正在解析”行） |
| `04-recognize.png` | 识曲：麦克风 + 结果卡（起风了/识别依据/播放这首歌/再听一次/其他版本） | 实机只有空闲/聆听/取消；**结果卡未被真机取证**（可用作设计意图参考，须标预演） |
| `05-downloads.png` | 下载：进行中/已完成/失败 + 用量 + 编辑 | 实机下载页是单列“已完成/进行中”+筛选 chips；无 mockup 的“失败(1)/重试/删除”独立区块（实机失败态未取证） |
| `press-timing.png` | 短按/长按音量反馈帧（0.00/0.45/0.72s、0.95/1.45/1.72s） | 动效预演；非真机 |
| `splash-frames.png` | 开屏 6 帧（0.20/0.45/0.72/0.95/1.45/1.72s） | 开屏动效预演；与真机启动瞬间白底黑耳机不是一张图 |
| `motion-rework.png` | 6 拍动效 + 底栏 3 态 | 动效预演；非真机 |
| `new-songs-v1.png` | 最近播放/最新单曲/猜你喜欢（1 个模块草案） | 模块草案；非真机 |
| `square-artists-01`~`05.png` | 发现（歌单广场/歌手大全/最近播放/最新单曲/猜你喜欢）、歌单广场、歌手大全、歌单详情、歌手详情 | 与最终旧版“发现”较接近（但 Tab 仍是 发现/搜索/识曲/下载/资料库）；**预演图** |

> 旧版开屏动效/按压反馈的**真实实现**证据只有 `00-brief` 提到的代码与这些预演图；真机只有 `walker-a/a01_t0.png` 一张静态瞬间。**不得把预演图当旧版真机**。

### 3.7 `docs/images`（13 图，**更早一代旧 UI，非 2.4.227+ 基准**）

- `docs/images/screens/ios-{discover,downloads,favorites,player,recognize,settings}.jpg`（720×1560，全为深色）：**6 Tab 旧一代**（首页/识曲/收藏/下载/历史/设置；发现叫“发现音乐”，含编辑精选/热门音乐/猜你喜欢；播放页是 5 按钮 + 底部进度；设置含主题外观/下载设置/保存位置/桌面歌词/清理缓存）。与 2.4.227+ 的 5 Tab、朱砂红、发现页模块不同代。
- `docs/images/screens/android-*.jpg`（5 张）、`docs/images/android-ui.jpg`、`ios-ui.jpg`（6 Tab 拼板）、`pc-home.png`、`pc-search.png`（PC 端）：都不是旧版 iOS 2.4.x 的直接基准；混入对照会误导。
- `docs/images/lp-press-2026-12-06/*`：旧版长按/按压曲线对比（设计分析图），非屏幕截图。

### 3.8 原型 v1（`docs/design/2026-12-12-原型/shots/`，16 手机图，非旧版、非 v3）

12-12 草案（待老板评审，见 `README.md`），浅色纸墨风 + 青绿主色：
- `01-discover`（发现：夜跑时听/歌手/最近播放；5 Tab 发现/收藏/识曲/下载/设置）、`02-search-idle`、`03-search-results`（合并 25 首/去重 4）、`04-player-cover`（封面+进度+爱心+下载）、`05-player-lyrics`（歌词+偏移）、`06-favorites`、`07-downloads`（我的下载 + **导入本地音乐/写回标签/整库整理/检查文件对齐**）、`08-list-detail`（酷我热歌榜）、`09-metadata-editor`（编辑歌曲信息：封面/文件名/歌名/歌手/专辑/对齐检查/写回）、`10-recognize-result`、`11-sleep`（助眠：搭配组合/分类/环境音卡片+音量）、`12-settings`（外观/播放/存储/歌单/心动/不感兴趣）、`13-about`（关于）、`14-queue-sheet`、`15-source-sheet`（音源详情）、`16-discover-loading`（骨架）。
- 用途：**只作布局参考**；其“导入/编辑/关于/音源/队列/助眠”等页面在**旧版真机里没有截图**，所以它是“v3 页面设计的前身”，不能拿来当旧版证据；与旧版差异（如青绿主色、关于页独立、音源弹层）已由 30-spec-conflicts 处理。

---

## 4 v3 真实截图清点

> v3 = `ios-v3` 2.5.0。日期为文件 mtime（取证时间）。**“真机”=1179×2556（iPhone 15，深色系统，除 M5 外）**；“模拟器”=1206×2622（M8/M7/M5）或 644×1400（M6）。

### 4.1 M4（12-13，`evidence/v3-M4`）——**以过期为主**

`device/lyrics/`（20 张，真机浅色）：
- `m4-00-discover.png`：**发现页占位**（“发现 / 发现页 M6 实现”）。
- `m4-01-search.png`：搜索页（`< 发现`、搜索框、综合/歌名/歌手/专辑、最近搜索 chips）。
- `m4-02-results.png`：搜索结果（《你比从前快乐》5 行；平台行 `QQ 20 · 网易 20 · 酷我 20 · 酷狗 20 · 合并 80 条 · 去重 20 条`）。
- `m4-03-playing-plain.png`、`m4-07-playing-wordlevel.png`：结果页 + 迷你条（播放中）。
- `m4-04-player-cover-plain.png`、`m4-08-...wordlevel.png`：播放页（**只有封面/标题/歌手/进度/循环-上一首-播放-下一首/播放列表**；**无爱心、无下载、无“…”更多** → 已过期）。
- `m4-05-lyrics-plain.png`：歌词（普通，`来源：QQ`，逐行；`偏移 0ms / 归零 / 字号·跟随系统`；底部 `播放列表` 按钮）。
- `m4-09-lyrics-wordlevel.png`：歌词（逐字，`来源：网易·逐字`；当前行逐字染色）。
- `m4-10-seek.png`、`m4-11-back-current.png`：点行 seek（`回到当前` 出现/点击后回到当前行）。
- `M4EYR_probe_01`~`08`：自动化坐标校准（搜索/歌词/封面/逐字/seek）。
- `simulator/evidence-v3-shots/`：`01-launch`（发现占位）、`player-cover`、`player-lyrics`（12-13，浅色）。

**过期判定**：发现页占位；播放页没有后来 M5 加的爱心、下载、`…` 更多、底部「下载」按钮；搜索页顶栏与 M5+ 不同（M4 是 `< 发现`+搜索框，M5+ 是居中「搜索」标题）；歌词页底部按钮也与 M5+ 不同（M4 只有 `播放列表`，M5+ 是 `播放列表`+`下载`，且 M8 顶部有 `…`）。**M4 只可用于“歌词能力（普通/逐字/seek）”与非 UI 证据，不能作为当前 UI 基准。**

### 4.2 M5（12-14~12-15，`evidence/v3-M5`）

- `device/favorites/a`（8 张，真机浅色）：`m5-00-launch` **发现占位**；`m5-01-favorites-saved` 收藏（1 首，“我喜欢的音乐”+播放全部/随机/定位+搜索+行）；`m5-02-favorites-empty` 空收藏；`m5-03-recent` 最近播放（2 首）；`m5-04-playing` 迷你条播放中；`m5-05-mini-favorited` 迷你条已收藏；`m5-06-favorites-with-song`；`m5-07-player` 播放页（浅色，占位封面，爱心+播放列表/下载）。`favorites/b`：重启后收藏保留。
- `device/downloads/`（a~g）：
  - `a/m5dl-00-launch` 发现占位；`03-player` 浅色播放页；`04-panel` **下载音质面板（标准/高品/无损）**；`05-downloading` 下载中（进度 45%，2.1 MB/s）；`06-done` 下载完成；`08-downloads` 下载页（1 首已完成，顶部 `JZ 音乐/Download/… · Download/Music`、编辑、播放全部/随机/全部歌手/未解决清单、搜索）；`09-local-playing` 下载页+迷你条；`10-player-local` 播放页本地播放；`11-more` 更多（`…`）；`12-source` 来源/更多面板。
  - `d/m5dl-40-already-downloaded`：已下载拦截面板；`e/m5dl-50-lower-quality-asks`（“只有标准，还要下载吗？”）；`f/m5dl-61-swiped` 左滑删除（红色“删除”）；`g/m5dl-70-search-results` **浅色搜索页**（`ameri`，QQ20/网易20/酷我20/酷狗20/合并80/去重5，行+爱心）；`71-context-menu` 长按菜单（下载）；`72-download-panel-from-search` 搜索页+下载面板。
  - `b` 重启保留；`c` 文件丢失→重新下载；`offline-playback/`（录屏+37 帧）。
- `device/import/`（a~i，真机浅色）：a=下载页菜单「导入本地音乐/存储自检」、导入本地音乐 sheet（选择文件+App 目录导入+文件列表+MP3/FLAC 大小）、导入报告；c/c2=编辑歌曲信息（歌名/锁定/歌手/专辑/歌词/封面/锁定字段 + **对齐检查** + 写回文件）、改标题后保存、重开、对齐面板、重新匹配；d=对齐不一致→采用；e=下载页长按菜单（编辑信息/对齐检查）、写回报告；f=WAV 编辑（含歌词/只写旁车）；g=批量选择/批量写回/批量结果；h=去重（重复行/去重报告）；i=存储自检（分类占用 + 可清理垃圾 + 清理确认/清理后）。
- `device/settings/`（a~f，真机）：
  - `a/m5set-01`~`05`：设置顶部（外观/播放/存储/歌单）、中段（心动/歌词/播放缓存/识曲/下载/数据/关于入口）、底部、**关于页**（`m5set-05-about`：应用图标+JZ 音乐 2.5.0 (1)+数据保留规则+诊断记录+导出按钮）。
  - `b1/b2`：外观 跟随系统/浅色/深色/跟随系统 切换；深色下 发现/收藏/识曲/下载（此时发现/识曲仍是占位）。
  - `d1/d2/d3`：车载开关→关；心动模式（熟悉度/不感兴趣/恢复）；识曲 12/15/20；下载组（仅 Wi-Fi/后台/已下载/保存位置弹层）；数据清空（最近播放/搜索/识曲 确认弹层与空态）；`d06-save-location-sheet` 保存位置（Download/Music + 恢复默认/新建文件夹）。
  - `e1`：搜索→收藏→存储占用（e01-results 深色搜索页；e03 存储占用；e04/05 iCloud 开关；e06 导出提示）。
  - `f1`：播放组；`f01-diagnostics` 播放诊断（记录 2 条 + JSON 片段）；`f02-copied`。
- `simulator/evidence-v3-shots/`：`01-launch`（发现占位）、`player-cover`、`player-lyrics`（12-15 浅色）。
- `simulator/evidence-v3-shots/xc/`（37 张，12-15，**干净浅色模拟器**）：设置（顶/中/底）、导入本地音乐（含深色态）、下载（进行中/已完成/文件丢失）、批量写回（失败/空）、存储自检、编辑歌曲信息、对齐检查、歌词（普通/逐字/特大字号）、播放页、**关于页（旧版式：3 条保留规则+诊断记录+导出；已被 M8 改版）**、保存位置 sheet、清空确认、播放诊断（空态）。

**M5 过期/注意**：发现=占位；识曲=占位（`M0 骨架`）；设置缺 M8 的“下载完成通知”开关；关于页为 M5 版式（M8 已扩为 4 组 + 导出 CTA + 版权）；`m5set-02/d02/d03` 等有**白色触点标记**（自动化点击指示，不是 UI）。收藏/下载/导入/编辑/设置主体与当前（M8）基本一致。

### 4.3 M6（12-15~12-16，`evidence/v3-M6`）——发现页全量（**真机深色**）

- `device/discover/d17/`（9 张，12-16 11:53，深色发现页全页）：`01-top`（☰? 标题“发现”+搜索框+banner 华语速爆新歌+歌手大全+最近播放 35 首+最新单曲…）、`02-artists`（歌手大全 8712）、`03-recent`（最近播放 35）、`04-new`（最新单曲）、`05-kuwo`（酷我热歌榜）、`06-netease`（网易热歌榜）、`07-bili`（Bilibili 全站音乐榜）、`08-square`（歌单广场 1758 张）、`09-bottom`。
- `device/discover/d18/`（12 张，12-16 11:59，深色）：`01-settings-dark` 设置深色；`02-discover-dark-top` 发现深色；`03-netease-dark`；`04-bili-dark`；`05-favorites-dark` 收藏深色；`06-recognize-dark` **识曲占位**（“M0 骨架”）；`07-downloads-dark` 下载深色；`08-appearance-restored`；`09/10/11` 搜索页/输入/结果（深色）；`12` 回发现。
- `device/discover/d11/`：深色 发现/酷我热歌榜/收藏/识曲占位/下载 + 恢复浅色（`08-discover-light`）。
- `d8/`（12-15 16:35，深色）：`01-square-hot` 歌单广场（热门，1758 张，酷我/网易）；`02-square-new`；`03-square-scrolled`；`04-playlist-detail`（网易歌单“欧式摆烂日常”，16 首）；`05-locate`；`06-after-playall`；`07-player`（浅色占位封面? 实际深色底+占位封面）；`08-queue`（播放列表 16 首）；`09-search-nomatch`（本页搜索“zzz”无匹配）；`10-back-discover`。
- `d9/`（12-15 16:41，深色）：`01-directory` 歌手大全（全部分类）；`02-cat-huayu` 华语；`03-cat-zuhe` 组合；`04-cat-scrolled`；`05-cat-rh-nv`；`06-letters-scrolled`；`07-letter-Z`；`08-artist-page` **歌手详情（林俊杰：头像/粉丝/播放全部/随机/定位/本页搜索/20 首）**；`09-before-more`；`10-after-more`（加载更多 40 首）；`11-player`；`12-queue`；`13-back-discover`。
- `d13a/`（12-16 00:59，深色）：`01-module`（发现内网易热歌榜模块）、`02-page` **网易热歌榜详情**（100 首；播放全部/随机/定位/本页搜索；排名+封面+歌名+平台+时长+爱心）、`03-after-tap`、`04-player`、`05-queue`、`07-nomatch`。
- `d13b/`（深色）：`01-subrow` 发现内网易歌单子行、`02-detail` **网易歌单详情**（欧美 R&B｜随节奏缓缓沦陷旋律，107 首，已载入 10 首/共 107）、`03-locate`、`04-after-playall`、`06-queue`、`08-nomatch`。
- `d14a/`（深色）：`01-hot` **Bilibili 全站音乐榜**（热歌榜；第 235 期·12 月 11 日更新；20 首）；`02-creation` **二创榜**（第 57 期·12 月 15 日更新；30 首）；`03-periods-sheet` **往期期数面板**（2026 年 第 57…48 期）；`04-older-period`（第 235 期）；`06-after-playall`；`07-player`；`08-queue`；`11-heart-on`（收藏爱心实心）。
- `d10/`（深色）：`01-recent-module` 发现内最近播放模块；`02-recent-page` **最近播放页**（6 首；播放全部/随机? 清空）；`03-confirm` 清空确认；`04-recent-empty` 空态；`05-recent-gone`；`06-search-page` 搜索空页；`07-search-typed`（`love`）；`08-search-result`（4 行 + 平台行）；`09-back-discover`。
- `d6/`：`01-module-rows` 发现子行、`05-chart-page` **酷我热歌榜详情**（100 首）；`d7/`：`01-module` 最新单曲、`05-new-page` **最新单曲页**（每日更新）；`d16/`：`01/02-banner` 轮播、`03-banner-detail` **网易歌单详情（从 banner）**；`d2`/`d4`/`d5_online`：发现首屏/刷新/在线；`d3`：首次缓存。
- `simulator/evidence-v3-shots/`（12-15 23:37，**浅色 644×1400**）：`01-launch` 发现、`player-cover`、`player-lyrics`；`discover/*` 16 张：`modules-order`（模块顺序：banner/歌手大全/最新单曲/酷我热歌榜/歌单广场）、`dark-s2`（深色发现）、`banner-netease-detail`（网易歌单详情 120 首）、`bilibili-period-185` 与 `bilibili-creation`（B 站榜/二创）、`square-netease-source`（歌单广场 网易源 30 张）、`netease-hot-search`（网易热歌榜本页搜索）、`netease-hot-retry` / `netease-subrow-retry` / `offline-failure-rows` / `stale-content` / `cached-first-frame`（失败/重试/离线/缓存/骨架首帧）、`bilibili-identity-queue` / `bilibili-unresolved-seed`。

**M6 与 M8 的差异（以 M8 为准）**：M6 发现页顶栏只有“发现”标题（无 ☰、无右上月亮）；M8（12-20 真机/模拟器）发现页是 `☰ + 发现 + 右上月亮`，且顶栏/底部 tab 图标为 M8 版本。M6 其余模块顺序/卡片结构与 M8 基本一致。

### 4.4 M7（12-17~12-19，`evidence/v3-M7`）——识曲/助眠/心动

**识曲（真机深色）**
- `recognize/r2/`（12-17 21:51，深色）：`01-idle`（识曲 + 听 12 秒 + 最近识过 晴天）、`02-listening`（环形波纹+正在聆听 还能听 10 秒）、`03-mid`、`04-result-mid`、`05-result`（“听出来了”卡片 + 播放这首歌 + 其他版本 10 个 + 最近识过）、`06-mini`、`07-player`（播放页 晴天，真封面，深色，爱心/播放列表/下载）、`08-queue-primary`、`09-back-result`、`10-others`（其他版本 10 个：铃声/加速/伴奏/Live/史诗/…）、`12-13` 迷你条/播放页/队列播放其他版本。
- `recognize/r8/`（12-17 22:33，深色）：`04-recognize-light.png` **实际画面是深色**（手机系统未变浅；“light”命名不可信）；`05-settings-dark`（外观深色）；`06-recognize-dark`（含“第一次用？”提示卡）；`07-settings-restored`；`08-playing`；`09-player`（占位封面，深色）；`10-player-modes`；`11-back-favorites`；`12-settings-data`。
- `r6a_history/`：`07-history`（最近识过/历史）、`08-mini`、`09-player`、`10-queue`；`r3a_nomatch`：`06-no-match`（这次没听出来 / 再听一次）；`r4`：`02-no-permission` / `02b-no-permission-full`（需要麦克风权限 / 去设置 / 再试一次）；`r5`：识曲 20 秒/聆听/结果；`r7`、`r8` 同组；`recognize-099da8fb`、`recognize-2391140b` 为重跑。
- `simulator/evidence-v3-shots/recognize/`（12-19 03:08，**浅色**）：`listening`、`result`、`history`、`versions`、`no-match`、`no-permission`。

**助眠（真机深色；12-19）**
- `sleep/d_s01/`（11:41）：`02-sidebar`（侧栏“84 种环境音 · 定时淡出”）、`03-sleep-page`（助眠：搭配组合 雨夜/海边/森林夜；分类 自然/雨/动物/器物/场所；环境音网格：河流/海浪/篝火/风/呼吸的风/树林风声/瀑布/踏雪/落叶叶/碎石路）；`05-moon-sleep`（发现顶栏月亮入口进助眠？）。
- `sleep/d_s02/`（12:37）：`01-sleep`、`02-rain-grid`（雨分类 8 项）、`03-layer1`、`04-layer2`、`05-three-layers`（3 层激活 + 正在播放 3 + 底部混音条）、`06-sheet`（单层音量/下载面板 70%）、`07/08`、`09-card-slider`（卡片上滑杆）、`10-thunder-sheet`、`11-close-one`、`12-all-off`。
- `sleep/d_s04/`（13:02）：`01-playing-3`、`02-timer-set`（定时面板 0:59?）、`04-timer-started`、`05-running-32s`（顶部 0:27）、`07-fading`（淡出中）、`08-retained`（已停止·3 层保留 + 大播放按钮）、`09-preset-resumed`、`10-paused`、`11-paused-timer-set`、`12-paused-after-fire`、`04a/b/c-custom-timer`（自定义定时）。
- `sleep/d_s11/`：收藏/播放/播放页/队列/模式/下载/识曲/设置/发现（18:48 的回归走查）。
- `M7` 下 `simulator/evidence-v3-shots/` 只有 `01-launch`、`player-cover`、`player-lyrics`、`recognize/*`；**助眠浅色在 M8 simulator**（见 4.5）。

**心动模式/Heartbeat（真机深色；12-18）**
- `heartbeat/h4/a/`（12-18 15:37）：`02-settings-heartbeat`（设置·心动模式：熟悉度滑杆“约 2 首里 1 首旧”、不感兴趣 0 首、恢复被减少推荐的歌；歌词/播放缓存/识曲/下载组）、`04-search-history`（搜索“钢琴”）、`05-results`、`06-playing`、`08-heartbeat`（播放页·心动模式：顶部“正在按你的口味选歌…”+“不感兴趣”；封面/标题/歌手/爱心/进度/模式-上一首-播放-下一首/播放列表/下载）、`09-pick1`（“为你探索”/耗尽）、`13-pick5`（“因为你常听 周杰伦”/“珊瑚海”）。
- `heartbeat/h1~h3,h6,h7,h8`：心动模式/切歌/失败/离线/重启等（多为过程与判据证据，未逐张）。
- `simulator/evidence-v3-shots/heartbeat/`（M8 simulator，**浅色**）：`queue-upcoming`、`more-menu-dislike`、`dislike-twice`、`tail-stop`、`plan-failure-notice`、`cold-start-reason`、`settings-count-0/2/restore`、`settings-familiarity-new/old`（与 M8 12-20 时点一致）。

### 4.5 M8（12-19~12-20，`evidence/v3-M8`）——系统面/关于/分享/导出/深链/Widget/通知/最新发现+识曲+助眠

**真机（深色）`device/system/`**
- `pre/m8-pre-01-launch.png`（12-20 02:16）：**最新发现页**（深色；☰ + 发现 + 月亮；banner 一周韩语上新；歌手大全 8269 位；最新单曲；最近播放 1 首；mini player）。
- `d_e/about/`（02:17，8 张）：`00-settings-about-entry`（设置·下载组含“下载完成通知”开关 + 关于 JZ 音乐入口）；`01-top`（**关于**：JZ 音乐图标 + 版本 2.5.0 (1) + 数据在哪）；`02-data`（数据在哪全文）；`03-renewal`（续签与更新）；`04-retention`（数据保留规则：覆盖安装/卸载/不做备份同步）；`05-feedback`（诊断与反馈：诊断记录 3 条 + 导出诊断文件 CTA + 说明）；`06-export-cta`；`07-copyright`（音乐与歌词来自第三方公开接口…）。
- `d_e/export/`：`01-about-cta`、`02-result`（已导出到「文件 › JZ 音乐 › 诊断」diagnostics-…json）；`d_e/m8-e-files-01/02`（Files 中诊断文件与 favorites 并列/打开 JSON）。
- `d_e/share/`：`01-favorites`、`02-playing`、`03-player`（更多菜单/播放入口）、`04-more-menu`（更多：分享/下载/音源详情/查看歌手/重新解析/不感兴趣）、`05-system-sheet`（系统分享面板预览：你比从前快乐 · 吴宗宪…）；`e-share-sheet`。
- `d_e/deeplink/`（12-20 02:39~02:40）：`01-unknown`（发现页 + 顶部提示“这个链接没有对应页面，已回到发现页”）、`02-notice`、`m8-dl-downloads`（下载 4 首 · 32 MB：晴天·Lucky小爱 11MB、晴天·舟子 9.6MB、晴天·蓝心羽 2.7MB、你比从前快乐 9.0MB）、`m8-dl-favorites`、`m8-dl-player`（深色播放页占位封面）、`m8-dl-recognize`（识曲空闲）、`m8-dl-search-hello`（搜索 hello 结果）、`m8-dl-search-pct`、`m8-dl-settings`（设置：外观/播放/存储/歌单；含下载完成通知）。
- `d_i/`（12-20 12:08~12:24）：`00/01-shortcuts`（快捷指令 App：JZ 音乐 搜索歌曲/听歌识曲/播放我的收藏）；`05-fav-cold`（收藏页 · 深色，1 首，clean）；`06-fav-queue`（播放列表 来自收藏，深色，clean）；`07-recognize-cold`（**顶栏与“识曲/听 12 秒”重叠鬼影**）；`08-search-cold`（搜索 晴天 结果，深色，clean）；`09-foreground-*`、`10-playing-*`（**多张有列表重影/上下屏叠加**）。
- `d_n/`（12-20 12:23~12:49）：下载完成通知场景：`00-default-off`（设置中段，**顶部与上一屏重叠**）、`01-default-off-completed`（下载完成 · 高品 9.0MB）、`02-app-toggle-on`（设置开关开，**重叠**）、`03-foreground-banner`（顶部通知横幅，**重叠**）、`04-tap-downloads`（下载页，clean）、`05-background-notice` / `05b-notification-center`（锁屏/通知中心）、`06-denied-notice`（**重叠**）、`07b-downloads-list`（clean）、`07b-downloads-after-deny`、`07c-denied-playable`、`08*`（重启/系统设置）。
- `d_w/`（Widget）：`00-home`（主屏，含小/中组件）、`01-small`（小号：今日精选·粤语金曲 光辉岁月/海阔天空/喜欢你）、`02-medium`、`03-next-day`、`03b-restored`、`04-tap-cold`（点 Widget 冷启动落发现页）、`05-before-foreground`/`05-tap-foreground`。
- `d_c/`（车载，12-20）：`01-before-bt`、`01-playing-untouched`、`02-disconnected-paused`（蓝牙断开→暂停）、`05-gate-under3`、`bt-connected` 等（天猫精灵蓝牙模拟）。

**模拟器（浅色，12-20 03:37）`simulator/evidence-v3-shots/`**
- `01-launch.png`：最新发现（浅色；☰+发现+月亮；banner 一周日语上新；歌手大全 8269 位；最新单曲；酷我热歌榜；底部 5 Tab）。
- `player-cover.png`：播放页（浅色；白底占位封面；列表循环；`晴天/周杰伦` + 绿爱心；进度 00:12/04:00；循环-上一首-暂停-下一首；底部 `播放列表` `下载`）。
- `player-lyrics.png`：播放页歌词（浅色；歌词/封面切换；逐行；当前行绿；`偏移 0ms / 归零 / 字号·跟随系统`；`来源：演示·逐字`；底部 `播放列表` `下载`）。
- `discover/` 16 张（同 M6 名称；浅色小图 644×1400）：banner/模块顺序/网易歌单详情/B站榜/歌单广场/离线/重试/缓存/深色等。
- `recognize/` 6 张（浅色 644×1400）：`listening`、`result`、`history`、`versions`、`no-match`、`no-permission`。
- `sleep/` 15 张（浅色 644×1400）：`entry`、`sidebar`、`three-layers`、`timer`、`presets`、`download-sheet`、`downloads`、`download-failure`、`source-failure`、`offline`、`mutex`（“正在播放(1) 已暂停 大雨—离线/互斥提示”）、`mini-hidden`、`mini-restored`、`retained`。
- `heartbeat/` 16 张（浅色 644×1400）：见 4.4。
- `system/` 10 张（浅色 644×1400）：`about.png`（**最新关于页浅色**：续签/数据保留/诊断与反馈/导出 CTA/copyright）、`about-export.png`、`artist-search.png`（点未收录歌手→搜索已填“周杰伦”、歌手范围、3 条结果）、`deeplink-*`、`intent-*`、`share-entry`。

### 4.6 v3 证据模式分布（用于挑代表图）

| 屏幕 | 浅色 · 真机 | 浅色 · 模拟器 | 深色 · 真机 |
|---|---|---|---|
| 发现 | —（M5 为占位） | M8 sim 01-launch；M6 sim 01-launch | **M8 pre 02:16**；M6 d17/d18-02 |
| 搜索 | **M5 m5dl-70**（12-14） | — | **M8 d_i-08**；M6 d10-06/07/08；M6 d8-09 |
| 播放页封面 | —（M5 占位封面；M4 过期） | **M8 sim player-cover**（占位封面） | **M7 r2-07-player**（真封面）；`v3-M8/.../deeplink/m8-dl-player.png`（占位） |
| 播放页歌词 | M4/M5 真机（M4 过期；M5 同 M8 布局） | **M8 sim player-lyrics**（演示歌词） | **无** |
| 收藏 | **M5 m5-01/02/03/06** | xc 部分 | **M8 d_i-05**；M6 d18-05 |
| 下载 | **M5 m5dl-08** 等 | xc 多张 | **M8 `m8-dl-downloads`**；`m8-n-07b-downloads-list`；M6 d18-07 |
| 识曲 | —（M5 占位） | **M8 sim recognize/**；M7 sim recognize/ | **M7 r2/r8/r3a/r4/r5/r6a**；M8 d_i-07（鬼影） |
| 助眠 | —（旧版仅深色） | **M8 sim sleep/** | **M7 d_s01/d_s02/d_s04/d_s11** |
| 设置 | **M5 m5set-01~05**（缺 M8 开关） | **xc**（干净；缺 M8 开关） | **M8 `m8-dl-settings`**；M6 d18-01；M7 r8-05 |
| 关于 | —（M8 无浅色真机） | **M8 sim system/about.png**（最新） | **M8 about-01~07** |
| 导入/编辑/自检 | **M5 import/**；xc | xc | xc 少量（批量写回/导入） |
| 详情/榜单/歌手/歌单 | — | M6 sim 小图（644×1400） | **M6 d8/d9/d13/d14/d6/d7/d16** |
| 队列/更多/分享 | — | M8 sim more-menu-dislike | **M8 d_i-06**；share-04/05；M7 r2-08 |
| 开屏/启动 | — | — | —（**全缺**） |

---

## 5 逐屏新旧对照表（代表图 / 缺哪边 / 建议补充）

> 路径均相对仓库根。旧版“真机”= `.tmp_shots/walker-*`（2.4.229，1179×2556）；“取证图”= `evidence/2.4.227/228`（1206×2622）；v3 标注“真机/模拟器”。**“建议补充”只给取证建议，不代表老板裁决。**

| # | 屏幕 / 状态 | 旧版代表图（模式） | v3 代表图（模式） | 缺哪边 / 质量 | 建议补充 |
|---|---|---|---|---|---|
| 1 | **开屏 / 启动瞬间** | 真机：`.tmp_shots/walker-a/a01_t0.png`（2.4.229，白底黑耳机；深色系统“先白后黑”）；预演图：`docs/ios/mockups/splash-frames.png`、`motion-rework.png`（**预演图，非真机**） | **无**（所有 `01-launch.png` 均已是发现页；M8 `pre/m8-pre-01-launch.png` 也是发现页） | **v3 缺**；旧版仅 1 张静态真机瞬间 | v3 补拍冷启动 0–2s（逐帧或录屏）+ 浅/深色启动图；旧版补 2.4.229 浅色启动瞬间 |
| 2 | **发现页（首屏）** | 浅：`2.4.227/shots/02-tab-tab-discover.png`、`2.4.228/01-launch.png`；深：`.tmp_shots/walker-a/a01_t3.png`、`walker-b/h1_discover.png`、`2.4.223/device/01-home.png` | 浅：`v3-M8/simulator/.../01-launch.png`（模拟器）；深：`v3-M8/device/system/pre/m8-pre-01-launch.png`（真机 12-20）；M6 `d17-01-top`（真机 12-16） | 两边有；**v3 浅色仅模拟器**；M6 顶栏旧 | v3 补浅色真机发现页（当前 M8） |
| 2a | 发现·滚动（歌单广场/榜单） | 浅：`2.4.227/03-scroll-tab-discover.png`；深：`walker-c/a03_mid.png`、`walker-a/map1~3.png` | 深：M6 `d17-05~09`；浅：M6 sim `discover/modules-order.png` | 有 | 无 |
| 2b | 发现·加载/失败/离线/缓存 | 旧版未取证（仅 2.4.229 歌手页错误态 `walker-b/f07_swipe.png`） | 浅：M6 sim `offline-failure-rows`、`cached-first-frame`、`netease-hot-retry`、`stale-content`（小图） | **旧版缺**；v3 仅模拟器小图 | 旧版无需补（已冻结）；v3 真机补 1 张离线/失败 |
| 3 | **搜索·空闲/历史** | 深：`walker-a/c01_search.png`（最近搜索 chips）；浅：`2.4.227/04b-suggest.png`（输入态） | 深：`v3-M7/device/heartbeat/h4/a/m7-h4a-04-search-history.png`；M6 `d10-06-search-page`（空） | 有（深）；**v3 浅色无搜索空/历史图** | v3 补浅色搜索空态/历史 |
| 3a | 搜索·结果 | 浅：`2.4.227/05-search-results.png`、`2.4.228/139C0FAB`（综合）、`3C5104CE`（歌手范围）；深：`walker-c/g1_playall.png` | 浅：`v3-M5/device/downloads/g/m5dl-70-search-results.png`（12-14）；深：`v3-M8/device/system/d_i/m8-i-08-search-cold.png`（12-20） | 两边有（浅色 v3 为 M5 时点） | v3 补 M8 浅色搜索真机（若需要） |
| 3b | 搜索·联想/输入中 | 浅：`2.4.228/75F1AF56`（联想“晴”）、`7FA2F34B`（输入 `x`）；深：`walker-a/c02_cand.png`（`qing`）、`walker-a/p0.png` | 深：M6 `d18-10-search-typed`；M6 `d10-07-search-typed`（`love`） | **v3 缺联想面板**（仅输入态） | v3 补搜索联想（输入中） |
| 3c | 搜索·加载骨架 | 浅：`2.4.228/0029577C`（骨架行） | **无** | **v3 缺** | v3 补搜索加载态 |
| 3d | 搜索·无结果 | 浅：`2.4.228/D623D868`、`2.4.227/04-empty-search.png`；深：`v231/e_xy.png` | 深：M6 `d8-09-search-nomatch`（本页搜索） | 有（v3 仅“本页搜索无匹配”，非全局搜索无结果） | v3 补全局搜索无结果 |
| 4 | **播放页·封面（播放/暂停/加载）** | 浅：`2.4.227/06-player.png`、`07-paused.png`、`10-favorited.png`、`20-player-from-mini.png`；`2.4.228/08CB7477`（播放）、`490A5E2E`（暂停）、`1441A094`（加载转圈）；深：`walker-b/d01_player.png`、`d02_paused.png`、`h3_player.png`、`walker-a/b04_playing.png` | 浅：`v3-M8/simulator/.../player-cover.png`（模拟器，占位封面）、`v3-M5/device/downloads/a/m5dl-03-player.png`（真机，占位封面）；深：`v3-M7/device/recognize/r2/m7-r2-07-player.png`（真机，真封面 晴天，12-17） | 两边有；**v3 浅色真机+真封面缺**；M4 `m4-04` **过期**（无爱心/下载/更多）；v3 播放加载态无图 | v3 补浅色真机播放页（带真封面）+ 加载态 |
| 5 | **播放页·歌词** | 浅主题但深底：`2.4.227/08c-lyrics.png`、`2.4.228/E823A236`；深：`walker-b/c6_lyrics.png`（61 行·QQ 官方·0.2s）、`e01c_lyrics.png`（53 行·网易云官方·0.1s，逐字底）、`e05c_scroll/resume.png`（回到当前）、`e07c_cover.png`（封面） | 浅：`v3-M8/simulator/.../player-lyrics.png`（模拟器，演示歌词）、`v3-M4/device/lyrics/m4-05/09/10/11`（真机 12-13，**布局旧**）；深：**无** | **v3 深色歌词缺**；v3 浅色真机最新歌词无（M4 过期/模拟器演示词） | v3 补浅色真机歌词（真实歌词）+ 深色歌词；旧版可补浅色歌词（若认为旧版深底不算浅色） |
| 6 | **收藏（有歌/空/最近播放）** | 浅：`2.4.227/11-favorites-tab.png`（1 首+大卡片）、`12-unfavorited.png`（空）；`2.4.228/742E4B18`（1 首）、`7B95D9D9`（空）；深：`walker-a/a02_fav.png`（254 首+大卡片）、`walker-b/h2_fav.png`、`walker-b/f02_favpage.png`（本页搜索/定位） | 浅：`v3-M5/device/favorites/a/m5-01-favorites-saved.png`（1 首）、`m5-02-favorites-empty.png`（空）、`m5-03-recent.png`（最近播放）；深：`v3-M8/device/system/d_i/m8-i-05-fav-cold.png`（1 首）、M6 `d18-05-favorites-dark`；最近播放：M6 `d10-02-recent-page` | 两边有 | v3 补深色空收藏/深色最近播放页（已有 d18-05 有歌版；空态仅浅色） |
| 6b | 收藏·本页搜索/左滑/长按 | `v231/b_fav`、`c_kb`、`h1_kb`（深，本页搜索键盘）；`walker-b/f07_swipe.png`（实际是歌手错误页） | 未找到 v3 收藏左滑/本页搜索图（v3 搜索入口在收藏页有搜索框，见 `m8-i-05`） | **v3 缺本页搜索/左滑** | v3 补收藏本页搜索与左滑/长按 |
| 7 | **下载（空/进行中/完成/已下载/筛选）** | 浅：`2.4.227/02-tab-tab-downloads.png`、`2.4.228/568612DE`（空）；深：`walker-a/a02_dl.png`（687 首·已显示 80）、`walker-d/k_list.png`（687 首/45h59m/27.32GB）、`k10_filter.png`（周杰伦 78 首筛选）；`ci-simulator` 空态 | 浅：`v3-M5/device/downloads/a/m5dl-08-downloads.png`（1 首）、`m5dl-05`（进行中 45%）、`m5dl-06`（完成）、`m5dl-40`（已下载拦截）、`m5dl-50`（低音质确认）、`m5dl-61`（左滑删除）、`m5dl-71`（长按菜单）；深：`v3-M8/device/system/d_e/deeplink/m8-dl-downloads.png`（4 首）、`m8-n-07b-downloads-list.png` | 两边有；**旧版浅色无“非空下载页”**（旧版非空仅深色 `k_list`）；**v3 深色下载进行中/失败无图** | 旧版可忽略（冻结）；v3 补深色进行中/失败 |
| 7b | 下载·音质弹层/确认 | 旧版仅“本地已有确认” `walker-b/d07_sheet.png`、`d07_sheet3.png`（深）；**旧版音质选择弹层未取证** | 浅：`m5dl-04-panel.png`（标准/高品/无损）、`m5dl-40`、`m5dl-50`；xc `1EB4077B`（批量写回失败） | 旧版缺音质弹层；v3 有 | 旧版补不了（冻结），在 10-old-ui 用代码为准 |
| 8 | **识曲（空闲/聆听/结果/失败/历史/无权限/其他版本）** | 浅：`2.4.227/02-tab-tab-recognize.png`（空闲）；`2.4.228/B704E740`（空闲）；深：`walker-a/a02_rec.png`（空闲+最近识过）、`walker-d/j01.png`（空闲）、`j02_rec.png`（聆听 还能听 9 秒）、`j03_stop.png`（取消）、`j04_menu.png`（12/15/20） | 浅：`v3-M8/simulator/.../recognize/{listening,result,history,versions,no-match,no-permission}.png`（模拟器）；深：`v3-M7/device/recognize/r2/{01-idle,02-listening,05-result,10-others}.png`、`r8-06`（含第一次用）、`r3a-06-no-match`、`r4-02b-no-permission`、`r6a-07-history` | **旧版缺 结果/失败/无权限/历史页真机**（仅 mockup `04-recognize.png` 预演图）；v3 齐全（浅色仅模拟器） | 旧版结果页只能引用预演图并标注；v3 补浅色真机识曲结果 |
| 9 | **助眠** | 深：`walker-d/m01b.png`（搭配组合+分类+环境音网格+音量条）、`m_page2/m02/m03/m04.png`（当时点击无响应）；侧栏 `walker-d/m_sidebar.png`、`2.4.227/18-sidebar.png`；**无浅色** | 浅：`v3-M8/simulator/.../sleep/{entry,three-layers,timer,presets,download-sheet,offline,mutex,mini-hidden}.png`（模拟器）；深：`v3-M7/device/sleep/d_s01-03-sleep-page.png`、`d_s02-05-three-layers.png`、`d_s02-06-sheet.png`、`d_s04-07-fading.png`、`d_s04-08-retained.png`、`d_s11` | 两边有；**旧版仅深色、无定时/预设/下载/离线/互斥**；v3 浅色仅模拟器 | v3 补浅色真机助眠；旧版缺口在 10-old-ui 用代码说明 |
| 10 | **设置（顶/中/底/外观三态/子页）** | 浅：`2.4.227/13-settings.png`、`14-dark.png`、`15-light.png`、`15-system.png`、`15b-toggle.png`；`2.4.228/096609AE`、`1D9D677D`、`53A40ABB`、`91ECFB04`（深色）；深：`walker-d/l01_s1~s5.png`（全页）、`l02_light/dark/follow.png`、`r1_root.png`、`s_store.png` | 浅：`v3-M5/device/settings/a/m5set-01~05.png`、`xc/0D5332F5`（顶/中/底）、`m5set-10~13`（外观三态）；深：`v3-M8/device/system/d_e/deeplink/m8-dl-settings.png`、M6 `d18-01-settings-dark`、M8 `d_n-02-app-toggle-on.png`（含下载完成通知）、M7 `r8-05`、`h4a-02`（心动模式） | 两边有；**v3 浅色设置早于 M8（缺下载完成通知）**；旧版浅色设置缺“心动/歌词/播放缓存/识曲/下载/数据/关于”中段（`2.4.227/03-scroll-tab-settings` 有中段） | v3 补 M8 浅色设置真机（含新开关） |
| 11 | **关于** | 深：`.tmp_shots/walker-d/l01_p4.png`（2.4.229 设置页底部一段：应用/版本/声明）；**旧版无独立页** | 深：`v3-M8/device/system/d_e/about/m8-about-01~07.png`（独立页，12-20）；浅：`v3-M8/simulator/.../system/about.png`（12-20 最新浅色）；xc `F73D3626`（M5 浅色**旧版式**） | 两边有；**v3 浅色真机最新关于缺**；M5 关于过期 | v3 补 M8 浅色真机关于（可选） |
| 12 | **详情/榜单（歌手大全/歌手详情/酷我榜/网易榜/B站榜/二创/期数/歌单广场/歌单详情/最新单曲/最近播放）** | 浅：`2.4.228/2B21D90E`（网易热歌榜）、`2.4.227/03-scroll-tab-discover.png`（歌单广场）、`ci-simulator` 歌单详情/最新单曲；深：`walker-a/b02_artists2.png`（歌手大全）、`b03_artist2.png`（歌手详情）、`walker-c/sq_hot/sq_new/i2_sq/i3_new.png`（歌单广场）、`i5_19.png`/`home0.png`/`l0_clear.png`（歌单详情） | 深：`v3-M6/.../d8-01`（歌单广场）、`d8-04`（歌单详情）、`d13a-02`（网易热歌榜）、`d9-01/08`（歌手大全/详情）、`d14a-01/02/03`（B站榜/二创/期数）、`d6-05`（酷我热歌榜）、`d7-05`（最新单曲）、`d10-02`（最近播放）、`d16-03`（banner 网易歌单）；浅：M6 sim `square-netease-source`、`netease-hot-search`、`bilibili-period-185`、`banner-netease-detail`（小图） | 两边有；**旧版缺酷我/B站榜详情**（B站仅 `.tmp_shots/mtc` 过程图）、**旧版浅色无歌手大全/详情**、**v3 浅色仅模拟器小图** | v3 补浅色真机详情页；旧版 B 站榜如需可用 mtc 过程图但需标注 |
| 13 | **我的歌单 / 导入** | **无截图**（旧版有 `ImportPlaylistView`、设置“歌单”段、发现页“我的歌单”模块；`2.4.227/13-settings.png` 仅露出“歌单”标题） | 浅：`v3-M5/device/import/a/{01-menu,02-sheet,03-folder-list,05-report}.png`、`b`、`c2/{c20-imported,c21-menu}`；xc 同页面 | **旧版全缺**；v3 齐全（浅色真机） | 旧版已冻结，只能以代码+**预演图/原型 v1 07** 作设计参考（须标注非旧版真机） |
| 14 | **编辑歌曲 / 批量写回 / 对齐 / 自检 / 去重** | **无截图**（旧版有 `SongMetadataEditor`、`StorageAuditSheet`、`DownloadLocationView`） | 浅：`v3-M5/device/import/c/{60-editor,61-edited-and-locked,64-alignment-panel,65-after-rematch}`、`e/{41-context-menu,42-editor,43-writeback-report}`、`f/`（WAV）、`g/a0~a5`（批量）、`h/b0~b1`（去重）、`i/80~84`（存储自检）；xc `17589616`（导入）、`1EB4077B`（批量写回失败）、`4A982AF5`（存储自检）、`F73D…`（关于，见上） | **旧版全缺**；v3 齐全 | 旧版以代码为准；v3 补深色编辑页（现多为浅色）可选 |
| 15 | **弹层：队列 / 音源 / 更多 / 播放模式 / 下载 / 保存位置 / 分享** | 队列：`2.4.227/08b-queue.png`（浅 45 首）、`2.4.228/A6A1A8D4`（浅 43 首）、`walker-b/d10_queue.png`（深 252 首）；音源：`walker-b/d09_panel4.png`（深，音源详情）；更多/模式：`walker-b/d12_menu.png`（深，播放模式 4 项+音源/播放列表/下载/分享）；下载确认：`walker-b/d07_sheet3.png`；保存位置：仅设置行 `walker-d/l01_p3.png`；分享：无（L05 SKIP） | 队列：`v3-M8/device/system/d_i/m8-i-06-fav-queue.png`（深）、`v3-M7/recognize/r2/m7-r2-08-queue-primary.png`（深）、`v3-M8/simulator/.../heartbeat/queue-upcoming.png`（浅）；更多：`m8-share-04-more-menu.png`（深）；分享：`m8-share-05-system-sheet.png`（深）；下载：`m5dl-04-panel.png`（浅）；保存位置：`m5set-d06-save-location-sheet.png`（深）、xc `C1F97411`（浅）；**音源详情：v3 无独立截图**（仅更多菜单入口） | 两边有（队列/更多/下载）；**音源详情 v3 缺**；**旧版没分享面板**；**旧版浅色弹层示例少** | v3 补音源详情页截图；旧版缺的弹层以代码为准 |
| 16 | **侧栏 / 助眠入口** | 浅：`2.4.227/18-sidebar.png`、`18b-sidebar-closed.png`；`2.4.228/B4EB300B`；深：`walker-a/a03_open.png`、`walker-d/m_sidebar.png` | 深：`v3-M7/device/sleep/d_s01-02-sidebar.png`；浅：`v3-M8/simulator/.../sleep/sidebar.png` | 两边有 | 无 |
| 17 | **迷你条** | 浅：`2.4.227/19-mini-player.png`（搜索结果+迷你条）、`09-player-closed.png`；`2.4.228/139C0FAB`；深：`walker-b/d13_mini.png`（封面+歌名+歌手+爱心+上一首+播放/暂停+下一首） | 浅：`v3-M5/device/favorites/a/m5-04-playing.png`、`m5-05-mini-favorited.png`、`m5dl-09-local-playing.png`；深：`v3-M6/.../d18-05-favorites-dark.png`、`v3-M7/.../r2-06-mini.png`、`v3-M8/.../m8-i-05-fav-cold.png`、M8 `d_s02` 等；隐藏/恢复：M8 sim `sleep/mini-hidden.png`、`mini-restored.png` | 两边有；**结构差异肉眼可见**：旧版迷你条 3 控件（上一首/播放暂停/下一首）+ 封面；v3 是 爱心/暂停/下一首（无上一首），且封面在占位时用音符图标 | 交由老板评判是否对齐（20-v3/10-old 详述） |
| 18 | **播放诊断 / 导出诊断** | 深：`walker-d/l04_diag2.png`（26 条；记录数/上次启动/歌单详情接口/复制全部/清空/最近记录） | 深：`v3-M5/device/settings/f1/m5set-f01-diagnostics.png`（2 条 + 结构化 JSON 片段）；浅：xc `4764E8AC`（空态）；M8 导出：`d_e/about/05-feedback`、`m8-export-01/02`、`m8-e-files-01/02` | 两边有；旧版浅色诊断无图 | 无 |
| 19 | **空/加载/失败/错误态** | 空：下载/收藏/搜索无结果（见上）；加载：搜索骨架 `0029577C`、播放加载 `1441A094`；错误：`walker-b/f07_swipe.png`（歌手页“歌手的歌暂时取不到 / 重试”） | 空：`m5-02`（收藏）、`m6-d10-04`（最近播放）、`m6-d8-09`（搜索无匹配）、`m5dl-40/50`；加载/离线/重试：M6 sim `offline-failure-rows`、`cached-first-frame`、`netease-hot-retry`、`stale-content`（浅色小图）；失败：xc `1EB4077B`（批量写回失败）；识曲无匹配/无权限；助眠离线/源失败 | 旧版“错误态”只有 1 张；v3 失败/离线多为模拟器小图 | v3 补深色真机离线/失败 1–2 张 |
| 20 | **iPad / 横屏** | 旧版无（仅 2.4.229 竖屏；`docs/design/2026-12-12-原型/shots/17~20-ipad-*.png` 是原型 v1） | 无（M8-S2 未开始；`S1-EVIDENCE-INDEX` 记录 iPad 未开始） | **两边都缺**（不在本子任务范围） | 待 M8-S2 设计/实现后补 |

---

## 6 对照图（`docs/dev/ui-align-research/shots/`）

四张图均为 Pillow 生成（脚本在临时目录，未入库；只缩放/并排/标注，未裁切/未改截图）。每格下方标了来源路径；旧版/新版本与模式在格上方标签。**带「无截图」的灰色占位框 = 该版本没有可用真实截图，不代表功能不存在。**

### 6.1 核心 8 屏 · 浅色组

![核心8屏浅色组](shots/compare-01-light-core.png)

- 文件：`docs/dev/ui-align-research/shots/compare-01-light-core.png`（2506×1866）。
- 配对（旧版 → v3）：
  1. 发现：`evidence/2.4.227/shots/02-tab-tab-discover.png` → `evidence/v3-M8/simulator/evidence-v3-shots/01-launch.png`（v3 为**模拟器**浅色）
  2. 搜索·结果：`evidence/2.4.227/shots/05-search-results.png` → `evidence/v3-M5/device/downloads/g/m5dl-70-search-results.png`（M5 真机浅色）
  3. 播放页·封面：`evidence/2.4.227/shots/06-player.png`（**旧版浅色主题下播放页仍为封面深色底**） → `evidence/v3-M8/simulator/evidence-v3-shots/player-cover.png`（模拟器；占位封面）
  4. 播放页·歌词：`evidence/2.4.227/shots/08c-lyrics.png`（**旧版歌词页深色底**） → `evidence/v3-M8/simulator/evidence-v3-shots/player-lyrics.png`（模拟器；演示歌词）
  5. 收藏：`evidence/2.4.227/shots/11-favorites-tab.png` → `evidence/v3-M5/device/favorites/a/m5-01-favorites-saved.png`
  6. 下载：`evidence/2.4.227/shots/02-tab-tab-downloads.png`（旧版浅色仅空态） → `evidence/v3-M5/device/downloads/a/m5dl-08-downloads.png`
  7. 识曲：`evidence/2.4.227/shots/02-tab-tab-recognize.png`（空闲） → `evidence/v3-M8/simulator/evidence-v3-shots/recognize/listening.png`（**状态不同**：v3 浅色空闲态无图，用聆听态）
  8. 设置：`evidence/2.4.227/shots/13-settings.png` → `evidence/v3-M5/device/settings/a/m5set-01-settings-top.png`（M5 时点，缺 M8 新开关）
- 读图注意：① 旧版 2.4.227 是**取证图**（1206×2622），非 iPhone 15 真机；② 旧版播放页/歌词页不随浅色变白（封面取色深底），v3 浅色是浅底；③ v3 三张浅色是模拟器（占位封面/演示歌词/模拟数据），已在标签注明。

### 6.2 核心 8 屏 · 深色组

![核心8屏深色组](shots/compare-02-dark-core.png)

- 文件：`docs/dev/ui-align-research/shots/compare-02-dark-core.png`（2506×1866）。
- 配对（旧版 2.4.229 真机 12-12 → v3 真机 12-17~12-20）：
  1. 发现：`.tmp_shots/walker-a/a01_t3.png` → `evidence/v3-M8/device/system/pre/m8-pre-01-launch.png`
  2. 搜索·结果：`.tmp_shots/walker-c/g1_playall.png` → `evidence/v3-M8/device/system/d_i/m8-i-08-search-cold.png`
  3. 播放页·封面：`.tmp_shots/walker-b/d01_player.png` → `evidence/v3-M7/device/recognize/r2/m7-r2-07-player.png`
  4. 收藏：`.tmp_shots/walker-a/a02_fav.png` → `evidence/v3-M8/device/system/d_i/m8-i-05-fav-cold.png`
  5. 下载：`.tmp_shots/walker-d/k_list.png` → `evidence/v3-M8/device/system/d_e/deeplink/m8-dl-downloads.png`
  6. 识曲：`.tmp_shots/walker-d/j02_rec.png`（聆听） → `evidence/v3-M7/device/recognize/r2/m7-r2-02-listening.png`（聆听）
  7. 助眠：`.tmp_shots/walker-d/m01b.png`（当时点击无响应） → `evidence/v3-M7/device/sleep/d_s02/m7-ds02-05-three-layers.png`
  8. 设置：`.tmp_shots/walker-d/r1_root.png` → `evidence/v3-M8/device/system/d_e/deeplink/m8-dl-settings.png`
- 读图注意：旧版深色强调色朱砂/红；v3 深色强调色也是朱砂（`AppearancePolicies.swift` dark accent `1.0/0.541/0.463`），浅色才是青绿（`0.20/0.55/0.48`）；两边底栏图标/选中态不同（旧版选中是红色胶囊底+图标，v3 是图标+文字着色）。

### 6.3 详情页与弹层

![详情页与弹层](shots/compare-03-details-sheets.png)

- 文件：`docs/dev/ui-align-research/shots/compare-03-details-sheets.png`（1950×1906）。
- 配对：
  1. 歌单广场：`evidence/2.4.227/shots/03-scroll-tab-discover.png`（浅，发现页滚动） → `evidence/v3-M6/device/discover/d8/m6-d8-01-square-hot.png`（深）
  2. 歌单详情：`.tmp_shots/walker-c/i5_19.png`（深） → `evidence/v3-M6/device/discover/d8/m6-d8-04-playlist-detail.png`（深）
  3. 网易热歌榜：`evidence/2.4.228/shots/2B21D90E-4656-4818-B577-F8EABAB4757C.png`（浅） → `evidence/v3-M6/device/discover/d13a/m6-d13a-02-page.png`（深）
  4. 歌手详情：`.tmp_shots/walker-a/b03_artist2.png`（深） → `evidence/v3-M6/device/discover/d9/m6-d9-08-artist-page.png`（深）
  5. 队列弹层：`.tmp_shots/walker-b/d10_queue.png`（深） → `evidence/v3-M8/device/system/d_i/m8-i-06-fav-queue.png`（深）
  6. 更多/播放模式菜单：`.tmp_shots/walker-b/d12_menu.png`（深，播放模式 4 项+音源/播放列表/下载/分享） → `evidence/v3-M8/device/system/d_e/share/m8-share-04-more-menu.png`（深，分享/下载/音源详情/查看歌手/重新解析/不感兴趣）
- 读图注意：浅/深模式以标签为准（v3 真机 M6/M7/M8 均为深色系统）；“歌单广场”旧版是发现页内截取（非独立页）；“更多菜单”两边条目不同，属结构差异。

### 6.4 导入 / 编辑 / 关于 / 开屏（含缺口）

![导入编辑关于开屏](shots/compare-04-import-about-launch.png)

- 文件：`docs/dev/ui-align-research/shots/compare-04-import-about-launch.png`（2586×1054）。
- 配对：
  1. 导入歌单：**旧版无截图**（占位框：旧版代码有入口 `SettingsView` 歌单段 / `ImportPlaylistView`，2.4.223~2.4.231 取证未覆盖） → `evidence/v3-M5/device/import/a/m5imp-02-sheet.png`（浅）
  2. 编辑歌曲信息：**旧版无截图**（占位框：旧版代码有 `SongMetadataEditor`） → `evidence/v3-M5/device/import/c/m5imp-60-editor.png`（浅）
  3. 关于：`.tmp_shots/walker-d/l01_p4.png`（2.4.229 深色，设置页内一段） → `evidence/v3-M8/device/system/d_e/about/m8-about-01-top.png`（M8 真机深色，独立关于页）
  4. 开屏：`.tmp_shots/walker-a/a01_t0.png`（2.4.229 真机启动瞬间，白底黑耳机） → **v3 无截图**（占位框）
- 读图注意：旧版缺的页面**没有用旧 mockup 或原型 v1 冒充**（旧 mockup 也没有导入/编辑/独立关于页）；原型 v1 的 `07-downloads`、`09-metadata-editor`、`13-about` 只在 §3.8 和 30-spec-conflicts 中作为设计参考，**非旧版真机、非 v3**。旧版“关于”是设置页内一段（`l01_p4` 上半是下载/数据组，下半“关于：应用 JZ 音乐 / 版本 2.4.229 (407) / 声明”），不是独立页面。

---

## 7 录屏清单（可用作动态/动效证据）

> 全部为 mp4/mov；`.tmp_video*` 临时目录（本次未发现）已忽略。未逐帧看内容；按文件名/日期/所在证据目录归类。

### 7.1 旧版（12-11~12-12，v2.4.223~2.4.232）

| 路径 | 大小 | 说明 |
|---|---|---|
| `evidence/2.4.223/shots/05-ci-record.mp4` | 3.5 MB | 2.4.223 CI 录屏 |
| `evidence/2.4.224/shots/03-record.mp4` | 1.2 MB | 2.4.224 |
| `evidence/2.4.225/shots/03-record.mp4` | 0.7 MB | 2.4.225 |
| `evidence/2.4.226/shots/03-record.mp4` | 1.1 MB | 2.4.226 |
| `evidence/2.4.227/shots/03-record.mp4` | 1.2 MB | 2.4.227 |
| `evidence/2.4.228/shots/03-record.mp4` | 1.0 MB | 2.4.228 |
| `evidence/ci-simulator/latest/03-record.mp4` | 1.7 MB | 旧版 2.4.232 模拟器录屏 |
| `.tmp_shots/a01_coldstart.mp4` | 1.1 MB | 2.4.230/231 真机冷启动（12-12 15:56） |
| `.tmp_shots/a02_tabs.mp4` | 2.0 MB | 真机 5 Tab 切换 |
| `.tmp_shots/c13_clip.mp4` | 0.3 MB | 收藏本页搜索/键盘（2.4.231 前后） |
| `.tmp_shots/d01_player.mp4` | 1.0 MB | 真机播放页 |
| `.tmp_shots/d20_fastshuffle.mp4` | 0.7 MB | 真机快速随机/切歌 |
| `.tmp_shots/walker-c/g05_random.mp4`、`g05c.mp4`、`g05rec.mp4` | 1.0/0.5/0.7 MB | 2.4.229 真机：歌单广场→详情→随机（不含有效随机点击，notes 已说明） |
| `.tmp_shots/v230/v1_typing.mp4`、`v2_typing.mp4`、`v5_typing.mp4`、`v9_clip.mp4` | 1.1/1.1/0.6/0.4 MB | 2.4.230 收藏本页搜索/键盘输入 |
| `.tmp_shots/v231/c13_focus.mp4`、`c13_full.mp4`、`c13_run2.mp4` | 0.2/0.8/0.6 MB | 2.4.231 收藏本页搜索焦点/键盘 |
| `tools/notify/inbox/12-12_115635_3988743773.mov.mov` | 45.7 MB | 老板群录屏（12-12 11:56，182s，540×1168）；`evidence/2.4.228/device/recording-analysis.md` 逐段分析（播放页转圈/榜单/封面不一致）；**旧版真实反馈录屏** |
| `tools/notify/inbox/12-12_134141_…mov`、`12-12_214906_…mov` | 46.7 / 64.1 MB | 12-12 后续群反馈录屏（旧版） |
| `tools/notify/inbox/12-09~12-11_*.mov` | 2~43 MB | 旧版反馈录屏（12-10 多条、12-11 三条），未逐条识别 |

### 7.2 v3（12-14~12-19，M5~M7；M4/M8 无录屏）

| 路径 | 大小 | 说明 |
|---|---|---|
| `evidence/v3-M5/device/downloads/offline-playback/recording.mov` | 2.9 MB | M5 离线播放（下载页/播放） |
| `evidence/v3-M6/device/discover/d3/m6-d3-launch.mp4` | 0.6 MB | M6 冷启动/发现 |
| `evidence/v3-M6/device/discover/manual/D1.mp4` | 7.2 MB | M6 发现页手动走查 |
| `…/manual/D3B.mp4`、`D4B.mp4`、`D5-offline.mp4` | 8.8 / 7.7 / 10.4 MB | 发现/刷新/离线 |
| `…/manual/D15A.mov`~`D15D.mov` | 9.6 / 13.6 / 19.2 / 10.4 MB | 12-16 发现页（banner/滚动/操作） |
| `evidence/v3-M7/device/recognize/manual/R3C.mov`、`R4.mov` | 10.0 / 5.6 MB | 识曲无匹配/无权限（`recognize-099da8fb/manual/` 另有 12-16 版本 11.7/5.3 MB） |
| `evidence/v3-M7/device/heartbeat/manual/H6.mov` | 14.7 MB | 心动模式；另 `h6-attempt1-download-continued/H6.mov` 17.8 MB、`h6-attempt3-…/H6.mov` 33.8 MB |
| `evidence/v3-M7/device/sleep/manual/DS02.mov`、`DS04.mov`、`DS08.mov`、`DS10.mov` | 35.2 / 54.5 / 6.2 / 79.1 MB | 助眠（12-19）：混音/定时淡出/保留/重开 |
| `tools/notify/inbox/12-14~12-19_*.mov` / `*.mp4` | 2~79 MB | 老板群 v3 反馈录屏（12-14 起；12-15 多条、12-16 多条、12-17 2 条、12-18 2 条、12-19 4 条；与 v3-M6/M7 的 manual 录屏多对应），未逐条识别 |

---

## 8 已知缺口与质量问题

### 8.1 旧版缺截图（v3 有）

| 屏幕/状态 | 旧版现状 | 可替代参考 | 备注 |
|---|---|---|---|
| 导入歌单、我的歌单、导入后歌单详情 | **无真机/取证图** | 旧版代码 `ImportPlaylistView`/`MyPlaylistViews.swift`；原型 v1 `07-downloads`（**非旧版**） | 2.4.229 walker-c G10：本机未导入过歌单，无法进入 |
| 编辑歌曲信息、批量写回、对齐检查、去重、存储自检 | **无图** | 旧版代码 `SongMetadataEditor.swift`、`StorageAuditSheet.swift`；原型 v1 `09-metadata-editor`（**非旧版**） | walker-d K09 因安全红线未执行 |
| 保存位置选择页 | 仅设置行 `walker-d/l01_p3.png`（含路径） | — | K14 未点开选择器 |
| 下载音质弹层（标准/高品/无损） | **无图**（只有“本地已有确认” `d07_sheet3`） | 旧版 `DownloadSheet.swift` 代码 | walker-b D07 因已有下载弹的是确认 |
| 下载进行中/失败/耗时 | **无图**（旧版下载页仅空态/已完成） | — | 安全红线不制造下载 |
| 识曲结果/其他版本/失败/无权限/历史页 | **无真机图**（仅空闲/聆听/取消/菜单） | 旧版 mockup `docs/ios/mockups/04-recognize.png`（**预演图，非真机**） | J05/J06 现场无可控音源 |
| 助眠：定时面板、混音弹层、预设、下载/离线、互斥 | **无图**（仅主页面 2.4.229 深色） | 旧版 `SleepView.swift` 代码 | M02–M04 当时点击无响应 |
| 旧版浅色：助眠、识曲结果、非空下载页、弹层、关于（无独立页） | **无图** | — | 旧版浅色取证集中在 2.4.227/228（下载 0 首） |
| 分享面板、导出收藏分享 | 无（L05 SKIP） | — | 旧版 `导出收藏数据` 会拉系统分享 |
| 播放诊断浅色 | 无（仅深色 `l04_diag2`） | — | 2.4.227 `03-scroll-tab-settings` 有入口 |
| 酷我热歌榜/B站榜详情（旧版） | **无独立截图**（发现页有模块；B站有 12-12 MTC 过程图 `.tmp_shots/mtc/SCAN_B2*`，未逐张） | 旧版 `BiliChartView.swift`/`ChartSongsView.swift` | 2.4.229 发现页三榜曾整块缺失 |

### 8.2 v3 缺截图（旧版有）

| 屏幕/状态 | v3 现状 | 说明 |
|---|---|---|
| **开屏/启动瞬间（任何模式）** | **完全无图** | 所有 `01-launch` 已是发现页；`m8-pre-01-launch` 同为发现页。M8-S1 的 pre 场景只抓启动后首屏 |
| **深色歌词页** | 无 | M7 r8/r2、M6 d18、M8 d_i 均未抓歌词；M4/M5 真机歌词是浅色 |
| **浅色真机发现页（当前 M8）** | 无 | 仅模拟器 `v3-M8/sim/01-launch.png`；M6 真机全深色 |
| **浅色真机识曲（当前）** | 无 | 模拟器有 `recognize/*`（644×1400）；M5 是占位；`m7-r8-04-recognize-light` 实为深色 |
| **浅色真机助眠** | 无 | 模拟器有 `sleep/*`（644×1400）；M7 真机全深色 |
| **浅色真机播放页（真封面）** | 无 | 浅色播放页只有 M5（占位封面）与 M8 模拟器（占位封面）；真封面在 M7 深色 `r2-07` |
| **浅色真机最新关于页** | 无 | 模拟器 `system/about.png` 是最新浅色；xc `F73D3626` 为 M5 旧版式 |
| **浅色真机 M8 设置（含下载完成通知）** | 无 | M5 设置浅色缺新开关；M8 真机全深色 |
| **浅色真机最新搜索（M8）** | 无（M5 `m5dl-70` 浅色可用） | M6/M8 搜索真机全深色 |
| **搜索联想 / 搜索骨架** | 无 | 仅有输入中（M6 d18-10、d10-07） |
| **音源详情页** | 无独立图 | 仅在 `m8-share-04-more-menu` 见入口；`m5dl-12-source` 是“更多”面板（文件名 source 易误会） |
| **播放页加载/缓冲态** | 无 | 旧版有 `1441A094` |
| **下载进行中（深色）/失败（深色）** | 无 | 进行中仅浅色 `m5dl-05` / xc；失败仅 xc 批量写回失败 |
| **iPad / 横屏** | 无 | M8-S2 未开始；不属本子任务 |
| **分享面板之外的系统面（通知中心/锁屏）** | 有（`d_n/m8-n-05b-notification-center.png`、`05-background-notice` 6MB） | 真实可用，但超大文件（6–7.8MB） |

### 8.3 过期截图（与当前 UI/当前版本不一致）

| 证据 | 何时 | 过期点 | 处理建议 |
|---|---|---|---|
| `evidence/v3-M4/device/lyrics/*`（20 张） | 12-13 | 发现页占位；播放页无爱心/下载/`…` 更多、底部无“下载”按钮；搜索页顶栏 `< 发现`（M5+ 为居中“搜索”）；歌词页底部仅“播放列表” | 只用于歌词功能/逐字/seek 证据；**UI 对照不要用 M4 播放页/搜索页**（本文件对照图已改用 M5/M7/M8） |
| `evidence/v3-M5/**` 的 `m5-00-launch`、`m5set-16/17/18/19` 等 | 12-14~15 | 发现=“发现页 M6 实现”占位；识曲=“M0 骨架”占位 | 只用作收藏/下载/导入/设置/关于（旧版式）证据；发现/识曲不要用 M5 |
| `evidence/v3-M5/simulator/.../xc/F73D3626`（关于） | 12-15 | M5 关于页只有 3 条保留规则+诊断记录+导出；M8 关于页扩为 4 组+导出 CTA+copyright | 浅色“关于”参考可看，但**当前结构以 M8 `m8-about-01~07` / sim `about.png` 为准** |
| `evidence/v3-M5/device/settings/a/m5set-01~05` | 12-15 | 缺 M8 新增“下载完成通知”开关（在设置·下载组） | 浅色设置对照可用，标注“M5 时点”；最新开关看 M8 `m8-dl-settings` / `d_n-02` |
| `evidence/v3-M6/**` 发现页 | 12-15~16 | M6 发现顶栏只有“发现”（无 ☰、无右上月亮）；M8 顶栏为 `☰ + 发现 + 月亮` | 模块/卡片结构仍可参考；顶栏以 M8 `m8-pre-01-launch` / sim `01-launch` 为准 |
| `evidence/v3-M7/device/recognize/r8/m7-r8-04-recognize-light.png` | 12-17 | 文件名叫 light，**实际是深色**（系统仍深色） | 不要当浅色证据；浅色用 M8 sim `recognize/*` |
| `evidence/2.4.228/shots/01-launch.png`、`2.4.227/01-launch.png`、`v3-M8/sim/01-launch.png`、`m8-pre-01-launch.png`、`v231/a_launch.png` | — | **均不是开屏**（都是已进入的发现页） | 开屏证据只有 `walker-a/a01_t0.png`（旧版静态瞬间）；v3 无 |
| `docs/images/screens/ios-*.jpg` | 更早版本 | 6 Tab 旧一代 UI，与 2.4.227+ 的 5 Tab 不同代 | 不作为旧版基准；若要旧版基准用 2.4.227/228 + walker |
| `docs/ios/mockups/01~05` | 设计期预演 | 与最终旧版不同（Tab 名 资料库/搜索、发现模块 编辑精选/猜你喜欢、播放页无 4 操作等） | 只作设计意图/动效参考，**必须标“预演图，非真机”** |
| `evidence/v3-M8/device/system/d_i/*`、`d_n/*` 部分 | 12-20 | 转场鬼影/上下屏叠加：`m8-i-07-recognize-cold`（顶栏重叠）、`m8-i-09-foreground-search`、`m8-i-10-playing-search`（列表重影）、`m8-i-10-playing-fav`（轻）、`m8-n-00-default-off`、`m8-n-02-app-toggle-on`、`m8-n-03-foreground-banner`、`m8-n-06-denied-notice` | 不选作代表图；同屏干净图见 `m8-i-08`、`m8-i-05`、`m8-dl-downloads`、`m8-n-07b-downloads-list` |
| `evidence/v3-M5` 多张设置/导入/编辑图 | 12-14~15 | 带**自动化白色触点/圆标**（如 `m5set-02/03/04`、`m5set-d02/d03/d06`、`m5imp-60/61` 底部白点），不是 App UI | 可作证据；做“美观对照”优先用 `xc` 干净模拟器图或 `m5set-01`（无明显触点） |
| `evidence/v3-M7` 多张（r2/r8/sleep） | 12-17~19 | 状态栏有**红色录屏指示点**（正常，仅说明在录屏） | 不影响界面；对照图可用 |
| `.tmp_shots/v231/s0_current.png` | 12-12 | 是 **App Store 已签名列表**，不是 App 界面 | 不要当 UI 证据 |

### 8.4 拍屏质量差 / 尺寸不足

1. **M8 真机 `d_i/`、`d_n/` 的转场鬼影**（见上表）：原因是截图落在页面转场/滚动动画中；同屏有干净图时改用干净图（本文件已用 `m8-i-05/06/08`、`m8-dl-downloads`、`m8-dl-settings`、`m8-n-07b-downloads-list`）。
2. **M6 模拟器小图 644×1400**：`evidence/v3-M6/simulator/evidence-v3-shots/**`、`v3-M7/simulator`、`v3-M8/simulator` 的 `discover/recognize/sleep/heartbeat/system` 多数是 644×1400（非 Retina 全尺寸）；放大做对照会糊，**只适合做浅色“有无/布局”参考**，不适合像素级比对。M8 sim 的 `01-launch`、`player-cover`、`player-lyrics` 是 1206×2622（清晰）。
3. **旧版 2.4.227/228 是 1206×2622 取证图**，与 walker 真机 1179×2556 尺寸/安全区略有差异；做“像素对齐”应以真机为准。
4. **旧版 2.4.229 walker 为深色系统**：浅色旧版仅 2.4.227/228 与 2.4.223~226 的发现页；**旧版浅色没有收藏/下载非空/播放页/歌词/识曲结果/助眠**（2.4.227 收藏=1 首、下载=空）。
5. **`evidence/v3-M8/device/system/d_n/m8-n-05-background-notice.png`（6.1MB）与 `05b-notification-center.png`（7.8MB）** 体积远大于普通截图（可能为锁屏高分辨率或长图），打开慢；引用前先确认尺寸。
6. **`.tmp_shots` 是临时目录**：walker-a/b/c/d、v230、v231、mtc 都在其中，不在 `evidence/` 版本管理内；若被清理，旧版真机图会丢——建议 lead 在汇总前把要用的图复制进 `evidence/` 或本轮 `shots/`（本轮约束只允许写 `shots/`，未复制原图）。

### 8.5 命名/归属易错点（给 lead 与其它子任务）

- `evidence/ci-simulator/latest` = **旧版 2.4.232 模拟器**（12-12），不是 v3；`01-launch`/`02-home` 也是旧版发现页。
- `evidence/v3-M8/simulator/evidence-v3-shots/01-launch.png`、`evidence/v3-M7/simulator/.../01-launch.png`、`v3-M6/.../01-launch.png`、`v3-M5/.../01-launch.png`、`v3-M4/.../01-launch.png` 全部是**发现页**（或发现占位），不是开屏。
- `v3-M4/device/lyrics/m4-00-discover.png` 是“发现页 M6 实现”占位，不是发现页截图。
- `v3-M7/.../m7-r8-04-recognize-light.png` 实为深色。
- `v3-M5/.../m5dl-12-source.png` 是播放页“更多”面板（源按钮），不是音源详情页。
- `.tmp_shots/mtc/M5_FAV*`（12-14）是 **v3 M5** 过程图，不是旧版。
- `docs/images/screens/ios-*.jpg` 是更早一代 6 Tab 旧 UI，不是 2.4.227+ 的旧版基准。
- `walkers` 笔记里的截图目录是 `.tmp_shots/walker-*`，不在 `evidence/2.4.229-device/`（那里只有 4 个 md）。

---

## 9 给 lead 的合并建议（只建议）

1. **视觉基准**：旧版用 `2.4.227/228`（浅色）+ `walker-a/b/c/d`（2.4.229 深色真机）+ `ci-simulator/latest`（2.4.232 模拟器补充）；v3 用 M8（12-20）最新图，M5 只用于收藏/下载/导入/设置主体，M4 只用于歌词能力，M6 用于详情/榜单（顶栏注明以 M8 为准）。
2. **对照图**直接嵌入最终 `v3-UI-ALIGN-INVENTORY.md`（相对路径 `docs/dev/ui-align-research/shots/compare-*.png`）。
3. **需要补拍的最小集合**（若老板要逐屏“按原版对齐”评审）：① v3 开屏 0–2s 浅/深；② v3 深色歌词页；③ v3 浅色真机发现/识曲/助眠/播放页真封面/最新关于/设置；④ v3 音源详情页；⑤ v3 全局搜索联想/骨架/无结果；⑥ 旧版（若允许重装旧包）导入歌单、编辑歌曲、助眠定时、识曲结果——否则旧版这些页只能以代码+预演图说明。
4. **不要**把 `docs/images/screens/ios-*.jpg`、`docs/ios/mockups/01~05`、原型 v1 当成旧版真机；若要引用预演图，统一加“预演图，非真机”。

---

## 10 引用过的关键文件

**旧版**
- `evidence/2.4.223/`、`2.4.224/`、`2.4.225/`、`2.4.226/`、`2.4.227/`、`2.4.228/`（`manifest.json`、`shots/`、`device/`）
- `evidence/2.4.228/device/recording-analysis.md`、`device/player-cover.png`、`device/bili-row-cover.png`
- `evidence/2.4.229-device/walker-a.md`、`walker-b.md`、`walker-c.md`、`walker-d.md`
- `.tmp_shots/walker-a/`、`walker-b/`、`walker-c/`、`walker-d/`、`v230/`、`v231/`、`.tmp_shots/*.mp4`
- `evidence/ci-simulator/latest/`（44 png + `03-record.mp4`）
- `docs/ios/mockups/00-overview.png`、`01-discover.png`~`05-downloads.png`、`press-timing.png`、`splash-frames.png`、`motion-rework.png`、`new-songs-v1.png`、`square-artists-01~05.png`、`mockups.html`、`motion-rework.html`
- `docs/images/screens/ios-*.jpg`、`docs/images/ios-ui.jpg`、`android-ui.jpg`、`pc-*.png`
- `docs/design/2026-12-12-原型/shots/`、`README.md`
- `ios/JZMusicHelper/Views/SettingsView.swift`（歌单/关于/保存位置/诊断段，行 40–232）、`ios/JZMusicHelper/Views/ImportPlaylistView.swift`? / `MyPlaylistViews.swift`、`SongMetadataEditor.swift`、`StorageAuditSheet.swift`、`DownloadLocationView.swift`、`SleepView.swift`、`RecognizeView.swift`、`NowPlayingView.swift`（仅用于确认“旧版有入口/功能”，未改代码）
- `tools/notify/inbox/*.mov`、`*.mp4`（仅登记）

**v3**
- `evidence/v3-M4/device/lyrics/`（20 png + `manifest.json`）、`evidence/v3-M4/device/README.md`、`v3-M4/simulator/evidence-v3-shots/`
- `evidence/v3-M5/device/{favorites,downloads,import,settings}/`、`v3-M5/simulator/evidence-v3-shots/xc/`、`v3-M5/S3-EVIDENCE-INDEX.md`、`S4-EVIDENCE-INDEX.md`
- `evidence/v3-M6/device/discover/`、`v3-M6/simulator/evidence-v3-shots/`、`v3-M6/S2-EVIDENCE-INDEX.md`
- `evidence/v3-M7/device/{recognize,sleep,heartbeat}/`、`v3-M7/simulator/evidence-v3-shots/`、`v3-M7/S2-EVIDENCE-INDEX.md`、`S3-EVIDENCE-INDEX.md`
- `evidence/v3-M8/device/system/{pre,d_e,d_i,d_n,d_w,d_c}/`、`v3-M8/device/system/manual-report.md`、`v3-M8/simulator/evidence-v3-shots/`、`v3-M8/S1-EVIDENCE-INDEX.md`
- `ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/AppearancePolicies.swift`（浅色 accent 青绿 `0.20/0.55/0.48`；深色 accent 朱砂 `1.0/0.541/0.463`）

**本任务产出**
- `docs/dev/ui-align-research/40-visual-evidence.md`（本文件）
- `docs/dev/ui-align-research/shots/compare-01-light-core.png`
- `docs/dev/ui-align-research/shots/compare-02-dark-core.png`
- `docs/dev/ui-align-research/shots/compare-03-details-sheets.png`
- `docs/dev/ui-align-research/shots/compare-04-import-about-launch.png`

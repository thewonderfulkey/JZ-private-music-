# M8-6 歌曲列表盘点：旧版 vs v3 2.5.2(4)

> 只读调研｜2026-12-21｜分支 `v3/m5-library`，HEAD `812304d2`（App 2.5.2 build 4，12-21 10:10 最终包 `2.5.2(4)`）
> 唯一写入：`work/m8-6-list-audit.md`；抽帧/对照图：`work/m8-6-shots/*`（同目录 `pm/` 是并行会话的抽取产物，本报告未依赖它）。
> 未改产品代码、未构建、未跑模拟器/真机、未触碰手机。
> 证据记号：**[观测]** 直接读源码/截图；**[推算]** 由源码几何或截图像素算出；**[推断]** 由多条证据推出但未实测。所有截图帧来自 `.tmp_m8_6/frames/`（2s 间隔抽帧，视频 12:39–12:44，303.43s，540×1168，30fps，**无音轨**），旧版截图来自 `evidence/2.4.227~2.4.229` 与 `.tmp_shots/walker-*`。
> 口径说明：旧版基准以冻结源码 `ios/JZMusicHelper`（v2.4.234/412）为准；旧截图（2.4.227/228/229）只用于像素核对，版本略早于冻结码，但本报告关键行参数（80 高、52 封面、16 心形、52%→100% 亮带）在 2.4.229 截图与冻结码中一致。

---

## 0 一页结论

**一句话：不是“某几屏没对齐”，是三套东西同时失配——① 行高/行距不是同一套（旧版处处 80pt，新版 List 页 94pt、Favorites/识曲 72pt）；② 标题被右侧吃掉了 26–36pt（平台胶囊用全名 +22~32pt、标题前距 8→12 +4pt；心形尺寸 22 vs 16 只是视觉更大，单独占宽反而与旧版打平）；③ 点击反馈的亮带被关在“行主体 Button”里，爱心是兄弟节点，且 List 页还多出上下 22pt 未覆盖；队列、发现模块、下载行、识曲版本行各有各的反馈缺口。封面缺失是另一条线：旧版有 `CoverResolver` 兜底、新版只有 `coverURL` 直读，而酷我榜/网易搜索/酷我搜索本就返回 nil。**

### 五个最关键的发现

1. **行高基准抄漏了两层（结构性根因 #1）**：旧版 `SongRow` 的 72 是**内容最小高**，外面还有 `padding(.vertical, 4)`×2，行总高 **80pt**；且旧版所有列表都把 List 行 inset 清零（`listRowInsets(EdgeInsets())`）再用页面 16pt 边距。新版只取了 72 当行总高，又混用 `List`（默认上下留白约 +22pt）与 `ScrollView`（没有这 22pt）：
   - 旧版：任何列表都是 **80pt**；
   - 新版 `List` 页（Artist/Chart/Search/Recent/Playlist/New/Bili/Download）：**≈94pt**（实测封面纵距 129–131px ÷ 1.385px/pt ≈ 93–94pt；模拟器 Search 149–151px ÷ 1.59 ≈ 94pt）；
   - 新版 `ScrollView` 页（Favorites/识曲历史/识曲版本）：**72pt**。
   → “要么显得窄/紧，要么显得宽/松”在纵向上完全成立，而且同一 `SongRow` 在相邻两页可差 22pt（72 vs 94）。

2. **词条不完整的最大元凶是“平台胶囊写全名”，不是字号变大（结构性根因 #2）**：字号与旧版一致（标题 17 / 副行 15 / 元信息 13），但新版把旧版 `platform.shortName`（酷我/QQ/网易/酷狗，宽约 29–36pt）换成了 `ShareText.displayName`（酷我音乐/QQ音乐/网易云音乐/酷狗音乐，宽约 50–68pt）。再叠加标题前 `HStack` 间距 8→12（+4pt）。按 393pt 屏归一：
   - 旧版普通行标题可用宽 **≈161pt**；新版网易行 **≈125pt**（−36），酷我行 **≈135pt**（−26）；
   - 旧版榜单整页（含 rank）**≈127pt**；新版网易榜整页 **≈91pt**（−36）。
   - 像素核对：t156 标题区约 124pt（旧 a02_fav 约 150–160pt）；t278 约 90–94pt（旧 2B21… 约 122–127pt）。所以 `吴宗宪 · 吴…`、`周杰伦 · J III M…`、`给我一首歌的…`、`还是会…` 都是同一根因；标题本身也会被截（`给我一首歌的…` 8 个字在 136pt 里差一点）。
   - 心形单独占宽并不是新增负担：旧版心形 44pt + 间距 4 + 行内右边距 4 = 52pt；新版心形 44pt + 兄弟间距 8 + 无行内边距 = 52pt，**打平**。矛盾在“心形离开反馈容器 + 心形视觉 16→22”。

3. **发现页酷我热歌“无封面 + 排布不同”是条件隐藏封面槽**：`DiscoverHomeChartRow` 在 `coverURL` 为空时**整块不渲染封面**（`DiscoverCards.swift:208-213`），而酷我榜解析器明确 `coverURL = nil`（`KuwoChartParser.swift:10,40`）。于是同一模块里：酷我行无封面、标题从 56pt 起；网易行有 44pt 封面、标题从 112pt 起；旧版两种榜都固定 46pt 封面槽（无图也占位），标题都从 112pt 起。同时新版模块行是 rank 28 / 封面 44 / 行槽 56 / 无播放三角，旧版是 rank 26 / 封面 46 / 行槽 60 / 右侧 play 三角；B 站模块还把副行从 `歌手 · 专辑` 改成 `歌手` + 右侧热度。t260/t266/t270 与旧 map1/map2 可直接并排看。

4. **亮带只覆盖行主体，不覆盖爱心、List 页还少上下 22pt（结构性根因 #3）**：`JZRowButton` 把亮带画在**自身 label 的背景**上（`RowButton.swift:77-91`），而 `SongRow` 的爱心是它外层的兄弟节点（`SongRow.swift:69-81`）。旧版外层 Button 包住整条 `SongRow`（含爱心），`tapFlashRow` 背景铺满整行。按源码几何推算：
   - 旧版标准行亮带 = 整行 **361×80 = 100%**（含封面、文字、胶囊、时长、爱心；不含页面 16pt 边距）；
   - 新版 List 行亮带 = **309×72 / 361×94 ≈ 65.6%**（右侧爱心+间距 52pt 不亮；上下各约 11pt 不亮）；
   - 新版 Favorites 行 = **309×72 / 361×72 ≈ 85.6%**（仅右侧 52pt 不亮）；
   - 新版识曲“其他版本”亮带只到 Spacer 为止，徽标+时长露出约 75–85pt（≈ 75%）；
   - 新版下载行亮带只盖主行 **309×52 / 361×94 ≈ 47%**，状态行/编辑勾选不在亮带内；
   - 新版队列行是 `.plain` 普通 Button，**没有亮带**（旧版有 `RowTapFlash` + 全行背景）。
   - 发现首页酷我/网易/B站模块行旧版是 `.press`（整行 0.95/0.78），新版 `.plain`，**完全无反馈**。
   录屏 2s 抽帧没有捕到按压瞬间（`pm/` 的 0.5–1s 抽帧也未捕到），以上为源码+几何结论；需 60fps 录屏验证观感。

5. **收藏按钮确实系统性放大，且“旧版对齐”注释写错了基准**：旧版列表行/迷你条心形是 **16pt**（列表 44×44 命中；迷你 38×44 命中），播放页是 `.title3` **20pt**；新版列表行、迷你条、播放页统一用 **22pt**（列表/迷你命中 44×44）。列表/迷你视觉线性 +37.5%、面积 ×1.89；播放页 +10%。`FavoriteButton.swift:10` 写“图标 22pt（Typography.title）……旧版对齐”，实际是拿 `Typography.title=22` 当旧版值；旧版 16/16/20 在源码里很清楚。收藏页 96 渐变头图里的 34pt 白心未变，不是“按钮太大”的来源。位置：列表行可见右边距 34→27pt（更贴边）、心形与时长可见间距 18→19pt；播放页 4 键左边距 16→12pt、心形中心约左移 3pt；迷你条右侧键组 170→176pt（+6pt）。

### 结论边界（先看）

- 旧版**也会截断**超长“歌手 · 专辑”（旧 a02_fav 的 `Hidetake Takaya...`、旧 2B21 的 `孙燕姿 · 未...`）。恢复旧版宽度后，`吴宗宪 · 吴…`/`周杰伦 · J III M…` 会明显好转，但**不保证所有长专辑名完整**；若老板要“一律完整”，需改副行策略（两行/省略专辑/自适应行高），见 §9 待拍板。
- 封面缺失是**数据+兜底引擎**问题，不是列表布局能单独修的：酷我榜与网易/酷我搜索返回 nil，旧版用跨源 `CoverResolver` 兜底，新版 `RemoteImage` 只读 URL；收藏/最近存的是快照，nil 会永驻。
- 录屏**无音轨**、2s 抽帧，无法核对老板口述细节与按压瞬间；本报告把事实与推断分开标注，§10 列未确认项。

---

## 1 范围、材料与口径

### 1.1 录屏与抽帧

| 项 | 值 | 证据 |
|---|---|---|
| 文件 | `.tmp_m8_6/feedback_1221.mp4` | `scan/meta.json` |
| 时长/帧率/尺寸 | 303.43s / 30fps / 540×1168（≈390pt 宽，52pt 封面实测 72px → 1.385px/pt） | `scan/meta.json`；`t156` 封面像素测量 |
| 音轨 | 全程 `rms=-180`（无音轨/静音） | `scan/audio.txt` |
| 关键抽帧 | 156 收藏行；158 播放页；174 发现/最近；176/178/180 歌手页；260 发现（最近卡+酷我模块）；266 B站模块；270 酷我/网易模块；278 网易热榜整页；154 下载空态 | `work/m8-6-shots/` |
| 抽帧限制 | 2s 间隔；未捕到按压瞬间/亮带；未见收藏页多行、最近页整页、下载有数据行、队列行、识曲历史、搜索整页结果 | — |

### 1.2 旧版基准与关键截图

- 冻结源码：`ios/JZMusicHelper`（`MARKETING_VERSION 2.4.234`、build 412；`10-old-ui.md` 已核）。
- 旧版真机/模拟器截图：
  - 2.4.229 真机（1179×2556，深色）：`a02_fav.png`（收藏行，52 封面、16 心形）、`b03_artist2.png`（周杰伦歌手页）、`map1.png`（发现酷我/网易模块）、`map2.png`（B 站模块）、`d10_queue.png`（队列）、`k_list.png`（下载）。
  - 2.4.227 浅色模拟器：`05-search-results.png`（搜索行）、`10-favorited.png`（播放页）。
  - 2.4.228 浅色模拟器：`2B21D90E-...png`（网易热歌整页 100 首）。
- 旧版源码：`Components.swift`（SongRow/TapFlashBand/RowTapFlash/PlatformChip）、`Tokens.swift`、`LayoutRules.swift`、`AppRouter.swift`、`LibraryView.swift`、`SearchTabView.swift`、`ArtistDetailView.swift`、`ChartSongsView.swift`、`NeteaseChartSongsView.swift`、`BiliChartView.swift`、`DiscoverView.swift`、`RecognizeView.swift`、`NowPlayingView.swift`、`DownloadsTabView.swift`、`MiniPlayerBar.swift`、`CoverResolver.swift`、`CoverImageCache.swift`、`KuwoChart.swift`、`Song.swift`。

### 1.3 新版基准

- `ios-v3` HEAD `812304d2`，`App/Version.xcconfig:1-2` = `2.5.2` / `4`。
- `SongRow` / `FavoriteButton` / `JZRowButton` / `ChromeVisualTuning` 均为 12-20/21 UI-S2 已落码状态；本文以当前工作树为准，不引用 12-20 前旧文档的旧代码状态（`20-v3-ui.md` 的旧描述如“无封面/无亮带/青绿”已过时，仅作历史）。
- 现有 `evidence/v3-UI-S2/simulator-r102/` 含搜索行、识曲版本/历史、队列、下载页模拟器图；`evidence/v3-UI-S2/device` 无图，真机视觉仅本录屏。
- 范围边界：v3 当前没有“我的歌单/导入歌单”（N01 未做），旧版 `MyPlaylistViews`/`MyPlaylistDetailView` 的 `SongRow` 列表无 v3 对应，未纳入逐屏表；发现首页的最近/新歌/歌单横滑卡不是歌曲行，只在封面证据里提及；`ChromeTuningPreview` 复用 `SongRow`，不单列；旧版下载的进行中/失败行与新版 `DownloadRow` 状态分支一并按源码核对，但以“已完成行”为主要对照。

### 1.4 旧版实际点击反馈（历史口径校准）

- 旧版 v2.4.234 实际只有**短按**：`.press` 0.95/0.78（最短 0.16s）；行用 `.plain` + `TapFlashBand`：松手后 `Color.primary` 18%，宽度 52%→100%（`easeInOut 0.16s`），停留至 `0.16+0.04=0.20s` 后 `easeOut 0.17s` 淡出，`RowTapFlash` 0.36s 清除；点歌/开页延迟 0.30s（`Components.swift:757-834`、`LayoutRules.swift:463-493`、`AppRouter.swift:119-134`）。
- 旧设计稿的长按慢铺 0.55s、22% 亮色、0.22s 延迟已于旧版 12-07 下线；`RowPressButtonStyle` 是残留未用代码（`10-old-ui.md` G-35、FB-06）。
- 历史会话 `session-2e79418b-...` / `session-b5b88a09-...` 记录的是更早一轮对点击反馈的要求（高亮从中间向两边扩散、长按/短按要填满整个词条、亮带充满后再弹悬浮栏等）；最终 2.4.234 的落点是**短按全行亮带**。本次“覆盖整条词条（含爱心）”与历史要求同向，不是新发明。

---

## 2 核心行契约对照（旧版 vs 新版）

### 2.1 标准歌曲行（SongRow）

| 项 | 旧版 v2.4.234 | 新版 2.5.2(4) | 差异/依据 |
|---|---|---|---|
| 组件/调用面 | `Components.swift:99-202`，Search/Favorites/Recent/Artist/Chart/Playlist/New/Recognize 历史共用；B站整页/队列/下载/识曲版本另有自定义行 | `SongRow.swift:20-230`，Search/Favorites/Recent/Artist/Chart/Playlist/New/Bili整页/Recognize 历史共用；首页模块/下载/队列/识曲版本另有行 | 调用面接近；B站整页从自定义行换成 SongRow（差异见 §3.2） |
| 行总高 | **80pt** = `frame(minHeight:72)` + `padding(.vertical,4)`×2（`Components.swift:190-192`；`Tokens.swift:59`；2.4.229 封面纵距 240px@3x=80pt） | **72pt** 行体（`SongRow.swift:96-98`；`VisualPolicies.swift:228`）；`List` 页实测**≈94pt**；`ScrollView` 页 **72pt** | 旧版只有一套 80；新版 72/94 两套（§4.1） |
| 列表容器/inset | List 页 `.listRowInsets(EdgeInsets())` 清零（`NowPlayingLocate.swift:193-197`）；ScrollView 页无 List inset；行外统一 `.padding(.horizontal,16)`；行内 `padding(.horizontal,4)` | List 页**不清零**（默认左右 16、上下约 11）；ScrollView 页行外 16、无 List 上下；行内无水平 padding | 旧：16+4=20 到内容；新：16；标题起点都是 80（见§2.2） |
| 封面 | 52×52，圆角 8，**永远占位**；无 URL/失败显示 `music.note` 占位；实际图经 `CoverImageCache.image(for:)` + `CoverResolver` 兜底（`Components.swift:18-90,137`；`CoverImageCache.swift:333-368`） | 52×52，圆角 8，占位 52×52（`SongRow.swift:114-125`；`RemoteImage.swift:74-84`）；仅读 `artworkURL ?? track.coverURL`，**无兜底/无重试** | 槽位一致；图源能力缺失（§7） |
| 标题 | `.body` 17 regular，单行，`minimumScaleFactor 0.85`，`layoutPriority(1)`（`Components.swift:141-145`） | TuningFont 17 regular，单行，minScale 0.85，无 `layoutPriority`（`SongRow.swift:133-140`） | 字号一致；宽度不足（§2.2）；priority 次要 |
| 副行 | `.subheadline` 15，`歌手 · 专辑`，单行（`Components.swift:150-153,199-201`） | TuningFont 15，`artistLine · album`，单行（`SongRow.swift:141-147,216-223`） | 一致（多歌手旧用原始 singer 串、新用 `/` 连接；同数据时应一致） |
| 平台胶囊 | `PlatformChip`：`platform.shortName`（酷我/QQ/网易/酷狗/本地）；caption2 11 semibold；水平 7/垂直 2；5% 底 + 10% 描边 0.5（`Components.swift:234-252`；`Song.swift:24-31`） | 同样式，但文案 `ShareText.displayName`（酷我音乐/QQ音乐/网易云音乐/酷狗音乐/本地文件）；B站行写「B站」（`SongRow.swift:181-201`；`ShareText.swift:17-25`） | **实测宽 29–36 → 50–68pt**（旧 QQ 最窄，酷我/网易/酷狗约 36；新 QQ≈50、酷我/酷狗≈58、网易≈68）（§2.2） |
| 名次（榜单行） | `%02d`、caption semibold、等宽、宽 26 右对齐、前 3 朱砂（`Components.swift:125-135`） | `"\(rank)"` 无补零、caption regular、宽 22 左对齐、前 3 朱砂（`SongRow.swift:102-110`；`DiscoverListControls.swift:18`） | 两套：整页用 22/`1`，首页模块用 28/`01`；旧版统一 26/`01`（t278 vs 旧 2B21） |
| 时长 | footnote 13 等宽，`minWidth:36` 右对齐（`Components.swift:164-169`） | footnote 13 等宽，无 minWidth；自然宽约 34（`SongRow.swift:162-167`） | 小差异；右对齐点一致 |
| 行内顺序 | `[rank] → 封面 → 标题/副行 → Spacer → 平台 → 时长 → 爱心`（`Components.swift:117-188`） | 视觉顺序相同：`[rank] → 封面 → 标题/副行 → Spacer → 平台 → 时长` + **兄弟**爱心（`SongRow.swift:69-95`） | 顺序未变，但爱心从“行内尾部”变成“行外兄弟” |
| 爱心 | 16pt glyph，44×44 命中（`minimumTapTarget`），在 trailing 内、时长后 4pt；`press` 反馈；无收藏心跳动画（`Components.swift:170-183,173-180`；`Tokens.swift:152-158`） | `FavoriteButton`：22pt glyph（`Typography.title`），44×44 命中，在行外、主 Button 后 8pt；`.jzPress` + bounce + symbol replace（`FavoriteButton.swift:27-48`；`SongRow.swift:69-81`） | 视觉 +6pt/线性 +37.5%；位置/归属变化（§6） |
| 点击反馈 | 外层 Button 包整条 SongRow（含心形）；`.tapFlashRow` 背景铺满整行 361×80；亮带 18% primary，52%→100% 0.16s，0.20s 起淡出，0.30s 后动作；心形内层 Button 拦截自己的点击（`Components.swift:789-834`；`SearchTabView.swift:432-444`；`LibraryView.swift:92-104`） | `JZRowButton` 只包 `rowContent`；亮带 309×72（Favorites）或 309×72/94（List）；动作延迟 0.30s 跨行唯一（`RowButton.swift:8-129`）；心形是兄弟，不参与亮带 | 亮带不覆盖心形/List 上下边/部分行尾（§5） |

### 2.2 标题可用宽度（核心量化）

**几何公式（[推算]，393pt 屏；行内文字起点：常规 80pt，榜单整页 114pt；旧→新左起点一致）**

| 项 | 旧版 | 新版 | 说明 |
|---|---|---|---|
| 常规行右侧占用（从标题结束到屏幕右边） | 间距 8 + 平台 36 + 4 + 时长 36 + 4 + 爱心 44 + 行内右 4 + 页边 16 = **152pt**（以网易/酷我/酷狗短名 36 计；QQ 旧值更窄） | 间距 12 + 平台 X + 4 + 时长 36 + 行间距 8 + 爱心 44 + 页边 16 = **120 + X** | X=网易云音乐 68 / 酷我音乐 58 / 酷狗音乐 58 / QQ音乐 51 |
| 常规行标题可用宽 | 393 − 152 − 80 = **161pt** | 393 − (120+X) − 80 = **193 − X** | 网易 **125**；酷我/酷狗 **135**；QQ **142** |
| 榜单整页标题可用宽 | 393 − 152 − 114 = **127pt** | 393 − (120+X) − 114 = **159 − X** | 网易 **91**；酷我/酷狗 **101**；QQ **108** |
| 像素核对 | 旧 a02_fav / b03_artist2：标题起约 85pt、平台起约 242pt、标题区约 **150–160pt**；旧 2B21：约 **122–127pt** | t156 约 **124pt**；t176 约 **136pt**；t278 约 **90–94pt** | 旧截图因字形内边距略小于公式，但新旧差值一致 |

**差值拆解（网易行，161→125，−36pt）**：
- 平台胶囊全名：+32pt（36→68）；
- 标题前 HStack 间距：8→12，+4pt；
- 旧版行内右 padding 4 取消：−4pt；
- 心形 4pt→兄弟 8pt 间距：+4pt（与上一条抵消，净 0）；
- 合计 **+36pt**。
**酷我行（+22 胶囊 +4 间距 = +26pt）**：161→135。

> 所以“被右侧挤压”成立；“多出页边距”不成立（旧版左边距 16+4，新版 16，新版反而多 4pt 内容宽）；心形外置本身不增加总占宽，真正吃宽的是**胶囊全名**。

### 2.3 发现首页模块行（`DiscoverHomeChartRow`）

| 项 | 旧版 `DiscoverSongRow` / `PagedRows` | 新版 `DiscoverHomeChartRow` / `DiscoverPagedRows` | 差异 |
|---|---|---|---|
| 行槽高 | `PagedRows` 60pt（`DiscoverView.swift:999,1034`） | `chartRowHeight = 56`（`DiscoverCards.swift:18`；`DiscoverPagedRows.swift:52-61`） | 60→56（−4） |
| 行内边距 | 页面 16（`DiscoverView.swift:686-691`） | 页面 16（`DiscoverHomeSections.swift:277`；`DiscoverBilibiliSection.swift:71`） | 一致 |
| rank | 26pt 右对齐，`%02d`，caption semibold，前 3 朱砂（`DiscoverView.swift:938-945`；`BiliChartView.swift:619-624`） | 28pt 右对齐，`%02d`，caption semibold，前 3 朱砂（`DiscoverCards.swift:202-207`） | 26→28（+2） |
| 封面 | 46×46，**圆角 8**，**始终占位**；无图由 `SongArtwork` 显示占位，异步兜底解析（`DiscoverView.swift:947`；`Components.swift:18-90`） | 44×44，**圆角 12**（`Radius.row`），**仅 `coverURL` 非空才渲染**；nil 时槽与间距全消失（`DiscoverCards.swift:17,208-213`） | 46→44；圆角 8→12；条件隐藏导致酷我/网易两行文本起点 56 vs 112（旧均 112） |
| 标题/副行 | 17 medium / 12 caption；`歌手`（酷我/网易）；B站 `歌手 · 专辑`（`DiscoverView.swift:949-964`；`BiliChartView.swift:630-638`） | 17 regular / 13 footnote；`artistLine`；B站只 `artistLine`，不显示专辑，右侧改热度（`DiscoverCards.swift:214-231`） | 字号/内容/尾部均变 |
| 尾部 | `play.fill` 12pt tertiary（`DiscoverView.swift:969-971`） | 无（酷我/网易）；B站为热度文本（`DiscoverCards.swift:225-231`；`DiscoverBilibiliSection.swift:61-64`） | 旧有播放三角；新无 |
| 反馈 | 外层 Button `.buttonStyle(.press)`（`DiscoverView.swift:588,635,673`） | 外层 Button `.buttonStyle(.plain)`（`DiscoverHomeSections.swift:267-272`；`DiscoverBilibiliSection.swift:58-65`） | **旧有整行 press，新无任何反馈** |
| 心形 | 无 | 无 | 一致 |
| 行宽 | 撑满内容区（16pt 边距） | 撑满内容区（16pt 边距） | 一致 |

### 2.4 其它行类型

| 行类型 | 旧版 | 新版 | 备注 |
|---|---|---|---|
| B 站整页 | 自定义行（`BiliChartView.swift:247-292`）：rank 26 `%02d`、封面 52、标题 17、副行 15 `歌手·专辑`、右侧 play 三角；无胶囊/无时长/无爱心；80pt；亮带整行 | 复用 `SongRow`（`BiliChartScreen.swift:31-55` → `DiscoverListScaffold.swift:203-220`）：rank 22 `1`、封面 52、标题/副行、平台胶囊「B站」+ 热度（替代时长）+ 心形；94pt；亮带只到心形前 | B 站整页标题可用宽约 **104pt**（旧约 239pt）；是新功能（心形/热度）与旧一致性的冲突点（§9） |
| 下载行 | 单行 `DownloadRow`（`DownloadsTabView.swift:1381-1478`）：48 封面、17 标题/15 `歌手·专辑`、右侧两行「时长+文件状态点 / 音质·体积」；`minHeight 72 + 上下 4 = 80`；整个行 Button，亮带覆盖状态；页面 16 + 行内 4 | `DownloadRow`（`DownloadRow.swift:47-111`）：48 封面、主行 52（标题/副行 + 文件状态点/时长），**下面再起一行状态**（`188-211`），行总高约 72 + List 上下 22 ≈ 94；亮带只盖主行 52（`JZRowButton` `65-70`），状态行/勾选圈外置；状态行单独 `onTapGesture` 触发同一动作但无亮带；无爱心 | 下载页变成“主行+状态行”两层；旧版是一行。反馈/高度/结构均不同 |
| 队列行 | 自定义行（`NowPlayingView.swift:1834-1900`）：序号/播放柱 20、封面 44、标题 15、副行 12、尾部时长 11 或“正在播放”胶囊；`padding 6/8`；LazyVStack 间距 4；行约 56、节距 60；全行 `TapFlashRow`；`RowTap 0.30` | 自定义行（`QueueSheet.swift:145-176`）：**无封面、无序号、无时长**；标题 17、副行 13、当前行扬声器图标；List 默认 16、无行高、`.plain`；**无 JZRowButton/无亮带** | 旧版队列是有封面的紧凑行，新版退化成纯文字两行；是“所有列表不一致”里最明显的一处 |
| 识曲“其他版本” | 自定义 `versionRow`（`RecognizeView.swift:398-430`）：44 封面、17/15、右侧徽标+时长；`frame(minHeight:72)`；外层 Button 包整行 + `tapFlashRow`（含徽标+时长） | `RecognizeVersionRowView`（`RecognizeVersionRow.swift:18-61`）：44 封面、17/15、徽标+时长在 `JZRowButton` **外**；行 72；亮带只盖主内容，徽标/时长不亮 | 视觉接近旧版，但反馈覆盖少了尾部约 75–85pt |
| 识曲历史 | `SongRow`（无爱心）外层 Button + `tapFlashRow`；行 80（`RecognizeView.swift:470-487`） | `SongRow`（无爱心）`JZRowButton` 铺满整行；行 72（`RecognizeHistorySection.swift:50-64`；`RecognizeScreen.swift:27-44`） | 反馈全宽保留，行高 80→72（−10%） |
| 播放页快捷 4 键 | 图标 `.title3`（20pt），4 等分，左右边距 16（`NowPlayingView.swift:863-932`） | 心形 `favoriteSize=22`、其他 20；4 等分，左右 12（`QuickActionsRow.swift:36-48`；`PlayerStyle.swift:12`；`VisualPolicies.swift:165`） | 心形 +2pt，整体 4 键约左移 3pt（§6） |
| 迷你条 | 心形 16pt medium，38×44；右侧 4 键（38/38/44/38）+ 4pt 间距、左 8 右 4（`MiniPlayerBar.swift:28-61,72-87`） | 心形 22pt，44×44；4 键均 44、无间距、左 8 右 4（`MiniPlayerBar.swift:67-95,160-214`；`FavoriteButton.swift:51-52`） | 心形 +37.5%；右侧键组 170→176pt（+6），标题区 −6pt |

---

## 3 逐屏盘点（全部歌曲列表）

> “行距”是相邻行的纵向节距（封面中心距/行槽）；“行高”是单元格总高。旧版所有标准行 80；新版 `List` 行 ≈94、`ScrollView` 行 72（详见 §4.1）。表中“无截图”表示视频/现有证据未覆盖，结论来自源码。

### 3.1 发现首页（模块行）

| 模块 | 新版实现/行 | 行距/槽 | 封面 | 标题/副行（宽） | 尾部 | 心形/反馈 | 旧版 | 证据 |
|---|---|---|---|---|---|---|---|---|
| 酷我热歌榜（模块） | `DiscoverHomeSections.swift:250-286` → `DiscoverPagedRows` → `DiscoverHomeChartRow`（`DiscoverCards.swift:186-237`） | 槽 56；3 行/页 | **无槽**（`coverURL=nil`，`KuwoChartParser.swift:10,40`；条件隐藏 `DiscoverCards.swift:208-213`） | 17 regular / 13；rank 28 `01`；标题从 56pt 起 | 无 play、无时长、无胶囊 | 无；`.plain` 无反馈 | `DiscoverView.swift:553-593,921-987`：槽 60、rank 26 `01`、封面 46 固定占位（圆角 8）、17 medium / 12、右侧 play、`.press` | t260/t270；旧 map1 |
| 网易热歌榜（模块） | 同上 | 槽 56；3 行/页 | 44，圆角 12，有图（album.picUrl，`NeteaseDiscoverParser.swift:165,176`） | 17 regular / 13；标题从 112pt 起 | 无 play、无时长、无胶囊 | 无；`.plain` 无反馈 | 同上，46 固定（圆角 8） | t270/t272；旧 map1 |
| Bilibili 模块 | `DiscoverBilibiliSection.swift:38-80` → `DiscoverPagedRows` → `DiscoverHomeChartRow` | 槽 56；3 行/页 | 44，圆角 12，条件（`mv_cover`，`BiliChartParser.swift:111`） | 17 regular / 13；**只歌手**；标题 112 | 热度 13（替代 play/时长） | 无；`.plain` 无反馈 | `BiliChartView.swift:613-649`：槽 60、rank 26、封面 46（圆角 8）、17 medium / 12 `歌手·专辑`、play、`.press` | t266；旧 map2 |

### 3.2 榜单整页、歌单详情、歌手页、最新单曲、B站整页

| 屏 | 新版行/容器 | 行距 | 封面 | 标题/副行宽 | 平台/时长/尾部 | 心形 | 反馈 | 旧版基准 | 证据 |
|---|---|---|---|---|---|---|---|---|---|
| 酷我热歌整页 | `ChartSongsScreen.swift:30-45` → `DiscoverListScaffold.swift:202-229` → `SongRow`，List 默认 inset | ≈94 | 52 | 17/15；rank 22 `1`；标题可用 ≈101（酷我胶囊 58） | 胶囊「酷我音乐」+ 时长 | 22，行外 | 亮带 309×72 / 361×94 | `ChartSongsView.swift:112-137`：SongRow、rank 26 `01`、80、全宽亮带；标题 ≈127 | 源码；无整页截图（t270 模块行可见同款「酷我音乐」胶囊） |
| 网易热歌整页 | 同上 | ≈94 | 52 | 17/15；rank 22 `1`；标题可用 **≈91**（网易胶囊 68） | 胶囊「网易云音乐」+ 时长 | 22，行外 | 同上 65.6% | `NeteaseChartSongsView.swift:79-102`：rank 26 `01`、80、全宽；标题 ≈127 | **t278**；旧 2B21 |
| 酷我歌单详情 | `PlaylistDetailScreen.swift:27-46` → scaffold → SongRow，List | ≈94 | 52 | 17/15；无 rank；≈135 | 全名胶囊 + 时长 | 22，行外 | 65.6% | `PlaylistDetailView.swift` SongRow；80；全宽 | 源码；无视频整页 |
| 网易歌单详情 | `NeteasePlaylistDetailScreen.swift:37-62` → scaffold → SongRow，List | ≈94 | 52 | 17/15；无 rank；≈125 | 全名胶囊 + 时长 | 22，行外 | 65.6% | `NeteasePlaylistView.swift` SongRow；80 | 源码；`v3-sim` 仅队列截图，无整页 |
| 歌手页 | `ArtistDetailScreen.swift:27-43` → scaffold → SongRow，List | ≈94 | 52 | 17/15；无 rank；≈135（酷我） | 「酷我音乐」+ 时长 | 22，行外 | 65.6% | `ArtistDetailView.swift:91-115` SongRow；80；全宽 | **t176/178/180**；旧 b03_artist2 |
| 最新单曲 | `NewSongsScreen.swift:27-47` → scaffold → SongRow，List | ≈94 | 52 | 17/15；无 rank；随平台 125–142 | 全名胶囊 + 时长 | 22，行外 | 65.6% | `NewSongsView.swift` SongRow；80 | 源码；无截图 |
| B 站整页 | `BiliChartScreen.swift:31-55` → scaffold → SongRow，List；`trailingText=热度`、`platformLabel=B站` | ≈94 | 52 | 17/15；rank 22 `1`；标题可用 **≈104**（B站 36 + 热度约 55） | 「B站」+ 热度（无时长）； | 22，行外 | 65.6% | `BiliChartView.swift:247-292` 自定义行：rank 26 `%02d`、封面 52、副行 `歌手·专辑`、play、**无胶囊/无时长/无爱心**；80；标题 ≈239；全宽亮带 | 源码；无整页截图；`work/m6-s2-ui-plan.md:541,593` 记录故意复用 SongRow |

### 3.3 搜索、收藏、最近、下载、识曲、队列

| 屏 | 新版行/容器 | 行距 | 封面 | 标题/副行宽 | 平台/时长 | 心形 | 反馈 | 旧版基准 | 证据 |
|---|---|---|---|---|---|---|---|---|---|
| 搜索结果 | `SearchScreen.swift:222-260` → `SearchResultRow.swift:24-31` → SongRow；List 默认 inset | ≈94（模拟器 149–151px÷1.59） | 52 | 17/15；无 rank；≈125–142；有「原唱/翻唱」徽标（在标题行内） | 全名胶囊 + 时长 | 22，行外 | 65.6% | `SearchTabView.swift:417-465`：List 清零 + 行外 16 + SongRow；80；全宽；徽标 | `v3-sim-search-results.jpg`；旧 2.4.227 `05-search-results.png` |
| 收藏 | `FavoritesScreen.swift:169-199`：ScrollView+LazyVStack；行 `.padding(.horizontal,16)`；`scrollPosition` | **72**（代码） | 52 | 17/15；无 rank；≈125（网易） | 全名胶囊 + 时长 | 22，行外 | 亮带 309×72 / 361×72 ≈85.6% | `LibraryView.swift:67-114`：ScrollView+LazyVStack；行外 16；SongRow 80；全宽亮带；心形在行内 | **t156**；旧 a02_fav |
| 最近播放 | `RecentPlaysScreen.swift:104-124`：List 默认 inset | ≈94（代码） | 52 | 17/15；无 rank；≈125–142 | 全名胶囊 + 时长 | 22，行外（U29 常显） | 65.6% | `DiscoverView.swift:1063-1111`：ScrollView+LazyVStack；80；全宽；心形在行内 | 视频未进最近整页；发现首页最近卡 t260（封面缺失）；旧 `RecentPlaysView` 源码 |
| 下载 | `DownloadsScreen.swift:196-225` List → `DownloadRow.swift` | ≈94（52 + 4 + 状态约 16 + List 22） | 48 | 17/15；主行 52 高（`DownloadRow.swift:96-111`）；状态另起一行 | 无胶囊；文件状态点+时长；下方状态行 | 无 | 主行 309×52；状态/勾选不亮 ≈47% | `DownloadsTabView.swift:478-565,1206-1257,1381-1478`：List 清零；单行 48 封面 + 标题/副行 + 时长/状态 + 音质/体积；80；整个 Button 亮带覆盖状态 | 旧 `k_list.png`；`v3-sim` `intent-downloads.png`；t154 为空态 |
| 识曲·其他版本 | `RecognizeScreen.swift:27-44` ScrollView+16 → `RecognizeVersionRow.swift:18-61` | 72（代码；模拟器 115–116px÷1.59≈72.5） | 44 | 17/15；`歌手·专辑`；徽标+时长在右侧 | 无胶囊；时长 | 无 | 亮带只盖主内容（徽标/时长外露）≈75% | `RecognizeView.swift:313-325,398-430`：44 封面、17/15、`frame(minHeight:72)`、徽标+时长在整行 Button 内；全宽亮带 | `v3-sim-recognize-versions.jpg` |
| 识曲·最近识过 | 同上 ScrollView+16 → `RecognizeHistorySection.swift:50-64` SongRow | 72（代码） | 52 | 17/15；无 rank；无爱心 | 全名胶囊 + 时长 | 无 | 全宽亮带（无右侧兄弟），但行高 72 而非 80 | `RecognizeView.swift:470-487` SongRow；80；全宽 | `v3-sim-recognize-history.jpg` |
| 队列 | `QueueSheet.swift:20-27,145-176`：List 默认 inset → 自定义行 | 约 70（估算：17+4+13 + 8 垂直 + List 22） | **无** | 17/13；无序号；无时长；仅当前行右侧扬声器 | 无 | 无 | **无亮带/无 press**（`.plain`） | `NowPlayingView.swift:1669-1712,1834-1900`：`ScrollView+LazyVStack`，行间距 4，行内 8/6 padding；序号 20 + 封面 44 + 标题 15（当前行 semibold）/副行 12；尾部时长 11 或“正在播放”；行 56；全行亮带 | `v3-sim` 队列截图；旧 `d10_queue.png` |
| 播放页 | 4 快捷（`QuickActionsRow.swift`） | — | — | 心形 22pt、其他 20pt；左右 12 | — | 22 | `.jzPress` | 旧 4 快捷：心形 `.title3` 20pt；左右 16；项高 52（`NowPlayingView.swift:863-932`） | **t158**；旧 2.4.227 `10-favorited.png` |
| 迷你条 | `MiniPlayerBar.swift:67-95` | — | 40 | 15/12 | 心形 22、44×44；右侧键组 170→176 | 22 | `.jzPress` + 4 键 | 心形 16、38×44；右侧 4 键 170 | **t156**；旧 a02_fav |
| 收藏页头图 | `FavoritesScreen.swift:66-95` | — | 96×96 圆角 12 渐变 + 34pt 白心 | — | — | 非按钮 | — | `LibraryView.swift:183-227` 96/34 相同 | t156；旧 a02_fav / 2.4.227 |

---

## 4 结构性根因

### 4.1 根因一：行高没有被行组件“拥有”，容器 inset 决定节距（72 / 94 vs 旧 80）

- 旧版：`SongRow` 自己定 72 最小高 + 上下各 4 + 行内左右 4（`Components.swift:190-193`）；所有 List 页 `.songListRow()` 把系统 inset 清零（`NowPlayingLocate.swift:193-197`）；所有 ScrollView 页也只加页面 16。**行高、行边距、页面边距是行组件+列表约定的固定契约，所以处处 80。**
- 新版：`SongRow` 自己定 72（`SongRow.swift:96-98`），但：
  - `FavoritesScreen` 用 ScrollView+LazyVStack（`169-191`）：无 List 上下留白 → **72**；
  - `RecentPlaysScreen`（`104-124`）、`SearchScreen`（`222-260`）、`DiscoverListScaffold`（`202-229`）、`DownloadsScreen`（`196-225`）用 `List` 且**没有** `.listRowInsets(EdgeInsets())` → List 默认上下约 11pt 叠加 → **≈94**；
  - `RecognizeScreen`（`27-44`）用 ScrollView → 72；
  - 首页模块另用固定槽 56（`DiscoverPagedRows.swift:52-61`），旧版 60。
- 结果：
  - 同一个 `SongRow` 在收藏页 72、在最近页 94；相邻两页可差 22pt（30%）。
  - 旧版 80 正好落在 72 与 94 之间。老板说“要么显得窄、要么显得宽”就是这个：**收藏/识曲偏紧（72），List 页偏松（94），都不是旧版 80**。
  - 同时 List 页行高 94，但亮带只 72 高 → 上下 22pt 也不亮（§5）。
- 为什么漏：UI-S2 的 C9 写“行最小高 72（旧版）”，把 `Tokens.Size.songRowHeight=72` 当成行总高，漏了旧版 `+.padding(.vertical,4)×2` 和 `.listRowInsets(EdgeInsets())` 两层；`SongRow.swift:14` 注释也只写“行最小高 72”。`VisualPoliciesTests.swift:65-66` 还把 `rowMinHeight=72` 钉死，说明当前测试锁的是 72 而不是旧版 80。
- 证据：[观测] 旧源码 + 旧 2.4.229 封面纵距 240px@3x=80pt；新截图 t176/t278 纵距 129–131px@1.385≈94pt；模拟器搜索 149–151px@1.59≈94pt；模拟器识曲版本 115–116px@1.59≈72.5pt；[推算] Favorites=72（无 List inset）。

### 4.2 根因二：右侧宽度被平台胶囊全名与标题间距吃掉（−26~36pt）

- 旧 `PlatformChip` 用 `platform.shortName`（`Components.swift:238`；`Song.swift:24-31`）；新 `SongRow.platformLabel` 用 `ShareText.displayName`（`SongRow.swift:197-201`；`ShareText.swift:17-25`）。
- 旧版尾部顺序 `[chip 36][4][duration 36][4][heart 44]`，HStack 间距 8、行内右 4、页边 16 → 152pt；
- 新版 `[chip X][4][duration 36]` 再由外层 `[8][heart 44]`，间距 12、页边 16 → `120+X`；X=68（网易）/58（酷我/酷狗）/51（QQ）→ 188/178/171pt。
- 净差：网易 +36，酷我/酷狗 +26，QQ +19。标题 17pt 中文每字约 17pt → 被吃掉约 1.5–2.1 个字。
- 结果：`吴宗宪 · 吴…`（t156）、`周杰伦 · J III M…`（t178）、`给我一首歌的…`（t180，标题本身）、`还是会…`（t278，标题 4 字都放不下）、`林达浪/…` 等。旧版同样有长专辑截断（`Hidetake Takaya...`、`孙燕姿 · 未...`），但可用宽多 26–36pt。
- 次因：
  - 旧标题有 `.layoutPriority(1)`（`Components.swift:145`），新 `titles` 无 priority（`SongRow.swift:131-149`），而 `trailing` 有 `.layoutPriority(1)`（`SongRow.swift:171`）；在极端挤压时标题/副行先让位。是否实际触发需真机/布局测试，但应一并补口径。
  - 榜单整页 rank：22 vs 旧 26；标题起点旧=新=114（旧 26+间距8+内边4，新 22+间距12）；rank 变窄但间距变宽，互相抵消；真正损失仍在右侧。
  - 首页模块无胶囊/心形，标题可用宽反而比旧版更宽；问题不是挤，是封面槽消失/字号/rank/尾部元素变了（§4.3）。

### 4.3 根因三：发现首页模块条件隐藏封面槽，且与数据 nil 叠加

- 新版 `DiscoverHomeChartRow`：`if let cover = track.coverURL, cover != "" { RemoteImage... }`（`DiscoverCards.swift:208-213`）。无 URL 时**不保留 44pt 槽**，HStack 少一个子视图与一个 12pt 间距 → 标题从 112pt 左移到 56pt，整行看起来像“没有封面的文字行”。
- 酷我榜解析器明确返回 nil（`KuwoChartParser.swift:10,40`）；旧版同样 `picURL=nil`（`KuwoChart.swift:148`），但旧 `DiscoverSongRow` 无条件画 46pt `SongArtwork` 槽（`DiscoverView.swift:947`；`Components.swift:66-80`），再由 `CoverResolver` 异步补图（`CoverResolver.swift:63-137`）。
- 网易模块有 album.picUrl，因此有封面；于是同一屏出现“酷我无封面/网易有封面”的排布不一致（t260/t270）。B 站 `mv_cover` 可为 nil（`BiliChartParser.swift:111`），也会出现同类跳变。
- 其它模块行差异：槽 60→56、封面 46→44 且圆角 8→12、rank 26→28、标题 medium→regular、副行 12→13、play 三角被删；B 站副行 `歌手·专辑`→`歌手` + 热度。整体是“另一套紧凑行”，不是旧版模块行的对齐。
- 结论：即便封面数据暂时无解，也**必须保留固定占位槽**；否则“无封面”同时变成“排布不同”。

### 4.4 根因四：点击反馈的归属错了（只属于主 Button，不属于行容器）

见 §5 专章。核心结构：
- 旧：`Button { ... } label: { SongRow(...).padding(.horizontal,16) }.tapFlashRow(id)` → 亮带背景画在整个 Button（含爱心、含全部行高）上；心形是 `SongRow` 内部的 Button。
- 新：`HStack { JZRowButton { rowContent }; FavoriteButton }`（`SongRow.swift:69-81`）；`JZRowButton` 把亮带画在 label 背景（`RowButton.swift:77-91`）；`rowContent` 高 72、不含心形；List 再加 22pt。于是亮带天生只能到“主按钮边界”。
- 这不是“动画参数没调好”，是**反馈容器边界画错了**；调时长/透明度/颜色都补不到爱心与 List 上下留白。

### 4.5 根因五：多套行实现，没有统一“行引擎”

当前至少有 6 套行/反馈实现：
1. `SongRow`（含 `JZRowButton` + `FavoriteButton` 兄弟）；
2. `DiscoverHomeChartRow`（`.plain`，无反馈，条件封面）；
3. `RecognizeVersionRowView`（`JZRowButton` + 外部徽标/时长）；
4. `DownloadRow`（主行 `JZRowButton` + 状态行独立手势）；
5. `QueueSheet` 行（`.plain`，无亮带）；
6. B 站整页（复用 `SongRow`，但语义/尾部/宽度与旧版不同）。
页面容器又有 3 套（ScrollView+LazyVStack、List 默认 inset、List+自定义行），各自补 padding/高度。这违反“一套引擎”：任何行视觉/反馈修正都要改 N 处；事实已经证明——C9 只改了 `SongRow`，结果收藏/最近/榜单/首页模块/队列/下载/识曲版本各差一截。

### 4.6 根因六：收藏按钮尺寸的“旧版基准”取错

- 旧版实际：列表行 16pt（`Components.swift:173`）、迷你条 16pt（`MiniPlayerBar.swift:80`）、播放页 20pt（`.title3`，`NowPlayingView.swift:915`）；收藏页头图 34pt（`LibraryView`，非按钮）。
- 新版：`FavoriteButton` 统一 22pt（`FavoriteButton.swift:10,33`；`Typography.title` = title2 22 **semibold**），播放页 `favoriteSize=22` 且 `TuningFont` 传 weight `.medium`（`VisualPolicies.swift:165`；`QuickActionsRow.swift:56,128-133`）。注释写“图标 22pt……旧版对齐”，是把 `Typography.title` 当成了旧版值；旧版没有任何 22pt 收藏心。
- 结果：列表/迷你线性 +37.5%、面积 ×1.89，且字重由 regular/medium 升到 semibold，视觉更“重”；播放页 +10% 且 regular→medium。这是老板“收藏按钮有点太大”的准确来源。

### 4.7 根因七：封面兜底引擎缺位（详见 §7）

- 旧版有 `CoverResolver`（QQ/Kugou/Netease/iTunes 严格匹配兜底 + 去重/缓存/并发 3/超时）+ `CoverImageCache`（本地封面 → 解析 → 忽略原唱兜底 → 直连 → 重试）。
- 新版 `RemoteImage` 只接 `RemoteImageLoading` 端口传 URL（`RemoteImage.swift:86-112`）；没有跨源解析、没有失败重试、没有本地封面路径（`RemoteImage` 只管远程）。
- 数据侧：`KuwoChartParser` nil；`NeteaseSearchParser` nil；`KuwoSearchParser` nil；`NeteaseDiscoverParser` 专辑 `picUrl`；`QQSearchParser` / `KugouSearchParser` 有图；B 站 `mv_cover`。收藏/最近存快照，nil 永驻。
- 所以“收藏/最近/播放页/酷我热歌”无封面是必然；“网易热歌”在视频 t270/t278 可见行都有封面，未复现——只有专辑无 pic 或远程失败时会占位（不排除老板看到的是网易来源的搜索结果/收藏）。

---

## 5 点击反馈专题（JZRowButton / 旧 RowTap / 亮带 / 扩散）

### 5.1 旧版实际实现与参数

| 项 | 旧版实际 | 证据 |
|---|---|---|
| 普通按钮 | `.press` scale 0.95 / dim 0.78；最短可见 0.16s；按下 spring(0.14,0.86)；松手 spring(0.30,0.70) | `Components.swift:557-576,610-739`；`LayoutRules.swift:455-500` |
| 行亮带 | `.plain` + `RowTapFlash.shared.flash(id)` + `.tapFlashRow(id)`；`TapFlashBand` 背景挂在**外层 Button（整条 SongRow，含爱心）** | `Components.swift:757-834`；`LibraryView.swift:76-104`；`ArtistDetailView.swift:91-115` |
| 亮带参数 | `Color.primary` 18%；初宽 52% 行宽 → 100%，`easeInOut 0.16s`；alpha 0→0.18（`easeOut 0.10s`）；0.16+0.04=0.20s 起 `easeOut 0.17s` 淡出；`rowID` 0.36s 清除 | `Components.swift:757-779,802-810`；`LayoutRules.swift:463-487` |
| 动作延迟 | `RowTap.afterHighlight` 0.30s；跨行 pending 取消，只执行最后一次 | `AppRouter.swift:119-134` |
| 覆盖范围 | 整行：页面 16pt 边距内全部（封面、标题、副行、胶囊、时长、爱心）；高度=行总高 80 | `LibraryView.swift:92-104`；`Components.swift:190-193` |
| 心形语义 | 心形是 `SongRow` 内部 Button（`.press`）；点它只触发 `onFavorite`；点行内其他区域触发外层 `onTap` + 全行亮带 | `Components.swift:170-183`；`LibraryView.swift:76-104` |
| 首页模块 | 不闪带；`.buttonStyle(.press)` 整行缩放/压暗 | `DiscoverView.swift:588,635,673` |
| B站整页/队列/下载/识曲版本 | 都是 `Button` 包整行 + `.tapFlashRow` 背景（下载 `TapFlashBand`）；全宽/整行高 | `BiliChartView.swift:247-292`；`NowPlayingView.swift:1834-1900`；`DownloadsTabView.swift:1206-1257`；`RecognizeView.swift:313-325` |
| 历史会话 | 老板曾要求“高亮扩散填满整个词条”“高亮充满词条后再弹悬浮栏”；最终 2.4.234 只留短按全行亮带 | `session-2e79418b-...`、`session-b5b88a09-...`；`VisualPolicies.swift:3-7`；`10-old-ui.md` FB-03/06 |

### 5.2 新版实际实现

- `JZRowButton`：`Button(action: handleTap) { label.background { flashBand } }`；`flashBand` 是 `Rectangle`，居中缩放 52%→100%，18% primary（`RowButton.swift:77-91`）；`handleTap` 先重置→展开→淡出（0.18s 起 0.17s 淡出，`PressTiming.washSettled = washExpand + 0.02`，即 0.18s；旧版 0.20s，差 0.02s）；动作走 `JZRowActionGate` 0.30s（`RowButton.swift:8-24,93-129`）。参数与旧版基本对齐。
- 问题在**作用域**：
  1. `SongRow` 中 `JZRowButton` 只包 `rowContent`；爱心在 `HStack` 外面（`SongRow.swift:69-81`）。
  2. 亮带只在 `rowContent` 内；高度 72；List 行总高 94，上下各约 11pt 不亮。
  3. 识曲版本：徽标+时长在 `JZRowButton` 外（`RecognizeVersionRow.swift:20-60`）。
  4. 下载：状态行、编辑勾选在主行外（`DownloadRow.swift:47-86`）。
  5. 队列：`.plain`，完全没有闪带（`QueueSheet.swift:145-176`）。
  6. 首页模块：`.plain`，完全没有反馈（`DiscoverHomeSections.swift:267-272`；`DiscoverBilibiliSection.swift:58-65`）。
  7. B 站整页：走 SongRow，同样止于心形前（且标题被挤到约 104pt）。

### 5.3 覆盖范围推算（393pt 屏）

> 以下按源码几何推算；录屏未捕到按压瞬间，未做像素实测。亮带为 18% primary；行面积按“页面 16pt 边距内的行单元格”算。

| 场景 | 行单元格 | 亮带实际覆盖 | 覆盖率 | 未覆盖 |
|---|---|---|---|---|
| 旧版标准行（Search/Favorites/Recent/Artist/Chart/Playlist/New/Bili整页/识曲历史） | 361×80 | 361×80 | **100%** | 无（页面 16pt 边距除外，旧版也不亮） |
| 新版 List 标准行（Search/Recent/Artist/Chart/Playlist/New/Bili） | 361×≈94 | 309×72 | **≈65.6%** | 右 52pt（爱心 44+间距 8）；上下各约 11pt |
| 新版 Favorites | 361×72 | 309×72 | **≈85.6%** | 右 52pt |
| 新版识曲“其他版本” | 361×72 | ≈270×72 | **≈75%** | 右徽标+时长约 75–85pt |
| 新版识曲历史 | 361×72 | 361×72 | 100% | 无（但行高 72 vs 旧 80） |
| 新版 B 站整页 | 361×≈94 | 309×72 | **≈65.6%** | 右 52pt；上下约 11pt |
| 新版下载 | 361×≈94 | 309×52 | **≈47%** | 右 52pt；上下 22pt；状态/勾选整行不亮 |
| 新版队列 | 约 361×70 | 无 | **0%** | 全部 |
| 旧版首页模块 | 361×60 | `.press` 整行缩放/压暗 | 100%（视觉反馈） | 无；新版 **0%** |
| 旧版队列/下载/识曲版本 | 整行 | 整行亮带 | 100% | 无 |

### 5.4 为什么“扩散到爱心处就不扩散”

- 亮带 `Rectangle` 是 `JZRowButton` 的 **label 背景**；label 的右边界就是 `rowContent` 的右边界（时长末尾），不是整行右边界。
- 52%→100% 的“100%”是 **主按钮宽度的 100%**，不是整行宽度的 100%。t156 里主按钮约 x16→x322，爱心命中区 x330→x374；亮带从中心扩散到 x322 就停了，右边 8pt 空隙 + 44pt 爱心区永远不亮。
- 旧版 `TapFlashBand` 挂在包住整行的外层 Button 上，52%→100% 的 100% 是整行（含爱心）的 100%，所以能铺到爱心。
- List 页还叠加垂直问题：亮带 72 高，行单元格 94 高，上下 List 留白不亮；即使把亮带移到整行宽，不处理 List inset 仍不是“完整覆盖词条”。

### 5.5 能否/是否应该把整行（含爱心）作为统一反馈容器

**结论：应该，且不需要回到“嵌套 Button”；用“行容器拥有反馈 + 两层并列命中区”即可，既覆盖整行又不破坏“点心形不触发行播放”。**

推荐结构（示意，非可编译代码）：

```swift
ZStack(alignment: .trailing) {
    // 1) 整行亮带：行容器拥有，铺满整行宽×行高，不参与命中
    RowFlashBand(progress: flash.progress, alpha: flash.alpha)
        .allowsHitTesting(false)

    // 2) 整行命中区：一个 Button，label 覆盖整行（含尾部 accessory 预留宽度）
    Button(action: rowTap) {
        HStack(spacing: 0) {
            rowContent
            Color.clear.frame(width: accessoryWidth) // 心形槽位，视觉由 overlay 画
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    // 行 Button 命中时触发行亮带：松手后 52→100%，0.30s 后动作

    // 3) 心形命中区：overlay 在最上层，独立 Button，不是行 Button 的 label
    if let favorite {
        FavoriteButton(...)
            .frame(width: 44, height: 44)
            .overlay(...)
    }
}
```

- **命中语义**：心形 overlay 在最上层，44×44 区域内的点击被心形 Button 拦截，不会触发下层行 Button；心形之外的整行（含 gap、列表空白）命中的是行 Button → 行播放/开页。没有 Button 嵌套；与当前“兄弟并列”一样安全，但反馈背景在共同父容器上，覆盖心形。
- **亮带语义**：点行体 → 亮带铺满整行（含心形下方）并延伸到当前行单元格的全部高度；点心形 → 只触发 `FavoriteButton` 的 `.jzPress`/bounce，不触发行亮带/行播放（与旧版一致：旧版点心形不会触发外层 Button）。若老板希望点心形也带一层整行亮带，则需另定（不建议，会弱化“心形是独立动作”）。
- **行高所有权**：行容器必须自己拥有总高（目标 80）与页面边距；List 页要么统一 `.listRowInsets(EdgeInsets())`（或由共享 `SongListSurface` 清零），要么不用 List。否则亮带再宽也盖不到 List 的 22pt 留白。
- **所有行共用**：`JZRowShell`/`RowFeedbackSurface` 只做“整行背景亮带 + 行命中 + 右侧 accessory 槽”，`SongRow`、`RecognizeVersionRowView`、`DownloadRow`（主行+状态行作为一个 height 槽）、`QueueSheet` 行都套它；首页模块行可保留自己的紧凑布局，但也要恢复整行 `.press`（旧版）或套同一反馈壳（推荐二选一后统一）。
- **风险/未验**：这是 SwiftUI 布局设计，不能在本只读轮次用构建/真机验证；需在实现轮做真机/模拟器验证：① 心形点击是否绝不触发 `onTap`（含长按/滑动起手）；② 行 Button 的 AX frame 与心形按钮不重叠导致 VoiceOver 顺序/焦点问题；③ List 行 `.listRowInsets(EdgeInsets())` 后 `swipeActions`（下载）与 separator 位置是否变化；④ 亮带在 List 复用/滚动时是否残留（`JZRowActionGate` 全局 pending 已处理快速连点）。这些必须进实现轮的判据/UI 用例，而不是“看着像”。

---

## 6 收藏按钮专题（旧 vs 新，精确值 + 视觉证据）

| 位置 | 旧版实际 | 新版实际 | 差异 | 证据 |
|---|---|---|---|---|
| 列表行 | glyph **16pt** `.system(size:16, weight:.regular)`；命中 `minimumTapTarget` 44×44；位于 trailing 内、时长后 4pt；可见右边距≈34pt（页 16+内 4+心形留白 14） | glyph **22pt**（`Typography.title` = title2 22 **semibold**）；命中 44×44；行外兄弟、时长后 8pt；可见右边距≈27pt（页 16+留白 11） | 视觉线性 +37.5%、面积 ×1.89，且字重 regular→semibold 更显大；更贴右 7pt；亮带不覆盖 | 旧 `Components.swift:170-183`；新 `FavoriteButton.swift:32-43`；旧 a02_fav（心形 46px@3x=15.3pt）；t156（30px@1.385=21.7pt） |
| 迷你条 | glyph **16pt** medium；`frame(width:38,height:44)`；`HStack spacing 4`；右侧 4 键总宽 38+38+44+38+3×4=170pt（左边距 8/右 4） | glyph **22pt semibold**；`44×44`（`FavoriteButton`）；`HStack spacing 0`；右侧 4 键 44×4=176pt；右边距 4/左 8 | 心形 +37.5% + 字重 medium→semibold；键组 +6pt，标题区 −6pt | 旧 `MiniPlayerBar.swift:28-61,72-87`；新 `MiniPlayerBar.swift:67-95,160-214`；t156 / 旧 a02_fav |
| 播放页 4 快捷 | 心形图标 `.title3` = **20pt** regular；4 等分 `itemWidth=max(56,(w−32)/4)`；左右 margin 16；项高 52 | 心形 `favoriteSize=22` **medium**；其他 20；4 等分、左右 margin 12；项高 `max(44,52)=52` | 心形 +2pt（+10%）+ regular→medium；4 键组内容宽 +8pt；心形中心约左移 3pt（402pt 屏旧中心≈62.3pt 归一到 390pt≈60.8pt、390pt 屏新中心≈57.8pt，约 −3pt） | 旧 `NowPlayingView.swift:863-932`；新 `QuickActionsRow.swift:36-48,52-73,128-133`；`PlayerStyle.swift:12`；旧 `10-favorited.png` 心形 x158–213/1206；t158 心形 x66–94/540 |
| 收藏页头图 | 96×96 渐变 + 白色 34pt 心（非按钮，无文字标签） | 96×96 渐变 + 白色 34pt 心（非按钮，无文字标签） | **未变** | `LibraryView.swift:183-227`；`FavoritesScreen.swift:66-95`；t156 / 旧 a02_fav |
| 是否带文字标签 | 列表行/迷你条：只有心形图标，无可见文字（仅 VoiceOver label「收藏/取消收藏」）；播放页快捷：图标下方有「收藏/已收藏」文字（caption2 11pt）；收藏头图：无标签 | 列表行/迷你条：只有图标，无可见文字（VoiceOver「收藏/已收藏」）；播放页快捷：图标下方「收藏/已收藏」（11pt）；收藏头图：无标签 | 可见标签位置未变；列表/迷你没有“标签导致变大”的问题，变大来自字形/字重 | `FavoriteButton.swift:42-43`；`QuickActionsRow.swift:55-62,136-141`；旧 `Components.swift:181`、`NowPlayingView.swift:868,921-924`；t156/t158 |
| 说明注释 | — | `FavoriteButton.swift:10` 写“图标 22pt（Typography.title）……旧版对齐”；`QuickActionsRow` 读 `favoriteSize=22` | 注释与旧版实际不符；`Typography.title` 22 不是旧版心形值 | 对照 `Components.swift:173`、`MiniPlayerBar.swift:80`、`NowPlayingView.swift:915`；t160 为收藏→播放页转场帧，尺寸以 t158 为准 |

**结论**：老板说“收藏按钮有点太大”是准确的，而且不是某一个页面；**列表行/迷你条 22 vs 16**贡献最大（视觉面积接近 2 倍），播放页 22 vs 20 是次要的 +10%。建议先按旧版精确值改：列表行/迷你条 16pt、播放页 20pt，命中区保 44（迷你 38×44 或 44×44 可按无障碍取舍）；`FavoriteButton` 应显式接收尺寸/场景（list/mini/header 不共用同一 22），不要再拿 `Typography.title` 当心形尺寸。若老板觉得 16 太小，再在 16–18 之间拍板，而不是保留 22。

---

## 7 封面缺失专题（数据 vs 渲染）

### 7.1 旧版：缺图有兜底

- `SongArtwork` 永远先画 52（或模块 46）槽；任务里 `await CoverImageCache.shared.image(for: song)`（`Components.swift:66-80`）。
- `CoverImageCache.image(for:)`：本地封面 → `CoverResolver.coverURL(for:)` → 失败再 `coverURLIgnoringOriginal` → 直连 `song.picURL`（`CoverImageCache.swift:333-368`），带重试。
- `CoverResolver`：`picURL` 有就直接用；nil 时按 QQ → 酷狗 → 网易 → iTunes 搜索严格匹配（`CoverResolver.swift:63-137,153-200`），3 并发、缓存、超时、去重。
- 需求里也记录了旧版封面策略“四平台图床 + iTunes 兜底”“酷我两成无图、酷狗旧图床假 200”（`2026-12-12-iOS重写-需求文档.md:871`）。

### 7.2 新版：缺图直读 + 无兜底 + 快照永驻

| 数据源 | 新实现 | 结果 | 证据 |
|---|---|---|---|
| 酷我热歌榜（模块/整页） | `coverURL: nil`（明确不解析假图） | 永远无图；模块还隐藏槽 | `KuwoChartParser.swift:10,40`；t260/t270 |
| 网易热歌榜 | `album.picUrl` → 有图 | 视频可见行有图 | `NeteaseDiscoverParser.swift:154-177`；t270/t278 |
| B 站榜 | `mv_cover`（可 nil） | 有则显示，无则模块隐藏槽 | `BiliChartParser.swift:10,111` |
| 网易搜索 | `coverURL: nil` | 该来源收藏/最近/播放页永久占位 | `NeteaseSearchParser.swift:20-31` |
| 酷我搜索 | `coverURL: nil` | 同上 | `KuwoSearchParser.swift:14-24` |
| QQ 搜索 | `albummid` 拼封面 | 有图 | `QQSearchParser.swift:18-32` |
| 酷狗搜索 | `trans_param` 封面 | 有图 | `KugouSearchParser.swift:18-31` |
| 收藏/最近 | 存 `DisplayedTrack` 快照（含 nil coverURL）；无回填 | nil 永驻；不因播放/重开而补 | `LibraryModels.swift:4-14,49-52,80-84` |
| 渲染 | `RemoteImage` 只加载传入 URL；idle/loading/failed 都占位；无跨源兜底、无重试 | 有 nil/失败即占位 | `RemoteImage.swift:61-112` |
| 播放页 | 封面 `RemoteImage(urlString: model.current?.coverURL)`（`CoverPane.swift:88`）；事实胶囊/系统正在播放同样依赖 track.coverURL | 同一 nil 传播到播放页/锁屏（`PlaybackEngine.swift:364-371` 的 `NowPlayingItem.artworkURL = item.coverURL`） | `CoverPane.swift:88,187`；`PlaybackEngine.swift:364-371` |

**视频中的实际对应**：
- t156 收藏行《你比从前快乐》平台胶囊「网易云音乐」、无封面；t158 播放页同曲无封面；t174/t260 最近卡《你比从前快乐》《晴天》占位，《海阔天空》有图；t260 酷我模块全无封面，网易模块有封面。  
- **推断（高置信）**：该收藏与最近中的《你比从前快乐》来自网易搜索（NeteaseSearchParser 返回 nil）；《晴天》（Lucky小爱）来自酷我/网易搜索之一（nil）；《海阔天空》来自有封面来源或旧缓存。因为旧版会兜底，所以旧版 Kuwo 榜与收藏行都有封面（map1、a02_fav 可证）；新版没有兜底。若收藏是从网易热歌榜（有 album.picUrl）加的，则应已有封面；视频中无封面，故更可能来自搜索或历史旧快照。**未能从设备读取 Favorites.json 逐条确认**（只读边界：不碰手机）。
- “网易热歌无封面”在 t270/t278 **未复现**：可见的网易热歌/网易模块行都有封面。可能是个别行无 album.pic 或远程加载失败，或老板看到的是网易来源的搜索结果/收藏。列入未确认项。

### 7.3 结论

- 只修列表布局不能解决“无封面”：必须决定**封面引擎**（旧 `CoverResolver` 的 v3 单源移植）或**数据补全**（解析/迁移/回填）。同时 `DiscoverHomeChartRow` 必须固定占位槽，不能让“无图”变成“排布不同”。
- 注意与 v3 既有 D11/“不拿解析/假图充数”口径的冲突：旧版 `CoverResolver` 会跨源搜索并严格匹配，本质是“用其他平台搜索结果补图”，不是假图，但会多发请求（旧版最多 3 并发、缓存 300、超时、iTunes 兜底）。这需要老板确认是否恢复这一行为及网络/耗电成本。
- 还有一个“一套引擎”问题：如果只在 `SongRow` 里做封面兜底，播放页/锁屏/MiniPlayer 仍无图。封面解析应在**一个共享封面能力**里完成（Domain/Platform 端口 + 缓存），由行、播放页、NowPlaying 共同消费；或把解析后的 coverURL 写回统一的展示/快照源，而不是各视图各写一套。

---

## 8 结构性建议（唯一源 + 怎么防再犯）

### 8.1 唯一源清单

| 能力 | 现状（多源/错源） | 建议唯一源 | 落点/闸 |
|---|---|---|---|
| 标准歌曲行布局 + 点击反馈 | `SongRow`、`DiscoverHomeChartRow`、`RecognizeVersionRowView`、`DownloadRow`、`QueueSheet` 行、B站整页 6 套 | **`JZRowShell`/`SongRow`**：一个行容器（整行亮带 + 行命中 + 右侧 accessory 槽 + 行高/边距）；变体只换内容/尾部，不换反馈与宽度契约 | `JZUI/RowButton.swift` + `Library/SongRow.swift`；静态闸：列表视图不得自建“封面+标题+尾部”行；允许清单只留首页模块/队列/下载/识曲版本 |
| 列表页容器/inset | 3 套：ScrollView+LazyVStack、List 默认 inset、List+自定义行；Favorites 72 vs Recent 94 | **`SongListSurface`**（或统一 List 包装）：页面 16、行 inset 0、行高由行组件给、分隔线/滚动/刷新统一；各页只给 header/content，不再各自 `.padding(.horizontal,16)` / `.listRowInsets` | `JZFeatures/Shared` 或 `JZUI`；用 UI 断言锁行距（见 §8.3） |
| 行高/几何令牌 | `ChromeVisualTuning` 有 72/52/17/15/13；但总高、页边距、行内 padding、rank 宽、心形 16/20 不在同一处 | 扩 `ChromeVisualTuning` / 新增 `RowLayoutTokens`：`rowTotalHeight=80`、`rowArtwork=52`、`pageMargin=16`、`rowInnerHorizontal=4`、`rankWidth=26`、`durationMinWidth=36`、`heartGlyph=16`（list/mini）、`heartPlayer=20`、`heartHit=44` | `JZCore/VisualPolicies.swift` + `DesignTokens`；`VisualPoliciesTests` 锁默认；调参预览同步 |
| 平台短名 | `SongRow` 用 `ShareText.displayName`（全名）；`SearchModel.shortName` 另写一份；`ShareText` 又一份全名 | **`PlatformText.shortName`（JZCore）**：酷我/QQ/网易/酷狗/本地；`SongRow`、Search 状态行共用；`ShareText.displayName` 仅用于分享/播放页事实胶囊/错误文案 | `JZCore/Platform.swift` 或 `PlatformText.swift`；单测 + 静态闸（`SongRow`/列表行不得引用 `ShareText.displayName`；不得再写第二份 switch） |
| 名次格式 | `SongRow`：`"\(rank)"` 宽 22；`DiscoverHomeChartRow`：`%02d` 宽 28；旧版 26 `%02d` | **`RankText.label(rank)` + `RowLayoutTokens.rankWidth=26`**，两处共用 `%02d` | `JZCore`；单测；t278 类截图验收 |
| 封面槽/兜底 | `SongRow` 固定占位但无兜底；`DiscoverHomeChartRow` 条件隐藏；酷我榜/网易搜索 nil；收藏/最近快照 nil | **一个 `CoverEngine`/`TrackArtwork`**：① 所有行固定槽位（无图也占位）；② 封面 URL 解析/兜底（若老板批准恢复）统一在一个端口；③ 行/播放页/NowPlaying 共用同一结果；④ 收藏/最近读取时可重解析或回填（仍单源） | Domain 端口 + Platform 实现 + 缓存；`RemoteImage` 只做显示；静态闸：行内不得条件隐藏封面槽 |
| 收藏心形尺寸 | 列表/迷你 22、播放 22；旧版 16/16/20 | `FavoriteButton(size:)` 或 `FavoriteMetrics`：list/mini=16、player=20、命中 44；`favoriteSize` 默认改 20 | `FavoriteButton.swift` + `VisualPolicies`；单测/截图验收 |
| 点击反馈 | 多套；亮带只主按钮 | `JZRowShell` 统一整行亮带；`JZRowActionGate` 保留全局 0.30s；首页模块恢复旧版 `.press`（或统一套壳）；队列/下载/识曲版本全部纳入 | `RowButton.swift`；UI/录屏判据；静态闸：列表行不得直接 `.plain` 且无反馈壳 |
| 首页模块行 | 条件封面、rank 28、槽 56、圆角 12、无 play、无反馈 | 保留独立紧凑行，但：固定 46 封面槽（无图占位，圆角 8）、rank 26/`%02d`、槽 60、标题 17 medium、副行 12、右侧 play（B 站热度作为可选替代）；`.press` 或 `JZRowShell` | `DiscoverCards.swift` / `DiscoverPagedRows.swift`；t270/t266 对照旧 map1/map2 |

### 8.2 怎么避免各页面再各写一套

1. **组件收口**：`SongRow` 是唯一标准歌曲行；`JZRowShell` 是唯一反馈/命中容器；`SongListSurface` 是唯一列表页容器。其他页面只允许“传参/换尾部”，不允许复制 HStack 布局或自带亮带。
2. **三类明确例外要登记并收口**：首页紧凑模块行（无爱心/无胶囊/有热度）、队列/下载的专用行、识曲版本行；它们也必须套 `JZRowShell` 的反馈/高度/槽位约定，不能继续“裸 Button + 自己的 padding”。
3. **加闸（不是写注释）**：
   - **静态闸 G-RowSingleSource**：`JZFeatures` 中凡出现 `Image/RemoteImage` + `Text(title)` + 尾部元信息的列表行，必须调用 `SongRow`/`JZRowShell`（白名单：`SongRow.swift`、`DiscoverCards.swift` 的 `DiscoverHomeChartRow`、`RecognizeVersionRow.swift`、`DownloadRow.swift`、`QueueSheet.swift`）；新文件绕过即红。
   - **静态闸 G-RowPlatformLabel**：`SongRow`/列表行文件不得出现 `ShareText.displayName`；短名只能来自 `PlatformText.shortName`；`SearchModel.shortName` 删除或改为调用同一源。
   - **静态闸 G-CoverSlot**：列表行不得出现“coverURL 为空则不渲染封面”的条件（`if let cover` 必须包在固定 52/46/44 槽内部，占位仍占位）；`KuwoChartParser` 等返回 nil 的行必须由统一封面组件占位。
   - **单元测试**：`RowLayoutTests` 锁行高 80、rank 26/`%02d`、短名映射、心形 16/20、槽位 52/46；`VisualPoliciesTests` 更新 `rowMinHeight` 语义（总高 80 或内容 72+行 padding 8，二选一并锁死）。
   - **UI 断言**（现有 136 条 UI 基础上加）：在 Favorites/Search/Artist/Chart 各取两行，断言行 frame 高度/行距为 80；对长标题/长专辑 fixture 断言行内文本可见范围或截图基线；对“心形点击不播放”用 UI 断言（当前 `FavoritesUITests` 只断言取消收藏后行消失，没有显式“点收藏不打开播放页”；建议补一条 `tap favorites.row.favorite` → 仍在收藏页、无 `player.close`）。
   - **录屏验收**：60fps 录屏“点行（主体）→ 亮带铺满整行含爱心；点心形 → 仅心形 press/bounce，不播行”，作为动效门；2s 抽帧不够。
4. **不要用临时方案**：
   - 不要在 7 个 List 页面逐个加 `.listRowInsets`（这是 7 个特判）；应由 `SongListSurface` 统一。
   - 不要在收藏页把胶囊单独改短（这是页面特判）；应改 `SongRow` + `PlatformText`。
   - 不要在酷我模块单独补占位（页面特判）；应让 `DiscoverHomeChartRow` 固定槽 + 封面引擎统一。
   - 不要给心形加一个“排除在亮带外也不闪”的补丁；应把反馈容器边界移回行容器。
   - 这些改法本身都能通过加闸/单测防再犯；否则下一次改另一行又会分叉。

### 8.3 影响面（需要同步回归）

- 共享组件：`SongRow`、`FavoriteButton`、`JZRowButton`、`RemoteImage`、`DiscoverHomeChartRow`、`DiscoverPagedRows`、`DownloadRow`、`RecognizeVersionRow`、`QueueSheet`、`MiniPlayerBar`、`QuickActionsRow`；`ChromeVisualTuning`/`VisualPolicies`/`DesignTokens`。
- 页面：发现首页 3 个模块、榜单 2 页、歌单 2 页、歌手页、最新单曲、B 站整页、搜索、收藏、最近、下载、识曲（版本/历史）、播放页、迷你条、队列。
- 数据/引擎：`PlatformText`（新增或等价）、`ShareText` 使用面、`SearchModel.shortName`、`KuwoChartParser`/`NeteaseSearchParser`/`KuwoSearchParser`（若补图）、`FavoriteEntry`/Recent 快照读取、`CoverResolver`/`CoverImageCache` 的 v3 移植（若批准）。
- 测试：`VisualPoliciesTests` 锁 72/52；`TuningUITests` 正式分支；`TuningSections` 行高滑杆 56–88；`FavoritesUITests`/`SearchFocusUITests`/`DiscoverUITests`/`RecognizeUITests`/`DownloadsUITests`/`PlayerUITests`/`SystemSurfaceUITests`；现有大量 `revealRow`/滚动辅助对行高敏感，行高从 72/94 统一到 80 后需复核 `maxSwipes` 与可见带。
- 调参：`ChromeVisualTuning.rowMinHeight` 当前语义是 72（行体）；若改总高 80，要明确滑杆代表“总高”还是“行体高”，并同步预览（`TuningSections.swift:131-137`）。
- iPad：M8-S2 尚未施工；若 iPad 复用同一 `SongRow`/`SongListSurface`，现在把契约定对，后面省一套分叉。

---

## 9 冲突 / 需要老板拍板的点

> 每条给推荐项与代价；不建议把问题留给实现时“看着调”。

| # | 待定问题 | 选项 | 推荐/代价 |
|---|---|---|---|
| Q1 | **行高到底以哪个为准**：旧版 80，还是保留新版 72/94 的设计？ | A. 统一 80（旧版实际）；B. 统一一个共同值（如 76/80/84，另行调参）；C. 保持 72 收藏、94 列表（不改） | **推荐 A**：老板说“与旧版不一致”，80 是旧版实测且能同时修掉 List 上下不亮与收藏/列表差 22pt。代价：行高变化 → 全量 UI 滚动辅助/截图基线回归；调参语义改“总高”。若老板觉得旧版 80 偏松，选 B 并给一个统一值，不要保留两套。 |
| Q2 | **“词条显示不完整”要修到什么程度**：旧版也截断长“歌手 · 专辑”。 | A. 恢复旧版宽度/单行（长专辑仍可能 `…`，如旧版 `Hidetake Takaya...`）；B. 副行允许 2 行/自适应行高，保证完整；C. 副行只显示歌手，隐藏专辑；D. 标题优先，专辑移到别处 | **推荐 A 作为“对齐旧版”的底线**，再问老板是否要 B（行高会随内容变/列表更松）或 C（信息减少）。若目标只是“别比旧版更早截断”，A 足够（胶囊短名 + 宽度恢复后标题区 125→161/91→127）。若要求“一律完整”，必须选 B/C，这是行为变化，需改需求/验收。 |
| Q3 | **收藏心形尺寸**：旧版 16（列表/迷你，regular/medium）/20（播放，regular）；当前列表/迷你 22 semibold、播放 22 medium。 | A. 精确旧版：列表/迷你 16 + 原字重、播放 20 regular，命中 44；B. 折中：列表/迷你 18、播放 20；C. 保持 22（仅列表/迷你缩到 18） | **推荐 A**（“太大”直接按旧版实测值；线性/面积/字重一起回去）。代价：16pt 点击目标仍靠 44 命中，无障碍不降；若老板仍觉得小再升到 18。播放页 20 可单独保留旧值。若选 B，字重也应回 regular/medium，不要 semibold。 |
| Q4 | **点击反馈的语义**：点心形时是否也要整行亮带？ | A. 跟旧版：点行体 → 全行亮带（含心形下方）；点心形 → 仅心形 press/bounce，不播行；B. 点心形也铺整行亮带（但只收藏不播放） | **推荐 A**：与旧版一致，也让“点心形”与“点行”反馈可区分。代价：需要把反馈容器上移到行容器（§5.5），并接受“心形自己的反馈较小”。 |
| Q5 | **B 站整页**：旧版是专用行（无胶囊/无时长/无爱心，有 play 三角，标题很宽）；新版复用 SongRow，加了“B站”胶囊、热度、爱心。 | A. 保留新版功能（爱心+热度+胶囊），接受标题≈104pt（或改成“无胶囊、保留热度+爱心”以让出 36pt）；B. 完全回旧版专用行（去爱心/胶囊，只留热度或 play），标题≈239pt；C. 用 SongRow 但只在 B 站页隐藏平台胶囊、热度放副行 | **推荐 C 或 A-改**：保留 v3 的“榜单行可收藏”能力，但别同时塞胶囊+热度+爱心把标题挤到 104pt。若老板坚持“B 站与旧版一致”，选 B（会去掉 M6 新加的 B 站心形，需要确认不丢 v3 功能）。 |
| Q6 | **封面兜底**：是否恢复旧版跨源 `CoverResolver`（QQ/酷狗/网易/iTunes 严格匹配），还是只保证占位/补能拿到的字段？ | A. 恢复一套 v3 CoverResolver（单源引擎）；B. 不跨源搜索，仅接受数据源自带封面 + 固定占位；C. 解析阶段尽量多取（如网易搜索/酷我搜索/酷我榜是否有可用封面字段）后仍无则占位 | **推荐 A 或 C+A**：老板要“有封面”，旧版靠的就是 A；但 A 会多网络请求/耗时，需老板确认成本；C 若接口能直接拿图更省，但可能仍覆盖不了酷我榜（旧版靠 A）。**不能**在无 A/C 的情况下承诺“都有封面”。同时无论选哪个，模块行必须固定占位槽。 |
| Q7 | **队列 / 下载是否纳入本轮“列表对齐”**：当前队列完全另一套（无封面/序号/时长/反馈），下载是主行+状态行。 | A. 全部纳入：队列回旧版结构（44 封面/序号/15+12/时长/整行亮带），下载回单行或保留两层但整行反馈；B. 只修标准 SongRow 列表，队列/下载登记为下一批；C. 队列保留新版极简、只补整行反馈与封面 | **推荐 A**（“所有歌曲列表”包含它们，且队列在旧版差异最刺眼）；代价：队列/下载用例改动较多；若排期不够选 B/C 并明确写“本次未对齐”。下载单行 vs 两层状态是产品信息密度选择，建议与老板确认（旧版单行 80，信息全在右侧两行；新版更可读但更高）。 |
| Q8 | **平台胶囊全名 vs 短名**：旧版短名；新版全名（“网易云音乐”等）。 | A. 全列表统一短名（旧版）；B. 保留全名，另改布局（减其他元素/两行副行） | **推荐 A**：旧版实测且是截断最大单一因素；全名只保留在分享/播放页事实胶囊。若老板偏爱全名，则 Q2 必须选 B/C 并接受更少标题空间。 |
| Q9 | **顶部“收藏”页心形/头图**：96/34 是否动？ | A. 不动（旧版一致）；B. 如需更小，另行调 | **推荐 A**：不是按钮，也不是本次“太大”的来源。 |
| Q10 | **调参入口已移除**：`ChromeVisualTuning` 默认值仍可改，但正式包无调参 UI。 | A. 直接改默认值并锁测试；B. 重新开测试包调参 → 老板读数 → 落码 | 若 Q1/Q2/Q3 需要老板“看手感”，选 B（重新开 `JZ_UI_TUNING` 测试包/或调参预览）成本一轮构建；否则 A 更快。 |

---

## 10 未确认项 / 局限

1. **录屏无音轨**：`audio.txt` 全程静音，无法核对老板口述的“窄/宽”具体指哪几屏；本报告按帧+源码推断，列出全部候选。
2. **按压瞬间未捕获**：2s 抽帧与并行会话的 0.5–1s `pm/` 抽帧都没有清晰亮带帧；亮带覆盖率为源码几何推算，需 60fps 录屏/真机按压验证。
3. **旧截图与冻结码版本差**：旧截图 2.4.227/228/229 早于冻结 2.4.234；行高/封面/心形/胶囊关键值在 2.4.229 截图上与冻结码一致，但个别页面（如首页模块排序、歌手页头图样式、播放页布局）可能已有版本差；本报告只把旧截图用于行几何与视觉对照，不把旧截图的所有页面细节当 2.4.234 事实。
4. **“网易热歌无封面”未复现**：t270/t278 可见网易行有封面；只有 `album.picUrl` 缺失或远程加载失败时才占位。老板所指可能是网易来源搜索结果/收藏，或某次加载失败；需设备数据/复现确认。
5. **收藏/最近“哪一首来自哪个来源”未从设备确认**：未读取手机 `Favorites.json`/`RecentPlays.json`（只读边界：不碰设备）；`你比从前快乐` 来自网易搜索是 [推断，高置信]，基于胶囊“网易云音乐”+ `NeteaseSearchParser` nil + 旧版兜底行为。
6. **旧版嵌套 Button 行为未在本轮重测**：旧 `SongRow` 心形 Button 嵌在行 Button 内；当前 v3 注释称“M5 反馈”因此改成兄弟。旧版真机/截图看心形可独立切换，但 SwiftUI 嵌套 Button 的平台行为/无障碍合并需实测；本报告推荐“ZStack 两层并列命中区”而非回退嵌套，但仍需实现轮真机验证。
7. **封面兜底网络成本未测**：旧 `CoverResolver` 多源搜索（最多 3 并发、缓存、超时、iTunes）请求量与耗时未在 v3 网络预算下评估；若恢复，需评估对发现页首屏/收藏页滚动加载的影响。
8. **B 站整页/队列/下载整页无录屏**：这三处结论主要来自源码与模拟器单图；老板实际看到的观感可能还包含未抽到的帧。
9. **行高 80 与 Dynamic Type/AX**：旧版 `@ScaledMetric` 用在部分卡片，行高 `frame(minHeight)` 随文本可能自增；新版 `TuningFont` 走 `UIFontMetrics`，大字号下 80 是否仍不截断未验（旧版也未做 AX 分档）。改行高时需补 AX 大字号检查。
10. **UI-S2 的既有验收口径**：`v3-UI-phase2-plan.md` 的 C9 已把“行高 72/封面 52/平台胶囊/亮带/心形 22”写进已交付结论，并有 `VisualPoliciesTests` 锁 72；本轮若改这些值，属于对已交付 UI-S2 基准的修正，需要同步改计划/测试/判据，不能只改代码。

---

## 11 证据索引（文件:行号）

### 11.1 旧版（`ios/JZMusicHelper/`）

- `Views/Components.swift:18-90` SongArtwork；`:99-202` SongRow（`:117` HStack、`:125-135` rank 26、`:137-139` 封面 52、`:141-145` 标题/layoutPriority、`:150-153` 副行、`:156` Spacer、`:162-187` trailing、`:173` 心形 16pt、`:177-183` 心形按钮、`:190-193` 72+padding 4、`:234-252` PlatformChip 短名、`:757-779` TapFlashBand、`:789-834` RowTapFlash/tapFlashRow、`:557-576` press）。
- `Views/Tokens.swift:31-43` 间距/页边距 16/minTap 44；`:47-53` 圆角；`:57-63` 52/72；`:136-148` 字号；`:152-158` minimumTapTarget。
- `Views/NowPlayingLocate.swift:193-197` `.songListRow()` 零 inset。
- `Views/LibraryView.swift:67-114` 收藏页 ScrollView + 行 Button + 全宽亮带；`:92-104` SongRow/padding/tapFlashRow；`:183-227` 头图 96/34。
- `Views/SearchTabView.swift:417-465` 搜索结果 List；`:432-444` SongRow/padding/tapFlashRow/songListRow。
- `Views/ArtistDetailView.swift:91-115` 歌手行；`:108` 行外 16；`:111` tapFlashRow；`:115` songListRow。
- `Views/ChartSongsView.swift:112-137` 酷我整页行；`:126` leadingRank；`:130` tapFlashRow。
- `Views/NeteaseChartSongsView.swift:79-102` 网易整页行；`:94` leadingRank；`:98` tapFlashRow。
- `Views/BiliChartView.swift:247-292` B 站整页自定义行；`:613-649` B 站模块行。
- `Views/DiscoverView.swift:553-593` 酷我模块；`:600-640` 网易模块；`:647-675` B 站模块；`:686-691` 模块行 page 16；`:921-987` DiscoverSongRow；`:993-1056` PagedRows 60；`:1063-1111` 最近页。
- `Views/RecognizeView.swift:313-325` 其他版本外层 Button；`:398-430` versionRow；`:470-487` 最近识过。
- `Views/NowPlayingView.swift:863-932` 播放页快捷；`:1669-1712` 队列容器；`:1834-1900` 队列行。
- `Views/DownloadsTabView.swift:478-565` 下载 List 清零；`:1206-1257` completedRow（`:1209-1242` 亮带）；`:1381-1478` DownloadRow。
- `Views/MiniPlayerBar.swift:28-61` 迷你条布局；`:72-87` 心形 16/38×44。
- `Services/LayoutRules.swift:463-493` PressTiming 参数；`Services/AppRouter.swift:119-134` RowTap 0.30。
- `Services/CoverResolver.swift:63-137` 封面兜底；`Services/CoverImageCache.swift:333-368` 本地/解析/回退/重试；`Services/KuwoChart.swift:137-150` `picURL=nil`；`Models/Song.swift:14-31` displayName/shortName。

### 11.2 新版（`ios-v3/`）

- `Packages/JZMusicUI/Sources/JZFeatures/Library/SongRow.swift:8-18` 注释；`:69-81` 兄弟结构；`:86-99` rowContent 72；`:102-110` rank 22；`:114-125` 封面 52；`:131-149` 标题/副行；`:151-172` trailing；`:181-201` 胶囊全名；`:216-223` 副行；`:232-239` 常量。
- `.../Library/FavoriteButton.swift:8-13` 注释 22；`:32-43` 图标/44 命中；`:51-52` 44。
- `.../JZUI/RowButton.swift:8-24` 动作门；`:77-91` 亮带背景在 label；`:93-129` 展开/淡出。
- `.../JZCoreKit/Sources/JZCore/Policies/VisualPolicies.swift:8-29` PressTiming；`:165` favoriteSize 22；`:228-233` 行默认。
- `.../JZUI/DesignTokens.swift:7-15` 间距；`:19-26` 圆角；`:33-64` 字体；`.../JZUI/TuningFont.swift:9-23` 动态字体。
- `.../Library/FavoritesScreen.swift:66-95` 头图 96/34；`:169-199` ScrollView；`:173-180` SongRow/padding 16。
- `.../Library/RecentPlaysScreen.swift:104-124` List；`:109-117` SongRow。
- `.../Discover/Shared/DiscoverListScaffold.swift:88-100` header；`:202-229` List/SongRow。
- `.../Search/SearchScreen.swift:222-260` 搜索结果 List；`.../Search/SearchResultRow.swift:24-31`。
- `.../Recognize/RecognizeScreen.swift:27-44` ScrollView+16；`.../Recognize/RecognizeHistorySection.swift:50-64`；`.../Recognize/RecognizeVersionRow.swift:18-61`。
- `.../Download/DownloadsScreen.swift:196-225` List；`.../Download/DownloadRow.swift:47-86`、`:96-111`、`:188-211`、`:284-289`。
- `.../Discover/Home/DiscoverHomeSections.swift:250-286` 模块行；`.../Discover/Home/DiscoverCards.swift:17-19` 44/56；`:186-237` 模块行；`:208-213` 条件封面；`.../Discover/Home/DiscoverPagedRows.swift:4-18,52-61`；`.../Discover/Home/DiscoverBilibiliSection.swift:38-80`。
- `.../Discover/Detail/BiliChartScreen.swift:31-55`；`.../Discover/Detail/ChartSongsScreen.swift:30-45`；`.../Discover/Detail/ArtistDetailScreen.swift:27-43`；`.../Discover/Detail/PlaylistDetailScreen.swift:27-46`；`.../Discover/Detail/NeteasePlaylistDetailScreen.swift:37-62`；`.../Discover/Detail/NewSongsScreen.swift:27-47`；`.../Discover/Shared/DiscoverListControls.swift:18` rank 22。
- `.../Player/QueueSheet.swift:20-27,145-176`；`.../Player/MiniPlayerBar.swift:67-95,160-214`；`.../Player/QuickActionsRow.swift:36-48,52-73`；`.../Player/PlayerStyle.swift:9-12`；`.../Player/CoverPane.swift:88,150-193`。
- `.../JZCore/ShareText.swift:17-25`；`.../Search/SearchModel.swift:209-217` 另一份 shortName；`.../JZCore/Platform.swift:1-13`。
- `.../JZDomain/Discover/Parsing/KuwoChartParser.swift:10,40`；`NeteaseSearchParser.swift:29`；`KuwoSearchParser.swift:22`；`QQSearchParser.swift:20-31`；`KugouSearchParser.swift:21-29`；`NeteaseDiscoverParser.swift:154-177`；`BiliChartParser.swift:10,111`。
- `.../JZUI/RemoteImage.swift:61-112`；`.../JZDomain/Library/LibraryModels.swift:4-14,49-52,80-84`。
- `.../JZCoreKit/Tests/JZCoreTests/VisualPoliciesTests.swift:65-66` 锁 rowMinHeight 72；`.../Player/TuningSections.swift:131-137` 行高滑杆 56–88。

### 11.3 抽帧/对照图（`work/m8-6-shots/`）

| 文件 | 内容 | 对应问题 |
|---|---|---|
| `new-t156-favorites.png` | 收藏页：`吴宗宪 · 吴…`、全名胶囊、无封面、大心形 | 截断/胶囊/封面/心形 |
| `new-t158-player.png` | 播放页：22pt 心形、4 键、无封面 | 心形尺寸/位置、封面 |
| `new-t174-discover.png` / `new-t260-recent-kuwo.png` | 发现/最近：2 张占位、酷我模块全无封面 | 最近封面、酷我模块 |
| `new-t154-downloads-empty.png` | 下载页空态（非数据行；数据行见模拟器 `intent-downloads`） | 下载布局对照 |
| `new-t176-artist.png` / `new-t178-artist.png` / `new-t180-artist.png` | 歌手页：`J III M…`、`给我一首歌的…`、行距 94 | 截断、行距、心形 |
| `new-t266-bili-home.png` / `t270-home-charts.png` | B 站/酷我/网易模块；酷我无封面、网易有封面 | 模块排布/条件封面 |
| `new-t278-netease-chart.png` | 网易整页：rank `1`、`还是会…`、`林达浪/…` | 整页挤压/rank |
| `old-2.4.229-favorites.png` | 旧收藏行：16pt 心、短名胶囊、80 行距、封面兜底 | 旧基准 |
| `old-2.4.229-artist.png` | 旧歌手页行：`酷我` 短胶囊、标题完整、80 行距 | 旧基准 |
| `old-2.4.229-home-charts.png` / `bili-home.png` | 旧模块：46 封面+播放三角、rank 26、60 槽 | 旧模块基准 |
| `old-2.4.229-queue.png` | 旧队列：序号+44 封面+15/12+时长/正在播放 | 队列旧基准 |
| `old-2.4.229-downloads.png` | 旧下载：48 封面、单行 80、右侧时长+音质 | 下载旧基准 |
| `old-2.4.227-player-favorited.png` | 旧播放页：20pt 心、左右 16 边距 | 播放页心形 |
| `old-2.4.227-search-results.jpg` / `old-2.4.228-netease-chart.jpg` | 旧搜索/网易整页：短胶囊、80 行距、rank `01` | 旧标准行基准 |
| `v3-sim-search-results.jpg` / `v3-sim-recognize-*.jpg` | 新版搜索 List 94、识曲版本/历史 72 | 新版行距/反馈缺口 |
| `crop_fav_row.png` / `crop_chart_row.png` / `crop_home_rows*.png` | 2× 放大测量用裁剪 | 像素核对 |

---

## 12 附：建议的实现顺序（供 next 轮拆片，不是本次待办）

1. **先定契约（Q1/Q2/Q3/Q8）**：统一行总高 80、短平台名、心形 16/20、单行/两行副行策略 → 改 `RowLayoutTokens`/`PlatformText`/`FavoriteButton`/`SongRow`（一次性，不加页面特判）。
2. **反馈容器上移**：`JZRowShell`（整行亮带 + 两层并列命中区），`SongRow`/识曲版本/队列/下载接入；List 页统一 `SongListSurface` 零 inset；首页模块恢复 `.press`。补“心形不播行”UI 断言 + 60fps 录屏判据。
3. **发现模块行**：固定 46 槽 + rank 26/`%02d` + 槽 60 + 标题/副行/尾部（play 或热度）统一；B 站整页按 Q5 拍板。
4. **封面引擎（Q6）**：若批准，移植旧 `CoverResolver` 的单一引擎（Domain 端口 + 缓存 + 严格匹配），或补数据字段；同时固定所有封面槽。先补“占位不跳”的静态闸/单测，再接兜底。
5. **回归**：`VisualPoliciesTests`、行几何单测、UI 行距/长标题/心形不触发、全量 136+ 用例（更新滚动辅助）、截图/录屏对照；最后更新 UI-S2 计划/证据口径（本次是对已交付 UI-S2 基准的修正）。

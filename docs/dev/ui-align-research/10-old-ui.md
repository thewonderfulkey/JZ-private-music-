# 旧版 iOS App UI/UX 全量盘点（10-old-ui）

> 子任务：旧版 UI/UX（task-1）｜只读调研、零改动｜2026-12-20
> 事实基准：`ios/JZMusicHelper`（冻结 v2.4.x；`project.pbxproj` 实测 `MARKETING_VERSION = 2.4.234`、`CURRENT_PROJECT_VERSION = 412`、`IPHONEOS_DEPLOYMENT_TARGET = 17.0`、`TARGETED_DEVICE_FAMILY = "1,2"`）。00-brief 写的“v2.4.231 前后”与实测 2.4.234 有 3 个小版本差，以代码实测为准。
> 辅助证据：`Assets.xcassets`、`LaunchScreen.storyboard`、`Info.plist`、`ios/SelfTest/main.swift`（UI 参数断言）、`docs/ios/mockups/*.png`（预演图，注意多数是早于最终代码的旧稿）。
> 边界：本表只做**旧版**盘点；v3 逐屏现状见 `20-v3-ui.md`。文中标 `v3:` 的是本次顺手核过的点（`JZUI/*`、`AppTab`、`RootShellView`、`PlayerScreen/CoverPane`、`DiscoverHomeSections`、`App/Resources/{Info.plist,Assets.xcassets}`），未标的不代表 v3 有/无。
> 建议口径：每条给“建议 · 归类”；**归类** = `纯视觉` / `前端交互` / `需动底层`；**建议** = `对齐`（旧版是事实基准、建议保留/复刻） / `可选` / `拍板`（旧版内部或与设计稿打架） / `登记`（记录现状） / `清理`（死代码/不一致）。不做最终裁决。
> 证据等级：全部为 **static-read**（代码/资产/预演图）；未真机/模拟器实测；时长均为代码常量，实际手感受系统动画曲线与设备影响。
> 字段说明：`00-brief §5` 要求每条带“v3 现状 + 差异类型 + 影响与建议”。因 `20-v3-ui.md` 已独立全量盘点 v3，本表**不重复造第二份 v3 事实**：每条给“旧版事实 + 建议 + 归类”，已核 v3 的点标 `v3:`，旧版独有/已核差异集中在 §14（O）；lead 汇总时按编号与 `20-v3-ui.md` 对齐。
> 条目数：**306 条** = G 36 + FB 29 + NAV 18 + D 33 + S 19 + P 34 + L 14 + W 32 + R 16 + Z 14 + T 17 + X 28 + O 16。

---

## 0 一页速览（先看这 20 条）

1. **版本/工程**：2.4.234 (412)，iOS 17.0，iPhone+iPad，**仅竖屏**（`Info.plist:37-40` 无 `~ipad` 旋转键），39 个 Views 文件 + 10 张 PNG 资产，无自定义字体、无书法/印章/山水图片。
2. **色**：纸 `#FAF8F3` / 浮纸 `#FFFDF8` / 朱砂 `#B03A2E`（浅）；`#0E0D0B` / `#1B1916` / `#FF8A76`（深）。旧版**全 App 无系统材质**（无 `.regularMaterial`/`.ultraThinMaterial`），全部实色/渐变/轻阴影。
3. **图标**：`AppIcon.png` 1024 RGB 单图 = 纸底 + 黑色耳机标（**无深色/Tinted 变体**）；`LaunchScreen.storyboard` 同一耳机标 150pt 居中；Splash 用矢量路径重画同一耳机（`SplashMarkPath.swift`）。
4. **开屏运行事实**：静帧停 **0.72s**（`0.12` 起始延迟 + `0.60` 静帧）+ 圆形揭开 **0.54s** = **约 1.26s**；点一下即跳过；开屏期间**强制浅色**；**不响应 Reduce Motion**（`SplashView.swift:40,82,89-103,127-141`）。
5. **5 Tab**：发现 / 收藏 / 识曲 / 下载 / 设置（`AppRouter.swift:17-19`）——**不是**设计总纲与预演图的“发现/搜索/识曲/下载/资料库”。搜索在发现页内；助眠在发现页左上侧栏。
6. **底栏**：自绘 58pt 纸底 + 0.5pt 分割线；选中项朱砂 10% 胶囊（`matchedGeometryEffect` 滑动）+ 图标换实心 + **只在选中时出文字**；下载徽标 99+；触觉 selection；bounce。
7. **按压**：按钮默认 `scale 0.95 / dim 0.78`，最短可见 **0.16s**；列表行**松手后**亮带从 52% 宽铺到 100%（`easeInOut 0.16s`、`18%` 主色）、0.17s 淡出；点歌/开播放页延后 **0.30s**。**只有短按**，没有“长按慢铺 0.55s / 0.22s 延迟”。
8. **触觉**：`Haptics` 11 个方法（light/medium/selection/notification）；实际 40+ 调用点；`scrubTick`（进度拖动）**定义了但从未调用**；下载开始给 `success`；下载完成只有本地通知、无触觉。
9. **播放页**：**深色**（黑底 + 封面 46pt 模糊 + 三停黑渐变）；封面圆角 22 + 投影；白色 64pt 圆形播放键；4 个快捷按钮（收藏/下载/歌词/音源）；底行四角 = 模式/上一/播放/下一/队列；2pt 白进度带（0.20 轨 / 0.34 缓冲 / 12pt 圆点）；下滑 56pt 或预测 170pt 收起；**双击**封面进歌词、双击歌词/黑底回封面。
10. **歌词**：当前行 `title2 bold`（大/特大三档），非当前行 **45% 白**（不是设计的 55%）；逐字 30fps、每词 140ms 混色；浏览 4s 后自动回当前；有“慢一点/归零/快一点”（±200ms，夹 ±2000ms，按歌记忆）与“回到当前”胶囊。
11. **识曲**：三拍舞台 236pt 高：聆听 = 3 圈声波（1.5s/圈、错峰 0.42s、1→1.55、透明度 0.32→0）+ 24 根径向电平（3→15pt）+ 12s 倒计时环；辨认 = 204pt 雷达弧（1.1s/圈、18% 弧长）；结果 = 0.55s 脉冲；失败 = 0.36s 抖 3 下 ±6pt；每拍对应 medium/success/warning/error 触觉。
12. **定位当前播放**：搜索/收藏/下载/榜单/歌单/歌手页有 `scope`“定位”胶囊；滑行计划 = 先跳到 `target-7` 行 → 24ms → 0.38s `smooth` 居中；目标行朱砂 0.14 底 + 3pt 左条，1.6s 后 0.45s 淡出；找不到时底部 Toast 1.8s。
13. **发现页实际模块顺序**：搜索胶囊 → 网易 Banner（148pt、4s 自动轮播）→ 歌手大全（12 个 64pt 圆头像）→ 最近播放（104pt 卡，最多 8）→ 我的歌单（300×100 模糊卡）→ 最新单曲（300×100 模糊卡，前 3 头像叠放）→ 酷我热歌榜（3 行/页分页，21 首）→ 网易热歌榜（同上）→ Bilibili 全站音乐榜（第 N 期，21 首）→ 歌单广场（酷我 8 张 + 网易一行 8 张）。
14. **没有的**：长按菜单 / 全局左滑（旧版 **0 处 `contextMenu`/长按手势**；左滑仅下载行与导入歌单 `onDelete`）；自定义页面转场（除系统 push/fullScreenCover/sheet）；`matchedTransitionSource`/zoom；列表 shimmer；全局离线横幅；独立“关于”页；「编辑精选 / 猜你喜欢」。
15. **设置**：`Form` 11 组（外观/播放/存储/歌单/心动模式/歌词/播放缓存/识曲/下载/数据/关于）；无独立关于页；无多人说明；播放诊断显示“最近 2000 条”但设置入口写“最近 200 条”（`SettingsView:63` vs `:309`，`AudioPlayer.swift:38` 实为 2000）。
16. **助眠**：入口只在发现页左上侧栏（`line.3.horizontal`）→ 推入 `SleepView`；84 个音效 / 8 分类 / 6 内置组合；2 列瓦片（左 52pt 朱砂块、右上 11pt 滑杆）；底部混音条（46pt 朱砂圆播放）；定时 15/30/60/90 + 自定义 1–720 分钟；进入助眠隐藏 MiniPlayer 并暂停音乐。
17. **搜索**：**自定义**胶囊搜索框（非 `.searchable`）+ 4 个范围胶囊（综合/歌名/歌手/专辑）+ 280ms 联想下拉（最多 8 条，最大高 330）+ 平台状态行（数量/暂无/超时）+ “已隐藏 N 首无音源” + 查看更多；最多 400 条。
18. **我的歌单/导入**：发现页“我的歌单”区 + `MyPlaylistsView` + `MyPlaylistDetailView`（96 封面、排名行、删除）+ 设置→导入歌单（粘贴 4 家分享链接）；**v3 当前“导入歌单”是占位文案**（`SettingsSectionStorage.swift:85,88`），旧版这一整块 UI 属于旧版独有。
19. **旧版死代码（建成未用）**：`RowPressButtonStyle`、`ImportBrowserView`、`PendingFeatureRow`、`Tokens.Motion.coverToggle / perCharacterSeconds / micPress`、`Radius.playerArtwork(20) / artworkLarge(16)`、`Size.playButton / transportButton`、`Haptics.scrubTick`、`LaunchMark`（light/dark 图片集）、`FontRole.pageTitle / navInline`、`LayoutRules.isWide`（仅测试用）、`DiscoverView` 的 `Color(hex:)`。
20. **旧版实现与 `docs/ios/IOS-UI-DESIGN.md` 大面积冲突**：Tab 集、搜索形态、App 图标、开屏时长/形态、播放页风格、按压时序、长按/左滑、MiniPlayer 材质、iPad 等——逐条见 §16；预演图（00–05）也多是更早一版设计，不能当最终观感基准。

---

## 1 覆盖面与文件地图

### 1.1 工程事实（`ios/` 根与 `project.pbxproj`）

| 项 | 实测 | 证据 |
|---|---|---|
| App 版本 / Build | `2.4.234` (412) | `JZMusicHelper.xcodeproj/project.pbxproj`（target 配置；project 级为 1.0） |
| 最低系统 | iOS 17.0 | 同上 |
| 设备族 | iPhone + iPad（`1,2`） | 同上 |
| 方向 | iPhone 仅竖屏；无 `UISupportedInterfaceOrientations~ipad`（iPad 也仅竖屏） | `Info.plist:37-40` |
| 显示名 / Bundle | `JZ 音乐` / `com.jz.musichelper` | `Info.plist:7-8`、`project.pbxproj` |
| 启动屏 | `UILaunchStoryboardName = LaunchScreen`（含 `~ipad`） | `Info.plist:33-36`；`LaunchScreen.storyboard` |
| 后台/文件 | 后台音频；Files 共享 + 原地打开；可“共享到 JZ 音乐”打开音频（Alternate） | `Info.plist:41-75` |
| 麦克风 | 文案“只采集几秒环境音，录音不会保存，也不会上传” | `Info.plist:76-77` |
| ATS | 任意加载（四家接口/CDN 有 http） | `Info.plist:80-84` |
| 版本差异 | 无 iOS 18 三变体 AppIcon、无 Live Activity/灵动岛、无 AppIntents 外的新系统面 | 资产清单；全仓无 `ActivityKit` |

### 1.2 Views/ 39 个文件地图

| # | 文件 | 对应屏幕/组件 | 入口/说明 |
|---|---|---|---|
| 1 | `ArtistDetailView.swift` | 歌手详情页（88pt 圆头像、热门歌曲、分页“显示更多”、搜索本页、定位） | 歌手大全/发现/播放页歌手 → push 或 sheet |
| 2 | `ArtistDirectoryView.swift` | 歌手大全（分类胶囊、字母条、3 列头像墙、固定搜索头、下拉刷新） | 发现“查看全部” |
| 3 | `BiliChartView.swift` | Bilibili 全站音乐榜页 + `BiliChartMiniRow`（发现页 3 行卡） | 发现“查看全部” |
| 4 | `ChartSongsView.swift` | 酷我榜单歌曲页（平台矢量标、排名行） | 发现酷我热歌榜“查看全部” |
| 5 | `Components.swift` | 公共组件：`SongArtwork`/`SongRow`/`OriginalBadge`/`PlatformChip`/`StatusLine`/`PlatformStatusRow`/`MediaCard`/`EmptyStateView`/`SkeletonRows`/`ToastView`/`SectionHeader`/`PendingFeatureRow`/按压样式/`TapFlashBand`/`RowTapFlash`/`TextSegmentedTabs` | 全局 |
| 6 | `DiscoverBanner.swift` | 发现页网易 Banner 轮播（148pt、4s 自动、圆点、caption 过滤） | 发现顶部 |
| 7 | `DiscoverCards.swift` | 卡片与骨架：`RemoteArtwork`/`RemoteSquareArtwork`/歌单卡/歌手圆头像/网格卡/播放量徽标/`FilterPill` 等 | 发现/歌单广场/歌手大全 |
| 8 | `DiscoverSidebar.swift` | 侧栏按钮（`line.3.horizontal`）+ 左侧 300pt 浮层（助眠入口） | 发现页 `topBarLeading` |
| 9 | `DiscoverView.swift` | 发现页整屏 + `NewReleaseCard` + `DiscoverSongRow` + `PagedRows` + `RecentPlaysView` | 默认 Tab |
| 10 | `DownloadLocationView.swift` | 设置 → 保存位置（文件夹列表/新建/保存/恢复默认） | 设置 → 下载 → 保存位置 |
| 11 | `DownloadSheet.swift` | 下载音质/取源确认 sheet（5 阶段） | 播放页/下载入口 `downloadFlow.isPresented` |
| 12 | `DownloadsTabView.swift` | 下载 Tab（头图/摘要/歌手筛选/搜索/三段列表/批量条/导入菜单）+ `DownloadRow` + `UnresolvedListSheet` + `FileStateDot` + `ArtistPickerSheet` + `DownloadRowActions` + **`ImportBrowserView`（不可达）** + `DocumentPickerPresenter` | 下载 Tab |
| 13 | `Haptics.swift` | 触觉封装（11 方法） | 全局 |
| 14 | `JZTabBar.swift` | 自绘 5 格底栏（58pt、胶囊、徽标）+ `JZTabBarMetrics` | 全局底部 |
| 15 | `LibraryView.swift` | 收藏 Tab（`FavoritesView`）+ 疑似重复复核 sheet | 收藏 Tab |
| 16 | `MiniPlayerBar.swift` | 迷你播放条 + overlay 注入 + 列表底部留白 | 全局（助眠页隐藏） |
| 17 | `MyPlaylistViews.swift` | `MyPlaylistCard` / 我的歌单列表 / 歌单详情 / `ImportPlaylistView` | 发现→我的歌单；设置→导入歌单 |
| 18 | `NeteaseChartSongsView.swift` | 网易热歌榜页 | 发现网易热歌榜“查看全部” |
| 19 | `NeteasePlaylistView.swift` | 网易歌单详情页 | Banner/网易歌单卡 |
| 20 | `NewSongsView.swift` | 最新单曲页 | 发现“查看全部” |
| 21 | `NowPlayingLocate.swift` | `SongLocator` + “定位”胶囊 + 行高亮 + Toast + `songListRow/songListSurface` | 列表页通用 |
| 22 | `NowPlayingView.swift` | 播放页（封面/歌词/快捷 4 键/进度/传输/更多菜单/歌手选择）+ `PlayerQueueSheet` + `QueuePlayingBars` | `fullScreenCover` |
| 23 | `PlayAllButtons.swift` | “播放全部 / 随机”按钮组 | 收藏/歌单/歌手/榜单 |
| 24 | `PlaylistDetailView.swift` | 酷我歌单详情 | 发现歌单卡 |
| 25 | `PlaylistSquareView.swift` | 歌单广场（酷我/网易分段 + 热门/最新 + 3 列网格） | 发现“查看全部” |
| 26 | `ReadableWidth.swift` | 宽屏限宽 700 居中 modifier | 多页 |
| 27 | `RecognizeStage.swift` | 识曲舞台（6 相位 + 声波/频谱/雷达/脉冲/抖动） | 识曲 Tab |
| 28 | `RecognizeView.swift` | 识曲 Tab（听 12/15/20 秒、结果卡、其他版本、最近识过） | 识曲 Tab |
| 29 | `RootTabView.swift` | 根壳：5 Tab 页容器（保活/交叉淡变/首访淡入）、侧栏、全屏播放页、下载 sheet、Intent 处理 | App 根 |
| 30 | `SearchTabView.swift` | 搜索页（自定义搜索栏/范围/联想浮层/历史/结果/隐藏无源/加载更多）+ `FlowLayout` | 发现搜索胶囊/歌手跳转 |
| 31 | `SettingsView.swift` | 设置 Form 11 组 + `PlaybackDiagnosticsView` | 设置 Tab |
| 32 | `SleepView.swift` | 助眠页（预设/分类/84 瓦片/底栏）+ `MiniSlider` + `SleepTile` + `SleepVolumeSheet` | 侧栏 → 助眠 |
| 33 | `SongDetailView.swift` | `SourceDetailView` 音源详情 sheet（文件名叫 SongDetail，结构叫 SourceDetail） | 播放页“音源”/更多菜单 |
| 34 | `SongListHeader.swift` | 列表头组件 + 酷我/网易**矢量品牌标** `ChartPlatformMark` + `SongCollectionScaffold` | 歌单/榜单/歌手/新歌 |
| 35 | `SongMetadataEditor.swift` | 编辑歌曲信息 sheet + `BatchMetadataEditor` + 封面裁切/写旁车 | 下载行左滑/批量编辑 |
| 36 | `SplashMarkPath.swift` | 开屏耳机标三段矢量路径（240×240 单位） | SplashView |
| 37 | `SplashView.swift` | 开屏覆盖层（静帧 + 圆形揭开退场 + 跳过 + 无障碍） | App 根 |
| 38 | `StorageAuditSheet.swift` | 存储自检 sheet（废纸篓/暂存/tmp/临时/孤儿） | 下载菜单 |
| 39 | `Tokens.swift` | 设计令牌（色/间距/圆角/尺寸/动效/字体角色/最小可点区） | 全局 |

### 1.3 Services / Models / 根配置里影响 UI/UX 的文件

| 文件 | UI/UX 作用 |
|---|---|
| `Services/SplashTimeline.swift` | 开屏时间轴、曲线、静帧/减弱动效常量、投影（`snapshot/motionDelta` 仅测试用） |
| `Services/RecognizeMotion.swift` | 识曲舞台全部尺寸/节拍/纯函数（ripple/bar/scan/burst/shake） |
| `Services/ScrollTouchPolicy.swift` | hook `UIScrollView.didMoveToWindow`，关闭 `delaysContentTouches`（行反馈不等滚动识别） |
| `Services/LocateGlide.swift` | 定位滑行计划：`settleRows=7`、`prepMilliseconds=24`、`durationSeconds=0.38` |
| `Services/ListLocate.swift` | 定位匹配（id 精确 → 同录音兜底；供列表/下载队列共享） |
| `Services/KeyboardDismiss.swift` | 收起键盘工具 + `dismissKeyboardOnTap()`（仅 `SongMetadataEditor` 用） |
| `Services/SongListPlay.swift` | “点行 = 整列当队列”的统一播放入口（前端触发链） |
| `Services/LayoutRules.swift` | 宽屏 700、播放页宽度/间距/封面边长、`MiniPlayerMetrics`、`LyricsUXRules`、`PlayerDismissRules`、`LyricOffsetRules`、`LyricsCacheRules`、`DownloadPathRules`、`PressTiming`、`ArtistChooserLayout` |
| `Services/AppRouter.swift` | Tab 定义（标题/图标/无障碍标题）、`showPlayer/showSidebar/pendingSleep/pendingSearch/lastArtistJump/searchPageDepth`、`RowTap.afterHighlight`（0.30s 延迟） |
| `Services/LaunchGate.swift` | 等开屏结束（3s 超时兜底）；数据加载/车载等排在开屏后 |
| `Services/LaunchBreadcrumbs.swift` | 启动阶段埋点（splash-start/splash-done/页面）；不做视觉 |
| `Services/BannerRules.swift` | Banner 显隐、4s 自动轮播、标题过滤（泛化词/≤2 字不显示）、`maxPixel=1400` |
| `Services/SearchSuggestRules.swift` | 联想触发门槛（CJK≥1、其它≥2）、280ms debounce、最多 8、去重/副标题 |
| `Services/SearchRanker.swift` | `SearchScope` 四档标签（综合/歌名/歌手/专辑）、空结果文案、`SearchJumpRules` 8s 窗口 |
| `Services/DiscoverRules.swift` / `DiscoverFeed.swift` | 发现页数据/模块状态机（idle/loading/loaded/failed）；Banner 列表；网易/酷我/B站/歌单广场加载 |
| `Services/ArtistFeed.swift` / `SquareFeed.swift` / `BiliChartFeed.swift` | 歌手大全/歌单广场/B站榜的加载与失败态 |
| `Services/ArtistPaging.swift` | 歌手页“显示更多”进度文案与追加去重 |
| `Models/SettingsStore.swift` | 外观三档（跟随系统/浅色/深色）、歌词字号三档（跟随系统/大/特大）、识别秒数 12/15/20、仅 Wi‑Fi、后台下载、iCloud、心动熟悉度、缓存上限、保存位置、按歌歌词偏移 |
| `Models/LibraryStore.swift` | 收藏/最近 50/搜索历史 20/识曲历史 50；`favoriteNotice`（2.4s Toast）文案；导出诊断 |
| `Models/Song.swift` | 平台短名（酷我/QQ/网易/酷狗/本地）、音质名与“实测”后缀、`durationText`（`--:--` 兜底） |
| `Models/DownloadItem.swift` | `DownloadListPaging`（首屏 8、首帧补到 80、步进 24、失败配额）、`DownloadRowSwipe`（删除/歌曲信息）、`BatchSelection` |
| `Services/DownloadFlow.swift` | 下载 sheet 5 阶段（choosing/resolving/offer/started/failed）；开始后 1.8s 自动关；`Haptics.success` |
| `Services/DownloadManager.swift:1770-1782` | 下载完成本地通知（1s 后，标题“下载完成”，正文“歌名 - 歌手”，默认声音） |
| `Services/DownloadNotifications.swift` | 首次下载请求通知权限 |
| `Services/NowPlayingCenter.swift:192-216` | 锁屏/控制中心：歌名/歌手/专辑/封面/播放速率/时长/已播/模式·后端名（无当前歌词行） |
| `Services/SleepCatalog.swift` | 84 音效（8 类、各自 SF Symbol）、6 内置组合（148×78 卡数据）、定时档位 15/30/60/90、淡出 30s、自定义 1–720 |
| `Services/PlaybackRules.swift:17-52` | 播放模式四态名称/图标：单曲循环 `repeat.1`、列表循环 `repeat`、随机 `shuffle`、心动 `sparkles` |
| `Services/DownloadLocation.swift` / `DownloadPathRules` | 保存位置路径文案、Music/Lyrics/Cover 三子目录、面包屑 |
| `Services/CoverImageCache.swift` / `CoverResolver.swift` | 封面缓存/兜底（占位图 `music.note`；无骨架脉冲） |
| `Services/IntentInbox.swift` / `JZIntents.swift` | 三个 App Intent：播放收藏 / 开始识曲 / 搜歌；UI 跳转见 `RootTabView:198-218` |
| `Services/HeartbeatEngine.swift` / `HeartbeatRules.swift` | 心动模式条/队列“即将播放”/设置“熟悉度”的数据口径（UI 只读） |
| `Services/AudioPlayer.swift:31-55` | `PlaybackTrace` 2000 条上限（诊断页文案的真值） |
| `JZMusicHelperApp.swift` | 根 ZStack：RootTab + Splash + 收藏 Toast；重复下载确认 dialog；启动强制浅色；tint；URL 导入 |
| `LaunchScreen.storyboard` / `Info.plist` / `Assets.xcassets` | 启动屏与品牌资产 |
| `JZWidgets/JZWidgets.swift` | 旧版主屏小组件 `DailyPicks`（systemSmall/Medium：8pt 朱砂圆点 + “今日精选 · 分类” + 3/4 首歌名；无封面/播放键） |

### 1.4 全部图片/颜色/字体资产

- `Assets.xcassets` **全部内容**：`AppIcon.appiconset/AppIcon.png`（1024×1024，RGB 无 alpha，72,687 B）、`LaunchMarkSolid.imageset`（1x/2x/3x 黑耳机，透明底）、`LaunchMark.imageset`（light=黑耳机、dark=白耳机，各 1x/2x/3x，**代码与 storyboard 均未引用**）、`Paper`/`PaperElevated`/`AccentColor`/`LaunchPaper`/`LaunchInk` 五个 colorset。
- 全工程**无** `.ttf/.otf` 自定义字体、**无** PDF/书法/印章/山水图片；所有图形 = 上述 10 张 PNG + 代码矢量（开屏路径、酷我/网易品牌标、SF Symbols）。
- 84 个助眠音效图标全部是 SF Symbols（`SleepCatalog.swift:37-214`）。

---

## 2 全局设计系统（G）

### 2.1 颜色与品牌

- **G-01 三色令牌（纸 / 浮纸 / 朱砂，含深色）** — 旧版：`Paper` light `#FAF8F3` (`0.980,0.973,0.953`) / dark `#0E0D0B` (`0.055,0.051,0.043`)；`PaperElevated` light `#FFFDF8` (`1.000,0.992,0.973`) / dark `#1B1916` (`0.106,0.098,0.086`)；`AccentColor` light `#B03A2E` (`0.690,0.227,0.180`) / dark `#FF8A76` (`1.000,0.541,0.463`)（`Assets.xcassets/*/Contents.json`；令牌入口 `Tokens.swift:16-27`）。建议：对齐 · 纯视觉。（v3：纸/浮纸/深色朱砂一致；**浅色 accent 是青绿** `0.20,0.55,0.48` / fill `0.16,0.47,0.41`，见 `AppearancePolicies.swift:48-56`（深色同文件 `59-67`）。）
- **G-02 开屏专用两色（无深色变体）** — 旧版：`LaunchPaper` `#FAF8F3`、`LaunchInk` `#000000`（`LaunchPaper.colorset`、`LaunchInk.colorset`）；App 图标底实测 `(250,248,243)`、墨实测约 `(28,27,25)`/`(19,18,16)`，比 `LaunchInk` 略灰。建议：对齐 · 纯视觉（复刻时统一墨色为 `#000` 或 `#1C1B19` 二选一并记入规范）。
- **G-03 朱砂的职责边界** — 旧版：tint（`RootTabView:67`、`JZMusicHelperApp:139`）、Tab 选中、主按钮（播放全部/开始下载/导入按钮）、已收藏心、进度已播、榜单前 3 名、链接/“查看全部”、Badge、定位高亮、识别结果播放钮、助眠选中；**错误主要用系统 orange/red**（`StatusLine:278-282`、`FileStateDot:1561-1565`），少数用朱砂写警告（`SongDetailView:48-51`、`StorageAuditSheet:297`）。建议：对齐 · 纯视觉。
- **G-04 颜色之外全部语义色 + 透明度 wash** — 旧版：无自定义文字/分隔色令牌；文字一律 `.primary/.secondary/.tertiary`；分隔线 `Color.primary.opacity(0.08)`（`JZTabBar:129`）；卡片底 `paperElevated`；常用 wash：`0.05/0.06/0.08/0.10/0.12/0.14/0.16/0.18/0.20/0.34/0.45/0.55/0.86/0.9`（例：`PlatformChip` 0.05 底 + 0.10 描边 `Components:244-249`；Tab 胶囊 0.10 `JZTabBar:93,96`；Toast 0.86 `Components:477`；搜索范围选中 0.9 `DiscoverCards:391`）。建议：登记 · 纯视觉（建议收敛成 wash 令牌）。
- **G-05 无系统材质 / 只有实色、渐变与 5 处阴影** — 旧版全 App **0 处** `.regularMaterial`/`.ultraThinMaterial`；阴影：播放页封面 `black 0.45, r26, y12`（`NowPlayingView:444`）、侧栏 `black 0.28, r24, x8`（`DiscoverSidebar:91`）、搜索联想面板 `black 0.12, r14, y6`（`SearchTabView:184`）、助眠底栏 `black 0.12, r12, y4`（`SleepView:375`）、Banner 文案 `black 0.35, r2, y1`（`DiscoverBanner:98`）。毛玻璃只用于播放页背景（封面 `blur(46)`，`NowPlayingView:311`）和“新单曲/我的歌单”卡片面板（`blur(16)` + `scaleEffect(1.2)` + 黑 0.42，`DiscoverView:883-890`、`MyPlaylistViews:116-123`）。建议：对齐 · 纯视觉。
- **G-06 渐变清单** — 收藏/下载头图 `vermilion 0.85 → 0.45` 左上→右下（`LibraryView:188-192`、`DownloadsTabView:1012-1016`）；Banner 文案底 `black 0 → 0.55`（`DiscoverBanner:90`）；播放页背景 `black 0.30 → 0.10 → 0.82`（`NowPlayingView:314-316`）；封面占位 `white 0.14 → 0.05`（`:465`）；歌词上下遮罩（`NowPlayingView:1421-1428`）；平台标底 `tint 0.16 → 0.02`（`SongListHeader:270`）；歌单广场/B站无渐变底。建议：对齐 · 纯视觉。

### 2.2 字体与排版

- **G-07 字体角色表 `FontRole`** — 旧版（`Tokens.swift:136-148`）：页面大标题 `.largeTitle.bold`（未直接用，靠系统 `navigationTitle`）；区块标题 `.title3.semibold`；歌名 `.body`；副行 `.subheadline`；元数据 `.footnote`；导航内联 `.headline`（未用）；播放页歌名 `.title.bold`；歌手 `.title3.medium`；歌词当前 `.title2.bold`；歌词其他 `.body`；按钮 `.body.semibold`。实际调用次数：sectionTitle 24、metadata 21、songTitle 14、songSubtitle 10、button 3、player/歌词/歌手各 1；`pageTitle`、`navInline` 为 **0 次**。建议：对齐 · 纯视觉（保留语义角色；`pageTitle/navInline` 要么删要么补用）。
- **G-08 全部文本走语义字体、无硬编码字号** — 旧版：全仓 `font(.system(size:))` 仅用于 **SF Symbol 图标**（如 8/9/10/12/13/14/15/16/17/18/20/22/28/30/32/34/36/38/40pt；`NowPlayingView` 文本全用语义字体），符合 `IOS-UI-DESIGN §4`。最小图标 8pt（`Components:323`、`SleepView:503`）。建议：对齐 · 纯视觉。
- **G-09 动态字体与缩放策略** — 旧版：`@ScaledMetric` 用于 `NewReleaseCard.cardHeight=100`（`DiscoverView:785`）、`MyPlaylistCard`（`MyPlaylistViews:23`）、`PagedRows.rowHeight=60`（`DiscoverView:999`）、`DiscoverBanner.height=148`（`DiscoverBanner:23`）；文本大量 `lineLimit(1/2)` + `minimumScaleFactor(0.7~0.85)`；`JZTabBar` 限制 `.dynamicTypeSize(...xxLarge)`（`JZTabBar:39`）；未做 AX 档专用布局。建议：对齐 · 前端交互（按设计“AX5 不重叠”补测）。
- **G-10 数字/时间格式** — 旧版：时长 `mm:ss`（`Song.durationText:305-310`，未知 `--:--`）；播放页已播 `m:ss`、剩余 `-m:ss`（`NowPlayingView:1290-1294`，未验证时长显示 `--:--`）；等宽数字用于时长/进度/码率/体积/序号/倒计时/诊断（`monospacedDigit` 多处）；榜单序号 `%02d`，前 3 朱砂（`Components:129-134`、`DiscoverView:939-944`、`BiliChartView:253-258`）；数字缩写 `CountFormat.short`（播放量/粉丝），体积 `ByteText.human`。建议：对齐 · 纯视觉。
- **G-11 多行文本与截断** — 旧版：歌名列表单行（`minimumScaleFactor 0.85`）、播放页歌名最多 2 行（0.7）、歌单标题 2 行、`ImportPlaylistView` 链接 3–6 行、诊断/未对齐明细 `fixedSize(horizontal:false, vertical:true)` 可换行；长路径中间截断（`SettingsView:216-217`、`StorageAuditSheet:195`）。建议：对齐 · 纯视觉。

### 2.3 间距 / 圆角 / 尺寸

- **G-12 间距尺（4pt 基数）** — 旧版 `xxs 4 / xs 8 / s 12 / m 16 / l 24 / xl 28 / xxl 32`，`pageMargin = 16`，`minTapTarget = 44`（`Tokens.swift:31-43`）。实际：发现模块间距 24（`DiscoverView:44`）；歌单广场/歌手网格横 8、竖 16/24；发现横排卡间距 12；页面左右 16；歌单首页/搜索/设置等一致。建议：对齐 · 纯视觉（v3 的 `Spacing` 是 `4/8/12/16/24` 另一套，见 `DesignTokens.swift:5-11`）。
- **G-13 圆角尺** — 旧版：`artworkSmall 8`、`card 12`、`artworkLarge 16`（**未用**）、`playerArtwork 20`（**未用**；实际播放页封面 `22`，`NowPlayingView:439,441`）、`sheet 20`（侧栏/助眠底栏）。实际另用：歌手选择卡 24、批量条顶 12、Banner 12、头图 12、榜单平台标 12、新单曲/我的歌单卡 12、歌曲封面 8（少量 11：`DiscoverView:518` 头像叠放）。建议：对齐 · 纯视觉（先统一 20/22 与 16 的取舍）。
- **G-14 关键尺寸** — 歌曲封面 52、歌曲行最小高 72（`Components:137,190`）；MiniPlayer 56 + 上下 4+4（`LayoutRules:84`）、封面 40 radius 8；收藏/下载头图图标块 96；歌单封面 132；最新单曲/我的歌单卡 300×100；歌手头像 64/88；播放页封面 `max(140,min(min(w-56,(h-380)*0.72),380))`（`LayoutRules:61-67`）、播放键 64、传输键 56、快捷区高 52、快捷项宽 `max(56,(w-32)/4)`、进度条宽 `w-48`；TabBar 58 / 胶囊 34 / 图标 19（`JZTabBarMetrics:137-144`）；批量条 52；播放诊断/设置行系统默认；弹层按钮 44。建议：对齐 · 纯视觉。
- **G-15 播放页布局规则** — 旧版：`playerWidth = min(available, min(screen, 700))`；`gap = clamp(h*0.02, 12, 24)`；`chromeHeight = 380`；封面上下受 `Spacer(minLength: gap)` 撑开（`NowPlayingView:224-272`、`LayoutRules:37-70`）。iPhone 393×852 → 封面 337；430×932 → 374；375×667 → 约 207；iPad/横屏→内容限 700。建议：对齐 · 纯视觉（v3 封面固定 320、无深色舞台，见 `CoverPane.swift:80-82`）。
- **G-16 最小可点区** — 旧版：`minimumTapTarget()` = minWidth/minHeight 44 + `contentShape`（`Tokens:152-158`）；用在 SongRow 收藏心、侧栏按钮；播放页顶栏/更多/封面、底部控制均 44+；Tab 按钮整格高 58；下载/收藏/歌单工具按钮均 ≥44；例外：搜索清空 28×40（`SearchTabView:246`）、队列关闭 30×30（`NowPlayingView:1748`）、搜索建议清除 28×32、列表搜索清除 28×32（`SongListHeader:59`）；非按钮文本不计。建议：对齐 · 前端交互（补齐 28/30 小按钮命中区）。

### 2.4 图标、品牌标与插图

- **G-17 图标来源（SF Symbols 为主）** — 旧版 100+ 个 SF Symbol；关键映射：Tab `house/ house.fill`、`heart/ heart.fill`、`waveform`、`arrow.down.circle(.fill)`、`gearshape(.fill)`（`AppRouter:32-50`）；播放 `play.fill/pause.fill`；传输 `backward.fill/forward.fill`；模式 `repeat/repeat.1/shuffle/sparkles`；更多 `ellipsis`；音源 `antenna.radiowaves.left.and.right`；歌词 `quote.bubble` + `text.alignleft`；队列 `list.bullet`；定位 `scope`；多选 `checklist`；删除 `trash`；重试 `arrow.clockwise`；返回当前 `arrow.down.to.line.compact`；识别 `mic.fill/stop.fill/waveform/checkmark/waveform.slash/mic.slash.fill`；助眠 `moon.zzz`、`sparkles`；侧栏 `line.3.horizontal`；导入 `ellipsis.circle`/`square.and.arrow.down`；等等（完整来自全仓 `systemName/systemImage` 扫描）。建议：对齐 · 纯视觉。
- **G-18 自绘矢量品牌标（2 处）** — 旧版：`BrandMark`（酷我 K/音符 + 网易云旋涡的 100×100 归一化点列 + Catmull-Rom 闭合路径），`ChartPlatformMark` 96pt 圆角 12 卡片 + 品牌色渐变底 + 0.5 描边；品牌色 `kuwoOrange (1.00,0.478,0.200)`、`kuwoBlue (0.161,0.714,0.961)`、`neteaseRed (1.00,0.302,0.302)`（`SongListHeader:217-309`、`BrandColor:247-251`）。用于酷我/网易榜单页头。建议：对齐 · 纯视觉（唯一非 SF 的业务图标；若 v3 无则为旧版独有观感细节）。
- **G-19 开屏耳机标路径** — 旧版：`SplashMarkPath` 三段手绘路径（band 59 点、cup 37 点、flank 36 点，240×240 单位；`SplashMarkPath:17-51`）；`band` 用扇形遮罩 `BandWedge` 自 152° 画到 385°；`cup/flank` 以 (120,176) 为锚镜像；`SplashView:153-177`。App 图标/LaunchMarkSolid 是同款耳机标位图。建议：对齐 · 纯视觉（品牌核心；资产可直接复用或重绘矢量）。
- **G-20 App 图标** — 旧版：`AppIcon.png` 1024×1024、RGB（无 alpha）、纸底 `#FAF8F3` + 近黑耳机标（头梁 + 左右各 3 根竖条杯体 + 外侧耳罩/按键），**只有 1 个 universal 1024 槽位**；无 dark/tinted 变体（`AppIcon.appiconset/Contents.json`；图已核）。v3：`AppIcon.appiconset` 只有 `Contents.json`、**无图片文件**。建议：对齐 · 纯视觉（先补图；是否按设计总纲改朱砂印章/三变体 → 拍板）。
- **G-21 LaunchScreen** — 旧版：`LaunchScreen.storyboard` 393×852 参考、`LaunchMarkSolid` 150×150 居中、背景 `LaunchPaper`、有 AutoLayout 居中约束；`Info.plist` 同时挂 iPhone/iPad；**固定浅色**（named color 无 dark 变体）；`Info.plist:27-32` 注释记录：为修“点图标后 0.47s 纯黑空窗”从 `UILaunchScreen` 换回 storyboard，要求与 SplashView 第一帧同一张画面。建议：对齐 · 纯视觉（v3 是空 `UILaunchScreen` 字典 + 无图标，启动是纯底色）。
- **G-22 LaunchMark 资产** — 旧版：`LaunchMarkSolid`（黑耳机，150/300/450，透明底）供 storyboard；`LaunchMark`（light=黑、dark=白，150/300/450）**未被任何代码/故事板引用**（仅资产残留）。建议：登记/清理 · 纯视觉。
- **G-23 页面头图（收藏/下载）** — 旧版：96×96 圆角 12 渐变朱砂块（`0.85→0.45`）+ 白色 34pt 图标（`heart.fill` / `arrow.down.circle.fill`）；右侧 `title3.bold` 标题 + `footnote.secondary` 摘要（收藏：“N 首 · 收藏即得”；下载：曲数/时长/体积/已显示）；`LibraryView:183-227`、`DownloadsTabView:1007-1061`。建议：对齐 · 纯视觉（v3 无此头图；旧版独有品牌页头）。
- **G-24 封面组件与占位** — 旧版：`SongArtwork` 52（可传 size/radius；`Components:18-90`）与 `RemoteArtwork`（可圆/圆角；`DiscoverCards:12-51`）；加载失败/中：`paperElevated` 底 + `music.note`（`footnote`/`title3`）`tertiary`；`CoverImageCache` 本地 Cover 旁车优先 → 远端；播放页封面加载完成 `easeOut(0.24)` 淡入（`NowPlayingView:189`）；Banner 图 `easeOut(0.22)`（`DiscoverBanner:144`）。无 shimmer/无渐显模糊。建议：对齐 · 纯视觉。
- **G-25 平台胶囊 / 原唱徽标 / 文件状态点** — 旧版：`PlatformChip` caption2 semibold、`primary 0.05` 填充 + `primary 0.10` 0.5 描边、secondary 文字、水平 7/垂直 2（`Components:234-252`）；`OriginalBadge` caption2 semibold、胶囊 0.45 描边、水平 5/垂直 1；“原唱”朱砂、其它灰（`Components:208-228`）；`FileStateDot` 6pt 圆点 5 态（绿 0.85=对齐 / 灰 0.55=仅旁车 / 橙 0.9=缺 / 灰 0.25=不支持 / 红 0.85=文件丢失；`DownloadsTabView:1549-1567`）。建议：对齐 · 纯视觉。
- **G-26 状态行 `StatusLine` / 平台状态行 `PlatformStatusRow`** — 旧版：`StatusLine` 高 18、图标 + caption、进度/换源/错误（橙）/提示四态（`Components:257-301`）；`PlatformStatusRow` 形如 `酷我 12 · QQ 8 · 网易 暂无 · 酷狗 5`，超时用 8pt `exclamationmark.triangle.fill` 橙 + “超时”，合并无障碍朗读（`Components:306-357`）。建议：对齐 · 纯视觉/前端交互。
- **G-27 列表搜索框 `ListSearchField`** — 旧版：胶囊 `paperElevated` + 0.5 描边 `primary 0.08`、最小高 38、放大镜 14pt、文本 `.subheadline`、清空 28×32（无内容时 opacity 0，0.16s 淡变）（`SongListHeader:35-78`）。用于收藏/歌单/榜单/歌手/新歌/B站。建议：对齐 · 纯视觉。
- **G-28 按钮与选择器体系** — 旧版：`PlayAllButtons`（主按钮朱砂圆角 12 高 44，白字 subheadline semibold；次按钮 paperElevated + 0.5 描边；禁用 opacity 0.5；`PlayAllButtons:13-73`）；`FilterPill`（选中 `primary 0.9` 黑底纸字，未选 paperElevated；高 32；`DiscoverCards:377-398`）；`TextSegmentedTabs`（文字 + 18×2 朱砂下划线；分隔 0.5×13 高、左右 14；44 高；spring 0.36/0.87；`Components:846-903`）；`PlayAllButtons` 与下载头图内的“播放全部/随机”小胶囊（高 34）**是两套样式**（`DownloadsTabView:1032-1056`）。建议：对齐 + 收敛 · 纯视觉（同一“选中胶囊”在搜索=黑 0.9、下载歌手=朱砂、歌单广场排序=黑 0.9，建议统一）。
- **G-29 通用空态/骨架/Toast/区块头** — 旧版：`EmptyStateView` 包 `ContentUnavailableView`（title/systemImage/description/action；`Components:412-432`）；`SkeletonRows(count:5)` 行高 72、封面 52、两条 12/10 高骨架条（primary 0.06/0.08/0.05，无动画；`Components:435-459`）；`ToastView` 胶囊 `primary 0.86` 底 + 纸色字 footnote medium、水平 16/垂直 8、底部留 `56+16`（`Components:467-483`）；`SectionHeader` 区块标题 + 右侧朱砂 footnote 动作（`Components:488-510`）。建议：对齐 · 纯视觉/前端交互。
- **G-30 通用卡片尺寸（发现/广场/歌手）** — 旧版：`MediaCard` 默认 160，最近播放用 104（封面 104、标题 subheadline semibold、副题 caption tertiary；`Components:362-408`）；`PlaylistCoverCard` 宽 132、封面 132 圆角 12、标题 subheadline medium 2 行、左下播放量胶囊（`headphones` 9pt + 数字，黑 0.42，自边 8；`DiscoverCards:93-115,223-242`）；`PlaylistGridCard` 方格、footnote medium 2 行 + caption2 meta（`:166-194`）；`ArtistCircleCell` 64 圆 + caption medium 名 + caption2 粉丝（`:247-286`）；`ArtistGridCell` 88 圆（`:289-326`）；`NewReleaseCard`/`MyPlaylistCard` 300×100（见 D-07/D-06）。建议：对齐 · 纯视觉。
- **G-31 骨架屏清单（形状/数量）** — 旧版：`SkeletonRows`（5/8/10 行）；`SquareSkeletonRow` 3 张 132 方 + 110×12 条（`DiscoverCards:331-350`）；`ArtistSkeletonRow` 5×64 圆 + 40×10 条（`:353-374`）；`NeteasePlaylistCardSkeleton` 3 张（`:145-162`）；`NewReleaseCardSkeleton` 300×100（`DiscoverView:906-917`）；`ArtistDirectory` 9 个 88 圆（`ArtistDirectoryView:239-254`）；`PlaylistSquare` 9 个方形（`PlaylistSquareView:309-320`）。全部静态、`accessibilityHidden`。建议：对齐 · 纯视觉。
- **G-32 宽屏 / iPad 规则** — 旧版：`ReadableWidth` 在 `sizeClass == .regular` 时 `maxWidth 700` 居中（`ReadableWidth:15-27`、`LayoutRules:10-19`）；已套：发现、搜索（结果/历史）、收藏、歌手大全/详情、歌单详情/广场/我的歌单、新歌、榜单、B站、热歌、识曲、助眠、最近播放；**未套**：下载 Tab（`List` 全宽）、设置 `Form`、播放诊断、保存位置、编辑/导入表单（系统 Form 全宽）、音源详情/队列/存储自检等 sheet。播放页 700 限宽 + 封面按 700 计算；Tab 仍底部 5 格；iPad 仅竖屏（`Info.plist` 无 `~ipad`）。建议：对齐 · 纯视觉（iPad 观感与设计总纲“单列 700 + 底栏”一致，差在设置/下载/表单页）。
- **G-33 外观三档与深浅色行为** — 旧版：`Appearance` = 跟随系统/浅色/深色（`SettingsStore:28-45`）；根 `.preferredColorScheme` 用设置值；**开屏期间强制 `.light`**，退出动画开始后才用设置值（`JZMusicHelperApp:136-138`）；`showSplash && !splashExiting`。`Paper/PaperElevated/AccentColor` 自动随系统明暗；`LaunchScreen`/`AppIcon` 不随。未做 `Increase Contrast` 专项/对比度自动化。建议：对齐 · 纯视觉/前端交互（决定深色用户是否仍先看浅色开屏）。
- **G-34 无障碍现状（全 App）** — 旧版：大量 `accessibilityElement(children:.combine)`、`accessibilityLabel/Hint/Value`、`.isSelected/.isButton` traits；进度条/助眠滑杆/迷你滑杆有 `accessibilityAdjustableAction`；Tab 无障碍标题“我的收藏”；下载徽标 `accessibilityValue("N 个下载")`；定位成功用 `UIAccessibility.post(.announcement)`（`NowPlayingLocate:132-135`）；列表行 hint“轻点播放/以整张歌单为队列播放”；歌词行 label=原句、当前行 value“第 N 行，共 M 行”；状态行合并朗读；骨架/装饰 `accessibilityHidden`。缺口：搜索清空 28×40、队列关闭 30×30 偏小；`SplashView` 忽略 Reduce Motion；少数纯图标按钮只有系统默认朗读；未做 AX 布局分档。建议：对齐 · 前端交互（以旧版为下限，v3 逐屏补）。
- **G-35 死代码 / 未用令牌（旧版实际，不代表设计意图）** — 见 §0-19 与 §16；重点：`RowPressButtonStyle`（`Components:582-600`）与 `.rowPress/.rowPressToPage` **全仓 0 调用**；`PressTiming.wash*` 仅被未用的 `RowPressButtonStyle`/`PressFeedbackSurface` 行分支引用；`ImportBrowserView`（`DownloadsTabView:1831-2169`）**无任何呈现入口**；`PendingFeatureRow`（`Components:513-535`）0 调用；`Tokens.coverToggle`、`perCharacterSeconds`、`micPress`、`Radius.playerArtwork`、`Radius.artworkLarge`、`Size.playButton`、`Size.transportButton`、`FontRole.pageTitle`、`FontRole.navInline` 0 调用；`Haptics.scrubTick` 0 调用；`LayoutRules.isWide` 仅 SelfTest；`DiscoverView` 的 `Color(hex:)` 0 调用；`LaunchMark` imageset 0 引用。建议：清理/登记 · 纯视觉或前端交互（不要把这些当成“旧版实际行为”）。
- **G-36 设计稿有、旧版实际没有的品牌元素** — 旧版实际**没有**：书法题字、朱砂印章、山水位图、霞鹜文楷字体、封面取色光晕（播放页是黑底+模糊封面，不是取色渐变）、`matchedTransitionSource` zoom、Live Activity/灵动岛。唯一品牌视觉 = 耳机标（图标/开屏/启动屏）+ 纸墨朱砂三色 + 品牌矢量标 + 96 渐变头图。建议：登记 · 纯视觉。

---

## 3 全局交互与反馈（FB）

### 3.1 按压反馈（旧版实际：只有短按）

- **FB-01 全局按钮按压样式** — 旧版：`PressFeedbackButtonStyle(scale:0.95, dim:0.78)` 写为 `.press`，`.pressSubtle` 是 `0.985/0.92`；根 `RootTabView:69` 与 `NowPlayingView:174`、`DownloadSheet:41` 对整棵子树注入 `.press`，另 100+ 处显式 `.buttonStyle(.press)` / `.pressSubtle`；例外：Tab 按钮 `0.93/0.70`（`JZTabBar:80`）、识曲舞台 `0.96/0.9`（`RecognizeStage:40`）、助眠瓦片 `0.94/0.9`（`SleepView:481`）、列表行/卡片用 `.plain + 行亮带` 或 `.pressSubtle`。建议：对齐 · 前端交互。
- **FB-02 按钮按下/松开时间轴** — 旧版：按下 `Tokens.Motion.pressDown = spring(0.14, 0.86)`；松开先补足 `PressTiming.minVisible = 0.16s`（`PressTiming.holdAfterRelease`），再 `pressUp = spring(0.30, 0.70)`（`Components:657-670`、`LayoutRules:458,496-499`）；Reduce Motion 时不缩放、只从 1 压到 `min(dim, 0.7)`（`Components:641-642`）。建议：对齐 · 前端交互。
- **FB-03 列表行“亮带铺满”** — 旧版实际：行用 `.buttonStyle(.plain)` + `RowTapFlash.shared.flash(id)` + `.tapFlashRow(id)`（`Components:789-834`）；亮带 `TapFlashBand` 在**松手/点击后**触发：宽度 `0.52 → 1.0`（`easeInOut 0.16s`），透明度 `0 → 0.18`（`easeOut 0.10s`），随后 `easeOut 0.17s` 淡出（延迟 `0.16+0.04=0.20s`）；`RowTapFlash` 的 `rowID` 保持 `0.36s`（`Components:757-779,789-812`；`PressTiming:455-500`）。即：一条“从 52% 宽向外铺满整行”的 18% 主色带，全程约 0.33–0.36s。建议：对齐 · 前端交互。
- **FB-04 行高亮的颜色语义** — 旧版：`Color.primary` 填充 18%（`Components:729,736`）——浅色模式是**黑 18% 压暗**，深色模式是**白 18% 提亮**；不是设计总纲写的“22% 亮色高亮”。按下的“长按慢铺”——旧版**无实现**（`SelfTest:4044` 小节标题即“按压反馈：只有短按”）。建议：拍板（保留旧版的 18% 主色，还是按设计改 22% 亮色/长按慢铺）· 前端交互。
- **FB-05 点行动作延迟 `RowTap`** — 旧版：`RowTap.afterHighlight` 延迟 `PressTiming.rowActionDelay = 0.30s` 再执行播放/开播放页（`AppRouter:119-134`、`LayoutRules:487`）；`pageCoversRow = 0.12`（仅测试引用）；即“先看到亮带铺开（0.16s）+ 停一下，再弹播放页”。涉及：搜索/收藏/最近/歌手/榜单/歌单/新歌/我的歌单/识曲版本/最近识过/下载已完成行/发现热歌（发现热歌用 `.press` 不闪带但同样 `RowTap` 延迟）/B站行（B站 playRow 解析成功后才走 `play`）。建议：对齐 · 前端交互。
- **FB-06 长按/慢铺/高亮停 0.10s + 0.40s 渐隐（设计总纲）** — 旧版实际**没有**：全仓 0 处长按手势/`contextMenu`；`PressTiming.washExpand=0.16` 是唯一铺开路径，`washAlphaIn`/`washAlphaTap`/`tapFade` 被未用的 `RowPressButtonStyle` 行分支引用，实际行亮带是 `TapFlashBand` 自己的 0.18/0.17；无 0.55s 慢铺、无 0.10s 停留、无 0.40s 渐隐。建议：拍板 · 前端交互（若按旧版实际，可删掉文档里的长按慢铺；若要按总纲，则需补实现）。
- **FB-07 设计总纲按压表 vs 旧版实际对照** — 旧版实际参数：按钮 `0.95/0.78/0.16s`；行 `0.52→1/0.16s/α0.18/0.17s/延迟0.30s`；设计总纲：按钮 `0.95/0.78/160ms`（一致）；行“短按 0.12s 铺满、长按 0.55s 慢铺、停 0.10s、0.40s 渐隐、点歌延迟 0.22s、22% 亮色”（**不一致**）；预演图 `press-timing.png` 标 0.12/0.55/0.22/0.40（也不一致）。建议：拍板 · 前端交互（以 `PressTiming` 与 `SelfTest` 断言为准，还是重新定）。
- **FB-08 滚动触摸策略** — 旧版：`ScrollTouchPolicy.install()` 在 App init hook `UIScrollView.didMoveToWindow`，强制 `delaysContentTouches = false`（`ScrollTouchPolicy:8-30`、`JZMusicHelperApp:37`），保证列表/滚动里按下立即高亮。建议：对齐 · 前端交互（很影响“跟手”观感）。
- **FB-09 点击反馈覆盖范围实况** — 旧版：真正“点行亮带”的页面：搜索、收藏、最近、歌手详情、酷我/网易榜单、新歌、歌单详情、我的歌单详情、识曲其他版本/最近识过、歌词行、队列行、下载已完成行、B站行；**只有 `.press` 缩放没有亮带**：发现页热歌/网易热歌/B站 3 行卡、下载头部、所有普通按钮；**卡片点击**：MediaCard/歌单卡/Banner/歌手卡/新单曲卡/我的歌单卡用 `.pressSubtle`（0.985/0.92），无亮带。建议：登记 · 前端交互。

### 3.2 触觉（Haptics）

- **FB-10 `Haptics` 封装** — 旧版：4 个静态生成器：`light`/`medium`/`selection`/`notification`（`Haptics:14-17`）；11 个方法：`playbackToggle`(light)、`trackChange`(light)、`scrubTick`(selection)、`favorite`(light)、`lyricSeek`(light)、`refresh`(light)、`tabChanged`(selection)、`listeningStart`(medium)、`success/warning/error`(notification)（`:22-80`）；`prepare()` 预热三个生成器（`:85-89`）。建议：对齐 · 前端交互（旧版有完整封装；v3 全仓无触觉）。
- **FB-11 触觉全表（旧版实际调用点）** — 旧版：
  - 播放/暂停：`NowPlayingView:1108`（`playbackToggle`）——**MiniPlayer 播放键没有触觉**（`MiniPlayerBar:101-119`）。
  - 上一首/下一首：`NowPlayingView:1024-1025,1035`（`trackChange`）；MiniPlayer 上一/下一**无触觉**（`MiniPlayerBar:51-57`）。
  - 循环模式切换：`NowPlayingView:1049`（`trackChange`）。
  - 收藏/取消收藏：MiniPlayer `:74`、播放页 `:871`、SongRow 收藏（搜索/收藏/最近/歌手/榜单/歌单/新歌/我的歌单：`SearchTabView:435` 无触觉!、`LibraryView:96`、`DiscoverView:1090`、`ChartSongsView:121`、`ArtistDetailView:103`、`PlaylistDetailView:224`、`MyPlaylistViews:386`、`NewSongsView:113`、`Netease*:79/89`；Recognize 版本行无收藏）；`Haptics.favorite()` light。
  - 歌词行点击跳转：`NowPlayingView:1473`（`lyricSeek`）。
  - 搜索/榜单刷新类：`DiscoverView:714`、`BiliChartView:573`（`refresh`）。
  - Tab 切换：`JZTabBar:51`（`tabChanged`，仅换 Tab 时）；侧栏打开按钮/入口行 `DiscoverSidebar:16,97`；`TextSegmentedTabs`（歌单广场/B站）`Components:881`；搜索范围? 无触觉（`FilterPill` 无）；下载歌手胶囊无触觉；收藏/下载头图按钮无触觉。
  - 识曲：开始聆听 `RecognizeStage:275`（medium）、结果 `:279` success、没听出 `:282` warning、失败 `:285` error（同文件另见 `RecognizeView` 无）。
  - 助眠：选定时/自定义/预设/保存/开关层/下载/重置/播放暂停等 18 个调用点（`SleepView:64,71,81,122,128,151,182,189,192,205,267,278,313,317,348,360,578,591`）——`success`/`tabChanged`/`warning` 混用。
  - 下载：**开始下载成功** `DownloadFlow:243`（`Haptics.success()`）；导入歌单成功 `MyPlaylistViews:529`；批量/单曲删除、取消下载、重试等**无**触觉；**下载完成无触觉**（仅本地通知）。
  - 定位：`LocateNowPlayingButton` 无触觉；列表清空搜索 `SongListHeader:465`（`trackChange`）。
  - 建议：对齐 · 前端交互（按旧版全表复刻；另标注：`MiniPlayer` 播放/切歌、`SearchTabView` 收藏、`SongListHeader` 大多无触觉——旧版本身不统一，需拍板是否“补齐”）。
- **FB-12 触觉缺口 / 与文档不一致** — 旧版：`scrubTick`（拖进度每 10%）**0 调用**；设计说“下载开始 light / 下载完成 success”，实际是“下载开始 success / 完成无”；设计说“拖拽排序 light”无（无排序 UI）；“普通点击不给触觉”基本守住（Tab/收藏/切歌/歌词/识曲/助眠除外，这些是旧版自己加的）；无 `prepare` 于多数页面（仅播放页、酷我榜单、导入歌单）。建议：登记/拍板 · 前端交互。

### 3.3 Tab / 页面 / 转场

- **FB-13 Tab 切换动效** — 旧版：`JZTabBar` 对 selection 用 `Tokens.Motion.tabSwitch = spring(0.33, 0.88)`（`JZTabBar:36`、`Tokens:92`）；Reduce Motion 改 `easeOut(0.15)`；选中胶囊 `matchedGeometryEffect(id:"tab.pill")` 滑动（`JZTabBar:89-99`）；选中文字 `.transition(.opacity)`；图标换 `filledSymbol` 并有 `.symbolEffect(.bounce, value: selected && !reduceMotion)`（`:101-113`）；按钮按下 0.93/0.70。建议：对齐 · 前端交互。
- **FB-14 Tab 内容切换** — 旧版：不用 `TabView`；`RootTabView` 用 ZStack 保活所有访问过的 Tab，仅 opacity 0/1 交叉淡变；已访问的 Tab 用 `withAnimation(Tokens.Motion.tabContent = spring(0.26, 0.94))`；新 Tab 首访延迟 `0.10s` 后插入并整页 `FirstVisitReveal`：opacity 0→1，`easeOut(0.22)`（下载 Tab 0.18）（`RootTabView:161-188,227-245,272-288,298-354`）；**无左右滑入、无缩放 0.985→1**。建议：对齐 · 前端交互（旧版实际与设计总纲“0.985→1 + 0.26s 交叉淡变”不完全一致）。
- **FB-15 侧栏动效** — 旧版：整层 `.animation(tabSwitch 0.33/0.88, value: isOpen)`；面板 `offset(x: isOpen ? 0 : -324)`；黑幕 `black 0.45` 淡入；面板阴影 0.28/24/x8；`DragGesture(minDistance:20)` 左滑 `translation.width < -40` 关闭；点黑幕关闭（`DiscoverSidebar:36-53`）。建议：对齐 · 前端交互。
- **FB-16 页面转场 / 弹层呈现** — 旧版：Tab 内用 `NavigationStack` push（系统默认滑动）；播放页 `fullScreenCover`（系统上滑，`RootTabView:71-79`）；`DownloadSheet`/`PlayerQueueSheet` 等用 `.sheet`（系统 sheet，队列 medium/large、下载 medium/large、歌手选择 large + clear 背景、助眠音量 height 220）；歌手详情/音源/队列/存储自检等 sheet 内嵌 NavigationStack；`PlaylistSquare` 与 `BiliChartView` 的**内容**（不是整页）用 `pageSwap = easeInOut(0.26)` 的左右滑入+淡出（`Tokens:115,127-130`、`PlaylistSquare:87-97`、`BiliChartView:424-428`）；B站切期用 `easeInOut(0.28)`（`BiliChartView:456`）。**无** `matchedTransitionSource`/`navigationTransition(.zoom)`/共享元素；**无** Tab 滑动。建议：对齐/拍板 · 前端交互（可把旧版 pageSwap 与系统转场保留；zoom 转场属设计总纲新增）。
- **FB-17 收藏/图标动效** — 旧版：`Tokens.Motion.favorite = .bouncy(duration: 0.26)`（`Tokens:75`），11 处心形切换用 `withAnimation` 包裹（`Tokens.Motion.favorite`）；例外：搜索结果的 `onFavorite` 未包动画（`SearchTabView:435`）；`SongRow` 心形有 `.symbolEffect(.bounce, value: isFavorite)`（`Components:177`）；播放页快捷 4 键 `.contentTransition(.symbolEffect(.replace))` + `.symbolEffect(.bounce, value: icon)` + `.animation(.snappy, value: icon)`（`NowPlayingView:919-929`）；模式/播放键 `.contentTransition(.symbolEffect(.replace))` + `.animation(.snappy, value:)`；**无显式 1→1.16→1 scale**（旧版只靠 bouncy + symbol bounce）。建议：对齐 · 前端交互（若按总纲补 1.16 缩放需另加）。
- **FB-18 封面 ↔ 歌词切换** — 旧版：`panelSwap = spring(0.34, 0.90)`（`Tokens:71`）；两份内容都是 `.transition(.opacity)` 交叉淡变（`NowPlayingView:233-270`）；封面/顶栏“封面”/更多菜单“回到封面”/双击黑底/双击歌词头/双击空歌词/双击歌词滚动区 → 回封面；封面双击 → 歌词（`:208-210,446-454,1157,1165,1380`）；**无** `coverToggle(0.42/0.86)` 使用、**无**缩放/旋转/位移；封面双击是唯一入口（快捷 4 键中的“歌词”是单击按钮）。建议：对齐 · 前端交互（v3 是单击封面进歌词；手势口径需拍板）。
- **FB-19 识曲三拍动效** — 见 R-04~R-14 与 §14；参数：相位切换 `easeInOut(0.22)`（reduce `easeOut(0.15)`，`RecognizeStage:72-74`）；声波、频谱、倒计时、雷达、脉冲、抖动、core/halo 缩放、结果卡 `resultIn = spring(0.42,0.86)` 从底部 12pt（实际 `.move(edge:.bottom)+opacity`，`RecognizeView:204-213`）、文案 `textSwap = easeOut(0.18)` + 6pt 上浮（`RecognizeView:162,177-178`）；Reduce Motion 关闭声波/脉冲/动词色/30fps 雷达（固定 0.25 旋转）/抖动，只留倒计时环与 0.15 淡变；阶段触觉见 FB-11。建议：对齐 · 前端交互。
- **FB-20 开屏退场动效（运行版）** — 旧版：`SplashView.exitDuration = 0.54`；`p = elapsed/0.54`；`markP = clamp(p/0.40)` → 图标 `scaleEffect(1 - 0.06*markP)`、`opacity(1-markP)`；`holeP = clamp((p-0.32)/0.68)` → 纸底用 `RevealHole` 以屏幕中心为圆心、半径 `hypot(w,h)*0.62*holeP` 的**圆形孔洞**（eoFill）露出下方首页（`SplashView:89-103,127-151,276-296`）；点击立即开始退场；`markShape` 永远用 `SplashTimeline.still`（静止完整耳机）；`exitLayer(0)` 在未退场时显示完整纸+图标；总时长 = `stillTotal 0.72 + 0.54 = 1.26s`；**无 Reduce Motion 分支**。建议：对齐 · 前端交互（先明确“静帧+圆孔揭开”还是“逐帧落笔/戴罩/声波”）。
- **FB-21 开屏逐帧时间轴（代码存在、UI 未消费）** — 旧版：`SplashTimeline` 定义 `bandDraw 0–0.58`、`entrance 0–0.62`（smootherstep）、`cupLeft 0.46/0.66`、`cupRight 0.52/0.66`（spring 0.52/0.86）、`sound 0.70/0.66`、`soundSecond 0.98/0.38`、`thump 0.74/0.36`（sin²）、`exit 1.22/0.42`、`markFade 1.22/0.28`、`contentIn 1.28/0.36`、`total=1.64`（`SplashTimeline:53-95`）；`startDelay 0.12`、`stillHold 0.60`、`stillTotal 0.72`、`reduceMotionHold 0.35/fade 0.30=0.65`（`:103-124`）；曲线：`bandCurve = t²(1.9-0.9t)`、`smootherstep`、`waveOpacity = 0.62(1-p)^1.1`、`waveScale = 0.86+0.30*easeOut`、`thump`、spring、`markOpacity` 等（`:172-245`）；`snapshot/motionDelta/longestStillWindow` 只被 `SelfTest:3772-3882` 引用，`SplashView` 只消费 `still`、`stillTotal`、`waveOpacity/waveScale`（后两者因 `still.wave=0` 实际不显示）。建议：拍板 · 前端交互/纯视觉（若想恢复逐帧动画，这是现成参数表；若保留静帧，应删/归档）。
- **FB-22 发现 Banner 轮播** — 旧版：`TabView(.page)` 148pt 高、左右 16、圆角 12；`BannerRules.autoAdvanceSec = 4`，`withAnimation(.easeInOut(0.45))` 翻页；圆点白色 14×5（选中）/5×5，0.26 `stateChange`；图加载 `easeOut(0.22)` 淡入；无标题则无 caption；点击进网易歌单（`DiscoverBanner:15-146`、`BannerRules:11`）。**Reduce Motion 不暂停自动轮播**。建议：对齐 · 前端交互。
- **FB-23 分页圆点/小分页** — 旧版：发现热歌/网易热歌/B站每 3 行一页（`TabView(.page)`，固定高 `60×3`），圆点 14×4 选中 / 5×4 未选（`primary 0.55/0.15`），0.2s easeInOut；`PagedRows` 可横向滑页（`DiscoverView:993-1056`）。建议：对齐 · 前端交互。
- **FB-24 搜索联想面板** — 旧版：出现/消失 `panelSwap(0.34/0.90)` + `.opacity + .scale(0.94, anchor:.top)`；280ms debounce；最多 8 条；最大高 330；圆角 12 + 0.08 描边 + 阴影 0.12/14/y6；行高 44，分隔线缩进 16+22（`SearchTabView:120-188`、`SearchSuggestRules:17-20`）。建议：对齐 · 前端交互。
- **FB-25 下载页动效** — 旧版：批量条出现/消失 `stateChange = spring(0.26)` + move bottom（`DownloadsTabView:620-623`）；进入/退出多选 `easeOut(0.15)`（`:966-978`）；全选 `easeOut(0.15)`（`:672`）；歌手胶囊选中 `spring(0.28, 0.86)`（`:1145`）；行亮带同 FB-03；报告 alert 点“查看明细”延迟 0.35s 再开 sheet（`:634`）；从菜单调系统文件选择器延迟 0.3s（`:363`）；下载开始成功页 1.8s 自动关（`DownloadFlow:246-249`）。建议：对齐 · 前端交互。
- **FB-26 Toast / 内联提示动效** — 旧版：`ToastView` 进入/退出 `.opacity + .move(edge:.bottom)`，出现 `stateChange(0.26)`、消失 `easeOut(0.2)`（`Components:480`、`DiscoverView:173-178`、`BiliChartView:574-579`）；`JZMusicHelperApp` 收藏 Toast `.easeOut(0.2)`（`:107`）；各时长：收藏 notice 2.4s（`LibraryStore:80-86`）、发现/B站 flash 1.4s、下载 notice 1.5s、定位 toast 1.8s、存储自检 2.0s、下载 sheet 自动关 1.8s；样式见 G-29。**无触觉**（除发现 flash 额外 `Haptics.success`、B站 `Haptics.refresh`、下载 `locateToast` 无）。建议：对齐 · 前端交互。
- **FB-27 状态/动画的 Reduce Motion 覆盖矩阵** — 旧版：尊重 `accessibilityReduceMotion`：Tab 胶囊/图标（`JZTabBar:36,91,112`）、Tab 首访/切换（`RootTabView:163-167,238-242`）、按钮按压缩放（`Components:641-642`）、歌单广场/B站 pageSwap（`PlaylistSquare:96-97,208-216`、`BiliChartView:424-428`）、识曲全舞台（`RecognizeStage:54,66,72,111,187-190,230,246`）、歌词推进（`LyricsPane:1517-1520`）、队列播放条（`NowPlayingView:1937-1941`）、定位高亮（`NowPlayingLocate:293`）、定位滑行（`:159-161`）。**不尊重**：开屏（`SplashView` 无 reduce 分支）、行亮带 `TapFlashBand`（无 reduce）、收藏心跳 `bouncy`/`symbolEffect(.bounce)`（`SongRow:177` 未 gate）、Banner 自动轮播、`FirstVisitReveal` 有 gate、`TextSegmentedTabs` 有 gate。建议：对齐/补 · 前端交互（补齐 4 个缺口）。
- **FB-28 手势与输入总表** — 旧版：
  - **长按**：0 处（无 `contextMenu`、无 `LongPressGesture`；`SongRow`/下载行/卡片均无长按）。
  - **左滑**：仅下载行（`swipeActions`：进行中“取消”；失败“删除/重试”；已完成“删除/歌曲信息” `DownloadsTabView:503-541,1783-1817`）；导入歌单列表 `onDelete`（`MyPlaylistViews:489-493`）。搜索/收藏/最近/榜单/队列/我的歌单行**无左滑**。
  - **下拉刷新**：`.refreshable` 仅发现、歌手大全、歌单详情、歌单广场（`DiscoverView:95`、`ArtistDirectoryView:47`、`PlaylistDetailView:96`、`PlaylistSquareView:103`）；收藏/下载/榜单/新歌/识曲无。
  - **双击**：播放页封面→歌词、歌词头/空态/滚动区/黑底→封面（`NowPlayingView:208,446,1157,1165,1380`）。其他页无双击。
  - **拖动**：播放页下滑关闭（`NowPlayingView:279-299`）、进度条拖动（`:994-1011`）、歌词浏览拖动（`:1434-1447`）、侧栏左滑关闭（`DiscoverSidebar:47-50`）、助眠 MiniSlider 拖动（`SleepView:423-429`）、歌手选择卡不拖。
  - **键盘**：搜索进入自动聚焦（300ms，`SearchTabView:85-94`）；`.scrollDismissesKeyboard(.interactively)`（搜索/收藏/歌单/歌手/新歌/榜单/B站/我的歌单）；`dismissKeyboardOnTap()` 仅编辑歌曲页（`SongMetadataEditor:169`）；搜索提交收起焦点；无键盘工具栏/上一项下一项；编辑页无滚动收起？Form 内点击空白可收。
  - **滚动**：`ScrollTouchPolicy` 关延迟；列表页 `scrollIndicators(.hidden)`；收藏有滚动位置恢复。
  - 建议：对齐/拍板 · 前端交互（旧版长按/左滑明显少于设计总纲与 v3；v3 已在下载/收藏加了 `contextMenu`，旧版没有）。
- **FB-29 交互反馈中的“不一致/缺口”汇总** — 旧版：① `SearchTabView:435` 收藏无触觉，其他页有；② `MiniPlayer` 播放/切歌无触觉，播放页有；③ 下载开始是 `success` 而非设计 `.light`；④ 下载完成无触觉；⑤ 拖进度无 `scrubTick`；⑥ 发现热歌用 `.press` 而其他歌单用“亮带”，反馈不统一；⑦ 收藏心只在 SongRow 和播放页/MiniPlayer 有 bounce，下载/编辑无；⑧ `TapFlashBand` 无 Reduce Motion；⑨ 发现 flash 多一个 `Haptics.success`。建议：登记/拍板 · 前端交互。

---

## 4 导航 / 外壳（NAV）

- **NAV-01 5 Tab 结构** — 旧版：`AppRouter.Tab = discover / favorites / recognize / downloads / settings`（`AppRouter:17-19`）；标题：发现/收藏/识曲/下载/设置（`:21-29`）；无障碍：发现/我的收藏/识曲/下载/设置（`:54-62`）。**非**设计总纲的“发现/搜索/识曲/下载/资料库”。搜索是发现页内 push；助眠是侧栏 push。建议：对齐 · 前端交互（v3 `AppTab` 与此一致；但图标/样式不同）。
- **NAV-02 TabBar 结构与外观** — 旧版：自绘 `HStack(spacing:0)` 5 等分；高 `JZTabBarMetrics.height=58`；左右 6；顶部 0.5pt `primary 0.08` 分割线；纸底 `paper` 并 ignore 底部安全区（`JZTabBar:24-43,127-144`）；选中项：`Capsule(continuous)` 朱砂 10% 底高 34、`HStack(spacing:5)` 图标 19pt + `caption2.semibold` 朱砂文字（选中才出字，`minimumScaleFactor 0.7`）；未选中仅图标（`Color.secondary`）；未选中图标 `regular`、选中 `semibold` + 实心符号（`:47-85,101-113`）。建议：对齐 · 纯视觉（v3 是 5 个图标+全文字、无胶囊/无选中态差异、无徽标；旧版观感核心之一）。
- **NAV-03 TabBar 徽标** — 旧版：仅下载 Tab；`activeDownloads` 数量（`DownloadActivity.shared.activeCount`）；`99+` 封顶；`caption2.bold` 白字、朱砂胶囊、min 16×16、水平 4、偏移 `(9,-6)`；不对 VoiceOver 单独朗读，由 Tab 的 `accessibilityValue("N 个下载")` 承担（`JZTabBar:19,108-125,83`、`RootTabView:33,44,60`）。建议：对齐 · 纯视觉/前端交互。
- **NAV-04 TabBar 无障碍与动态字体** — 旧版：每个 Tab 有 `accessibilityIdentifier("tab-<raw>")`、label、value（下载数）、`.isSelected`；整体 `accessibilityElement(children:.contain)`；限制 `dynamicTypeSize(...xxLarge)`；有 `PerfProbe.tabTapped/selected/committed`（不影响 UI）（`JZTabBar:39-43,80-85`）。建议：对齐 · 前端交互。
- **NAV-05 Tab 内容保活** — 旧版：`visited` 集合 + ZStack 保留已访问 Tab 的整棵 `NavigationStack`；非当前页 opacity 0、`allowsHitTesting(false)`、`accessibilityHidden(true)`；切回不重建、不丢滚动/搜索状态；首访才创建（`RootTabView:37-44,142-145,161-188,261-354`）。建议：对齐 · 前端交互（v3 用条件分支渲染，切 Tab 可能重建；旧版“保活”是体验差异）。
- **NAV-06 页面标题与返回** — 旧版：5 个 Tab 根页用大标题（`navigationTitle` 默认 large）：发现（`DiscoverView:76`/`RootTabView:311`）、我的收藏（`LibraryView:150`）、识曲（`RootTabView:328`）、下载（`RootTabView:337`）、设置（`SettingsView:244-245`）；所有二级页 `.navigationBarTitleDisplayMode(.inline)`；返回用系统 `<`/左缘右滑（无自定义返回/无“再点当前 Tab 回根”）；搜索页 `navigationTitle("")` inline，无“取消”按钮，靠系统返回（`SearchTabView:80-81`）。建议：对齐 · 前端交互。
- **NAV-07 搜索入口** — 旧版：发现页顶部一个胶囊搜索入口（`magnifyingglass` 15pt + “搜索歌曲、歌手、专辑” subheadline + 右侧“四家一起找” caption2；高 42、纸浮底胶囊、左右 16；`DiscoverView:189-216`），点击 push `SearchView`；播放页点歌手未收录时也会跳到搜索并设 scope=artist（`NowPlayingView:570-580`）；无搜索 Tab。建议：对齐 · 前端交互（与设计总纲/v3 的独立搜索 Tab 不同；需拍板）。
- **NAV-08 侧栏** — 旧版：仅发现页 `topBarLeading` 的 `line.3.horizontal`（17 semibold，44 命中，`Haptics.tabChanged`）；`SidebarOverlay` 整屏覆盖（含底栏）：黑幕 `black 0.45`、面板宽 300 `paperElevated` 圆角 20 阴影 0.28/24/x8；标题“JZ 音乐助手” `title3.bold` + 副题“把夜里的声音调好” `footnote.secondary`；唯一入口行：`moon.zzz.fill` 朱砂 + “助眠模式” + “八十四种环境音，可叠加” + 右 chevron；页脚“更多入口陆续搬进来” `footnote.tertiary`（`DiscoverSidebar:10-120`）。**无**播放历史/设置/资料库入口。建议：对齐 · 纯视觉/前端交互（v3 也有侧栏；旧版仅一个入口，很轻）。
- **NAV-09 助眠入口链路** — 旧版：侧栏行 → `router.pendingSleep = true` → `DiscoverView` onChange → `showSleep = true` → `navigationDestination` 推入 `SleepView`（`RootTabView:63-65`、`DiscoverView:85-91`）；`SleepView.onAppear` 置 `router.sleepPageVisible = true` → `MiniPlayerOverlay` 隐藏迷你条（`MiniPlayerBar:167`、`SleepView:100-101`）；`SleepAudioEngine.onWillStart` 在音乐播放中时暂停音乐（`RootTabView:96-99`）；离开后迷你条恢复。建议：对齐 · 前端交互。
- **NAV-10 MiniPlayer 布局** — 旧版：`HStack(spacing:4)`：左侧整块 Button（封面 40 圆角 8 + 文本区：歌名 subheadline semibold 1 行、歌手 caption secondary 1 行；整块 `contentShape`）+ 心（16pt 38×44）+ 上一（15pt 38×44）+ 播放/暂停（17pt 44×44；解析中改 `ProgressView().scaleEffect(0.7)`）+ 下一（15pt 38×44）；左 8、右 4；`minHeight 56`；背景 `paperElevated` 圆角 12；底部 2pt 进度条（轨道 `primary 0.08`，已播 `accent`，左右 10，offset 到贴底；`MiniPlayerBar:26-140`）。**无**分享/下载/更多/长按；**无** `.regularMaterial`（与设计不同）。建议：对齐 · 纯视觉（v3 MiniPlayer 仅 127 行，功能/样式需对照）。
- **NAV-11 MiniPlayer 进场/隐藏/留白** — 旧版：仅当有当前歌**且不在助眠页**显示；外层底衬一整条 56 高 `paper`（防止列表透出）；出场/入场 `.move(edge:.bottom)+.opacity`，`Tokens.Motion.miniPlayer = spring(0.34, 0.86)`；列表底部留白：播放中 `64`（56+8）、无歌 `24`（`LayoutRules:84-92`、`MiniPlayerBar:153-225`）；下载页批量条出现时底部留白取 `max(64, 56+52)`（`DownloadsTabView:897-904`）；设置/下载空态用 `MiniPlayerClearance`，列表用 `MiniPlayerSpacer`。建议：对齐 · 前端交互。
- **NAV-12 点击 MiniPlayer 展开** — 旧版：点左侧信息区 → `onTap` → `router.showPlayer = true` → `fullScreenCover` 打开 `NowPlayingView`（`RootTabView:46-48,71-79`、`MiniPlayerBar:30-49`）；**无**共享元素/zoom 放大动画（直接系统 fullScreenCover 上滑）；收藏/切歌/播放键各自独立，不进播放页。建议：对齐/拍板 · 前端交互（设计总纲的 zoom 转场未实现）。
- **NAV-13 播放页容器** — 旧版：`RootTabView` 上 `.fullScreenCover`（不是 `.sheet`）；`NowPlayingView` 自己支持下滑关闭（`dismiss()`）；`.preferredColorScheme` 由全局设置决定；播放页内 `DownloadSheet`/`SourceDetailView`/`PlayerQueueSheet`/`ArtistDetailView`/歌手选择 sheet 复用（`RootTabView:71-79`、`NowPlayingView:107-175`）；下载 sheet 在根与播放页二选一（根条件 `downloadFlow.isPresented && !router.showPlayer`）。建议：对齐 · 前端交互。
- **NAV-14 外部入口 / Intent / 深链** — 旧版：`onOpenURL` 仅文件 URL → `DownloadManager.enqueueOpenIn` 导入（`JZMusicHelperApp:143-146`）；App Intents：`PlayFavoritesIntent`、`StartRecognitionIntent`、`SearchMusicIntent`（`JZIntents.swift`），经 `IntentInbox` 在 `RootTabView:192-218` 分发（播放收藏并开播放页 / 切识曲自动开听 / 切发现并搜）；多处（根/发现/下载/资料库）等待 `LaunchGate` 防冷启动抢跑；`router.searchPageDepth` 防重复 push；歌手跳转 8s 内恢复（`SearchJumpRules:183-190`）；**无** URL scheme 深链（v3 新增 `jzmusic://`）；Widget 点击默认打开 App（无深链）。建议：登记/对齐 · 前端交互。
- **NAV-15 安全区与底部留白** — 旧版：TabBar 纸底 `ignoresSafeArea(edges: .bottom)`；页面用 `MiniPlayerSpacer/Clearance`（见 NAV-11）；设置、下载空态 `.safeAreaInset(edge: .bottom)`；播放页 body 固定 `height: h` 贴顶，无底部安全区特别处理（transports 在 `Spacer(minLength: gap)` 之后）；搜索/列表页 `.scrollDismissesKeyboard(.interactively)`；侧栏 `ignoresSafeArea(edges: .vertical)`；助眠底栏 `.padding(.bottom, 12)` + 页底留白 96（`SleepView:48`）。建议：对齐 · 前端交互。
- **NAV-16 通知与系统面** — 旧版：下载完成本地通知（`DownloadManager:1770-1782`）；锁屏/控制中心 `MPNowPlayingInfoCenter` 字段：title/artist/album/artwork/duration/elapsed/playbackRate/comments=`播放模式 · 后端名`（`NowPlayingCenter:192-216`）；后台音频；无 Live Activity/灵动岛/锁屏歌词行/自定义控制中心按钮（设计总纲 §4.2 的目标未实现）；`JZWidgets` 为极简“今日精选”文本卡（8pt 朱砂圆点 + 3/4 歌名，`JZWidgets:49-87`）。建议：登记 · 需动底层/前端交互（本轮范围外，但属“旧版观感面”的缺口）。
- **NAV-17 页面可达性图（实际）** — 发现 →（搜索 / Banner→网易歌单 / 歌手大全→歌手详情 / 最近播放 / 我的歌单→歌单详情 / 最新单曲 / 酷我榜单 / 网易热歌 / B站榜 / 歌单广场→歌单详情/网易歌单）；侧栏→助眠；收藏→重复复核/播放页；识曲→播放页；下载→编辑/批量/整理/存储自检/未对齐/查看位置（设置）/播放页；设置→播放诊断/导入歌单/保存位置。**不可达**：`ImportBrowserView`（无呈现调用）。`RecentPlaysView` 内的 `SongLocator` 只用于 `locatedFlash` 高亮状态，未接工具栏“定位”/`locateToast`（实际无入口触发）——`DiscoverView:1069-1111`。建议：清理/对齐 · 前端交互。
- **NAV-18 全局 Toast 位置** — 旧版：收藏 Toast 在 App 根 ZStack 最上层（`zIndex(2)`，VStack Spacer + `ToastView`，默认底部留 56+16；`JZMusicHelperApp:98-107`）；发现/下载/定位 Toast 通过各页 `.overlay(alignment:.bottom)` 或 `locateToast`（`NowPlayingLocate:265-272`），同样底部留 72；B站用页内 overlay；定位按钮在 toolbar trailing。建议：对齐 · 纯视觉/前端交互。

---

## 5 发现页与全部详情/榜单/歌单/歌手/新歌/我的歌单（D）

### 5.1 发现首页

- **D-01 发现页整体骨架** — 旧版：`ScrollView` + `LazyVStack(alignment:.leading, spacing: 24)`，顶部 8，左右由各子块 16；`scrollIndicators(.hidden)`；`.readableWidth()`；大标题“发现”；左上 `SidebarMenuButton`；`.refreshable`；`.task` 等开屏后分阶段加载（Banner→歌手→新歌/网易新→热歌/网易热→B站→歌单广场/网易歌单）；`scenePhase == .active` 再加载；底部 `MiniPlayerSpacer`；Toast overlay（`DiscoverView:42-125,132-158`）。建议：对齐 · 纯视觉/前端交互。
- **D-02 模块顺序（实际）** — 旧版：搜索胶囊 → Banner（有才显示）→ 歌手大全 → 最近播放（有才显示）→ 我的歌单（有才显示）→ 最新单曲 → 酷我热歌榜 → 网易热歌榜 → Bilibili全站音乐榜（loaded 且非空才显示）→ 歌单广场（含网易歌单行）→ MiniPlayer 留白（`DiscoverView:43-66`）。**没有**「编辑精选」「猜你喜欢」（设计中这两块只存在于 Widget 的 `DiscoverCatalog`，不在页面）。建议：对齐 · 前端交互（旧版模块顺序与 v3 `DiscoverHomeSections` 略有差异：v3 无“我的歌单”，酷我/网易榜单是否合并见 20-v3）。
- **D-03 发现页搜索入口** — 旧版：胶囊 `paperElevated` 高 42、左右 16、内部 12；`magnifyingglass` 15 + “搜索歌曲、歌手、专辑” subheadline `tertiary` + 右侧“四家一起找” caption2 `tertiary`；`NavigationLink` push `SearchView`；`.press`；AX label/hint“打开搜索页”（`DiscoverView:189-216`）。建议：对齐 · 纯视觉。
- **D-04 顶部 Banner 轮播** — 旧版：`DiscoverBannerCarousel`；高 148（`@ScaledMetric`）、左右 16、圆角 12、clipped；`TabView(.page)`；自动 4s `easeInOut(0.45)`；圆点白 14×5/5×5；图未加载时 `paperElevated`；caption 非泛化且 >2 字才显示：底部 `footnote.medium` 白字、黑 0→0.55 渐变、左右 12、底 12、投影 0.35；点击进 `NeteasePlaylistView`；`pressSubtle`；图片预取 `maxPixel 1400`；AX label=标题或“推荐歌单”（`DiscoverBanner:15-146`、`BannerRules:8-60`）。建议：对齐 · 纯视觉/前端交互。
- **D-05 歌手大全横排** — 旧版：标题“歌手大全” `title3.semibold` + 计数（“N 位”/“热门歌手”）`caption.tertiary` + 右侧“查看全部” `footnote.vermilion`；横排 `HStack(spacing:8)` 最多 12 个 `ArtistCircleCell`（64pt 圆头像 + 名字 `caption.medium` + 粉丝 `caption2.tertiary`）；`:pressSubtle`；骨架 5 个 64 圆；失败 `StatusLine.error` + 重试；点击进歌手页（`DiscoverView:341-385`、`DiscoverCards:247-286,353-374`）。建议：对齐 · 纯视觉。
- **D-06 最近播放横排** — 旧版：仅当 `library.recentSongs` 非空；标题“最近播放” + “N 首” + “查看全部” → `RecentPlaysView`；横排最多 8 张 `MediaCard(size:104)`（104 封面圆角 8、歌名 `subheadline.semibold`、歌手 `caption.tertiary`、`pressSubtle`）；**点卡片以整份最近播放（最多 50）为队列、播第 index 首，0.30s 后开播放页**；无行亮带、无触觉（`DiscoverView:389-429,719-728`）。建议：对齐 · 前端交互。
- **D-07 我的歌单横排** — 旧版：仅当有导入歌单；标题“我的歌单” + “N 个” + “查看全部” → `MyPlaylistsView`；横排 `MyPlaylistCard` 300×100（高 `@ScaledMetric 100`）：左 100 封面（无图时黑 0.55 + `music.note.list`）、右 200 面板（封面放大 1.2 `blur 16` + 黑 0.42 底；顶部平台小标签白底 0.22 圆角 4；底：name `body.semibold` 白 1 行、creator `caption` 白 0.72、`N 首 · 平台全名` `caption2` 白 0.55；右下 chevron 13pt）；`pressSubtle`；点进 `MyPlaylistDetailView`（`DiscoverView:436-470`、`MyPlaylistViews:19-144`）。建议：对齐 · 纯视觉（v3 发现页无此模块；属旧版独有 UI）。
- **D-08 最新单曲横排** — 旧版：标题前 3 个 22pt 圆头像叠放（spacing -8、1.5pt 纸色描边）+ “最新单曲” + “每日更新” + “查看全部”→ `NewSongsView`；`NewReleaseCard` 300×100（高 `@ScaledMetric 100`）：左 100 封面、右 200 面板（同模糊底；左上“新单曲” chip：`caption2.semibold` 白、白 0.22 圆角 4、6/2；底：歌名 `body.semibold` 白 1 行、歌手 `caption` 白 0.72、`albumLine` `caption2` 白 0.55；右下 `play.fill` 13pt 白 0.92、padding 12）；`pressSubtle`；最多 12 张；点卡播整排 12 首并开播放页；骨架 = 300×100 圆角 12 `primary 0.06`；失败重试（`DiscoverView:481-538,780-917`、`KuwoPlaylist:57`）。建议：对齐 · 纯视觉/前端交互。
- **D-09 酷我热歌榜模块** — 旧版：标题“酷我热歌榜” + “查看全部”→ `ChartSongsView(chart:.hot)`；`PagedRows` 每页 3 行、共最多 21 首、横向滑页；每行 `DiscoverSongRow`：排名 `%02d` 26 宽（≤3 朱砂，其余 secondary）、46 封面圆角 8、歌名 `body.medium`、歌手 `caption.secondary`、尾部 `play.fill` 12 `tertiary`、最小高 56；按钮 `.press`（缩放/压暗，不闪带）；页点 14×4/5×4 `primary 0.55/0.15`；空/加载 = `SkeletonRows(3)`；失败 = `StatusLine.error` + 重试（`DiscoverView:553-593,686-703,921-987,993-1056`）。建议：对齐 · 纯视觉/前端交互。
- **D-10 网易热歌榜模块** — 旧版：标题“网易热歌榜” + “查看全部”→ `NeteaseChartSongsView`；同样 3 行/页、最多 21 首；数据 `feed.neteaseHot`（`DiscoverSourceIDs.hotRowLimit = 21`）；加载/失败/骨架同上（`DiscoverView:600-640`、`DiscoverLatestRules:15,19`）。建议：对齐 · 纯视觉/前端交互。
- **D-11 Bilibili 全站音乐榜模块** — 旧版：仅 `biliFeed.isVisible`（loaded 且非空）时出现；标题“Bilibili全站音乐榜” + “第N期”（`caption.tertiary.monospacedDigit`）+ “查看全部”→ `BiliChartHomeView`；`BiliChartMiniRow`：排名 + 46 封面 + 标题 `body.medium` + `歌手 · 专辑` `caption.secondary` + `play.fill` 12；3 行/页；**无专属骨架/失败块**（未加载/失败直接不显示）；点行按需解析原曲，解析成功 → `play(visibleSongs)`（整榜队列，0.30s 后开播放页）；失败 → 底部 Toast “没搜到《x》的原曲”（`Haptics.refresh`）（`DiscoverView:647-676,708-717`、`BiliChartView:613-649`）。建议：对齐 · 前端交互。
- **D-12 歌单广场模块** — 旧版：标题“歌单广场” + “N 张”/“每日更新” + “查看全部”→ `PlaylistSquareView`；横排最多 8 张 `PlaylistCoverCard`（132 封面 + 左下播放量徽标 + 名称 `subheadline.medium` 2 行）；`pressSubtle`；加载 = 3 张 `SquareSkeletonRow`；失败 = 重试块；紧随其后是网易歌单行（一直显示，除非用户点 x 关闭）：加载 3 张 `NeteasePlaylistCardSkeleton`，失败 = `paperElevated` 圆角 12 卡片（橙三角 + “网易歌单暂时取不到” + 原因 2 行 + “重试” + `xmark` 28），加载成功最多 8 张 `NeteasePlaylistCard`（132 封面 + 名称 2 行 + “N 首”）；`hideNeteaseRow` 为页面局部状态，离开重进会恢复（`DiscoverView:220-337`、`DiscoverCards:93-162,331-350`）。建议：对齐 · 纯视觉/前端交互。
- **D-13 发现页失败/重试统一块** — 旧版：`retryBlock` = `StatusLine(.error(message))` + 朱砂 footnote“重试”；用于歌手/歌单广场/最新单曲/酷我热歌/网易热歌；文案统一“XX 暂时取不到，稍后再试”；无全局离线横幅（`DiscoverView:693-702`）。建议：对齐 · 前端交互。
- **D-14 发现页下拉刷新** — 旧版：`.refreshable { refreshEverything() }` 并发刷新 daily/square/artists/bili（`DiscoverView:95-97,152-158`）；无自定义刷新头；系统转圈。建议：对齐 · 前端交互。
- **D-15 发现页 Toast** — 旧版：发现页的 `flash` 只有 B站解析失败回调调用（收藏提示走根层 Toast）；B站 `flash` = `Haptics.refresh()` + `stateChange` 显示 + 1.4s 后 `easeOut 0.2` 消失；`flash` 里的 `Haptics.success` 只有 `flash` 函数（用于 `playBili` 失败时反而 success，见 `DiscoverView:171-180,708-717`——语义略怪）。建议：对齐 · 前端交互。
- **D-16 发现页空/初始态** — 旧版：没有“整页空态”；首屏各模块各自显示骨架或隐藏；Banner 无数据不占位；歌手/新歌/热歌失败各自重试；无离线提示（`DiscoverView:42-70`、`DiscoverView:341-676`）。建议：登记/可选 · 前端交互。

### 5.2 歌单/榜单/歌手/新歌/我的歌单/导入

- **D-17 酷我歌单详情** — 旧版：`SongCollectionScaffold`；头部：112 封面（圆角 12）+ 标题 `title3.semibold` 2 行 + 作者 `subheadline.secondary` + meta（`N 首 · 播放量 · 更新于`）`caption.tertiary`；`PlayAllButtons`（未加载时点播放/随机 → 显示 `loadHint` “歌单载入中，马上开始…”并在加载后自动执行，`PlaylistDetailView:185-213`）；`SongHeaderSearch`（本页搜索 + meta）；行 `SongRow` + 心 + `leadingRank` **无**（不显示排名）；`tapFlashRow` + `RowTap`；骨架 8；失败 EmptyState“歌单暂时打不开”；下拉刷新；`SongCollectionScaffold` 自动挂“定位”按钮；导航标题“歌单” inline；无倒序（`PlaylistDetailView:9-272`、`SongListHeader:408-444`）。建议：对齐 · 纯视觉/前端交互。
- **D-18 网易歌单详情** — 旧版：`SongCollectionScaffold`；头部无封面：标题（页面名，2 行）+ `N 首 · 网易歌单` + `PlayAllButtons` + `SongHeaderSearch`；行带 `leadingRank`（从 1 起）+ 心；骨架 10；失败“这个歌单暂时取不到”；`navigationTitle` 用歌单名（fallbackTitle）；定位由 scaffold 提供（`NeteasePlaylistView:11-166`）。建议：对齐 · 纯视觉。
- **D-19 歌单广场页** — 旧版：`TextSegmentedTabs` 切换 酷我/网易（0.36/0.87，触觉）；酷我下：`FilterPill` 热门/最新 + 右侧“N 张”；3 列 `LazyVGrid`（列间距 16、行间距 24、左右 16）；`PlaylistGridCard`（方形封面 + 播放量徽标 + 名称 `footnote.medium` 2 行 + `N 首 · 作者` `caption2`）+ `pressSubtle`；网易下：3 列 `NeteasePlaylistGridCard`；切换时整块内容 `pageSwap(0.26)` 左右滑入+淡出（方向随索引），`reduceMotion` 时直接切；刷新 `.refreshable`；底部分页：`loadingMore` 小 spinner / “没有更多了”；骨架 9 格；失败 EmptyState（两种文案）；`onAppear` 最后一项触发加载更多（`PlaylistSquareView:13-339`、`DiscoverCards:166-220`、`KuwoPlaylist:86-92`）。建议：对齐 · 纯视觉/前端交互。
- **D-20 酷我榜单页** — 旧版：`SongCollectionScaffold` + 头部 `ChartPlatformMark(brand:.kuwo)` 96pt + 标题（chart.name 去“酷我”，`title3.semibold`）+ `共 N 首 · 酷我官方榜 · 每日更新`；`PlayAllButtons` + `SongHeaderSearch`；行 `SongRow` + 心 + `leadingRank`；`tapFlash` + `RowTap`；骨架 10；失败 EmptyState；`Haptics.prepare()`；数据按日缓存；导航标题 chart.name inline；定位由 scaffold 提供（`ChartSongsView:10-206`、`SongListHeader:254-309`）。建议：对齐 · 纯视觉。
- **D-21 网易热歌榜页** — 旧版：同 D-20，用 `ChartPlatformMark(brand:.netease)`；标题“网易热歌榜”；卡片标题取 `page.name` 去“网易”，空则“热歌榜”；`共 N 首 · 网易官方榜 · 每日更新`；行带排名；文案与失败态同上（`NeteaseChartSongsView:11-160`）。建议：对齐 · 纯视觉。
- **D-22 最新单曲页** — 旧版：`SongCollectionScaffold`；头部“每日最新单曲推荐” `title3.semibold` + meta（`N 首 · 最新 M月D日 · 酷我每日新歌`）+ `PlayAllButtons` + `SongHeaderSearch`；行 `SongRow` + 心（无排名）；骨架 10；失败 EmptyState“最新单曲暂时取不到”；`task` 确保加载；定位由 scaffold 提供；导航标题“最新单曲” inline（`NewSongsView:10-151`）。建议：对齐 · 纯视觉。
- **D-23 歌手大全页** — 旧版：`ScrollView` + `LazyVStack(spacing:16, pinnedViews:[.sectionHeaders])`；固定头 = `ListSearchField`（搜索歌手名字或拼音，左右 16、上下 8、纸底）；搜索态：`searchMeta`（正在找/找到 N 位/没搜成）+ 搜索网格（3 列，`ArtistGridCell` 88 圆 + 别名/歌曲数）；非搜索态：分类胶囊（`KuwoArtist.categories`，选中条件 `category==id && prefix==""`）+ 字母条（热门/A–Z；选中朱砂下划线 2pt、最小 20×28）+ “N 位 · 按粉丝排序” + 3 列网格 + 触底加载更多；骨架 9 个 88 圆；空态 3 种（取不到/搜索失败/没找到，含“清空搜索”）；`.refreshable`；`onChange(search.typed)` 实时搜索；`navigationTitle("歌手大全")` inline（`ArtistDirectoryView:14-263`、`DiscoverCards:289-326`）。建议：对齐 · 纯视觉/前端交互。
- **D-24 歌手详情** — 旧版：`SongCollectionScaffold`；头部 88 圆头像 + 名称 `title3` 2 行 + 别名 `caption.tertiary` + meta（粉丝/歌曲数/专辑数，`subheadline.secondary`）+ `PlayAllButtons`；`ListSearchField`；标题“热门歌曲”；行 `SongRow` + 心（无排名）；`tapFlash` + `RowTap`；分页底部：`显示更多`（或失败变“重试”）+ `已显示 X / Y 首` / “已全部加载 · N 首”；骨架 8；失败 EmptyState“歌手的歌暂时取不到”；`task` 首载；导航标题歌手名 inline（`ArtistDetailView:7-290`、`ArtistPaging:1-29`）。建议：对齐 · 纯视觉。
- **D-25 Bilibili 榜单页** — 旧版：顶部 `TextSegmentedTabs` 热歌榜/二创榜（`BiliChartKind`）；期数胶囊（`第N期 · M月D日` + chevron.down，最小高 30、纸浮底、0.08 描边）→ `sheet` “往期”列表（List plain，行 44，选中勾朱砂，“关闭”）；`SongHeaderStack`：期数胶囊 + `SongActionRow`（播放全部/随机）+ “共 N 首” + `SongHeaderSearch`；行：排名（≤3 朱砂）+ 52 封面 + 标题 + `歌手 · 专辑` + `play.fill`；`tapFlash`；骨架 10；失败 EmptyState“B站榜单暂时取不到”；切换榜单：优先 5 分钟缓存，否则拉取，`pageSwap` 淡入；行内按需解析原曲（`resolved` 字典）后播整榜；toast 兜底；`readableWidth`；`nowPlayingLocator` 定位（`BiliChartView:13-602`）。建议：对齐 · 纯视觉/前端交互。
- **D-26 我的歌单列表页** — 旧版：`ScrollView` + `LazyVStack(spacing:0)`；空态 EmptyState“还没有导入歌单 / 在「设置 → 导入歌单」里粘贴分享链接”；每行 `MyPlaylistRow`：52 封面 + 名称 `body` + meta（`N 首 · 平台全名 · 作者`）`subheadline.secondary` + 右 chevron 13；行最小高 72 + 左右 16、上下 4；`tapFlashRow` + 同时 `TapGesture` 触发 flash；点进详情；`MiniPlayerSpacer`；导航标题“我的歌单” inline（`MyPlaylistViews:148-220`）。建议：对齐 · 纯视觉。
- **D-27 我的歌单详情** — 旧版：`SongHeaderStack`：96 封面 + 名称 `title3` 2 行 + meta（首数/平台/作者）`caption.secondary`；`PlayAllButtons`（整份可播）；`SongHeaderSearch`；行 `SongRow` + 心 + `leadingRank`（1 起）+ `tapFlash`；删除：toolbar `trash`（destructive）→ `confirmationDialog` “删除「X」？”（删除歌单/取消），删后 dismiss；定位按钮；空态“这个歌单已经不在了”；`MiniPlayerSpacer`；导航标题歌单名 inline（`MyPlaylistViews:227-414`）。建议：对齐 · 纯视觉/前端交互。
- **D-28 导入歌单页** — 旧版：`Form`；“歌单链接”区：`TextField` 3–6 行（URL 键盘、无自动大写/纠错）+ 行内“从剪贴板粘贴”与“导入”（导入中转 `ProgressView`）；`StatusLine` 进度/错误/信息；说明“支持 QQ/网易/酷我/酷狗公开歌单分享链接，整段分享文案会忽略前后文字；导入后整份存本机不联网不变；私密歌单/我喜欢读不到”；“已导入（N 个）”区：列表行（名称 + meta）、`onDelete` 左滑删除、底部“清空已导入歌单（N 个）” destructive → 确认；导入成功 `Haptics.prepare`/`success`；错误仅 StatusLine 红/橙；导航“导入歌单” inline（`MyPlaylistViews:418-535`）。建议：对齐 · 前端交互（v3 当前为占位；见 O-08）。
- **D-29 最近播放页** — 旧版：`ScrollView` + `LazyVStack`；行 `SongRow`（心常显、已收藏）+ 左右 16；`tapFlash` + `RowTap`（以当前 `recentSongs` 快照为队列从所点歌起播并开播放页；**此页点行不调用 `recordPlayed`、不重排**）；`MiniPlayerSpacer`；`readableWidth`；纸底；导航“最近播放” inline；**无空态、无下拉刷新、无“定位”工具栏**（虽然声明了 `SongLocator`，但没有任何触发/展示定位 Toast 的入口；`locatedFlash` 永远 false）（`DiscoverView:1063-1112`）。建议：对齐/清理 · 前端交互。
- **D-30 详情页公共骨架** — 旧版：`SongCollectionScaffold`（`ScrollViewReader` + `ScrollView` + `LazyVStack(0)`；`readableWidth`、隐藏滚动条、`scrollDismissesKeyboard(.interactively)`、纸底、`nowPlayingLocator` 自动挂定位按钮+Toast；离场清搜索）；`SongHeaderStack`（左右 16、底 8、纸底）；`SongHeaderSearch`（`ListSearchField` + `caption2.tertiary` 结果计数行，空时占位 `" "` 不跳动）；`SongActionRow`（`leading` + `PlayAllButtons` + Spacer）；`ListNoMatchRow`（放大镜 28 + “没有匹配「x」的歌” + “清除搜索”胶囊朱砂 0.12，触觉 `trackChange`）；`SongHeaderCaption`（`caption.secondary` 可换行）（`SongListHeader:90-198,408-482`）。建议：对齐 · 纯视觉/前端交互。
- **D-31 详情页空态/失败文案清单** — 旧版：酷我歌单“歌单暂时打不开”；网易歌单“这个歌单暂时取不到”；榜单“榜单暂时取不到”；新歌“最新单曲暂时取不到”；歌手详情“歌手的歌暂时取不到”；歌手大全“歌手暂时取不到/搜索没成功/没找到这位歌手”；歌单广场“歌单广场暂时取不到/网易歌单暂时取不到”；B站“B站榜单暂时取不到”；我的歌单“还没有导入歌单/这个歌单已经不在了”；统一 `systemImage`（music.note.list/chart.bar/person.2/person.crop.circle…）+ “重试”按钮；EmptyState 均为系统 `ContentUnavailableView`（`*View.swift` 各文件；`Components:412-432`）。建议：对齐 · 纯视觉/前端交互（旧版文案偏“开发/诊断口吻”，如“接口可能变了或网络不通”；是否保留需拍板）。
- **D-32 详情页“定位”按钮** — 旧版：`SongCollectionScaffold` 自动在 toolbar 右上挂 `LocateNowPlayingButton`；酷我/网易歌单、歌手详情、新歌、酷我/网易榜单、B站、我的歌单详情、收藏、下载、搜索（结果态）都有；**最近播放/我的歌单列表**无。按钮形制：`scope` caption semibold + “定位” footnote semibold 朱砂、`vermilion 0.10` 胶囊、内高 30 / 外命中 44；AX label“定位到正在播放”+ hint“滚到当前播放的那首歌并闪一下；不在本列表会提示”（`NowPlayingLocate:223-250`、`SongListHeader:376-389`）。建议：对齐 · 前端交互。
- **D-33 平台矢量标卡片** — 旧版：`ChartPlatformMark` 96×96 圆角 12：`paperElevated` 底 + 品牌色 `0.16→0.02` 渐变 + 0.5 描边 + 96×0.78 的矢量标；酷我 = 橙环（椭圆 rx43.49/ry44.41、厚 5.61）+ 橙 K + 蓝音符；网易 = 红旋涡（eoFill 多段 Catmull-Rom 路径）；统一 `accessibilityHidden`；仅酷我/网易榜单页头使用（`SongListHeader:217-339`）。建议：对齐 · 纯视觉（旧版独有品牌细节；如 v3 无则值得补）。

---

## 6 搜索（S）

- **S-01 入口与进入路径** — 旧版：发现页搜索胶囊（D-03）；播放页点歌手未收录 → 跳发现并打开搜索、带 `scope=.artist` 与 `lastArtistJump`（8s 内有效，`SearchJumpRules:183-190`、`NowPlayingView:570-580`）；Intent 搜索（`RootTabView:214-217`）；**无搜索 Tab**；`router.searchPageDepth` 防重复 push（`SearchTabView:95-103`）。建议：对齐/拍板 · 前端交互（与设计总纲的搜索 Tab 冲突）。
- **S-02 页面骨架** — 旧版：`VStack(spacing:0)`：`searchField` → `scopeBar` → `ZStack(top)` 内容 + 联想浮层；纸底；`navigationTitle("")` + inline；无系统 `.searchable`、无“取消”按钮；返回靠系统 `<`/右滑（`SearchTabView:63-112`）。建议：对齐/拍板 · 纯视觉/前端交互（`.searchable` vs 自绘是冲突点）。
- **S-03 搜索输入框** — 旧版：胶囊 `paperElevated` + `primary 0.08` 0.5 描边；高 44；左右 16/上下 8；内部 12；放大镜 15pt；`TextField` `.body`，placeholder“搜索歌曲、歌手、专辑”；`never` 大写/无纠错、`submitLabel(.search)`；清空按钮 `xmark.circle.fill` 15 `tertiary`，28×40 命中；右侧“搜索” `footnote.semibold` 朱砂、“空词禁用”；`.press`（`SearchTabView:216-269`）。建议：对齐 · 纯视觉。
- **S-04 自动聚焦** — 旧版：进入 300ms 后聚焦输入框；若 `router.suppressSearchFocus`（从播放页歌手跳转过来）则消费标志不聚焦；返回/跳转不保证重新聚焦（`SearchTabView:85-94`）。建议：对齐 · 前端交互。
- **S-05 范围胶囊** — 旧版：四档 `综合/歌名/歌手/专辑`（`SearchRanker:160-176`）；`FilterPill` 选中黑 0.9 / 未选纸浮；高 32、左右 12；横向可滚；切换范围立即用当前/已提交词重搜，不重置已提交词（`SearchTabView:274-295`）。建议：对齐/拍板 · 纯视觉/前端交互（选中色与下载歌手胶囊不一致；范围是否在结果空时给“改用综合搜索”见 S-12）。
- **S-06 联想下拉** — 旧版：触发条件 CJK ≥1 字、其它 ≥2 字；280ms debounce；最多 8 条；面板 `paper` 圆角 12 + 0.08 描边 + 阴影 0.12/14/y6，最大高 330；行高 44：放大镜 `footnote.tertiary` + 歌名 `subheadline`（1 行）+ 歌手 `caption2.tertiary`（仅当歌手不在歌名中）；分隔线左缩进 16+22；点行：闪带 → 收起 → 回填歌名 → 收起键盘 → 立即搜索；`panelSwap` 显示/隐藏（`SearchTabView:120-212`、`SearchSuggestRules:14-69`）。建议：对齐 · 前端交互。
- **S-07 搜索触发规则** — 旧版：输入不自动搜；触发 = 键盘搜索键 / 点“搜索” / 切范围（有条件）/ 点历史词 / 点联想 / 歌手跳转 / Intent；`runSearch` 清空旧结果与平台状态、重置分页、记录历史、`isSearching=true`（`SearchTabView:288-295,502-558`）。建议：对齐 · 前端交互。
- **S-08 空闲态与历史** — 旧版：无历史 → `EmptyStateView`“搜一次，四家一起找 / QQ 音乐 / 网易云 / 酷我 / 酷狗 同时搜，按可信度合并排序”；有历史 → “最近搜索” `SectionHeader` + “清空”；`FlowLayout(spacing:8)` 流式胶囊（`subheadline`、左右 12/上下 7、纸浮底 + 0.08 描边、`.press`）；历史最多 20 条（`LibraryStore:19`）；底部 `MiniPlayerSpacer`（`SearchTabView:353-393`、`FlowLayout:649-690`）。建议：对齐 · 纯视觉/前端交互。
- **S-09 结果列表与行** — 旧版：`List` + 隐藏底/分隔/insets（`songListSurface`）；`PlatformStatusRow`（顶部）+ `scopeNote`（非综合时）+ 行；`SongRow`：52 封面、歌名 + `OriginalBadge`（`OriginalRules.searchBadge`）、“歌手 · 专辑”、平台胶囊、时长、心（`isFavorite`）；整行 button `.plain` + `tapFlashRow` + `RowTap`（0.30s 后以 `visibleSongs` 为队列开播并开播放页）；行左右 16；`locatedFlash`；`MiniPlayerSpacer`；AX 合并由 SongRow 负责（`SearchTabView:397-480`、`Components:99-202,257-357`）。建议：对齐 · 前端交互。
- **S-10 平台状态行** — 旧版：顶部一行 `酷我 12 · QQ 8 · 网易 暂无 · 酷狗 5`；失败项 8pt 橙三角 + “超时”；空结果“暂无” `tertiary`；有结果数字 `secondary`；合并朗读“酷我 12 条，QQ 8 条，网易无结果，酷狗超时”（`Components:306-357`）。建议：对齐 · 纯视觉/前端交互。
- **S-11 范围说明** — 旧版：非综合时显示 `只看歌名含「x」的 · N 首` / `只看歌手是「x」的 · N 首` / `只看专辑名含「x」的 · N 首`（`caption.tertiary`，左右 16，下 4）（`SearchTabView:337-349,404-411`）。建议：对齐 · 纯视觉。
- **S-12 无结果 / 未提交 / 加载态** — 旧版：加载中且无结果 → `SkeletonRows()`（5 行）；已提交且 0 结果 → `EmptyStateView`“没有找到「x」” + 范围描述 + 若范围非综合给“改用综合搜索”；已输入未提交且无结果 → 自绘“输入完按「搜索」 / 正在输入「x」”（`text.magnifyingglass` 30 light）；无结果时仍保留范围栏（`SearchTabView:299-334`、`SearchScopeRules:236-247`）。建议：对齐 · 前端交互。
- **S-13 “显示隐藏无源”控件** — 旧版：结果尾部“已隐藏 N 首无音源” + “显示/收起”朱砂按钮；**但 `showHidden` 只切换按钮文字，列表从未渲染 `hiddenSongs`**（`visibleSongs` 永远过滤掉死歌，`hiddenSongs` 只用于计数）——控件实际无效（`SearchTabView:51-57,447-448,482-497`）。建议：清理或补全 · 前端交互（v3 若已按需求做了“显示无源”，以 v3 为准）。
- **S-14 加载更多** — 旧版：页脚胶囊按钮“查看更多结果”/“正在加载…”（`arrow.down.circle` 或 `ProgressView` 0.7；高 44、纸浮底、0.10 描边、`press`）；每页 20，最多 400；按 `SearchRanker.dedupeKey` 去重；平台计数累加合并；到顶显示“已经到底了 · 共 N 首”；`loadMore` 还要求 keyword 未变（`SearchTabView:49,562-643`）。建议：对齐 · 前端交互。
- **S-15 播放解析状态** — 旧版：结果尾部 `StatusLine(.progress("正在解析音源…"))`（`SearchTabView:452-457`、`Components:257-301`）。建议：对齐 · 前端交互。
- **S-16 定位当前播放** — 旧版：结果态 toolbar 右上 `LocateNowPlayingButton`；定位到 `visibleSongs` 中的当前歌；不在列表提示“《x》不在这个列表里”；空列表“列表还是空的”；无当前“还没有在播放的歌”；高亮 1.6s 淡出；`locateToast` 1.8s；VoiceOver 播报（`SearchTabView:468-478`、`NowPlayingLocate:100-177`）。建议：对齐 · 前端交互。
- **S-17 状态重置与返回** — 旧版：搜索页由 push 新建实例，重新进入即全新状态（无跨页缓存）；`onDisappear` 取消搜索/联想任务并 `searchPageDepth -= 1`；`onAppear` 加深度；`consumePendingSearch` 处理 Intent/歌手跳转；`restoreLastJumpIfNeeded` 处理 8s 内恢复（`SearchTabView:95-110,502-527`）。建议：登记 · 前端交互。
- **S-18 键盘与滚动** — 旧版：结果/联想 `.scrollDismissesKeyboard(.interactively)`；提交搜索收起键盘；点搜索按钮先 `fieldFocused=false` 再搜；无键盘工具栏、无“取消”；输入框清空后保持焦点（`SearchTabView:178,216-269`）。建议：对齐 · 前端交互。
- **S-19 搜索范围/排序/来源口径** — 旧版：四家同时搜、`SearchService.searchRanked` 合并排序、`SearchScopeRules.filter` 本地过滤；结果行显示平台胶囊；平台状态行给每家人数/超时；无“按平台筛选”或“综合排序”切换（`SearchTabView:529-558`、`SearchScopeRules:209-233`）。建议：登记 · 前端交互（旧版范围=歌名/歌手/专辑，不是平台）。

---

## 7 播放页 / 歌词 / 心动 / 队列 / 音源（P）

- **P-01 容器与呈现** — 旧版：`NowPlayingView` 由 `fullScreenCover` 打开（`RootTabView:71-79`）；整页 `.buttonStyle(.press)`；全屏黑底视觉（不跟随纸色/外观，文字固定白/灰白）；无导航栏（自绘顶栏）；`onTapGesture(count:2)` 等手势自定义；`.sheet` 挂音源/队列/下载/歌手详情/歌手选择；`onChange(currentSong)` 重置拖动（`NowPlayingView:107-175`）。建议：对齐/拍板 · 前端交互（v3 播放页是浅色纸底；旧版是深色沉浸，属最大观感差异之一）。
- **P-02 背景** — 旧版：`Color.black` + 封面 `scaledToFill` 铺满、`blur(46)`、`opacity 0.85` + 三停渐变 `black 0.30 → 0.10 → 0.82`（top→bottom）；`ignoresSafeArea`；封面图未到时纯黑+渐变；无专辑取色；`clipped`（`NowPlayingView:303-319`）。建议：对齐 · 纯视觉。
- **P-03 顶栏** — 旧版：高 ≥44 + 顶 4；`chevron.down` 44×44 白；中间标题“正在播放”/“歌词” `footnote.medium.tracking(2)` 白 0.65；右侧（歌词时）“封面” `footnote.medium` 白 0.8（44×44）与 `ellipsis`（44×44，白、semibold）；AX：“收起播放页”“回到封面”“更多”（`NowPlayingView:323-369,371-425`）。建议：对齐 · 纯视觉。
- **P-04 更多菜单** — 旧版：系统 `Menu`；顺序：歌词态“回到封面”+ 分隔 → `Section("播放模式")` 四模式（`Label(displayName, systemImage:symbolName)`）→ 心动时“不感兴趣”（destructive，`hand.thumbsdown`）→ “音源详情”（`antenna.radiowaves.left.and.right`）→ “播放列表”（`list.bullet`）→ 有歌时“下载…”（`arrow.down.circle`）与 `ShareLink("分享", systemImage:"square.and.arrow.up")`；无“收藏/歌词”（快捷区承担）；无“定时关闭/睡眠定时”；无“歌单/加歌单”（旧版无此功能）（`NowPlayingView:371-425`）。建议：对齐 · 前端交互。
- **P-05 布局尺寸** — 旧版：`w = min(geo.width, min(screenWidth, 700))`；`gap = clamp(h*0.02, 12, 24)`；`coverSide = max(140, min(min(w-56, (h-380)*0.72), 380))`；`topBar` → 封面/歌词分支 → 标题/心动/快捷/进度/传输；`errorLine`；底部 `Spacer(minLength: gap)`；整页高 `h` 贴顶（`NowPlayingView:212-273`、`LayoutRules:37-70`）。建议：对齐 · 纯视觉。
- **P-06 封面舞台** — 旧版：圆角 **22**（`continuous`）、`white 0.12` 0.5pt 描边、投影 `black 0.45, r26, y12`；下方提示“双击封面看歌词” `caption2` 白 0.35；双击进歌词 `panelSwap`；AX button、label“专辑封面”、hint“双击看全屏歌词”、`accessibilityAction`（`NowPlayingView:429-461`）。建议：对齐/拍板 · 纯视觉/前端交互（圆角 22 vs 令牌 20；v3 是单击 + 圆角 16）。
- **P-07 封面加载/占位** — 旧版：`loadCover` 清空当前图 → `CoverImageCache.image(for:)` → 校验仍是同一首 → `withAnimation(.easeOut(0.24))` 赋图（`NowPlayingView:178-190`）；无图占位：白 0.14→0.05 渐变 + `music.note` `largeTitle.light` 白 0.6；换歌时旧图先消失再淡入新图。建议：对齐 · 纯视觉。
- **P-08 标题与歌手** — 旧版：宽 `w-56`；歌名 `FontRole.playerTitle`（title bold）白、居中、最多 2 行、`minimumScaleFactor 0.7`；歌手 `title3.medium`（白）、1 行、0.8、作为 Button 可点（打开歌手），解析中 opacity 0.55，空则禁用；AX id `player-title`/`player-artist` + hint“查看这位歌手的歌曲”；`chipsRow` 下 2（`NowPlayingView:705-743`）。建议：对齐 · 纯视觉/前端交互。
- **P-09 事实 chips 行** — 旧版：横向 `ScrollView`（不显示指示器）；`caption2.medium` 白 0.78；胶囊 `white 0.10` 底 + `white 0.18` 0.5 描边；水平 8/垂直 3；最小高 24；内容顺序：格式大写（如 FLAC）→ 码率（如 320 kbps）→ 原唱标签或平台短名 → 音质档（本地/320k 档/实测 Nk（目标 320k）/待测）→ “已下载”；合并 AX“音质 …”（`NowPlayingView:800-859`）。建议：对齐 · 纯视觉。
- **P-10 心动条** — 旧版：仅 `mode == .heartbeat` 显示；`HStack(spacing:6)`：`sparkles` `caption2.semibold` 朱砂 + 文案（`heartbeatNotice` 优先，否则 reason，否则“心动模式”）`caption` 白 0.72 单行尾部截断；规划中 `ProgressView().controlSize(.mini)` 白 0.55 + AX“正在选下一首”；“不感兴趣” `caption2.medium` 白 0.62、`white 0.10` 胶囊 9/4、`press`、`Haptics.trackChange`，AX hint “减少这首歌和这位歌手的推荐，并跳到下一首”；宽 `w-56`（`NowPlayingView:755-793`）。建议：对齐 · 纯视觉/前端交互。
- **P-11 快捷 4 键** — 旧版：等宽 `max(56,(w-32)/4)`，高 52；图标 `title3`（收藏已选朱砂 `heart.fill` / 其余白 0.82），标签 `caption2` 白 0.58（1 行，0.75）；顺序：收藏/已收藏、下载/已下载、歌词/封面、音源；图标 `contentTransition(.symbolEffect(.replace))` + `symbolEffect(.bounce, value: icon)` + `.animation(.snappy, value: icon)`；下载/音源无歌时禁用（opacity 0.35）；收藏 `Haptics.favorite` + `bouncy(0.26)`；AX label；`quickButton` 最小高 44（`NowPlayingView:863-932`）。建议：对齐 · 纯视觉/前端交互。
- **P-12 进度条与时间** — 旧版：宽 `w-48`；轨道 `white 0.20` 4pt、缓冲 `white 0.34` 4pt、已播白 4pt、圆点 12pt 白；命中区高 22；拖动 `DragGesture(minDistance:0)`：手指位置/宽度算比例，拖动中只改 `dragSeconds`，松手才 `player.seek`；时间行 `caption.monospacedDigit` 白 0.55：左 `m:ss`，右 `-m:ss`（时长未验证显示 `--:--`）；AX label“播放进度”、value“已播/总长”、可上下滑 ±5s；**拖动无触觉**（`NowPlayingView:936-1012,1290-1294`）。建议：对齐 · 前端交互。
- **P-13 传输行** — 旧版：5 等分（`sideWidth = max(52,(w-24-64)/4)`）：模式（icon + `caption2` 文字）、上一首、64×64 白圆播放/暂停（黑图标 `title2.bold`，解析中转 `ProgressView` 黑）、下一首、队列（`list.bullet` + “播放列表”）；键高 56；图标 `title2.medium` 白；`press`；`.snappy`；`contentTransition(.symbolEffect(.replace))`；触觉：模式 `trackChange`、上一/下一 `trackChange`、播放 `playbackToggle`；AX：模式“播放模式，当前X”+hint“轻点切换”、上一首/下一首/播放暂停/播放列表（`NowPlayingView:1016-1129`）。建议：对齐 · 纯视觉/前端交互。
- **P-14 错误行** — 旧版：仅 `player.errorText` 非空时在传输行下显示：`exclamationmark.circle.fill` `caption2` + 文案 `caption2` 最多 2 行（0.85）+ Spacer，橙色；宽 `w-48`；合并 AX（`NowPlayingView:262-265,1136-1149`）。建议：对齐 · 纯视觉/前端交互。
- **P-15 歌词入口/舞台** — 旧版：`showLyrics` 切换封面/歌词；歌词态：`lyricsStage`（头 + 偏移行 + 空态/`LyricsPane`）；封面隐藏；进度/传输行保留在下；顶部标题变“歌词”、右上出“封面”；双击头部/空态/滚动区/黑底回封面；`panelSwap` 切换；`showLyrics` 时禁用下滑关闭（`NowPlayingView:107-110,198-200,233-270,1153-1179`）。建议：对齐 · 前端交互。
- **P-16 歌词头** — 旧版：宽 `w-32`；歌名 `subheadline.semibold` 白 1 行 + meta `caption2` 白 0.45 1 行（“正在取歌词…”/“还没取到歌词”/“N 行 · 来源[ · 逐字]”）+ Spacer + 偏移标签 `caption2.monospacedDigit` 白 0.55（“对齐”或“+0.2s”/“−0.2s”）；双击回封面（`NowPlayingView:1181-1204,1241-1253`）。建议：对齐 · 纯视觉。
- **P-17 歌词偏移三粒** — 旧版：`慢一点 / 归零 / 快一点` 三按钮；三粒等宽、最小高 30、`caption.semibold` 白 0.82、`white 0.10` 胶囊 + `white 0.16` 0.5 描边；步长 ±200ms、范围 ±2000ms、按歌曲 id 记忆（`SettingsStore.adjustOffset/resetOffset`）；AX 容器“歌词时间微调（只作用当前这首歌）”（`NowPlayingView:1211-1247`、`LayoutRules:263-286`、`SettingsStore:204-228`）。建议：对齐 · 前端交互（v3 也有“归零/字号”，是否含慢/快见 20-v3）。
- **P-18 歌词窗与遮罩** — 旧版：`ScrollView(.vertical, showsIndicators:false)`；`LazyVStack(spacing:16)`；行宽 `w-48`，上下 `padding(.vertical,160)`；整窗 `.mask` 上下 10% 渐隐（`.clear → .black @0.10 → .black @0.90 → .clear`）；背景 clear 区域挂双击回封面；`onAppear` 无动画居中当前行；`onChange(lyricScrollIndex)` 跟随滚动；`onChange(seekNonce)` 重新钉住（`NowPlayingView:1361-1417,1420-1429`）。建议：对齐 · 纯视觉/前端交互。
- **P-19 歌词行样式** — 旧版：当前行：`FontRole.lyricCurrent`（title2 bold）白；设置“大”→ `title.bold`、“特大”→ `largeTitle.bold`；逐字时 `AttributedString` 混色；非当前行：`FontRole.lyricOther`（body）**白 0.45**；行距 `lineSpacing(3)`；居中；行内上下 4；点击跳句（冷却 0.35s、seek 后 `Haptics.lyricSeek` + 闪带）；每行 AX：label 原句、当前行 value“第 N 行，共 M 行”、hint“跳到这一句”；`RowTapFlash`（`NowPlayingView:1552-1640,1468-1480`）。建议：对齐/拍板 · 纯视觉（45% vs 设计 55%；大/特大只影响当前行，非当前行固定 body）。
- **P-20 逐字染色** — 旧版：`line.hasWordTiming` 时当前行用 `TimelineView(.animation(minimumInterval: 1/30, paused: !isPlaying))`；每个 `word` 的进度 = `clamp((nowMs - word.startMs)/140, 0, 1)`，从 `white 0.45` 混到白；无延迟/无 scale；`perCharacterSeconds=0.14` 令牌未用（硬编码 140）；`mixColor` 在 sRGB 逐通道线性插值（`NowPlayingView:1593-1598,1622-1657`）。建议：对齐 · 前端交互。
- **P-21 浏览态/自动回当前** — 旧版：`browseGesture`（`DragGesture(minDistance:10)`）一拖即 `browsing=true`、取消回位任务；松手后 4s（`LyricsUXRules.dwellSeconds`）无交互则回当前行；`browsing` 时底部出现“回到当前”胶囊（`arrow.down.to.line.compact`、`caption.semibold` 白、黑 0.55 底 + 白 0.18 0.5 描边，`press`，底部 12）并 0.2s 淡入+上移；滚动刚结束 0.35s 内点歌词不跳（防误触）；tap 判定 ≤8pt / ≤0.5s（`LyricsUXRules:127-156`、`NowPlayingView:1434-1480`）。建议：对齐 · 前端交互。
- **P-22 歌词跟随/钉行** — 旧版：`lyricAdvance = spring(0.28, 1.0)`；目标距上次居中行 >3 行 → 直接 `pinLine`（无动画）；否则动画 `scrollTo(center)`；`pinLine` 在 `[0,40,140,320]ms` 连滚 4 次抗布局跳动；`seekNonce` 变化清 browsing 并重新钉住（`NowPlayingView:1509-1545`、`LayoutRules:171` 滚动提前量 0ms）。建议：对齐 · 前端交互。
- **P-23 歌词空/加载/失败** — 旧版：加载中 `ProgressView().tint(.white)` + “正在取歌词…”；无词：`quote.bubble` `title3.light` 白 0.5 + “这首歌还没取到歌词” `subheadline` 白 0.8 + 失败原因 `caption2` 白 0.45（最多 2 行？`multilineTextAlignment`，左右 24）+ “重试” `caption.semibold` 白；进入播放页时若歌词空自动 `reloadLyrics`；AX 未显式给（文本可读）（`NowPlayingView:161-166,1257-1286`）。建议：对齐 · 纯视觉/前端交互。
- **P-24 歌词字号设置** — 旧版：设置三档“跟随系统/大/特大”（`SettingsStore:48-65`）；实际仅切换当前行字体（`NowPlayingView:1613-1619`）；`LyricFontScale.dynamicTypeSize` 计算属性**未被使用**；非当前行仍 body；未做整体歌词放大。建议：登记/拍板 · 前端交互。
- **P-25 队列 sheet 外观** — 旧版：`presentationDetents([.medium,.large])`、drag indicator visible、`presentationBackground(paper)`；内容 `VStack`：header + （心动时）“即将播放”区 + 空态或 `ScrollViewReader` 列表；列表 `LazyVStack(spacing:4)`、左右 8、底部 16；初始 `opacity(0)` → 定位后 0.12 淡入；当前行居中（`NowPlayingView:1669-1729`）。建议：对齐 · 纯视觉/前端交互。
- **P-26 队列头** — 旧版：左：`title3.bold` “播放列表” + `footnote.secondary` 副题（`N 首 · 模式 · 约 M 分钟`，总时长四舍五入分钟）；右：关闭按钮 `xmark` 13 bold `secondary`、30×30 圆 `primary 0.08`、`press`、AX“关闭播放列表”；左右 16、上 8、下 12（`NowPlayingView:1731-1769`）。建议：对齐 · 纯视觉。
- **P-27 队列行** — 旧版：高约 44+12；左 20 宽：当前行 `QueuePlayingBars`（播放中）或 `pause.fill` 朱砂（暂停），非当前 `caption2.monospacedDigit` 序号 `tertiary`；44 封面圆角 8；歌名 `subheadline`（当前 semibold 朱砂，否则 regular 主色）1 行；歌手 `caption.secondary`；尾部：当前“正在播放/已暂停” `caption2.semibold` 朱砂胶囊 `vermilion 0.14` 8/3，否则时长 `caption2.monospacedDigit` `tertiary`；点击：闪带 → `player.jump(to:)` → `dismiss()`；AX label“N 歌名，歌手”+hint；`.buttonStyle(.plain)` + `tapFlashRow`（`NowPlayingView:1834-1900`）。建议：对齐 · 纯视觉/前端交互。
- **P-28 队列空态/心动“即将播放”** — 旧版：空：`music.note.list` `title2.light` `tertiary` + “播放列表是空的” `subheadline.secondary` 居中；心动：标题“即将播放 · 心动模式” `caption.semibold.secondary` + 行（36 封面、歌名 `subheadline`、理由 `caption2.secondary`、`play.fill` 朱砂 44 命中、“xmark” secondary 44 命中，播放即跳转并关 sheet，x 为 `heartbeat.dislike` + `Haptics.trackChange`）（`NowPlayingView:1681-1683,1774-1830,1904-1914`）。建议：对齐 · 纯视觉/前端交互。
- **P-29 音源详情 sheet** — 旧版：`SourceDetailView`（文件名 `SongDetailView.swift`）；`NavigationStack` + `List`；Section：歌曲（歌名 `headline`、歌手·专辑 `footnote.secondary`）、匹配身份（结论 ✅“同一条录音”/⚠️“不是这首歌”、实际匹配、候选时长、不匹配时朱砂说明）、当前播放（后端/真实码率/容器/解析方式/体积/备注；解析中 `ProgressView` + “正在解析音源…”）、歌词（行数/来源/逐字）、时长（实际/元数据/差 >1s 提示）、当前歌词行（行文本/行时间/播放位置/偏差 `%+.1f 秒`/逐字/匹配备注）、底部说明“音质不是接口自报…”；导航标题“音源详情” inline + 关闭按钮（`SongDetailView:7-153`）。建议：对齐 · 纯视觉/前端交互。
- **P-30 点歌手（跳转逻辑）** — 旧版：点击歌手名 → `ArtistSearchRules.uniqueTapNames` 拆合唱（最多 12）；1 位：查酷我歌手资料 → 命中 `ArtistDetailView` sheet；未收录 → 跳搜索（scope=artist）；多位：弹出歌手选择卡（异步逐个补全、去重、pending 态）；选择空白 id → 跳搜索；否则 sheet 歌手详情；解析中歌手名 opacity 0.55；`openingArtist` 防重入（`NowPlayingView:486-580,677-699`）。建议：对齐 · 前端交互。
- **P-31 歌手选择卡** — 旧版：自定义 sheet：`presentationBackground(.clear)`、`.large`、drag indicator hidden；底部卡片圆角 24、填充 `Color(white:0.12)`、白 0.08 0.5 描边；行高 76（`ArtistChooserLayout`），最多可见 4 行，超过则 `ScrollView` 高 `4×76`；头像 52 圆（无图用首字/灰底）；名字 `body.medium` 白、副题 `caption` 白 0.5（pending“…”/未收录/“N 首”/“歌手”）；右侧 `ProgressView().controlSize(.mini)` 或 chevron；`.pressSubtle`；左右 18；卡片左右 16、底 24（`NowPlayingView:587-675`、`ArtistChooserLayout:510-531`）。建议：对齐 · 纯视觉/前端交互。
- **P-32 播放页无障碍** — 旧版：顶栏/封面/歌手/心/下载/歌词/音源/模式/上一/播放/下一/队列/更多均有 label；进度条 adjustable ±5s；歌词每行 label + 当前行 value + hint；封面 `accessibilityAction` 双击看词；`player-title`/`player-artist`/`player-favorite`/`player-playpause`/`player-prev`/`player-next` 给 UITest 的 id；封面图 `SongArtwork`/直接 Image 未给 label（封面是 button，有 label）；`QueuePlayingBars` hidden（`NowPlayingView` 各处；`Components:177-183`）。建议：对齐 · 前端交互。
- **P-33 播放页适配** — 旧版：宽度自适应 700 上限；高度用 `h` 与 `coverSide` 公式；无横屏（仅竖屏）；无 iPad 双栏；Dynamic Type 未做专门布局，靠 `minimumScaleFactor` 与 `lineLimit`；`Reduce Motion`：歌词推进无动画、pinLine 仍多次滚动、面板切换仍有 spring（`panelSwap` 未 gate）、封面加载 fade 仍有。建议：对齐/补 · 前端交互。
- **P-34 播放页内部不一致/死代码** — 旧版：① 封面圆角 22 vs 令牌 `playerArtwork 20`；② 非当前歌词 45% vs 设计 55%；③ `coverToggle(0.42/0.86)` 定义未用（实际 `panelSwap 0.34/0.90`）；④ `perCharacterSeconds` 未用（硬编码 140）；⑤ 拖进度无 `scrubTick`；⑥ 下载/音源在无歌时禁用，收藏未禁用（但内部 guard）；⑦ `loading` 歌词时 `lyricsEmpty` 与 `lyricsMeta` 双份“正在取歌词…”；⑧ “歌词”快捷键文案在歌词态变“封面”，图标变 `text.alignleft`（与顶栏“封面”并存）。（`NowPlayingView` 多处、`Tokens:47-53`。）建议：清理/拍板 · 前端交互。

---

## 8 收藏 / 资料库（L）

- **L-01 收藏 Tab 与空态** — 旧版：Tab 名“收藏”（无障碍“我的收藏”）；页面标题“我的收藏”大标题；空：`heart` 38pt 朱砂 0.7 + “还没有收藏的歌” `headline` + “在播放页点 ❤，或在搜索结果里左滑收藏” `footnote.secondary`（**注意：搜索页没有左滑收藏**，文案与实现不符）（`LibraryView:247-261`、`SearchTabView` 无 `swipeActions`）。建议：对齐/修正文案 · 纯视觉。
- **L-02 收藏头部** — 旧版：96×96 渐变朱砂块（0.85→0.45）+ 白 `heart.fill` 34；“我喜欢的音乐” `title3.bold`；“N 首 · 收藏即得” `footnote.secondary`；若有疑似重复：胶囊按钮 `rectangle.stack.badge.minus` + “疑似重复 N 首” `caption.medium`、`vermilion 0.10` 底 + 0.25 描边、最小高 28、`press`；左右 16、上下 16（`LibraryView:183-227`）。建议：对齐 · 纯视觉。
- **L-03 收藏操作行** — 旧版：`PlayAllButtons`（主“播放全部”朱砂圆角 12 高 44；次“随机”纸浮 + 0.5 描边）；作用于 `filteredFavorites`（搜索过滤后的列表）；空时 disabled + opacity 0.5；随机：`replaceQueue(shuffle:true)` 不打开播放页；播放全部：以过滤列表为队列 + `recordPlayed(first)` + 打开播放页；`Haptics` 无（`LibraryView:231-239`、`PlayAllButtons:13-73`）。建议：对齐 · 前端交互。
- **L-04 收藏列表骨架** — 旧版：`ScrollViewReader` + `ScrollView` + `LazyVStack(0)`；顶部 `stickyListHeader`（`SongHeaderStack`：头 + `SongHeaderSearch`，纸底，随滚动吸顶）；`ListNoMatchRow` 或行；`MiniPlayerSpacer`；`.scrollTargetLayout()`（`LibraryView:63-114`）。建议：对齐 · 纯视觉/前端交互。
- **L-05 收藏本页搜索** — 旧版：`ListSearchField`（占位“搜歌名 / 歌手 / 专辑”）+ 计数行（`SongListFilter.filteredMetaText`，如“已显示 X / Y 首”）；本地按 `LibrarySearch.rank` 排序；不匹配 → `ListNoMatchRow`（清除搜索）；离场 `search.clear()`（`LibraryView:36-53,172-180`、`SongListHeader:35-78,147-179`）。建议：对齐 · 前端交互。
- **L-06 收藏行** — 旧版：`SongRow(song, showsFavorite:true, isFavorite:true, onFavorite: toggle)` + 左右 16；行 `.plain` + `tapFlashRow` + `locatedFlash`；点击：闪带 → `recordPlayed` → 记锚点 → `RowTap`(0.30s) → 以 `filteredFavorites` 为队列播并开播放页；收藏切换 `Haptics.favorite` + `bouncy(0.26)`；`SongRow` 行高 ≥72、52 封面、平台胶囊、时长、心（`LibraryView:75-108`）。建议：对齐 · 前端交互。
- **L-07 滚动位置记忆** — 旧版：`@SceneStorage("favorites.scroll.anchor")` 存当前锚点歌曲 id；`.scrollPosition(id:)` 记录；`onAppear` 仅首次 `proxy.scrollTo(anchor, anchor:.top)`；点行时先 `noteAnchor`；点顶/搜索/切 Tab 回来可回到上次位置；注意与“定位”并存（`LibraryView:24,113-133,160-163`）。建议：对齐 · 前端交互（v3 无 `SceneStorage/scrollPosition`；旧版独有细节）。
- **L-08 收藏定位** — 旧版：toolbar 右上 `LocateNowPlayingButton`；`locator.locate(current:, songs: filteredFavorites, proxy:)`；定位到 `filteredFavorites`（搜索过滤后）；Toast/高亮/滑行同 FB-16（`LibraryView:136-145`）。建议：对齐 · 前端交互。
- **L-09 疑似重复复核** — 旧版：入口在收藏头部胶囊（L-02）；`sheet` 打开 `DuplicateReviewSheet`：`NavigationStack`；空 → `ContentUnavailableView("没有疑似重复", checkmark.circle, …)`；有 → `List` 按组：每组行（44 封面、歌名 `subheadline.medium`、歌手 `caption.secondary`、facts `caption2.secondary`=码率/体积/时长/或“码率未测得”、平台名 `caption2.secondary`）+ 按钮“合并（留音质好的）”（`borderedProminent` + `arrow.triangle.merge`）与“不是同一首”（`bordered`）；底部 `safeAreaInset` 若可撤销：“撤销上一次合并”（`arrow.uturn.backward`，minHeight 40）；导航“整理重复” inline + “完成”；`onAppear` 刷新重复组（`LibraryView:152,272-362`）。建议：对齐 · 前端交互。
- **L-10 收藏 Toast / 去重反馈** — 旧版：根层 `ToastView`；`LibraryStore.note` 2.4s 自动消失；文案：已在收藏里《x》/收藏已自动去重：合并 N 条重复/已合并「同一个文件」的 N 首重复/已合并，保留音质更好的那条（可撤销）/已撤销合并；位置底部 + 56+16；`.easeOut(0.2)`（`JZMusicHelperApp:98-107`、`LibraryStore:62-86,151,355,413,561,579`）。建议：对齐 · 前端交互。
- **L-11 最近播放页** — 旧版：见 D-29；行心常显且已收藏；无定位按钮/无空态/无下拉刷新；点行：闪带 → 取当前 `library.recentSongs` 快照 → `RowTap` 0.30s → 以该快照为队列从所点歌起播并开播放页；本页点行**不**调用 `recordPlayed`、不重排列表（对比：发现页“最近播放”卡片的 `play()` 会先 `recordPlayed`）；`DiscoverView:1063-1112`、`DiscoverView:719-728`。建议：登记/拍板 · 前端交互。
- **L-12 数据规模与清空** — 旧版：最近播放最多 50（`LibraryStore:17`）、搜索历史 20（`:18`）、识曲历史 50（`:19`）；收藏无上限；设置“数据”组可清空三者（带条数）（`SettingsView:220-230`）；收藏去重/合并（`FavoriteDedupeService`）启动时后台跑。建议：登记 · 前端交互。
- **L-13 长按/左滑（收藏）** — 旧版：**无**；长按、左滑都不存在；收藏行的“取消收藏”只能点心（`heart.fill`）或在播放页/MiniPlayer；没有“多选/批量取消收藏”；与设计总纲“收藏/下载/删除收进 swipeActions”冲突（`LibraryView` 无 `swipeActions/contextMenu`）。建议：拍板 · 前端交互（是否补旧版没有的全局长按/左滑）。
- **L-14 “资料库”合并页** — 旧版：**不存在**；收藏和最近播放分处“收藏 Tab”和“发现/最近播放→查看全部”；无“历史”Tab；与设计总纲 `资料库（收藏/最近/历史）` 冲突。建议：拍板 · 前端交互（v3 同旧版无资料库 Tab；保持现状或按设计已由 30-spec 裁决）。

---

## 9 下载 / 本地库 / 编辑 / 存储自检 / 保存位置 / 批量写回 / 导入（W）

### 9.1 下载 Tab

- **W-01 页面结构** — 旧版：`DownloadsTabView` 由 `RootTabView` 包 `NavigationStack`、大标题“下载”；有歌时 `List(.plain)` + 隐藏底/分隔；头图（W-04）→ 导入进度条（W-20）→ 写回/对齐进度 → `正在下载（N）` → `失败（N）` → `已完成/歌手（N）` → 加载更多 → 底部 64pt 占位；`.safeAreaInset(.bottom)` 额外留白（批量条出现时取 `max(64, 56+52)`）；无内容时显示空态（W-03）；`locateToast`；`.searchable` 挂列表（`DownloadsTabView:169-295,478-692,897-904`）。建议：对齐 · 纯视觉/前端交互。
- **W-02 顶栏** — 旧版：左 `ellipsis.circle` 打开“导入与整理”菜单；右：普通态 = `checklist`（AX“多选”）+ `LocateNowPlayingButton`；多选态 = “全选/取消全选” + “完成”；无“编辑”文字按钮；搜索框固定在导航栏抽屉 `.navigationBarDrawer(displayMode:.always)`（`DownloadsTabView:181-183,667-690,664-666`）。建议：对齐 · 前端交互。
- **W-03 空态** — 旧版：`EmptyStateView`“还没有下载任务 / 在播放页点「下载」，选一个音质。\n已有的本地音乐也可以导进来。” + 动作“导入本地音乐”；下方 footnote“会打开系统「文件」选择器；也可以点右上角「⋯」从「JZ 音乐」文件夹导入”；`.safeAreaInset` 放 `MiniPlayerClearance`；padding top 24 / bottom 32（`DownloadsTabView:371-390`）。建议：对齐 · 纯视觉。
- **W-04 头图与摘要** — 旧版：96×96 渐变朱砂块 + 白 `arrow.down.circle.fill` 34；标题“我的下载” `title3.bold`；摘要（`artist?` + “N 首” + 时长（“X 小时 Y 分”或“M 分钟”）+ 体积 + 若还有更多“已显示 X”）`footnote.secondary` 最多 2 行；下方小胶囊“播放全部”（play.fill）与“随机”（shuffle）高 34、`paperElevated` + 0.10 0.5 描边、footnote、禁用当 `finished` 空；再下：`folder` + 当前路径 + `·` + `Music · Lyrics · Cover`（caption2 tertiary 1 行）；最下：歌手筛选条（W-05）；左右 16、上下 16（`DownloadsTabView:1007-1081`）。建议：对齐 · 纯视觉/前端交互。
- **W-05 歌手筛选条** — 旧版：横滚 `HStack(spacing:8)`：“全部 N” + 前 12 位歌手胶囊（顺序由 `DownloadArtistFilter.groups` 决定）+ “全部歌手” chevron.down；胶囊最小高 44、左右 12；选中朱砂底白字（计数白 0.85）、未选 `paperElevated` + 0.10 0.5 描边（计数 secondary）；选中切换 `spring(0.28,0.86)` + `press`；点“全部歌手”→ `ArtistPickerSheet`（List plain + `.searchable("搜歌手名")`，行：名称/时长/“N 首”/选中勾朱砂，44 高）；筛选后空提示“这位歌手名下已经没有已下载的歌了。点上面的「全部」看整个库。”；筛选值变化重置分页；若筛选的歌手已不存在自动清空（`DownloadsTabView:105-128,570-581,1089-1163,1699-1781`）。建议：对齐 · 前端交互。
- **W-06 搜索** — 旧版：`.searchable(prompt:"搜歌名 / 歌手 / 专辑 / 文件名")` 固定显示；输入后 200ms 防抖写 `appliedQuery`；缓存（`DownloadsSearchCache`）按 revision/query/artist 失效；匹配歌名/歌手/专辑/文件名；切换查询/歌手重置 `visibleLimit` 到 8 并补行；无结果时列表只剩空 + 加载更多？实际：`slices` 返回空，显示头图+空（无专门“无结果”空态；仅头图/摘要与“已显示 0”）；底部 `loadMoreRow` 有额外提示“搜索命中的歌里还有 N 首没显示…”（`DownloadsTabView:273-278,562-595,727-733,1593-1674`）。建议：对齐/补 · 前端交互（搜索无结果建议补空态，v3 已有/无见 20-v3）。
- **W-07 分段与计数** — 旧版：Section 头 `footnote.semibold.secondary`、`textCase(nil)`、左右 16、上 12；顺序：正在下载（N）→ 失败（N，若 `shown<failed.count` 写“失败（N · 已显示 M）”）→ 已完成（N）/当前歌手（N，带已显示）；排序：新→旧（`DownloadItem.newestFirst`）；`DownloadListPaging`：首帧 8、补到 80、步进 24；失败配额：预算 <20 取 `min(failed, max(1, budget/4))`，否则 `min(failed, max(budget/4, min(20, budget)))`；进行中始终全显示；`首次进入/换搜索/换歌手` 重置为 8 并异步补到 80（`DownloadsTabView:130-137,696-708`、`DownloadItem:431-503`）。建议：对齐 · 前端交互。
- **W-08 进行中行** — 旧版：`activeRow`：`rowHeadline`（多选时 20pt 圈 + 52 封面 + 歌名 `body` 1 行 + 副题“质量 · 等待中/进度%” `subheadline.secondary` + 右侧歌手 `footnote.tertiary`）+ 若下载中且进度 <0.999：`ProgressView(value:)` 朱砂、左右 16；上下 8；点击仅在多选态切换勾选；整行 `.onTapGesture`（非 Button，无行亮带）；左滑“取消”（destructive，`xmark.circle`）（`DownloadsTabView:503-514,1261-1281,1306-1332`）。建议：对齐 · 纯视觉/前端交互。
- **W-09 失败行** — 旧版：副题“质量 · 失败”橙色；`errorMessage` `caption2` 橙色最多 3 行；左右 16；左滑两键：删除（destructive，trash）+ 重试（`arrow.clockwise`、tint 朱砂）——**无确认**直接删/重试；`retry(itemID:useBackground:true)`（`DownloadsTabView:520-546,1285-1303`）。建议：对齐/拍板 · 前端交互（左滑删除无确认 vs 多选删除有确认）。
- **W-10 已完成行 `DownloadRow`** — 旧版：48 封面（圆角 8）；歌名 `body` 1 行；`歌手 · 专辑` `subheadline.secondary` 1 行；右侧两行：上一行“文件状态点（若有）+ 时长 `footnote.monospacedDigit.tertiary` 定宽 36 右对齐”，下一行“质量行 `caption2.tertiary`”：`本地 · `（若 import）+ `item.quality.labeled(kbps: 实测)` + ` · ` + `体积`（实测码率 = `totalBytes*8/duration/1000`）；行最小高 72、垂直 4、水平 4；`contentShape`；整行 AX 合并；无平台胶囊/无心/无排名；`PerfProbe.firstRow`（`DownloadsTabView:1381-1478`、`Song:65-74`）。建议：对齐 · 纯视觉。
- **W-11 文件状态点** — 旧版：6pt 圆点：`inSync` 绿 0.85、`sidecarOnly` 灰 0.55、`missing` 橙 0.9、`unsupported` 灰 0.25、`fileMissing` 红 0.85；AX label = `DownloadCompanion.FileTruth.label(state)`；只在有 `fileState` 时显示在时长左侧（`DownloadsTabView:1549-1568,1453-1455`）。建议：对齐 · 纯视觉/前端交互。
- **W-12 已完成行交互** — 旧版：整行 Button `.plain` + 自定义闪带（`showTapFlash`：`TapFlashBand` 0.36s，非 `tapFlashRow`）+ `RowTap` 0.30s；点：多选态切换勾选；普通态：以 `scopeSongs`（所有已下载，按歌手筛选后，新→旧）为队列、点中歌为起点，0.30s 后播并开播放页；若该行不在当前列表 → Toast“这一行不在当前列表里，下拉刷新后再点”；左滑“删除”（destructive，立即删文件）+“歌曲信息”（pencil、tint 灰、`SongMetadataEditor`）；无长按；`locatedFlash` + 定位；**无“播放/分享”行内按钮**（与预演图 05 不同）；无点击“取消下载”之外的暂停（进行中只能取消）；`armVisibleRows/revealRowForCurrentSong` 分页定位逻辑（`DownloadsTabView:817-877,1206-1257,1783-1817`）。建议：对齐 · 前端交互。
- **W-13 多选与批量条** — 旧版：点 `checklist` 进多选：清空 `picked`；行前 20pt `checkmark.circle.fill`（选中朱砂）/`circle`（灰 0.5）；右上“全选/取消全选”（带 0.15 easeOut）+“完成”；批量条仅在选中 ≥1 时出现：高 52、`paperElevated`、顶部圆角 12、左右 8；“已选 N 首” `footnote.medium.secondary` + “编辑”（pencil，44 高）+“删除”（trash，`vermilion 0.14` 胶囊、44 高，destructive 语义）；出现 `stateChange` + move bottom；编辑 → `BatchMetadataEditor`（picked 项）；删除 → `confirmationDialog`“删除选中的 N 首？”（文件一起删不掉）→ 逐项 cancel/remove + 退出多选 + Toast“已删除 N 首”；条目变化/搜索/筛选时 `picked` 自动裁剪（`DownloadsTabView:919-994,242-261`）。建议：对齐 · 前端交互。
- **W-14 批量编辑** — 旧版：`BatchMetadataEditor`：`Form`，开关“改歌手”+ 文本框“歌手”、“改专辑”+ 文本框“专辑”；footer“将改 N 首。只改这里填的字段并锁住它们；歌名与封面不动。”；取消/应用（空/未选禁用）；应用后逐项 `MetadataWriter.apply` + `enqueueCompanionFill`（`SongMetadataEditor:412-461`）。建议：对齐 · 前端交互。
- **W-15 单曲编辑入口** — 旧版：已完成行左滑“歌曲信息”→ `.sheet` `SongMetadataEditor(item:onSaved:)`，保存后 Toast 提示（`DownloadsTabView:188-191,1249-1253`）。建议：对齐 · 前端交互。
- **W-16 编辑歌曲信息表单** — 旧版：`NavigationStack` + `Form`，Section 顺序：① 文件（原文件名 `footnote.monospaced` 可选中）② 歌曲信息（歌名必填/歌手/专辑；footer 说明改过的字段锁住、不改文件名）③ 封面（72 预览 + `PhotosPicker` 从相册选 + 取消 + 提示）④ 待确认（若匹配到建议：分数 `%.2f` + 歌名·歌手·专辑 + “采用这个”）⑤ 文件里现在是（逐字段：歌名/歌手/专辑/封面/歌词 + 符号与颜色：✓ 绿=一致、橙三角=没写进、蓝循环=旧值、灰减号=本来没有；按钮“以文件为准（覆盖列表）”；footer 解释 A 方案；读不出显示说明；读取中 spinner）⑥ 动作：重新联网匹配（`arrow.triangle.2.circlepath`）/ 恢复自动（`arrow.uturn.backward`，destructive）⑦ 来源（当前来源/手填锁定/封面可能不匹配橙字）⑧ message；toolbar 取消/保存（保存禁用空歌名）；overlay 大 spinner；`.dismissKeyboardOnTap()`；`task` 读文件真值；保存：封面写盘（600 方图 JPEG 0.85 → Cover 旁车）或失败提示，然后 rematch 回调 Toast（`SongMetadataEditor:19-409`）。建议：对齐 · 前端交互（旧版信息密度高；v3 MetadataEditorScreen 也走“文件是真相”，逐项对照见 20-v3）。
- **W-17 封面选择/写盘** — 旧版：`PhotosPicker(.images)` → `loadTransferable(Data)` → `squareJPEG(side:600)`（按最大边等比裁切居中，JPEG 0.85）；预览 72 圆角 8；取消按钮；写 `Cover` 旁车并 `CoverImageCache.invalidate`；失败 Toast“封面写盘失败，歌曲信息已保存”（`SongMetadataEditor:327-386,465-497`）。建议：对齐 · 前端交互。
- **W-18 导入本地音乐（系统选择器路径）** — 旧版：菜单“导入本地音乐（选择文件）”→ `DocumentPickerPresenter.present`：`UIDocumentPickerViewController(forOpeningContentTypes:[.audio,.item], asCopy:true)`、多选、显示扩展名；顶层 VC 被占时 0.3s 重试最多 3 次，否则错误文案；`onPick` 后 dismiss 再回调；选完 `flash("已选 N 个文件，开始导入…")` → 导入进度 banner（W-20）；系统选择器说明文案“选了就等它一下，别反复点；一次选 150 首以内最稳”；导入报告 `alert("导入")`；`ImportBrowserView` 里还有同款选择器入口（不可达，见 W-19）（`DownloadsTabView:196-202,303-366,350-366,2176-2258`、`ImportBrowserView:1875-1897,2158-2168`）。建议：对齐 · 前端交互。
- **W-19 `ImportBrowserView`（建成但不可达）** — 旧版：`NavigationStack` + `List(.insetGrouped)`：顶部提示、 “从「文件」里选（推荐这条）”区（主按钮“选择文件导入” + 长说明）、 “或者从「JZ 音乐」文件夹导入”区（打开「文件」App、刷新、全选本页 N 首、扫描整个容器并导入）、footer 说明可播格式/不支持格式/去重；路径面包屑“文件 › JZ 音乐 › …”；文件夹行（`folder` 朱砂/chevron）、音频行（`music.note` + 大小/格式 + 勾选圈）、不支持格式灰显 + 提示；`上一级`；空文件夹/读取中文案；toolbar 关闭/导入（N）；`onDelete`? 无；无任何 `present`/`NavigationLink` 指向它 → **死界面**（`DownloadsTabView:1831-2169`；全仓搜索仅定义处）。建议：清理或接回 · 前端交互（若产品仍想保留“文件夹浏览导入”，这是现成设计）。
- **W-20 导入/写回进度 banner** — 旧版：`List` 顶部行（无背景/无分隔/无 insets）：`ProgressView` 0.8 + 标题（“正在取回 N/M”/“正在导入 N/M”/“正在写回歌曲信息 N/M”/“正在检查文件对齐 N/M”）`footnote.semibold` + 当前文件名 `caption2.secondary` 1 行 + 取消/停止 footnote；写回/检查共用 `writeProgressRow`；`importProgress` 可取消；`fileStateScanProgress` 不可取消（`DownloadsTabView:402-467`）。建议：对齐 · 前端交互。
- **W-21 整理重复** — 旧版：菜单项“整理重复（同曲留最高音质）”（`rectangle.stack.badge.minus`；整理中变“正在整理重复…”并禁用）→ `confirmationDialog`“把同一首歌的多条合成一条？（只留音质更好的）”按钮“整理”（destructive）+“取消”；整理后用 `lastImportReport` 走导入报告 alert：“没有需要整理的重复”/“已合并 N 条，释放 X”；`deduping` 状态（`DownloadsTabView:203-219,310-316,626-641`）。建议：对齐 · 前端交互。
- **W-22 文件对齐检查 / 歌曲信息写回** — 旧版：菜单项“检查文件对齐（封面/标签/歌词）”（`doc.text.magnifyingglass`，点击 `scanFileStates()` → flash“没有可检查的歌”/“开始检查 N 首…”）与“把歌曲信息写进音频文件（封面/歌名/歌手/专辑）”（`square.and.arrow.down.on.square`）→ `confirmationDialog`“把现在显示的歌曲信息写进音频文件？”（按钮“开始写回”+“取消”；message 明确“将处理 N 首：歌名/歌手/专辑/时长/封面/歌词一起写进音频文件本身（别的标签和音频本身一个字节都不动）；已一致会跳过；没封面的补 Cover 旁车”）；完成后 `alert`（标题“文件对齐检查”/“歌曲信息写回”，消息报告；若 `lastUnresolved` 非空多一个“查看明细（N 首）”→ 0.35s 后开 `UnresolvedListSheet`）（`DownloadsTabView:319-342,432-467,626-651`）。建议：对齐 · 前端交互。
- **W-23 未对齐明细 sheet** — 旧版：`UnresolvedListSheet`：`NavigationStack`+`List`；行：名称 `body`、原因 `footnote.orange`、字段明细 `caption2.monospaced` 可选中；footer 图例“「只重跑这些」只动上面 N 首，不碰其它歌。字段明细里 ok=一致 · differs=旧值 · missing=没写进 · empty=本来就没有”；toolbar：关闭 / 复制（`doc.on.doc`→“已复制”1.5s）/ “只重跑这些”（`retryUnresolvedSongInfo` 后 dismiss）；标题“未对齐 N 首” inline（`DownloadsTabView:1482-1542`）。建议：对齐 · 前端交互（v3 无“未对齐/只重跑”界面；旧版独有）。
- **W-24 存储自检 sheet** — 旧版：入口菜单“存储自检（空间被谁占了）”（`internaldrive`）；`StorageAuditSheet`：`NavigationStack`+`List`；顺序：汇总（磁盘合计/音频合计/记录合计/音频−记录（>50MB 朱砂警告）/旁车与其它 + footer）→ 废纸篓（仅 >0：行“废纸篓里还压着”+ 文件数 + 清空按钮 + footer 说明 .Trash 真凶）→ 按目录 → ImportStaging（清空导入暂存）→ 写标签临时文件（前 6 个 + 清掉 1h 前）→ tmp 旧残留（前 6 个）→ 孤儿音频（前 10 个 + 删掉）；所有删除前 `confirmationDialog`；toolbar 关闭 / 复制 / 重新检查（`arrow.clockwise`）；底部胶囊提示 2s；空/加载“正在量磁盘…”；复制格式固定文本；`task` 自动跑（`StorageAuditSheet:11-349`、`DownloadsTabView:329-333,648-651`）。建议：对齐 · 前端交互。
- **W-25 保存位置** — 旧版：设置 → 下载 → “保存位置” NavigationLink（右侧当前路径 2 行 + 下方绝对路径 `caption2.tertiary` 中间截断，`SettingsView:200-217`）；`DownloadLocationView`：`Form`；“当前保存位置”区（路径/绝对路径可选中/三子目录 `歌曲 → Music　歌词 → Lyrics　封面 → Cover`/保存提示朱砂/书签失效橙字）；“选一个文件夹”区（`folder` 行 + “默认”标记 + 勾；新建文件夹…）；“保存”主按钮（`borderedProminent` 禁用未选/当前）；“恢复默认（文件 › JZ 音乐 › Download）”；新建 alert（TextField“文件夹名，例如 车载音乐”；“创建并保存”；说明建在 JZ 音乐下立即生效）；失败 alert“没保存成”；导航“保存位置” inline；路径文案规则：默认“文件 › JZ 音乐 › Download”，iCloud Drive 映射“iCloud Drive …”，子目录 Music/Lyrics/Cover（`DownloadLocationView:17-202`、`LayoutRules:325-388`）。建议：对齐 · 前端交互。
- **W-26 导入报告/结果 alert** — 旧版：`alert("导入", isPresented: lastImportReport != nil)` 单按钮“好”；`activeReport` 优先取 `lastFileStateReport` 再 `lastSongInfoWriteReport`；`clearReports()` 同清两者；报告文案由 `DownloadManager` 生成（长文本）；单按钮最多 +“查看明细”（`DownloadsTabView:196-202,626-641`）。建议：对齐 · 前端交互。
- **W-27 下载音质/取源 sheet** — 旧版：`DownloadSheet`：`NavigationStack` + `ScrollView` + `VStack(spacing:24)`；背景 `paper`、导航“下载” inline、“关闭”按钮；`.presentationDetents([.medium,.large])`、drag visible；阶段：
  - choosing：标题“选择音质” `title3`；三档行（`DownloadGuard.qualityOptions()`；行：质量名 `body` + 说明 `caption.secondary` 2 行 + chevron；60 高、纸浮底圆角 12、`press`）；底部说明“点一下就直接开始下载：先核对音源（跨平台换源，最多 40 秒），拿到的就是这一档才下；万一只取到更低档位，会先问你一句，不会悄悄降级。”
  - resolving：`ProgressView` + “正在核对音源…” + 40 秒说明 + “取消”；
  - offer：标题“可以下载 X”/“只有 X” + note（isExact 灰 / 否则橙）+ facts（来源/实测/体积，三行 + 分隔线，纸浮底圆角 12）+ 可选“取源诊断”（caption2 monospaced 可选中，纸浮底）+ 主按钮“开始下载/重新下载”朱砂圆角 12 高 44 + “换个档位” + 仅 Wi-Fi/后台提示；
  - started：`checkmark.circle.fill` 40 朱砂 + “已开始下载” + 质量·体积 + 说明 + “去看下载”（dismiss 后 `showPlayer=false`、`tab=.downloads`）；**1.8s 自动关**（`DownloadFlow:246-249`）；
  - failed：橙三角 + 文案 + 可选诊断 + “重试”/“关闭”；
  - 重复下载确认在根：`confirmationDialog`“本地已有《x》”（仍然下载（两份并存）/ 覆盖本地（删旧再下）destructive / 取消）+ message（已有：歌名·歌手（质量·体积））；header 56 封面 + 歌名/歌手 + “已在本地”；`Haptics.success` 开始成功（`DownloadSheet:9-328`、`JZMusicHelperApp:119-135`、`DownloadFlow:109-262`）。建议：对齐 · 前端交互（v3 `DownloadPanel` 结构不同；按 20-v3 对照）。
- **W-28 下载完成通知** — 旧版：`DownloadManager.notifyCompletion`：仅在通知已授权时发；标题“下载完成”、正文“歌名 - 歌手”、默认声音、1s 后触发；无触觉、无应用内完成动画/横幅（`DownloadManager:1770-1782`）；`DownloadNotifications.requestIfNeeded` 首次开始下载时请求权限（`DownloadFlow:111`）。建议：对齐/补 · 前端交互（旧版无完成动效；设计总纲有“行内进度收起 + snappy 图标切换”未实现）。
- **W-29 播放全部/随机** — 旧版：头图小胶囊“播放全部”→ `scopeSongs`（已完成 + 当前歌手筛选，新→旧）→ `SongListPlay.playAll` → 打开播放页；`随机` → `replaceQueue(shuffle:true)`（不打开）；无歌禁用；`scopeSongs` 与列表显示顺序一致（`DownloadsTabView:1346-1362`）。建议：对齐 · 前端交互。
- **W-30 分页/加载更多** — 旧版：列表底部“已显示 X / Y 首” `footnote.secondary` + 胶囊按钮“继续加载 min(24, 隐藏) 首（还有 N 首没显示）”（`arrow.down.circle`、`subheadline`、44 高、纸浮底）；若在搜索中额外提示“搜索命中的歌里还有 N 首没显示…”；`onAppear` 自动加载（0.4s 节流）；`hasMore` 为 false 不显示任何“到底了”文案；`visibleLimit` 初值 8、补行每步 4 到 80；`revealRowForCurrentSong` 定位时自动扩页到目标行（`DownloadsTabView:711-752,804-831`、`DownloadItem:431-503`）。建议：对齐 · 前端交互。
- **W-31 定位当前播放（下载页）** — 旧版：toolbar 定位按钮；若当前歌手筛选不含当前歌：先查 `completedSongs` 是否在库里，不在 → “《x》不在下载里”；在 → 清空筛选并 `DispatchQueue.main.async` 重试；`revealRowForCurrentSong` 扩页；`ListLocate.pair(finished)` 以 `rowIDs`（UUID）滚动；`locator.locate` 高亮/滑行/Toast；`locatedFlash(item.song)`（`DownloadsTabView:843-877`、`NowPlayingLocate:72-97`）。建议：对齐 · 前端交互。
- **W-32 下载页空/失败/进度三态汇总** — 旧版：导入中 banner（W-20）、写回/对齐 banner、进行中 ProgressView、失败行橙字、报告 alert、无网络时“仅 Wi‑Fi”拦截在 DownloadSheet 的 failed（`DownloadGuard.refusalReason`）；列表无整页“加载中”骨架（本地数据即时读）；`armVisibleRows` 分帧补行（`DownloadsTabView:765-813`）。建议：登记 · 前端交互。

---

## 10 识曲（R）

- **R-01 识曲 Tab / 顶栏** — 旧版：大标题“识曲”；右上 `Menu`：`HStack(spacing:2)` “听 12 秒” `footnote` + chevron.down 9pt；菜单 12/15/20 秒（当前项带 `checkmark`）；监听/辨认中禁用；写在 `SettingsStore.recognizeSeconds`（`RecognizeView:77-101`、`SettingsStore:101-103`）。建议：对齐 · 纯视觉/前端交互。
- **R-02 页面骨架** — 旧版：`ScrollView` + `VStack(spacing:24)`：`RecognizeStage`（高 236）→ `phaseText` → `resultSlot` → `recentSection` → `MiniPlayerSpacer`；顶 16；`readableWidth`；隐藏滚动条；背景挂 1×1 `FingerprintHostView`（`opacity 0.01`）；`onDisappear` 取消聆听；切 Tab / 开播放页自动取消（监听/辨认中）；`pendingRecognize` Intent 自动开听；`task` 处理 Intent（`RecognizeView:52-130`）。建议：对齐 · 纯视觉/前端交互。
- **R-03 舞台结构与尺寸** — 旧版：`RecognizeStage` 是整块 Button（`PressFeedbackButtonStyle(0.96, 0.9)`）；高 236、满宽；层级：halo（160）→ 聆听层（声波+频谱）/ 倒计时环（204）→ 雷达环（204，辨认）→ 成功脉冲（136，结果）→ core（136 纸浮圆 + 0.5 0.08 描边 + 图标 36pt）；AX ignore + label（按相位“开始识曲/正在聆听，轻点停止/正在辨认/已识别出歌曲，轻点再听一次/这次没听出来，轻点再试一次/识别没成功，轻点再试一次”）+ `.isButton`（`RecognizeStage:15-47`、`RecognizeMotion:23-29`）。建议：对齐 · 纯视觉/前端交互。
- **R-04 聆听拍** — 旧版：三圈声波：`circle` 136、描边朱砂 2pt、峰值 0.32（0.32×(1-p)）、周期 1.5s、错峰 0.42s、scale 1→1.55；24 根径向电平条：宽 3、半径 80、基准长 3、最大 15、峰值透明 0.75，长度 `3 + 12*level*wobble`（`wobble=0.55+0.45|sin(i*0.73+t*2.3)|`），旋转均分 15°，透明度 `0.75*(0.45+0.55*level)`；12s 倒计时环：204、底轨 `primary 0.08` 2pt、进度朱砂 0.90 2pt、`trim 0→countdownProgress`、-90°、`linear(0.9)` 随 remaining；`TimelineView(.animation(minimumInterval:1/30))`；halo 0.05 + `1+level*0.06`；core `1+level*0.03`；图标 `stop.fill` 朱砂；触觉 `listeningStart` medium（`RecognizeStage:90-182,213-237`、`RecognizeMotion:33-127`）。建议：对齐 · 前端交互。
- **R-05 辨认拍** — 旧版：声波/频谱收掉；204 底环 `vermilion 0.10` 2pt + 0.18 弧长 `AngularGradient(0→vermilion)` 2.5pt，`1.1s/圈`（`scanRotation`），`TimelineView(30fps, paused: reduceMotion)`（reduce 时固定 0.25 圈）；`waveform` 图标 + `.symbolEffect(.variableColor.iterative.reversing, options:.repeating, isActive: recognizing && !reduceMotion)`；halo 0.08 + scale 1.02；core 0.97；文案“正在辨认…”/“比对曲库中”（`RecognizeStage:186-209,239-267`、`RecognizeView:147-148`、`RecognizeMotion:59-61,130-136`）。建议：对齐 · 前端交互。
- **R-06 结果拍** — 旧版：`SuccessBurst` 136 圆环、朱砂 0.55→0、2pt、scale 1→1.55、`easeOut(0.55)`（仅 `result && !reduceMotion`）；core 1.05、halo 1.10、图标 `checkmark` 朱砂；触觉 `success`；结果卡 `move(edge:.bottom)+opacity`，`resultIn = spring(0.42, 0.86)`；`phaseText` “听出来了” + 无副题（`RecognizeStage:279,313-327`、`RecognizeView:149-150,204-213`、`RecognizeMotion:66-67,139-148`、`Tokens:102`）。建议：对齐 · 前端交互。
- **R-07 没听出来/失败拍** — 旧版：`keyframeAnimator` 横向抖：6 → −6 → 3.6 → −2.1 → 0，时长 0.06/0.09/0.08/0.07/0.06（共 0.36s）；图标 `waveform.slash`（没听出）/`mic.slash.fill`（失败）secondary；文案 `title3` + 副题（“确认声源还在放、手机是外放（没戴耳机）、音量别太小”/失败原因）+ 按钮“再听一次/再试一次”；文案切换 `.textSwap = easeOut(0.18)`、插入从下 6pt 上浮 + 淡入、移除只淡出；触觉 warning / error；halo 0.05 不缩放；core 1（`RecognizeStage:75-85,271-291`、`RecognizeView:151-197`、`RecognizeMotion:69-70,151-156`）。建议：对齐 · 前端交互。
- **R-08 聆听流程（UX 细节）** — 旧版：点麦克风 → 申请权限（拒绝 → `.failed("没有麦克风权限。到「设置 → JZ 音乐 → 麦克风」里打开再试。")`）→ **若音乐在播先暂停**（`player.toggle()`）→ 开始采集（`AudioCapture`）→ 每秒递减 `remaining`；第 6 秒（`earlySeconds`）尝试早停命中（`KugouRecognizer` 命中即出结果）；到点停采 → 辨认；再点舞台/按钮可取消（`cancelListen` 清空状态回 idle）；切 Tab、打开播放页、离开页面都会取消进行中；结果保留（`RecognizeView:494-599`）。建议：对齐 · 前端交互。
- **R-09 采集阈值与电平** — 旧版：`level = level*0.55 + min(max(rms*5.5,0),1)*0.45`；停采后 `pcm.count < 8000*2` → “麦克风没采到声音（可能被别的 App 占着）”；`peak < 0.008` → “几乎没听到声音。确认声源还在放、手机是外放（没戴耳机）、音量别太小。”；`channelError`（酷狗/网易通道错误）→ `failed(channelError)` 否则 `noMatch`；开始 → `.listening`；录音不保存（Info.plist 文案）（`RecognizeView:537-618`）。建议：登记 · 需动底层（UI 门限已列）。
- **R-10 结果卡** — 旧版：`HStack`：64 封面（无图 `paperElevated` 圆角 8 + `music.note`）；标题 `headline` 最多 2 行 + `mainBadge`（原唱/版本/翻唱，朱砂 `caption2.semibold` 胶囊 0.5 描边）；歌手 `subheadline.secondary`；专辑 `caption.tertiary`；右侧解析中 `ProgressView` 或 `play.circle.fill` 32 朱砂（`press`，AX“播放这首歌”）；下方 `scoreNote`：`识别依据：酷狗/网易/指纹通道[ · 通道标为原唱/翻唱/原唱但非录音室版][ · 时长 Ns][ · 与候选同歌手同长]`；`resolved == nil` 提示“找不到同一版本，试试其他版本”；`accessibilityElement(.combine)`（`RecognizeView:215-343`）。建议：对齐 · 纯视觉/前端交互。
- **R-11 其他版本** — 旧版：标题“其他版本” `title3` + “N 个” `caption.tertiary`；最多 10 条；行：44 封面 + 歌名 `body` + `歌手 · 专辑` `subheadline.secondary` + 仅原唱版显示“原唱”胶囊 + 时长 `footnote.monospacedDigit.tertiary`；行最小高 72；`tapFlash` + RowTap 延迟；点击以“其他版本”列表为队列播该版本并开播放页；排序：原唱优先 → 命中歌手优先 → 干净标题优先 → 时长短优先（`RecognizeView:398-449,702-755`、`StudioPick`）。建议：对齐 · 前端交互。
- **R-12 最近识过** — 旧版：`SectionHeader("最近识过")`；无历史 → “第一次用？” + 3 条提示（“外放不用开到最大，正常音量就够 / 一米内，别用手挡住麦克风 / 环境太吵就换个地方”）；有 → 最多 10 条 `SongRow`（无收藏/无排名）+ `tapFlash` + 点播最近识过列表；`MiniPlayerSpacer`（`RecognizeView:453-490`）。建议：对齐 · 纯视觉/前端交互。
- **R-13 失败/权限文案** — 旧版：权限拒绝、没采到声音、几乎没声音、通道错误（`酷狗通道：…`/`网易通道：…`/`指纹生成失败`）、`noMatch` 的提示；无“麦克风被占用”系统级提示；无“重试中”倒计时；无“识别历史失败记录”（只记成功的）（`RecognizeView:526-645`）。建议：对齐 · 前端交互。
- **R-14 不识曲？识曲页面无空状态** — 旧版：页面始终展示舞台 + 文案 + 结果位 + 最近识过；无“未开始”大空态；无“识别中取消确认”（直接取消）（`RecognizeView:52-70`）。建议：登记 · 前端交互。
- **R-15 减少动效（识曲）** — 旧版：`reduceMotion` 时不显示声波/频谱、不显示成功脉冲、图标不动 `variableColor`、雷达不转（固定 0.25 圈、30fps 暂停）、halo/core 不随 level/phase 缩放、stage 相位改 `easeOut(0.15)`、倒计时环仍在、文字仍切换；触觉不随 Reduce Motion 关闭（`RecognizeStage:54,66,72,111,186-190,230,246`、`RecognizeMotion:75`）。建议：对齐 · 前端交互。
- **R-16 识曲预演图/设计冲突** — 预演图 `04-recognize.png` 是旧设计（“识 所 得”卡片、朱砂“识”印、整宽“播放这首歌”按钮、圆角结果卡内嵌、底部 Tab 含搜索/资料库）；实际代码无结果卡容器/无“识”印/无整宽播放按钮/无搜索 Tab。可对齐的只有“三拍舞台”思路；细节以旧版代码 + `motion-rework.png`（其底部 Tab 与旧版实际一致）为准。建议：登记 · 纯视觉。

---

## 11 助眠（Z）

- **Z-01 入口与页面** — 旧版：发现左上侧栏 → “助眠模式” → 推入 `SleepView`；`navigationTitle("助眠")` inline；背景 `paper`；`ScrollView` + `LazyVStack(spacing:24)`：搭配组合 → 分类 → 2 列音效网格 → 页脚说明；顶部 12、底部（无激活 24 / 有激活 96）；`readableWidth`；隐藏滚动条；底部浮层混音条；toolbar trailing：下载/缓存菜单 + 定时按钮；`onAppear` 置 `sleepPageVisible = true`（隐藏 MiniPlayer），离开置 false；`Timer.publish(1s)` 刷新倒计时（`SleepView:10-115`、`DiscoverView:84-91`）。建议：对齐 · 纯视觉/前端交互。
- **Z-02 搭配组合** — 旧版：标题“搭配组合” `title3` + 右侧“点一下整组调出来” `footnote.tertiary`；横滚：6 个内置（雨夜/海边/森林夜/壁炉/旅途/深睡）+ 自定义（右上 `xmark.circle.fill` 15 删除，`Haptics.warning`）+ 有激活层时“存下当前混音”卡（虚线 1pt `[4,3]` 朱砂 0.45、`plus.circle.fill` 22、`footnote.secondary`）；卡 148×78、圆角 12；内置/自定义：名称 `body.semibold` 1 行 +（自定义）`person.fill` 9pt + 说明 `footnote` 2 行；当预设全部层都激活 → 朱砂底 + 纸色字，否则纸浮底；点卡 `Haptics.success` + `engine.apply(p)`；`buttonStyle(.plain)`（`SleepView:170-269`、`SleepCatalog:269-292`）。建议：对齐 · 纯视觉/前端交互。
- **Z-03 分类条** — 旧版：8 类：自然/雨/动物/器物/场所/交通/城市/噪声（各带 SF Symbol：`leaf.fill`/`cloud.rain.fill`/`pawprint.fill`/`clock.fill`/`building.2.fill`/`tram.fill`/`car.fill`/`waveform`）；横滚胶囊：`Image(caption)` + `Text(metadata.medium)`；内边距 12/7；选中朱砂底 + 纸字，未选纸浮 + secondary；点选 `Haptics.tabChanged` + `stateChange(0.26)`；`buttonStyle(.plain)`（`SleepView:273-299`、`SleepCatalog:227-236`）。建议：对齐 · 纯视觉/前端交互。
- **Z-04 音效网格** — 旧版：`LazyVGrid(2 列, spacing:12)`，行距 16；84 个音效以 `SleepTile` 呈现：高 74、圆角 12；左 52pt 色块（开：朱砂 + 纸色图标 20；关：纸浮 + secondary；准备/下载中：`ProgressView`；`PressFeedbackButtonStyle(scale: 0.94, dim: 0.9)`）；右侧：名字 `footnote`（开 semibold primary / 关 regular secondary）+ 已下载 `checkmark.circle.fill` 10 bold 绿；下一行 `speaker.fill` 8 + `MiniSlider`（高 16，knob 11，轨道 3pt，已播/圆点随开关：朱砂或 secondary）；内边 10/8；开：`vermilion 0.10` 底 + 0.45 1pt 描边；关：纸浮；整体 a11y ignore + label“名称，分类”+ value“开/关，音量 N%”+ traits + action + adjustable ±10%；点名字 → 下载音量 sheet（`SleepView:303-321,448-540`、`SleepCatalog:37-214`）。建议：对齐 · 纯视觉/前端交互。
- **Z-05 开关反馈** — 旧版：点击瓦片左块：开→`Haptics.tabChanged`，关→`Haptics.success`，`engine.toggle`；点名字：`Haptics.tabChanged` + 打开音量 sheet；点下载：同上；预设应用 `success`；删除自定义 `warning`；重置 `warning`；播放/暂停 `tabChanged`；底部条出现/消失 `stateChange(0.26)` + move bottom（`SleepView:53-55,312-317`）。建议：对齐 · 前端交互。
- **Z-06 底部混音条** — 旧版：仅 `activeIDs` 非空；`HStack(spacing:12)`：左（`barTitle`：正在播放（N）/已停止 · N 层保留/已暂停（N）`footnote.secondary` + `engine.summary` `subheadline.medium` 1 行；整块可点 → 打开第一层的音量 sheet）+ 重置（`arrow.counterclockwise` 15 semibold secondary，40×40 纸色圆，AX“重置：取消全部勾选并恢复默认音量”）+ 播放/暂停（17 bold 纸色，46×46 朱砂圆）；背景 `paperElevated` 圆角 20、阴影 0.12/12/y4；内边 16/12；左右 16、底 12（`SleepView:334-379`）。建议：对齐 · 纯视觉/前端交互。
- **Z-07 音量 sheet** — 旧版：`.sheet(item: $volumeTarget)` + `.presentationDetents([.height(220)])`；内容：图标朱砂 + 名称 `title3` + 英文 `footnote.secondary` + Spacer + “完成” `button`；`Slider`（speaker.fill / speaker.wave.3.fill）；下载状态行（已下载 `checkmark.circle.fill` 绿；未下载 `arrow.down.circle` 灰；“已下载到本地，飞行模式也能听”/“还没下载，播放时才拉取”；右侧“删除/下载” `footnote.semibold` 朱砂）；主按钮“关掉这一层/打开这一层” `bordered` 朱砂、满宽；内边 24（`SleepView:96-98,544-604`）。建议：对齐 · 纯视觉/前端交互。
- **Z-08 定时** — 旧版：toolbar 按钮：`moon.zzz` + 有定时显示 `mm:ss`（`monospacedDigit`）否则“定时”；颜色：有定时朱砂、否则 secondary；点击打开 `confirmationDialog("定时关闭")`：15/30/60/90 分钟按钮（`Haptics.success` + `engine.startTimer`）、自定义…、关闭定时（destructive，`Haptics.tabChanged`）；message“到点后先淡出 30 秒再停，明晚点一下就能原样回来。”；自定义 alert：TextField“分钟（1–720）”数字键盘，“开始”（范围 1...720）/取消 + 说明“到点后先淡出 30 秒再停。”；`SleepTimerMinutes.fadeOutSeconds = 30`（`SleepView:62-88,149-166`、`SleepCatalog:298-308`）。建议：对齐 · 纯视觉/前端交互。
- **Z-09 保存组合** — 旧版：`alert("保存为搭配组合")`：TextField“给它起个名字”、“保存”/“取消”，message“会存下当前这几层和各自的音量，下次一键调出来。”；`sleepSavePreset` 按钮仅当有激活层；保存后 `Haptics.success`（`SleepView:89-95,204-207,262-269`）。建议：对齐 · 前端交互。
- **Z-10 错误提示** — 旧版：`overlay(alignment:.top)`：`engine.lastError` 非空 → 顶部胶囊朱砂底、纸色字 `footnote`、水平 16/垂直 8、上 12；`opacity` 过渡；点击清除（`SleepView:102-114`）。建议：对齐 · 纯视觉/前端交互。
- **Z-11 下载/缓存菜单** — 旧版：toolbar 图标 `arrow.down.circle`/`arrow.down.circle.fill`（下载中朱砂）；菜单：下载“当前分类”全部（`arrow.down.to.line`）、清空播放缓存（`trash`）、删除全部已下载（`trash.fill`，destructive，仅当有已下载）；`Haptics.success` / `tabChanged`；AX“下载与存储”（`SleepView:119-145`）。建议：对齐 · 前端交互。
- **Z-12 与音乐互斥 / MiniPlayer** — 旧版：进入 SleepView 时 `router.sleepPageVisible = true` → `MiniPlayerOverlay` 不显示迷你条（`MiniPlayerBar:167`、`SleepView:100-101`）；`RootTabView.onAppear` 设 `SleepAudioEngine.shared.onWillStart`：若音乐在播则 `music.toggle()` 暂停（`RootTabView:96-99`）；助眠页不显示“当前音乐”卡片；退出助眠后迷你条回来。**无**“助眠会暂停音乐，是否继续？”确认框。建议：对齐/拍板 · 前端交互（静默暂停音乐是否提示/是否可共存）。
- **Z-13 无障碍** — 旧版：瓦片 a11y ignore + label/value/traits/action/adjustable（±10%）；`MiniSlider` label“音量”/value %/adjustable ±10%；底部控制有 label；预设/分类为普通 Button（无显式 label，靠文本）；`SleepVolumeSheet` 原生 Slider；下载中的 `ProgressView` 无 AX 文案（`SleepView:395-442,448-540`）。建议：对齐 · 前端交互。
- **Z-14 助眠状态/空态** — 旧版：无整页空态/骨架（音效目录内置）；加载中/下载中显示 `ProgressView`；下载失败用顶部错误胶囊；无网络时点播放依赖 `SleepAudioEngine` 报错；`library.downloaded.count`/体积显示在页脚（`SleepView:323-330,470-476`）。建议：登记 · 前端交互。

---

## 12 设置 / 关于 / 播放诊断（T）

- **T-01 设置页容器** — 旧版：`Form` 大标题“设置”；11 个 Section（外观/播放/存储/歌单/心动模式/歌词/播放缓存/识曲/下载/数据/关于）；`.scrollContentBackground(.hidden)` + 纸底；`.safeAreaInset(.bottom)` 放 `MiniPlayerClearance`；任务加载歌词缓存数与播放缓存用量；`confirmationDialog` 清歌词；**无**导航栏右上按钮；**未**套 `readableWidth`（iPad 全宽）（`SettingsView:19-282`）。建议：对齐 · 纯视觉/前端交互。
- **T-02 外观** — 旧版：`Picker("外观")` 分段：跟随系统/浅色/深色；`accessibilityIdentifier("appearance-picker")`；切换即时生效（`SettingsView:40-48`、`SettingsStore:28-45`）。建议：对齐 · 前端交互。
- **T-03 播放** — 旧版：`Toggle("车载自动播放")` + 长说明（连车载蓝牙/车机自动播：上次续播/热门歌单；App 被杀后需先打开一次）；`NavigationLink("播放诊断")` 右侧“最近 200 条”；说明“在线播放固定 320k…” + 卡歌时进诊断复制记录（`SettingsView:50-70`）。建议：对齐 · 前端交互（“200 条”文案过期，见 T-14）。
- **T-04 存储** — 旧版：`Toggle("iCloud 备份")` + 条件说明（开启：下载与导入随 iCloud 备份，换机/重装可恢复，占空间；关闭默认：不占 iCloud、重装/换机丢本地文件，在线收藏和歌单不受影响——该段用 SwiftUI Markdown 粗体 `**…**`，按系统应渲染为粗体，未真机核）；按钮“导出收藏数据（排查重复用）” `square.and.arrow.up`；点击后 inline `exportNote`“已导出到「文件 › JZ 音乐 › 诊断」，把里面最新那几个 JSON 发给开发即可。”/“导出失败：还没有收藏数据？”（**不自动消失**）（`SettingsView:73-101`、`LibraryStore.exportDiagnosticsCopy`）。建议：对齐/修正 · 前端交互（核对 Markdown 粗体显示与“导出诊断”命名）。
- **T-05 歌单** — 旧版：`NavigationLink("导入歌单")`，右侧：未导入“QQ / 网易 / 酷我 / 酷狗”，已导入“已导入 N 个”（`SettingsView:105-120`）。建议：对齐 · 前端交互（v3 目前占位）。
- **T-06 心动模式** — 旧版：熟悉度 Slider（`minOldShare...maxOldShare`，步进 0.05）+ 右侧当前文案（“全是新歌”/“约 N 首里 1 首旧”）；说明“向左更多没听过的新歌，向右更多收藏/下载过的歌…”；`LabeledContent("不感兴趣", "N 首")`；按钮“恢复被减少推荐的歌”（无 disliked 时禁用）（`SettingsView:124-146`、`HeartbeatRules`）。建议：对齐 · 前端交互。
- **T-07 歌词** — 旧版：`Picker("歌词字号")`：跟随系统/大/特大；`Stepper("可缓存歌曲数量：N 首", 50...1000, step 50)`；说明“超出后先丢最旧的”；`LabeledContent("已缓存", "N 首")`；`Button("清空歌词缓存", role:.destructive)` → `confirmationDialog("清空 N 首歌词缓存？")` 清空/取消（清空后刷新计数）（`SettingsView:148-165,250-259`、`LyricsCacheRules:295-317`）。建议：对齐 · 前端交互。
- **T-08 播放缓存** — 旧版：`Stepper("可缓存歌曲数量：N 首", step 5)`；说明“听过的歌整首留在本地（约 N MB），再听直接本地播放，断网也能听；满了挤掉最早缓存的那首”；`LabeledContent("已缓存", "N 首 · N MB")`；“清空播放缓存” destructive，**无确认**直接清 + 刷新（`SettingsView:167-181`）。建议：对齐/拍板 · 前端交互（清空无确认）。
- **T-09 识曲** — 旧版：`Picker("聆听时长")` 分段 12/15/20 秒（`SettingsView:183-190`）；与识曲页右上菜单同源。建议：对齐 · 前端交互。
- **T-10 下载** — 旧版：`Toggle("仅 Wi-Fi 下载")`、`Toggle("后台下载")`；`LabeledContent("已下载", "N 首")`；`NavigationLink("保存位置")` 右侧当前路径（2 行）+ 下方绝对路径 `caption2.tertiary` 中间截断（`SettingsView:192-218`）。建议：对齐 · 前端交互。
- **T-11 数据** — 旧版：三个 destructive 按钮：清空搜索历史（N 条）/清空最近播放（N 首）/清空识曲历史（N 首）；**无确认**直接清；无“清空收藏/下载/全部数据”（`SettingsView:220-230`、`LibraryStore:16-20,227-247`）。建议：对齐/拍板 · 前端交互。
- **T-12 关于（设置内一节）** — 旧版：`Section("关于")`：`LabeledContent("应用", "JZ 音乐")`、`LabeledContent("版本", "\(version) (\(build))")`、版权说明“音乐与歌词来自第三方公开接口（QQ 音乐 / 网易云 / 酷我 / 酷狗），仅供个人使用；版权归各平台所有。”；**无独立关于页**、无多人说明、无续签/更新/数据保留/反馈入口（`SettingsView:232-238`、`262-266`）。建议：拍板 · 纯视觉/前端交互（v3 已有独立 `AboutScreen`：身份→数据在哪→续签与更新→数据保留→诊断与反馈→版权，属 v3 新增）。
- **T-13 播放诊断页** — 旧版：`List`；Section 1：说明“记录最近 2000 条：播完→换曲→取源起止→起播，以及启动阶段与网易取数失败原因；每条带时间戳与当时的 App 状态（前台/后台）”；`LabeledContent("记录条数")`、`LabeledContent("上次启动停在", "<stage>（正常切后台/未正常退出，可能是闪退）")`、`LabeledContent("歌单详情接口", "N 次请求")`；“复制全部”（`UIPasteboard`，变“已复制”，无自动复原）、“清空记录”（destructive）；Section“最近记录（新的在上）”：空提示“还没有记录。放一首歌、切几次歌，再回来看。”；非空为 `reversed()` 列表，`caption.monospaced`、可选中、可换行；`task` 每秒刷新；导航“播放诊断” inline；`PlaybackDiagnosticsView` 在设置 Tab 的 `NavigationStack` 内，而 `RootTabView:351` 给设置 Tab 也挂了 `miniPlayerBar` overlay，因此 push 到诊断页后底部**仍有** MiniPlayer（`SettingsView:241` 的 `MiniPlayerClearance` 只作用于根 Form）（`SettingsView:294-354`、`AudioPlayer:31-55`）。建议：对齐 · 纯视觉/前端交互。
- **T-14 设置内不一致** — 旧版：① “最近 200 条”（`SettingsView:63`）vs 诊断页“最近 2000 条”（`:309`）vs 实际 `PlaybackTrace.limit = 2000`（`AudioPlayer:38`）；② “导出收藏数据（排查重复用）” vs `IOS-TRACE-REDLINES`/文档说的“导出诊断”；③ iCloud 说明用 Markdown 粗体 `**…**`（若 `Text` 未解析会显示星号；未真机核）；④ 清空播放缓存/数据无确认；⑤ “关于”只有一节，无独立页（`SettingsView:63,73-101,167-181,220-238`）。建议：清理/拍板 · 前端交互。
- **T-15 设置页反馈** — 旧版：无触觉（除导入歌单成功/清空歌词确认后无）；`Toggle/Slider/Stepper` 系统默认；只读行 `LabeledContent`；保存位置/导入歌单/播放诊断 push；无“设置项搜索”（`SettingsView` 全文）。建议：登记 · 前端交互。
- **T-16 关于/帮助/反馈缺口** — 旧版：无帮助中心/FAQ；无“关于”独立页；无“多人使用说明”；无“检查更新/续签”；无“导出完整诊断包”（仅收藏数据 + 播放诊断复制）；识别/失败提示里让用户“进设置→JZ音乐→麦克风”；文件对齐未对齐让用户“把截图发出来”（`SettingsView:232-238`、`RecognizeView:530`、`SongDetailView:48-51`、`DownloadsTabView:1508-1509`）。建议：登记/拍板 · 纯视觉/前端交互（v3 新增 About 已覆盖部分）。
- **T-17 设置页 iPad/宽度** — 旧版：Form 全宽、未套 `readableWidth`（`SettingsView` 无 `.readableWidth()`）；而发现/收藏/歌手等套了 700——iPad 上设置页明显更宽（与设计“单列 700”不一致）。建议：对齐 · 纯视觉/前端交互（补 700 或明确 Form 例外）。

---

## 13 其他弹层 / 状态（X）

> X 段是“所有弹层/全局状态”的索引与补充；细节已在各域给过的，这里只补形制、呈现、键位/关闭方式与跨屏差异。

- **X-01 弹层总表** — 旧版全部 `.sheet`/`fullScreenCover`：① 播放页 `fullScreenCover`；② 队列（medium/large、paper 背景、drag visible）；③ 音源详情（默认 large、内嵌 NavigationStack、关闭按钮）；④ 下载音质/取源（medium/large、drag visible）；⑤ 歌手详情（sheet 内 NavigationStack + “关闭”）；⑥ 歌手选择（large、clear 背景、drag hidden、底部自绘卡）；⑦ 编辑歌曲信息（sheet；默认 large）；⑧ 批量编辑（sheet）；⑨ 存储自检（sheet）；⑩ 未对齐明细（sheet）；⑪ 歌手筛选（sheet）；⑫ 疑似重复复核（sheet）；⑬ B站往期（sheet）；⑭ 助眠音量（height 220）。另系统 `PhotosPicker`、`UIDocumentPickerViewController`（非 sheet）与 `confirmationDialog`/`alert` 见 X-17~X-19、W-17/W-18（`*View.swift` 各处）。建议：对齐 · 前端交互。
- **X-02 弹层背景/圆角** — 旧版：播放页黑底；队列显式 `presentationBackground(paper)`；下载 sheet 内容纸底（未设 `presentationBackground`）；音源详情/存储自检/未对齐/歌手筛选/重复复核/编辑页 = 系统默认 sheet 背景（未设 `presentationBackground`，浅色下系统白，**不是** `paper`，与纸底不统一）；歌手选择 clear；助眠音量默认。sheet 圆角由系统（无 `presentationCornerRadius` 自定义）。建议：对齐/拍板 · 纯视觉（统一 sheet 背景是否要 `paper`）。
- **X-03 播放队列 sheet** — 旧版：见 P-25~P-28；入口 = 播放页底行“播放列表”/更多菜单“播放列表”；`showQueue`；medium/large；空态/心动 upcoming；当前行居中 + 0.12 淡入；关闭 = 下滑/点 x/点行后自动关。建议：对齐 · 前端交互。
- **X-04 音源详情 sheet** — 旧版：见 P-29；入口 = 播放页“音源”快捷键/更多菜单“音源详情”；关闭按钮 + 下滑；只读诊断型界面（非用户向美化页）。建议：对齐 · 前端交互。
- **X-05 歌手选择 sheet** — 旧版：见 P-30/P-31；入口 = 播放页歌手名多歌手时；`showArtistChooser`；`onDismiss` 执行待办（打开歌手页或跳搜索）；点击背景/选行关闭。建议：对齐 · 前端交互。
- **X-06 下载音质/取源 sheet** — 旧版：见 W-27；入口 = 播放页“下载”快捷键 / 更多菜单“下载…”；`DownloadFlow.isPresented`；**打开播放页时根下载 sheet 自动让位**（`RootTabView:84-85`）；下载开始后 1.8s 自动关。建议：对齐 · 前端交互。
- **X-07 更多菜单（播放页）** — 旧版：见 P-04；系统 `Menu`，无自定义样式；条目多时系统自动滚动；无“取消”项（系统点击外关闭）。建议：对齐 · 前端交互。
- **X-08 导入与整理菜单（下载页）** — 旧版：见 W-02/W-18/W-21/W-22/W-24；`Menu` 5 项 + 3 分隔；长标签（“把歌曲信息写进音频文件（封面/歌名/歌手/专辑）”）；AX“导入与整理”。建议：对齐 · 前端交互。
- **X-09 疑似重复复核 sheet** — 旧版：见 L-09；入口收藏头图“疑似重复 N 首”胶囊；`sheet`；列表 + 合并/不是同一首 + 撤销；完成后“完成”。建议：对齐 · 前端交互。
- **X-10 存储自检 sheet** — 旧版：见 W-24；入口下载菜单；自动运行；复制/重跑；删除确认；底部胶囊提示。建议：对齐 · 前端交互。
- **X-11 未对齐明细 sheet** — 旧版：见 W-23；入口报告 alert“查看明细”；复制/只重跑这些。建议：对齐 · 前端交互。
- **X-12 保存位置页** — 旧版：见 W-25；push 页（非 sheet）；Form；新建/保存/恢复默认。建议：对齐 · 前端交互。
- **X-13 编辑歌曲信息 / 批量编辑** — 旧版：见 W-16/W-17/W-14；编辑为 sheet（nav 取消/保存）；批量编辑为 sheet（取消/应用）；`dismissKeyboardOnTap` 仅编辑页。建议：对齐 · 前端交互。
- **X-14 导入歌单页** — 旧版：见 D-28；push；Form；粘贴/导入/清空；`onDelete` 列表左滑。建议：对齐 · 前端交互。
- **X-15 歌手筛选 sheet** — 旧版：`ArtistPickerSheet`（`DownloadsTabView:1699-1781`）：`NavigationStack`+`List(.plain)`+`.searchable("搜歌手名")`；“全部歌手”+分组“歌手（N 位）”；行：名称/时长/“N 首”/勾；点击即回传并关；导航“按歌手筛选” inline + “完成”。建议：对齐 · 前端交互。
- **X-16 B站往期 sheet** — 旧版：见 D-25；`periodSheet`：List plain、每期“第 N 期”+ 日期 monospaced + 当前勾；点击关闭并切换；导航“往期”+“关闭”。建议：对齐 · 前端交互。
- **X-17 助眠相关弹层** — 旧版：见 Z-07/Z-08/Z-09/Z-10（音量 sheet height 220；定时 confirmationDialog；自定义定时/保存组合 alert；顶部错误胶囊）。建议：对齐 · 前端交互。
- **X-18 重复下载确认** — 旧版：根级 `confirmationDialog`（`JZMusicHelperApp:119-135`）：标题“本地已有《x》”；按钮“仍然下载（两份并存）”、“覆盖本地（删旧再下）”（destructive）、“取消”；message 带已有文件名/质量/体积；由 `DownloadFlow.start` 检测本地重复触发；`resolveDuplicate` 三选一。建议：对齐 · 前端交互。
- **X-19 删除/清空/覆盖确认汇总** — 旧版：`confirmationDialog`：整理重复（W-21）、写回歌曲信息（W-22）、删除选中 N 首（W-13）、清空歌词缓存（T-07）、清空已导入歌单（D-28）、删除歌单（D-27）、清空废纸篓/孤儿（W-24）、定时关闭（Z-08）；`alert`：导入报告、文件对齐/写回报告、新建文件夹、没保存成、自定义定时、保存组合、清空搜索/最近/识曲历史**无确认**、清空播放缓存**无确认**、左滑删除单行**无确认**。建议：对齐/拍板 · 前端交互（危险动作确认口径不统一）。
- **X-20 Toast / 胶囊提示汇总** — 旧版：根层收藏 Toast（2.4s）；发现 flash（1.4s）；B站 flash（1.4s）；下载 `locateToast`（1.5s，`flash`）；定位 toast（1.8s）；存储自检提示（2.0s，纸浮胶囊、非 `ToastView`）；助眠错误胶囊（朱砂底，常驻至点掉）；搜索/导入/播放内联 `StatusLine`；播放页 `errorLine`。位置统一底部（除助眠顶部）；`ToastView` 统一底 56+16。建议：对齐/收敛 · 纯视觉/前端交互。
- **X-21 空态汇总** — 旧版：`EmptyStateView` 用于搜索（无历史/无结果）、下载（无任务）、歌手大全（3 种）、歌手详情、新歌、榜单（酷我/网易/B站）、歌单详情（酷我/网易）、歌单广场（2 种）、我的歌单（空/歌单消失）、重复复核；自绘空态：收藏（L-01）、播放队列（P-28）、歌词（P-23）、搜索未提交（S-12）、`ListNoMatchRow`（7 处）、下载搜索 0 结果（无提示，W-06）、最近播放（无）、识曲（无）、助眠（无）、设置（无）。建议：对齐/补 · 纯视觉/前端交互。
- **X-22 骨架/加载态汇总** — 旧版：`SkeletonRows`（搜索 5、热歌/网易热歌 3、榜单 10、新歌 10、歌单 8、歌手 8、B站 10）；`SquareSkeletonRow` 3；`ArtistSkeletonRow` 5；`NeteasePlaylistCardSkeleton` 3；`NewReleaseCardSkeleton` 1；`ArtistDirectory` 9 圆；`PlaylistSquare` 9 格；`ProgressView`：播放解析（播放页/搜索行/音源详情/下载 sheet/MiniPlayer/队列? 无）、导入/写回/检查 banner、加载更多、下载中行、识曲准备、助眠准备、图片读取 spinner；无 shimmer、无骨架文字动画。建议：对齐 · 纯视觉/前端交互。
- **X-23 加载更多/分页汇总** — 旧版：搜索“查看更多结果”（20/页、400 上限）；下载“继续加载 24 首”（8→80→+24、自动补行）；B站/歌单广场/歌手大全触底自动加载（`onAppear` 末项）；歌手详情手动“显示更多”；酷我榜单/新歌/网易歌单/酷我歌单一次全量（无分页）；酷我榜单/网易热歌/酷我歌单/网易歌单无“到底”文案，B站/歌单广场显示“没有更多了”，歌手详情显示“已全部加载 · N 首”。建议：对齐 · 前端交互。
- **X-24 离线/网络/权限/失败态** — 旧版：无全局离线条/无网速提示；搜索靠平台状态行“超时/暂无”；发现/详情靠 `retryBlock`/EmptyState“重试”；下载靠 `DownloadGuard.refusalReason`（仅 Wi‑Fi 拦截）与失败行；识曲靠麦克风权限失败/无声音失败；文件选择器失败有 `onFail` 文案；导入失败用 `alert`/StatusLine；`NetworkReachability` 仅用于判断 Wi‑Fi，不驱动 UI；无“重连中”进度；无“无网络时禁用按钮”（仅下载 `disabled` 部分）。建议：对齐/补 · 前端交互。
- **X-25 键盘/焦点** — 旧版：仅搜索页自动聚焦（300ms）；`suppressSearchFocus`；搜索/收藏/歌单/歌手/新歌/榜单/B站/我的歌单 `.scrollDismissesKeyboard(.interactively)`；编辑页 `dismissKeyboardOnTap()`；导入歌单/保存位置/新建文件夹/助眠自定义/保存组合使用系统 `TextField` + alert；无键盘工具栏、无 Tab 导航、无“完成”按钮（除系统 return）；搜索键盘 `submitLabel(.search)`；清空后保持焦点。建议：对齐 · 前端交互。
- **X-26 系统控件清单** — 旧版使用：`NavigationStack`、`Form`、`List`、`ContentUnavailableView`、`TabView(.page)`、`Picker(.segmented)`、`Stepper`、`Toggle`、`Slider`、`TextField`、`PhotosPicker`、`ShareLink`、`Menu`、`confirmationDialog`、`alert`、`.refreshable`、`.searchable`（仅下载/歌手筛选）、`.swipeActions`（仅下载）、`UIDocumentPickerViewController`、`UNUserNotificationCenter`、`MPNowPlayingInfoCenter`；**未用**：`.contextMenu`、`.sheet(item:)` 之外的 popover、`TabView` 主壳、`NavigationSplitView`、`matchedGeometryEffect`（除 Tab 胶囊）、`PhaseAnimator/KeyframeAnimator`（仅识曲抖动）、`symbolEffect`（Tab/心/识曲/播放键）。建议：登记 · 前端交互。
- **X-27 文案/语气** — 旧版：大量“开发/诊断口吻”与长说明：如“接口可能变了或网络不通”“取源诊断”“字段明细 ok=一致 · differs=旧值”“把里面最新那几个 JSON 发给开发即可”“删了找不回来”“不要反复点”“上次空间翻倍的真凶”；对用户用“你/您”混用（“你可以…”/“请确认…”/“您”未见）；空/失败多给原因与下一步；新手提示（识曲、导入、下载）较好。建议：登记/可选 · 纯视觉（文案统一可另列）。
- **X-28 主题/外观对弹层的影响** — 旧版：播放页固定深色（不随外观）；Alert/Dialog 随系统明暗；sheet 默认系统背景（浅色白/深色黑），与 `paper` 纸底不一致；`paper` 背景的 queue/download 在深色下 `#0E0D0B`；侧栏 `paperElevated`；收藏/下载头图渐变朱砂在两外观都亮。建议：登记/拍板 · 纯视觉。

---

## 14 旧版独有 / v3 新增（O）

> “旧版独有”= 对照本次已核 v3 事实确认旧版有、v3 无或明显不同的 UI/UX 要素；v3 逐屏完整差异以 `20-v3-ui.md` 为准。**已核 v3 依据**：`ios-v3/Packages/JZMusicUI/Sources/JZUI/*`（DesignTokens/ButtonStyles/JZTabBar/ListStyle）、`AppTab.swift`、`RootShellView.swift`、`PlayerScreen.swift`、`CoverPane.swift`、`DiscoverHomeSections.swift`、`SettingsSectionStorage.swift`、`App/Resources/{Info.plist,Assets.xcassets}`、关键词扫描（全 `JZFeatures`）。

- **O-01 App 图标图片** — 旧版：`Assets.xcassets/AppIcon.appiconset/AppIcon.png` 1024 纸底黑耳机单图。v3：`AppIcon.appiconset/Contents.json` 只有空槽位（无 png）；v3 `Info.plist` 仍支持 iPad。建议：对齐 · 纯视觉（旧版独有且是启动第一眼）。
- **O-02 LaunchScreen / LaunchMark / Splash 覆盖层** — 旧版：storyboard + `LaunchMarkSolid` 150pt + `SplashView`（静帧 0.72s + 圆孔揭开 0.54s、点击跳过、无障碍 label、启动期强制浅色）。v3：`UILaunchScreen` 为空字典、无 storyboard、无 Splash、无 `SplashTimeline`（全仓无 Splash/Launch 文件）。建议：对齐 · 纯视觉/前端交互（需拍板开屏版本与时长）。
- **O-03 浅色朱砂主色** — 旧版：浅色 accent `#B03A2E`（深色 `#FF8A76`）。v3：浅色 accent 青绿 `0.20,0.55,0.48` / fill `0.16,0.47,0.41`。建议：拍板 · 纯视觉（深色已一致）。
- **O-04 自绘 TabBar 观感** — 旧版：58pt 纸底、0.5 分割、选中朱砂 10% 胶囊滑动、未选中仅图标、选中才出文字、图标换实心 + bounce、下载徽标 99+、selection 触觉、`tab-*` AX id、Dynamic Type 上限 xxLarge。v3：`JZTabBar` 全部 item 图标+文字、`buttonStyle(.plain)`、无胶囊/无徽标/无动画/无触觉；发现图标 `sparkles`（旧版 `house`）；v3 有 `accessibilityIdentifier("tab.\(item.id)")`（旧版为 `tab-<raw>`），但无下载数 `accessibilityValue`；除选中着色外无额外选中态差异。建议：对齐 · 纯视觉/前端交互。
- **O-05 按压反馈系统 + 触觉** — 旧版：`PressFeedbackButtonStyle`（0.95/0.78/0.16s）、`.pressSubtle`（0.985/0.92）、行亮带（52%→100%、0.16s、18%、0.17s 淡出）、`RowTap` 0.30s 延迟、`ScrollTouchPolicy`、`Haptics` 11 方法 + 40+ 调用点。v3：仅 `JZPrimaryButtonStyle`（opacity 0.82 / 0.14s），全仓无 Haptics/无 `sensoryFeedback`/无行亮带/无按压 token。建议：对齐 · 前端交互。
- **O-06 动效令牌与参数表** — 旧版：`Tokens.Motion`（13 条）、`RecognizeMotion`（ripple/bar/scan/burst/shake）、`PressTiming`、`SplashTimeline`、`LyricsUXRules`/`PlayerDismissRules`/`LocateGlide`、`TextSegmentedTabs` spring 等。v3：`DesignTokens` 无动效段、`JZUI` 无动效令牌；仅零散 `withAnimation`（SearchModel 7、FavoritesScreen 2、LyricsPane 2、DiscoverBanner 1、DiscoverListScaffold 1、SidebarOverlay 1、RecognizeStage 3）。建议：对齐 · 前端交互（迁移为 v3 动效令牌时逐条对账）。
- **O-07 播放页深色沉浸舞台** — 旧版：黑底 + 模糊封面 46 + 三停渐变、封面 22 圆角+投影、白 64 圆播放、4 快捷键、模式/队列两角、2pt 白进度带 + 0.20/0.34 缓冲 + 12pt 圆点、下滑关闭、双击封面↔歌词、歌手 chooser、chips 行、心动条、歌词 45% 非当前 + 逐字 140ms + 偏移三粒 + 浏览 4s 回位；v3：`Palette.background` 浅色纸底、封面 320 圆角 16、单击封面进歌词、无深色背景/无 4 快捷键/无模式与队列两角、进度组件自成一版（`ProgressPane` 75 行，未逐行核）、底部只有“播放列表/下载”两胶囊；歌词有回到当前/归零/字号（`LyricsPane`）。建议：拍板/对齐 · 纯视觉/前端交互（最大观感差异）。
- **O-08 我的歌单 + 导入歌单 UI** — 旧版：发现页“我的歌单”横排 300×100 模糊卡、`MyPlaylistsView` 列表、`MyPlaylistDetailView`（96 封面、播放全部/搜索/排名行/删除/定位）、`ImportPlaylistView`（粘贴 4 家分享链接、状态行、已导入 onDelete、清空）。v3：设置“歌单”仅占位“歌单导入功能上线后可用”（`SettingsSectionStorage.swift:80-96`）；发现页无“我的歌单”模块；`QueueSheet` 里“来自我的歌单”只是队列来源标签。建议：拍板 · 前端交互（旧版独有一整块；功能归属 M 后续，UI 可先保留设计）。
- **O-09 未对齐明细 / “只重跑这些”** — 旧版：`UnresolvedListSheet` + 报告 alert + 复制/只重跑。v3：全仓无“未对齐/只重跑”（有“对齐检查/写回报告”的新实现，随 M5 重做）。建议：登记/拍板 · 前端交互（旧版有、v3 新模型不同；见 20-v3 与 30-spec）。
- **O-10 `ImportBrowserView`** — 旧版：完整文件夹浏览 + 全容器扫描导入界面，但**不可达**。v3：无（`ImportSheet` 是另一套导入 UI）。建议：清理/登记 · 前端交互。
- **O-11 收藏滚动位置记忆** — 旧版：`@SceneStorage("favorites.scroll.anchor")` + `.scrollPosition` 恢复。v3：无 `SceneStorage/scrollPosition`（全 `JZFeatures` 扫描无）。建议：可选对齐 · 前端交互。
- **O-12 Toast 系统 / `favoriteNotice`** — 旧版：`ToastView` + 根层收藏通知 2.4s + 多处 `flash`。v3：全 `JZFeatures` 关键词未检出 `Toast`/`favoriteNotice`（用各自内联状态/提示；以 20-v3 为准）。建议：对齐 · 前端交互。
- **O-13 96×96 渐变头图** — 旧版：收藏/下载页头图标块。v3：`FavoritesScreen/DownloadsScreen` 头部样式未见同款 96 渐变块（未逐行核；按 20-v3 详核）。建议：可选对齐 · 纯视觉。
- **O-14 平台矢量品牌标** — 旧版：`ChartPlatformMark` 酷我/网易矢量标 96pt 卡。v3：`Discover`/`ChartSongs` 未见品牌矢量标（`BiliChart`/`ChartSongsModel` 存在；需 20-v3 核）；如无则属旧版独有品牌细节。建议：可选对齐 · 纯视觉。
- **O-15 旧版“设计稿有、实际代码没有”的 UI**（**不是旧版实际观感**，登记避免误当基准）：搜索独立 Tab、资料库 Tab、设置 gear 入口、5 个 Tab 的“发现/搜索/识曲/下载/资料库”；发现“编辑精选 / 猜你喜欢”；播放页浅色设计（预演图 03：顶部心/下载、无快捷行、无模式/队列两角）；识曲“识所得”卡 + 整宽“播放这首歌”（预演图 04）；下载“编辑/进行中/已完成/失败”的旧稿（预演图 05：有“播放/分享/重试/删除”行内按钮、无头图/筛选/批量）；长按菜单与全局左滑（`IOS-UI-DESIGN` 要求，旧版代码 0 处）；zoom 转场；iPad 双栏/横屏；锁屏歌词行/Live Activity/灵动岛；Widget 封面+控制；AppIcon 朱砂印章三变体；书法/印章/山水；`.searchable` 搜索；MiniPlayer `.regularMaterial`。建议：登记/拍板 · 纯视觉/前端交互（与 §15 对照）。
- **O-16 v3 新增（不能丢，仅登记）** — 已核：独立 `AboutScreen`（身份/数据在哪/续签与更新/数据保留/诊断与反馈/版权）；`RootShellView` 的 `linkNoticeBar` 深链落点提示；`jzmusic://` URL scheme；`DiscoverHomeSections` 的模块化布局与 `DiscoverFailureRow`/`DiscoverSkeletons`/`DiscoverLoadMoreFooter`；`DownloadPanel`/`ImportSheet`/`BatchWritebackSheet`/`StorageAuditSheet`/`MetadataEditorScreen`/`DownloadsScreen` 新维护模型；下载/收藏 `contextMenu`（旧版无长按）；`PlaybackDiagnosticsScreen`、`Settings` 分组；`Recognize/` 与 `Sleep/` 的 v3 组件（同类功能，细节不同）；v3 iPad 全方向支持（旧版仅竖屏）；`minBodyContrast` 等对比度约束（`AppearancePolicies`）。建议：登记 · 不动/保留（由 lead 汇总评判表）。

---

## 15 旧版动效目录（触发 / 参数 / 时长 / 曲线 / 文件:行号）

| # | 动效 | 触发 | 参数 / 曲线 / 时长 | 位置 |
|---|---|---|---|---|
| 1 | 按钮按下 | 任意 `.press` 按钮按下 | `scale 0.95`、`opacity 0.78`；`spring(0.14, 0.86)`；`pressSubtle 0.985/0.92`；Tab `0.93/0.70` | `Components:557-576,641-659`、`Tokens:96`、`JZTabBar:80` |
| 2 | 按钮松开 | 松手 | 补足最短可见 **0.16s**；`spring(0.30, 0.70)`；Reduce Motion 不缩放、只压到 `min(dim,0.7)` | `Components:660-670`、`Tokens:98`、`PressTiming:458` |
| 3 | 行亮带铺满（点击） | 行 `RowTapFlash.flash` | 宽 `0.52→1` `easeInOut 0.16s`；α `0→0.18` `easeOut 0.10s`；随后 `easeOut 0.17s` 淡出（delay 0.20s）；`rowID` 保持 0.36s；填充 `Color.primary` | `Components:757-812`、`PressTiming:463-483` |
| 4 | 点行延迟动作 | `RowTap.afterHighlight` | 延迟 **0.30s**（`rowActionDelay`）后播/开播放页；`pageCoversRow 0.12`（仅测试） | `AppRouter:119-134`、`PressTiming:487-493` |
| 5 | 收藏心跳 | 心形切换 | `bouncy(0.26)` + `symbolEffect(.bounce, value:)`（SongRow/quick row）；无显式 1.16 scale | `Tokens:75`、`Components:177`、`NowPlayingView:872,919-929` |
| 6 | 快捷/模式/播放图标切换 | 图标名/状态变化 | `.contentTransition(.symbolEffect(.replace))` + `.symbolEffect(.bounce)` + `.animation(.snappy)` | `NowPlayingView:919-929,1055,1118,1123` |
| 7 | 封面↔歌词 | 双击封面 / 双击歌词头·空态·滚动区·黑底 / 快捷键 / 顶栏“封面” / 菜单 | `panelSwap = spring(0.34, 0.90)`；两侧 `.transition(.opacity)`；`coverToggle(0.42/0.86)` 未用 | `Tokens:69-71`、`NowPlayingView:208-210,233-270,1157,1380` |
| 8 | 歌词行推进 | `lyricScrollIndex` 变化 | 距离 >3 行直接钉；否则 `lyricAdvance = spring(0.28, 1.0)` 居中；`pinLine` 在 0/40/140/320ms 连滚；`scrollLeadMs=0` | `Tokens:73`、`NowPlayingView:1509-1545`、`LayoutRules:171` |
| 9 | 逐字染色 | 当前行有逐字时间 | 30fps `TimelineView`；每词 `(nowMs-startMs)/140ms` 线性混色 `white 0.45→white` | `NowPlayingView:1594-1598,1633` |
| 10 | 歌词浏览自动回位 | 拖动歌词 ≥10pt | 拖时 `browsing=true`；松手 4s 无交互回当前；0.35s 冷却；点击 ≤8pt/≤0.5s 算 tap；回位动画 `spring(0.28,1.0)`；按钮出现 `easeInOut(0.2)` | `NowPlayingView:1339,1434-1480`、`LayoutRules:127-156` |
| 11 | 播放页下滑收起 | 非歌词态向下拖 ≥8pt | 跟手 `offset(y)`；`opacity = max(0.35, 1 - offset/700)`；关：位移 ≥56 或预测 ≥170；否则回弹 `spring(0.32, 0.86)` | `NowPlayingView:109-110,279-299`、`LayoutRules:231-248` |
| 12 | 播放页封面加载 | 换歌 | 旧图清空 → 新图 `easeOut(0.24)` 淡入；封面 22 圆角+阴影 0.45/26/y12 | `NowPlayingView:178-190,439-444` |
| 13 | 进度拖动 | 进度条 DragGesture(min 0) | 跟手 thumb 12pt；松手 seek；无触觉；无动画 | `NowPlayingView:976-1012` |
| 14 | 队列当前行定位 | 打开队列 | 首帧 `scrollTo(center)` → `easeOut(0.12)` 整表淡入 | `NowPlayingView:1718-1729` |
| 15 | 队列播放指示 | 当前行播放中 | 3 根 2.5×[7,13,9] 柱，`scaleY 0.45↔1`，`easeInOut 0.42/0.50/0.58` 无限往返，delay 0/0.1/0.2；Reduce Motion 静止 | `NowPlayingView:1922-1949` |
| 16 | Tab 胶囊滑动 | 切 Tab | `tabSwitch = spring(0.33, 0.88)`；`matchedGeometryEffect`；Reduce Motion `easeOut(0.15)` | `JZTabBar:36,89-99`、`Tokens:92` |
| 17 | Tab 图标反弹 | 选中 | `.symbolEffect(.bounce, value: selected && !reduceMotion)` | `JZTabBar:112` |
| 18 | Tab 内容切换 | 已访问 Tab 切换 | 整页 opacity 交叉淡变 `tabContent = spring(0.26, 0.94)`；无缩放/滑动 | `RootTabView:161-169,272-288`、`Tokens:94` |
| 19 | Tab 首访 | 首次进入某 Tab | 延迟 0.10s 插入；`FirstVisitReveal` opacity 0→1 `easeOut(0.22)`（下载 0.18） | `RootTabView:178-187,227-245,345` |
| 20 | 侧栏 | 点汉堡/点遮罩/左滑 | 面板 `offset -324→0`、黑幕 0→0.45、`tabSwitch(0.33/0.88)`；拖动 ≥20pt、左移 >40 关 | `DiscoverSidebar:36-53` |
| 21 | 歌单广场/B站内容切换 | 切来源/排序/榜单 | `pageSwap = easeInOut(0.26)`；内容 move+opacity（方向随索引）；Reduce Motion 直接切 | `Tokens:115,127-130`、`PlaylistSquare:87-97,207-217`、`BiliChartView:424-428` |
| 22 | B站切期 | 选往期 | `easeInOut(0.28)` 更新行 | `BiliChartView:456-459` |
| 23 | Banner 自动轮播 | 定时 4s | `easeInOut(0.45)`；圆点 `stateChange(0.26)`；图 `easeOut(0.22)`；Reduce Motion 不暂停 | `DiscoverBanner:58-68,106-117,144`、`BannerRules:11` |
| 24 | 发现 3 行分页 | 横滑 | `TabView(.page)`；页点宽度 14/5×4，`easeInOut(0.2)` | `DiscoverView:1012-1055` |
| 25 | 搜索联想面板 | 输入达门槛/收起 | `panelSwap(0.34/0.90)` + opacity + `scale(0.94, top)`；280ms debounce | `SearchTabView:71-77,149-188` |
| 26 | 搜索输入自动聚焦 | 进入页面 | 300ms 后聚焦（可被 `suppressSearchFocus` 抑制） | `SearchTabView:85-94` |
| 27 | 识别三拍切换 | phase 变化 | `easeInOut(0.22)`（reduce `easeOut(0.15)`）；halo `easeOut(0.12/0.30)`；core `stagePop=spring(0.34,0.62)`（reduce 0.15） | `RecognizeStage:72-74,96-97,225-226`、`Tokens:104-108` |
| 28 | 识别声波/频谱/倒计时 | listening | 见 R-04；30fps；倒计时 `linear(0.9)`；ripple 1.5s/错峰 0.42 | `RecognizeStage:123-182`、`RecognizeMotion:33-57` |
| 29 | 识别雷达 | recognizing | 1.1s/圈；18% 弧；30fps（reduce 暂停、固定 0.25 圈） | `RecognizeStage:186-209`、`RecognizeMotion:59-61,130-136` |
| 30 | 识别成功脉冲/失败抖 | result / noMatch·failed | 脉冲 0.55s `1→1.55`、α 0.55→0 `easeOut`；抖 6/−6/3.6/−2.1/0，0.06/0.09/0.08/0.07/0.06=0.36s | `RecognizeStage:75-85,313-327`、`RecognizeMotion:66-70,139-156` |
| 31 | 识别结果卡/文案进出 | phase=result / 文案变 | 结果卡 `move(bottom)+opacity`、`resultIn=spring(0.42,0.86)`；文案 `textSwap=easeOut(0.18)`、入 6pt 上浮+淡入、出仅淡出 | `RecognizeView:162,177-178,204-213`、`Tokens:102,104` |
| 32 | 分页骨架/加载 | 加载中 | 静态骨架（无动画）；`ProgressView` 系统环 | `Components:435-459` 等 |
| 33 | 下载批量条 | 进入多选并选中 | `stateChange=spring(0.26)` + move bottom；多选切换 `easeOut(0.15)` | `DownloadsTabView:620-623,966-978` |
| 34 | 下载歌手胶囊 | 选中切换 | `spring(0.28,0.86)` | `DownloadsTabView:1145` |
| 35 | 设置/弹层 | — | 全系统默认（Form 行、alert、confirmationDialog、sheet、push）；无自定义转场 | `SettingsView` 等 |
| 36 | 助眠底栏出现 | 激活层从 0→>0 | `stateChange(0.26)` + move bottom | `SleepView:53-55` |
| 37 | 助眠分类/预设切换 | 点分类/应用预设 | 分类 `stateChange(0.26)`；预设即时（无动画）；`press` 无（`.plain`） | `SleepView:279,182-190` |
| 38 | 定位高亮 | 点“定位” | 目标行朱砂 0.14 底 + 3pt 左条；1.6s 后 `easeOut(0.45)` 淡出；`LocatedFlash` 用 `stateChange(0.26)` | `NowPlayingLocate:120-129,275-295` |
| 39 | 定位滑行 | 点“定位” | 先跳 `target-7`；24ms 后 `smooth(0.38)` 居中；reduce 无动画；目标距上次 ≤3 行则只有 `smooth(0.38)` | `NowPlayingLocate:141-166`、`LocateGlide:20-49`、`Tokens:80` |
| 40 | 定位 Toast | 定位失败/空 | `stateChange(0.26)` 出现；1.8s 后 `easeOut(0.2)` 消失；`.opacity+move(bottom)` | `NowPlayingLocate:168-177,265-272` |
| 41 | 开屏静帧+圆孔退场 | 启动/点击 | 静帧 0.72s；退场 0.54s：mark `p/0.40` 缩放 -6%+淡出；孔 `(p-0.32)/0.68`，半径 `0.62*斜边`；`TimelineView(.animation)` 每帧；无 reduce 分支 | `SplashView:40,82,89-103,127-151,276-296`、`SplashTimeline:111-124` |
| 42 | 开屏逐帧动画（未渲染） | —（仅测试） | 见 FB-21；`snapshot`/`motionDelta` 仅 `SelfTest:3772-3882` 用 | `SplashTimeline:53-95,150-266` |
| 43 | 发现/收藏 Toast | 收藏 notice / B站 flash | 见 FB-26；收藏 2.4s；发现/B站 1.4s；`.easeOut(0.2)` 退 | `LibraryStore:80-86`、`JZMusicHelperApp:98-107`、`DiscoverView:171-180`、`BiliChartView:572-581` |
| 44 | 下载开始成功页 | 开始下载 | `stage=.started` → 1.8s 后自动 `dismiss` | `DownloadFlow:241-250` |
| 45 | 下拉刷新 | 下拉 | 系统 `.refreshable`（发现/歌手大全/歌单详情/歌单广场） | 各文件 |

---

## 16 旧版实际 vs 设计总纲 / 预演图 冲突（与 `30-spec-conflicts.md` 对账用）

> 口径：以旧版**实际代码**为准；下表只列旧版代码与 `docs/ios/IOS-UI-DESIGN.md`（下称“总纲”）/`docs/ios/IOS-IA-SCREENS.md`（“IA”）/`docs/ios/mockups/*.png`（“预演图”）不一致的点。

| # | 主题 | 旧版实际（代码） | 总纲/IA/预演图 | 入口 |
|---|---|---|---|---|
| 1 | 5 个 Tab 是哪 5 个 | 发现 / 收藏 / 识曲 / 下载 / 设置（`AppRouter:17-19`） | 总纲 §7.1、IA §1、预演图 00–05：发现 / 搜索 / 识曲 / 下载 / 资料库（设置收进资料库 gear） | NAV-01、O-15 |
| 2 | 搜索形态 | 发现页内自定义胶囊 → push 搜索页；自绘搜索栏 + 范围胶囊 + 联想浮层 | 总纲 §1/§9：`.searchable` + 独立搜索 Tab | S-02、O-15 |
| 3 | App 图标 | 纸底黑耳机单图 1024；无三变体 | 总纲 §7.2：朱砂印章 + “音”负形 + Light/Dark/Tinted 三变体 | G-20、O-01 |
| 4 | 开屏时长/形态 | 静帧 0.72s + 圆孔揭开 0.54s = 1.26s；无 reduce 分支；点即跳过；强制浅色 | 总纲 §2/§6.1：1.46s 或 1.52s / 1.72s 逐帧“落笔→戴罩→出声”；Reduce Motion 0.65s；预演图 `splash-frames.png` 1.72s 六帧；`splash-icon-v1.html` 1.46s/1.52s | G-21、FB-20、FB-21、FB-27 |
| 5 | 开屏时间轴代码 vs 实际 | `SplashTimeline` 1.64s 逐帧常量存在，但 `SplashView` 只用 `still`/`stillTotal`；`snapshot` 仅测试 | 总纲按 `SplashTimeline` 逐帧写（1.46s/1.72s），与代码不符 | FB-21 |
| 6 | 搜索页“取消” | 无取消按钮，靠系统返回（`SearchTabView:80-81`） | 预演图 00/02 有“取消”；IA §1 返回语义“搜索栏取消” | S-02 |
| 7 | 播放页风格 | 深色黑底 + 模糊封面 + 白 64 圆播放 + 4 快捷 + 两角模式/队列 + 2pt 白进度带 | 总纲“播放页是全 App 唯一重的地方”（未指定明暗）；预演图 `03-player.png` 是浅色纸底 + 顶栏心/下载 + 无快捷行 | P-01、O-07 |
| 8 | 封面↔歌词手势 | 双击封面进歌词；双击歌词/黑底回封面 | 总纲未细化；v3 是单击封面；手接口径待定 | P-06、FB-18 |
| 9 | 歌词非当前行 | 白 45%（`NowPlayingView:1609,1630`） | 总纲 §4 明确“不用 45%，用 55%” | P-19 |
| 10 | 歌词行推进/逐字 | 行推进 `spring(0.28, 1.0)`；逐字 140ms 硬编码 | 总纲 §6.1：行推进 0.38/0.92；逐字 `linear 0.14` | FB-15、P-20 |
| 11 | 封面↔歌词曲线 | `panelSwap(0.34, 0.90)` 交叉淡变+透明度 | 总纲 §6.1：`spring(0.42, 0.86)` + 轻微缩放（且 `coverToggle` 定义未用） | FB-18、P-34 |
| 12 | 按压（行） | 点击后亮带 52%→100%、0.16s、18%、0.17s 淡出；动作延迟 0.30s；无长按慢铺 | 总纲 §6.1：短按 0.12s 铺满、长按 0.55s 慢铺、停 0.10s、0.40s 渐隐、点歌延迟 0.22s、亮色 22%；预演图 `press-timing.png` 0.12/0.55/0.22/0.40 | FB-03、FB-04、FB-05、FB-07 |
| 13 | 按压（按钮） | 0.95/0.78、最短 0.16s、pressDown 0.14/0.86、pressUp 0.30/0.70 | 总纲 §6.1：0.95/0.78、160ms（一致）；曲线未写 | FB-01、FB-02 |
| 14 | 长按 / 左滑 / 上下文菜单 | 长按 0 处；`contextMenu` 0 处；`swipeActions` 仅下载行；`onDelete` 仅导入歌单 | 总纲 §1/§2/IA §2.1：动作入口用长按菜单与 `.swipeActions`（收藏/下载/删除）；预演图 05 有行内播放/分享/重试/删除 | FB-28、W-12、L-13 |
| 15 | Tab 切换 | 胶囊 `spring(0.33, 0.88)`；内容整页 opacity 交叉淡变 `0.26/0.94`；首访 0.22 淡入 | 总纲 §6.1：胶囊 0.36/damping 0.80；内容 0.985→1 + 交叉淡变 0.26 | FB-13、FB-14 |
| 16 | MiniPlayer | 实色 `paperElevated`，圆角 12，左右 8，56 高；4 操作（心/上一/播/下一）；底部 2pt 进度线；无长按 | 总纲 §5.3/IA §1：`.regularMaterial` + 1pt separator；长按菜单（收藏/下载/音源）；点任意处开播放页 | NAV-10、NAV-12 |
| 17 | 播放页进入转场 | 系统 `fullScreenCover` 上滑；无共享元素/zoom | 总纲 §6.1：`matchedTransitionSource` + `.navigationTransition(.zoom)`（iOS 18+），iOS 17 回退 sheet | NAV-12、FB-16 |
| 18 | TabBar 动画/文字 | 选中才显示文字；胶囊 `matchedGeometryEffect`；图标 bounce；无“全标签常显” | 总纲 §6.1：文字只淡入、图标换实心并 bounce；IA/预演图：系统 TabView（标签常显） | NAV-02、FB-13 |
| 19 | 下载页形态 | 头图 96 渐变 + 歌手筛选 + 三段列表 + 批量条 + 菜单（导入/整理/对齐/存储自检/写回）+ 搜索；行左滑删除/歌曲信息；无行内“播放/分享” | 预演图 05：编辑文字按钮、占用摘要、行内播放/分享/重试/删除、无头图/筛选/批量；总纲 §6.1“下载完成行内进度收起 + snappy”未实现 | W-01~W-12、W-28 |
| 20 | 识曲页形态 | 舞台 236 高，无结果卡容器；结果卡是普通行布局 + `play.circle.fill` 32；下方“其他版本”列表 | 预演图 04：“识 所 得”卡 + 朱砂“识”印 + 整宽“播放这首歌” + 底部 Tab 含搜索/资料库；总纲 §6.3 三拍（思路一致，布局不同） | R-03、R-10、R-16 |
| 21 | 发现页模块 | 搜索入口 + Banner + 歌手大全 + 最近播放 + 我的歌单 + 最新单曲 + 酷我热歌榜 + 网易热歌榜 + B站榜 + 歌单广场 | 预演图 00/01：编辑精选 + 最近播放 + 猜你喜欢；总纲/IA §3.1 另有结构；`myPlaylists`/网易/B站/广场为旧版后加 | D-02、O-15 |
| 22 | 收藏/资料库 | 收藏 Tab 独立；最近播放藏在发现“查看全部”；无“资料库”合并页 | 总纲/IA：资料库 Tab（收藏/最近/历史） | L-14、O-15 |
| 23 | 单曲进入播放页 | 列表点行 → 延迟 0.30s → 打开播放页（整列队列） | 总纲未明确延迟；预演图未体现（v3 行为见 20-v3） | FB-05、D-09 |
| 24 | 字体/品牌元素 | 无书法/印章/山水/霞鹜文楷；品牌只有耳机标 + 三色 + 两矢量标 + 96 渐变块 | 总纲 §2 映射表提到书法体作图片资产（启动/关于）、朱砂印章（图标/空态/关于）；§7.2 图标印章 | G-36、O-15 |
| 25 | iPad / 横屏 | 仅竖屏；单列 700（设置/下载/表单例外）；Tab 底栏 | 总纲 §6.1 注释“iPad 也走同一条底部栏”；IA §4.1：iPad 发现 3 列、播放页双栏、横屏同构、`⌘` 快捷键 | G-32、T-17、O-15 |
| 26 | 触觉 | 11 方法、40+ 调用；下载开始 `success`；下载完成无；拖进度无；有 Tab/收藏/切歌/歌词/识曲/助眠 | 总纲 §6.2：下载开始 light、完成 success、拖进度每 10% selection、拖拽排序 light、禁止滚动/翻页/打勾/Toast 触觉 | FB-11、FB-12 |
| 27 | 收藏/下载页头 | 96×96 渐变朱砂块 + 34pt 白图标（旧版后加的品牌头图） | 总纲/预演图未出现（预演图是纯文字大标题 + 摘要） | G-23、L-02、W-04 |
| 28 | 关于/多人 | 设置内“关于”一节（应用/版本/版权）；无独立页/无多人说明 | 总纲/IA 未单列；v3 已新增 `AboutScreen`（身份/数据/续签/数据保留/反馈/版权） | T-12、O-16 |
| 29 | 空/失败/骨架 | 静态骨架、`ContentUnavailableView`、重试块、内联 `StatusLine`；无全局离线条 | 总纲 §1“每个状态都要设计 5 态”；IA §2.2/2.3；– | X-21~X-24 |
| 30 | 播放页“音源/歌词偏移” | 音源详情是 diagnostic 列表（匹配身份/后端/码率/容器/时长差/当前行偏差）；歌词偏移 3 粒；无“音质档位”在播放页直接切 | IA §3.5/3.6；总纲未细化 | P-17、P-29 |

> 注：预演图 `00-overview/01-discover/02-search/03-player/04-recognize/05-downloads` 是**早于最终代码的旧稿**（5 Tab 含搜索/资料库、浅色播放页、旧识曲卡、旧下载行）；`motion-rework.png` 的底栏（house/heart/waveform/download/gear）与三拍识曲与代码一致；`splash-frames.png`、`press-timing.png` 与代码**不一致**；`new-songs-v1.png`、`square-artists-*.png` 未逐张核（40 任务在核）。以代码为准。

---

## 17 Top 15 最影响旧版观感 / 体验的要素

> 排序 = 对“打开 App 第一眼 → 日常最常用 → 全局手感”的影响权重；每条给旧版事实、为什么重要、建议归类（不代替裁决）。

1. **启动三件套（AppIcon + LaunchScreen + Splash）** — 纸底黑耳机图标、LaunchScreen 同图 150pt、Splash 静帧 0.72s + 圆形揭开 0.54s（点击可跳过、强制浅色）。这是“原版感”的第一来源，v3 目前图标空、无 Splash、启动只有底色。证据：G-20~G-22、O-01/O-02。归类：纯视觉/前端交互。
2. **朱砂 + 纸墨三色系统（含深色）** — 浅 `#B03A2E` / 深 `#FF8A76`，纸 `#FAF8F3` / `#0E0D0B`，浮纸 `#FFFDF8` / `#1B1916`；全局 tint、选中、主按钮、心、进度、榜单前三、定位高亮。v3 浅色主色是青绿，观感气质不同。证据：G-01~G-06、O-03。归类：纯视觉。
3. **自绘 5 格 TabBar** — 58pt 纸底 + 0.5 分割 + 选中朱砂 10% 胶囊滑动 + 图标实心 + 选中才出字 + 下载徽标 + selection 触觉 + bounce；未选仅图标，信息密度低、品牌感强。证据：NAV-02~NAV-04、FB-13、O-04。归类：纯视觉/前端交互。
4. **全局按压/点击反馈** — 按钮 0.95/0.78/0.16s；行点击 52%→100% 的 18% 主色亮带（0.16s 铺开、0.17s 淡出）；点歌/开播放页延迟 0.30s 让高亮先走完；`ScrollTouchPolicy` 关滚动触摸延迟。这是“跟手、有回弹”的核心。证据：FB-01~FB-09、O-05。归类：前端交互。
5. **全局触觉表** — `Haptics` 11 方法，覆盖 Tab/收藏/切歌/模式/歌词跳句/定位/识曲三拍/助眠/导入成功/下载开始；`prepare` 预热。v3 无触觉。证据：FB-10~FB-12。归类：前端交互。
6. **播放页深色沉浸舞台** — 模糊封面 46 + 三停黑渐变 + 22 圆角封面/投影 + 64pt 白圆播放 + 4 快捷键 + 模式/队列两角 + 2pt 白进度带（0.20/0.34 缓冲 + 12pt 圆点）+ 下滑 56/170 收起。v3 是浅色纸底 + 320 封面 + 单击换歌词，观感差异最大。证据：P-01~P-14、O-07。归类：纯视觉/前端交互。
7. **封面 ↔ 歌词切换 + 歌词浏览** — 双击手势、`panelSwap(0.34/0.90)` 交叉淡变、当前行 `title2 bold`、非当前 45%、逐字 30fps/140ms、浏览 4s 自动回当前、“回到当前”胶囊、偏移三粒（±200ms/按歌记忆）、歌词上下 10% 渐隐遮罩。证据：FB-18、P-15~P-24。归类：前端交互/纯视觉。
8. **收藏心跳与收藏页** — `bouncy(0.26)` + `symbolEffect(.bounce)`、心形朱砂、96 渐变头图、收藏即得文案、疑似重复复核、滚动位置记忆、定位当前播放、Root 级 2.4s Toast。证据：FB-17、L-02~L-10、O-11/O-12。归类：纯视觉/前端交互。
9. **识曲三拍舞台** — 3 圈声波（1.5s/0.42s/1.55）+ 24 根电平（3→15pt）+ 12s 环（0.9s linear）+ 204 雷达（1.1s/18%）+ 0.55s 脉冲 + 0.36s 抖 3 下 + 阶段触觉 + Reduce Motion 降级。旧版最有“设计记忆点”的一屏。证据：R-03~R-07、FB-19、§15-27~31。归类：前端交互/纯视觉。
10. **列表定位当前播放** — “定位”胶囊、7 行预备跳 → 24ms → 0.38s smooth、目标行朱砂 0.14 + 3pt 左条 1.6s 淡出、失败 Toast 1.8s、VoiceOver 播报；横跨搜索/收藏/下载/榜单/歌单/歌手/B站/新歌/我的歌单。证据：FB-16、D-32、NAV-17。归类：前端交互。
11. **发现页层叠卡片与模块节奏** — 148pt Banner（4s 自动、caption 渐变）；96pt 渐变头图；300×100 模糊底卡（最新单曲/我的歌单）；3 行分页热歌榜 + 圆点；歌单广场 132 卡；歌手圆头像 64；模块间距 24。证据：D-04~D-12、G-23/G-30。归类：纯视觉。
12. **搜索体验** — 自定义胶囊框 + 4 范围胶囊 + 280ms 联想浮层（最多 8、330 高）+ 平台状态行（数量/暂无/超时）+ 自动聚焦 + 搜索历史流式胶囊 + 查看更多 + 定位；且“输入完按「搜索」”明确。证据：S-02~S-16。归类：前端交互/纯视觉。
13. **我的歌单 / 导入歌单整块 UI** — 发现页“我的歌单”模块 + 300×100 模糊卡 + 列表 + 详情（96 封面/排名/删除/定位）+ 导入表单（4 家链接、粘贴、状态行、已导入 onDelete、清空）；v3 目前只有占位。证据：D-06、D-26~D-28、O-08。归类：前端交互（功能归属后续里程碑）。
14. **助眠页与音频混音 UX** — 6 预设卡（148×78，激活朱砂底）+ 8 分类胶囊 + 84 音效 2 列瓦片（左 52 色块/11pt 滑杆/下载勾）+ 底栏（46 朱砂圆播放、重置、层数摘要）+ 定时菜单/自定义/淡出 30s + 音量 sheet（220）+ 进入即隐藏 MiniPlayer 并暂停音乐。证据：Z-01~Z-13。归类：纯视觉/前端交互。
15. **界面统一的“小规矩”** — 4pt 间距尺、8/12/20/22 圆角、无系统材质只有轻阴影、列表无分隔线、等宽数字、`--:--` 兜底、最小 44 命中区、语义字体与 AX 组合、失败态统一“原因 + 重试”、Toast 统一底部留白。这些单看小，合起来决定“像不像一个做完的 App”。证据：G-07~G-16、G-29、X-21~X-25、G-34。归类：纯视觉/前端交互。

> 另（未入 15 但值得单列）：**旧版死代码/不一致清理**（FB-29、P-34、S-13、T-14、D-29、W-19、NAV-17）和 **我的歌单/未对齐明细等旧版独有界面**（O-08/O-09）——它们不一定都要“对齐”，但盘点/评判表里不能漏。

---

## 18 待老板拍板的问题（按影响排序）

1. **Tab 集与入口**：按旧版实际（发现/收藏/识曲/下载/设置；搜索在发现内；助眠在侧栏）还是设计总纲（发现/搜索/识曲/下载/资料库；设置 gear）？目前 v3 已按旧版实际 5 Tab 做（但图标/样式不同）；若改设计总纲，会影响搜索入口、收藏/最近结构、设置入口的一大片 UI。
2. **开屏对齐哪一版**：A 旧版运行时实际（静帧 0.72s + 圆孔揭开 0.54s，共 1.26s）；B `SplashTimeline` 逐帧（1.64s，落笔/戴罩/声波，目前仅测试/预演）；C 总纲/预演图（1.46/1.52/1.72s 分镜）。另外：是否补 Reduce Motion 0.65s？是否保留“开屏强制浅色”？是否保留点击跳过？
3. **App 图标**：A 旧版纸底黑耳机单图（1024，无变体）；B 设计总纲朱砂印章“音”字 + Light/Dark/Tinted 三变体；C 以现有耳机标重做三变体（黑/白/朱砂）。v3 当前无图标文件。
4. **浅色主色**：全量换回朱砂 `#B03A2E`（旧版实际），还是保留 v3 浅色青绿（深色两者都是 `#FF8A76`）？这是“像不像原版”的第一颜色决策。
5. **按压/行高亮采用哪套**：A 旧版实际（按钮 0.95/0.78/0.16s；行点击 52%→100%/0.16s/18%/0.17s；点歌延迟 0.30s；无长按慢铺）；B 总纲（短按 0.12s、长按 0.55s 慢铺、停 0.10s、0.40s 渐隐、22% 亮色、0.22s 延迟）；C 预演图 `press-timing`（0.12/0.55/0.22/0.40）。**注意旧版 `SelfTest` 钉死的是 A**。
6. **长按 / 左滑 / 上下文菜单**：旧版 0 长按、仅下载行左滑；v3 已在下载/收藏加 `contextMenu`、下载行有 `swipeActions`。是否按旧版“不做长按/全局左滑”，还是按总纲/现行 v3 补？若补，作用范围（收藏/搜索/榜单/我的歌单）？
7. **播放页风格与手势**：A 旧版深色模糊封面舞台（+ 4 快捷键/两角/白 64 圆/白进度带/下滑收起/双击换歌词）；B v3 浅色简洁（320 封面/单击换歌词/底部两胶囊）。若选 A，设计总纲需补“播放页深色”条款；封面↔歌词用单击还是双击？
8. **歌词细节**：非当前行 45%（旧版）还是 55%（总纲）？行推进 `0.28/1.0`（旧版）还是 `0.38/0.92`（总纲）？保留“慢一点/归零/快一点”三粒与“回到当前”吗？字号三档只放大当前行（旧版）还是整体歌词（更合理）？
9. **我的歌单 / 导入歌单**：v3 当前占位；旧版有完整 UI 与功能（导入/详情/删除/发现页模块）。本轮 UI 对齐是否包含这块（若功能未迁，先做占位/设计还是等功能里程碑）？
10. **搜索形态**：旧版自定义搜索框 + 范围胶囊 + 联想浮层 + 平台状态行；总纲要求 `.searchable`；是否保留旧版自绘（观感/信息更全）？搜索放发现内还是独立 Tab？
11. **关于页**：保留旧版“设置内关于一节”，还是保留 v3 新增 `AboutScreen`（身份/数据/续签/数据保留/反馈/版权）？还是两者合并（设置里留一节 + 关于页承接多人/续签）？
12. **设置 11 组**：是否按旧版 11 组（外观/播放/存储/歌单/心动/歌词/播放缓存/识曲/下载/数据/关于）对齐？其中“清空播放缓存/清空搜索历史/最近/识曲历史/左滑删单行”旧版无确认——是否补确认？旧版“最近 200 条”文案过期是否按 2000 修？
13. **iPad**：保持旧版“单列 700 居中 + 底部 5 格 + 仅竖屏”（设置/下载/表单也要限宽吗）？还是按总纲/IA 的 iPad 横屏/双栏/快捷键？v3 已支持 iPad 全方向，旧版仅竖屏。
14. **触觉范围**：照旧版全表（含 Tab/收藏/切歌/歌词跳句/识曲/助眠）？还是按总纲更克制（只“改变状态”时）？是否补旧版缺的：拖进度 selection、下载完成 success、MiniPlayer 播放/切歌、搜索收藏？是否去掉旧版多给的（如助眠到处 success）？
15. **旧版“独有但未必想留”的细节**：96 渐变头图、平台矢量标、收藏滚动记忆、Toast 系统、行点击 0.30s 延迟、`ScrollTouchPolicy`、发现 3 行分页圆点、B站榜/我的歌单模块——逐项“保留/不要”；以及旧版死代码（`ImportBrowserView`、`RowPressButtonStyle` 等）是否清理、是否接回。
16. **旧版内部不一致以谁为准**：封面圆角 22 vs 令牌 20；选中胶囊（搜索黑 0.9 / 下载歌手朱砂 / 歌单广场排序黑 0.9）；收藏空态写“搜索结果里左滑收藏”但搜索无左滑；搜索“显示隐藏无源”按钮无效；最近播放无定位；歌单详情无排名而其他列表有；设置“最近 200 条” vs 诊断 2000；iCloud 说明的 Markdown 粗体未真机核。
17. **开屏/启动观感**：v3 现在 `UILaunchScreen` 空 + 无图标 = 启动纯底色；是否接受“先补图标+启动屏，Splash 后置”还是三项一起做？旧版曾出现 0.47s 纯黑，已由 storyboard 修；新线用空字典是否也要按旧版经验处理？
18. **动效令牌**：是把旧版 `Tokens.Motion/RecognizeMotion/PressTiming/SplashTimeline/LyricsUXRules/PlayerDismissRules/LocateGlide` 整表迁成 v3 动效令牌（保证手感一致），还是按 v3 新设计重定一套参数（保留旧版观感但不照抄数值）？

---

## 19 未覆盖 / 不确定

- **未真机/模拟器实测**：全部结论来自静态代码、资产、自检断言与预演图；SwiftUI 实际手感（`matchedGeometryEffect` 顺滑度、sheet detents、`List` 左滑/菜单外观、`PhotosPicker`、系统文件选择器、VoiceOver 实际朗读顺序、AX5 布局、iPad 尺寸）**未验证**；时长是代码常量，不等于实际帧表现。
- **预演图只核了 9 张**（含只在 `00-overview` 里看到的 `02-search`）：`00-overview`、`01-discover`、`03-player`、`04-recognize`、`05-downloads`、`splash-frames`、`press-timing`、`motion-rework`；`new-songs-v1.png`、`square-artists-01..05.png`、`mockups.html`、`splash-icon-v1.html` 未逐张看（40 视觉任务在核）。
- **v3 仅做已核点**：JZUI 5 文件、`AppTab`、`RootShellView` 前 120 行、`PlayerScreen`、`CoverPane`、`DiscoverHomeSections` 列表、`SettingsSectionStorage` 歌单占位、`AboutScreen` 头部、`App/Resources`；未全量读 v3 其余 screen/component，**“旧版独有”清单只覆盖已核项**，完整差异以 `20-v3-ui.md` 为准。
- **文档只读了**：`IOS-UI-DESIGN.md` 全文、`IOS-POLISH.md` 全文、`IOS-IA-SCREENS.md` 的 §1/§4.1/§4.2/§4.3/§5、`IOS-TRACE-REDLINES.md` 全文；`IOS-FEATURE-PARITY.md`、`IOS-DISCOVER.md`、`IOS-DOWNLOADS.md`、`IOS-RECOGNIZE.md`、`IOS-HEARTBEAT.md`、`IOS-SETTINGS.md` 等未逐页读（`30-spec` 在核）；可能还有旧版 UI 细节写在那些文档里（尤其下载/识曲/心动）。
- **旧版代码未全读**：`AudioPlayer`、`DownloadManager` 大部、`DownloadCompanion`、`AudioTagEmbedder`、`HeartbeatEngine`、`SleepAudioEngine`、`SearchService/Adapters`、`NowPlayingCenter` 大部、`CoverImageCache`、Widget/Intents/UITests 全文（UITest 只读了前 320 行与测试名）；因此“所有触发点/所有文案”可能仍有个别遗漏（已覆盖 Views 全部 39 个文件与主要 Services/Models）。
- **动态行为相关**：`PerfProbe`/`LaunchBreadcrumbs` 仅记录不展示；启动分阶段加载的实际时长未测；`LaunchGate` 3s 超时与开屏 1.26s 的关系只在代码层确认；`player.deadSongKeys` 如何产生未追（属底层）。
- **助眠音效/预设文案**：84 个音效只统计数量与分类、未逐个核中文名/英文名/图标是否都对应；`SleepAudioEngine` 的淡出/报错体验未实测。
- **文件选择器/导入**：`DocumentPickerPresenter` 在真机上的行为（旧注释提到“那台机器上选择器不回调”）无法静态验证；`ImportBrowserView` 不可达是代码事实，是否曾通过其他方式呈现未发现。
- **未核对**：`SelfTest` 全部 UI 相关断言（只读了 1966-2065、3738-4077、部分 2011-2024 等）；`Check_ui_hygiene`/`check_pbxproj` 脚本未读；`docs/dev/` 其他旧线记录未读。
- **数据口径**：`favoriteNotice` 的 2.4s 与 `Toast` 停留时长是代码常量；`PlaybackTrace` 2000 条是 `AudioPlayer:38` 实测；`LibraryStore` 的 50/20/50 为代码实测。

---

## 20 引用过的关键文件

**旧版源码（`ios/JZMusicHelper/`）**：`Views/` 全部 39 个文件（重点：`Components.swift`、`NowPlayingView.swift`、`DiscoverView.swift`、`DownloadsTabView.swift`、`SearchTabView.swift`、`RecognizeView.swift`、`RecognizeStage.swift`、`SleepView.swift`、`SettingsView.swift`、`LibraryView.swift`、`JZTabBar.swift`、`MiniPlayerBar.swift`、`SplashView.swift`、`SplashMarkPath.swift`、`Tokens.swift`、`Haptics.swift`、`RootTabView.swift`、`NowPlayingLocate.swift`、`SongListHeader.swift`、`DownloadSheet.swift`、`SongMetadataEditor.swift`、`StorageAuditSheet.swift`、`SongDetailView.swift`、`MyPlaylistViews.swift`、`DiscoverCards.swift`、`DiscoverBanner.swift`、`DiscoverSidebar.swift`、`BiliChartView.swift`、`PlaylistSquareView.swift`、`PlaylistDetailView.swift`、`ArtistDetailView.swift`、`ArtistDirectoryView.swift`、`DownloadLocationView.swift`、`PlayAllButtons.swift`、`ReadableWidth.swift`）；`Services/{SplashTimeline,RecognizeMotion,ScrollTouchPolicy,LocateGlide,ListLocate,KeyboardDismiss,SongListPlay,LayoutRules,AppRouter,LaunchGate,LaunchBreadcrumbs,BannerRules,SearchSuggestRules,SearchRanker,DiscoverRules,DiscoverFeed,ArtistPaging,DownloadFlow,DownloadNotifications,DownloadManager,NowPlayingCenter,SleepCatalog,PlaybackRules,DownloadLocation}.swift`；`Models/{SettingsStore,LibraryStore,Song,DownloadItem}.swift`；`JZMusicHelperApp.swift`；`LaunchScreen.storyboard`；`Info.plist`；`Assets.xcassets/**`；`JZWidgets/JZWidgets.swift`。
**测试/断言**：`ios/SelfTest/main.swift`（1966-2065、2011-2024、3738-4077 等 UI 段）；`ios/JZMusicHelperUITests/JZMusicHelperUITests.swift`（测试名与 1-320 行）。
**文档/预演图**：`docs/ios/IOS-UI-DESIGN.md`、`docs/ios/IOS-POLISH.md`、`docs/ios/IOS-IA-SCREENS.md`、`docs/ios/IOS-TRACE-REDLINES.md`、`docs/ios/mockups/{00-overview,01-discover,03-player,04-recognize,05-downloads,splash-frames,press-timing,motion-rework}.png`。
**v3 已核点**：`ios-v3/Packages/JZMusicUI/Sources/JZUI/{DesignTokens,ButtonStyles,JZTabBar,ListStyle}.swift`、`JZFeatures/Shell/{AppTab,RootShellView}.swift`、`JZFeatures/Player/{PlayerScreen,CoverPane}.swift`、`JZFeatures/Discover/Home/DiscoverHomeSections.swift`、`JZFeatures/Settings/{AboutScreen,SettingsSectionStorage}.swift`、`ios-v3/App/Resources/{Info.plist,Assets.xcassets}`、`ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/AppearancePolicies.swift`。

---

## 21 条目统计

| 域 | 条数 | 编号范围 |
|---|---|---|
| G 全局设计系统 | 36 | G-01～G-36 |
| FB 全局反馈/动效/触觉/手势 | 29 | FB-01～FB-29 |
| NAV 导航/外壳 | 18 | NAV-01～NAV-18 |
| D 发现/详情/榜单/歌单/歌手/新歌/我的歌单 | 33 | D-01～D-33 |
| S 搜索 | 19 | S-01～S-19 |
| P 播放页/歌词/心动/队列/音源 | 34 | P-01～P-34 |
| L 收藏/最近播放 | 14 | L-01～L-14 |
| W 下载/本地库/编辑/自检/保存位置/写回/导入 | 32 | W-01～W-32 |
| R 识曲 | 16 | R-01～R-16 |
| Z 助眠 | 14 | Z-01～Z-14 |
| T 设置/关于/诊断 | 17 | T-01～T-17 |
| X 其他弹层/状态 | 28 | X-01～X-28 |
| O 旧版独有/v3 新增 | 16 | O-01～O-16 |
| **合计** | **306** | — |

---

*本文件为旧版 UI/UX 全量盘点（旧版事实基准）。v3 当前逐屏对照见 `20-v3-ui.md`；设计总纲/需求/原型冲突裁决见 `30-spec-conflicts.md`；截图/对照图见 `40-visual-evidence.md`。*



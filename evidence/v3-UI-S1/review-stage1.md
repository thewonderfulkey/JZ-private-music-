# v3-UI 阶段 1 · 独立代码审查（只读）

> 审查者：独立审查（非实现者）｜时间：2026-12-20 16:54（Asia/Shanghai）｜只写本文件，未改产品/测试/文档。
> 审查对象：产品代码以 `8ef4af87` 为准（`3682208e` 只加 G30–G32/工具/文档，产品代码未再变）；测试包 IPA 来自 `0fb8ecfe`（CI run #85）。文档/证据在 16:38–16:54 有并发更新，本文按 16:54 工作区快照核对，并标注与 `8ef4af87` 的差异。
> 方法：读 diff/全文/旧版 `ios/` 参考/UI 用例；静态推演；本地跑闸与 pbxproj；解包核 IPA。**本机无 Xcode/手机、run85 simulator 仍在跑**——运行时行为凡未实测均标“推演/未验”。

---

## 0 结论

**可交付但有条件** —— 作为“给老板真机测试 + 调参”的测试包，方向与主体实现成立，**但不建议把当前 run85 包当作“已可交”直接发出**，先满足：

1. **等 run85 全量 UI 绿**（118 条；至少 `TuningUITests` / `SplashUITests` / `PlayerUITests` / `DownloadsUITests` / `ImportMetadataUITests` 绿）。若红，先区分产品回归 vs 用例预期；未绿不写“通过”。
2. **包与审查代码同源**：run85 是 `0fb8ecfe`，缺 `8ef4af87` 的 `fullScreenCover` 显式 `.uiTuning` 透传与 `allowsHitTesting` 挪位。推演上 run85 的调参**大概率可用**（iOS 17 模态继承环境；`0fb8ecfe` 中 overlay 本就在被禁触摸的 `root` 之外），但**没有运行时证据**。优先用当前 HEAD 重打并重跑；若坚持发 run85，至少以 run85 的 `TuningUITests` 绿作为“调参真能用”的证据，并在指南里注明是 pre-hardening 包。
3. **给老板的说明补齐已知缺口**（或先修最小项）：双击歌词/黑底回封面未做；刷新/识曲/助眠/下载开始触觉未接；Reduce Motion 未全覆盖；约 112 处 `.plain` 按钮无按压；P6 点行自动开页未做；下载角标只统计 queued/downloading。
4. 若“现在立刻发”是硬要求：**现在先不发**（run85 结果未回 + 文档已出现“已交付”超前提法 + 上述条件未核）。

**Top 风险见 §3**；最需要先处理的是行点击 0.30s 延迟被无条件套到编辑选中/重试（§3.1）、调参包/证据链未闭环（§3.2）、以及 FR-TRACE 对 P7/P12“双击歌词回封面”的虚报（§3.3）。

---

## 1 范围合规（通过，少量登记偏差）

**通过项（已核对 diff，非只看声明）**

- `JZCoreKit/Sources` 只改 `AppearancePolicies.swift`，新增 `Policies/VisualPolicies.swift`、`Policies/SplashTimeline.swift`、`FailureCopy.swift`；测试只改/增 `AppearanceThemeTests`、`VisualPoliciesTests`、`SplashTimelineTests`。
- `JZDomain` / `JZMusicAdapters`（含 `JZPlatform`/`JZAudio`）/ `ios/` **零改动**；旧版只读参考未动。
- `Package.swift` 只有 JZUI/JZFeatures 两处 `.define("JZ_UI_TUNING")`（测试包态；正式包前移除，计划与 G31 均钉住）。
- 既有逻辑改动均在计划内且最小：`PlayerModel` 只把歌词偏移夹从 ±5000 改 ±2000；`DownloadModel` 只加 `activeCount` 计算投影；`AppContainer` 加 `await downloads.start()`（幂等）和调参存储注入；`demoEnabled` 移到 extension 仅为 G06 行数。
- `PlayerModel` 偏移夹：`PlayerModel.swift:62-63,355-357` 与 `MotionPolicies.lyricOffsetLimitMs` 单一来源；按歌记忆仍走既有 `LyricsOffsetStore`。
- `AppContainer.startDownloadTasks`：`downloads.start()` 的 `started` 守卫在 `DownloadModel.swift:80-83`，先置位再 await，重复调用幂等；启动订阅用于冷启动角标，合理。
- 既有标识/文案基本保留（逐项见 §4）；`ios/` 冻结与逻辑测试由 CI 覆盖。

**登记偏差（不阻塞，但应如实记录）**

| 项 | 事实 | 判断 |
|---|---|---|
| `FailureCopy` | 计划/证据写“只加调参 2 条常量”，实际加 `tuningEncodeFailed`、`tuningSaveFailed` + `tuningSaved(_:)` 共 3 个符号（`FailureCopy.swift:185-192`） | 低；补一句登记或把动态文案改常量可消除歧义 |
| `AppContainer` | 除调参/下载启动外，`demoEnabled` 从主类体移到 extension（`AppContainer.swift:424-433`） | 低；G06 迫使，行为不变 |
| `RootShellView` | 加根 `.buttonStyle(.jzPress)`、`.tint`、Mini 动画、`forceLight`、badge、`uiTuning`；属共享壳改动，影响全 App（见 §2.7） | 中风险需回归，非越界 |
| `DownloadRow` | 整行重写（不再复用 `SongRow`），字体/封面/状态行/左滑/长按/编辑需单独回归（见 §2.6） | 中风险，测试待 run85 |

**越界结论**：未发现动底层/旧 `ios/`；JZCoreKit 边界合规。

---

## 2 逐项审查

### 2.1 调参环境/触摸/run85 与 8ef4af87 的差异（重点）

- 数据流：`JZMusicApp.swift:58-59` `.uiTuning(container.tuning)` → `RootShellView`；当前 `RootShellView.swift:108-112` 把 `tuningStore` 显式再注入 `fullScreenCover` 的 `PlayerScreen`；`PlayerTopBar.swift:69-89` 的 `player.tuning` 与 `PlayerScreen.swift:64-74,80-82` 的 `tuningOverlay`/`isTuning` 都会读同一 store。`ChromeTuningPreview` 在 `TuningPanel` 内，继承同一环境。
- **run85（0fb8ecfe）差异**：`git show 0fb8ecfe:.../RootShellView.swift` 的 `fullScreenCover` **没有** `.uiTuning(tuningStore)`；`PlayerScreen` 是 `root.allowsHitTesting(!isTuning).overlay { tuningOverlay }`。
- **推演 A（环境）**：项目最低 iOS 17.0（`project.pbxproj: IPHONEOS_DEPLOYMENT_TARGET = 17.0`）；iOS 15+ sheet/fullScreenCover 继承 presenting view 的环境（本仓库同一条 fullScreenCover 里 `PlayerScreen` 一直依赖 `.remoteImageLoader` 也说明这点）。因此 run85 **大概率**能拿到 `uiTuning`，`player.tuning` 会出现。**但这不是实测结论**；`TuningUITests` 是唯一能证明它的用例。
- **推演 B（触摸）**：`root.allowsHitTesting(!isTuning).overlay { tuningOverlay }` 中 overlay 是后加的外层，**不受**前面 `allowsHitTesting` 影响；所以 8ef4af87 把 `allowsHitTesting` 挪进 `page` **不是在修一个已证实的触摸阻断**，两者等价（8ef4af87 更清晰、且把 `page` 与手势一起禁掉）。run85 面板应可点。
- **建议（最小）**：优先用 `3682208e` 重打，别让“审查的代码”和“老板装的包”差两笔；若时间不允许，先看 run85 `TuningUITests` 结果——绿则可交 run85（注明 pre-hardening），红则必须重打。

### 2.2 调参面板（`TuningPanel` / `PlayerTuningOverlay` / `TuningStore`）

- 结构：三模式（封面/歌词/全局）、340/508 高度、ScrollView、滑块/分段/开关、实时写 store、0.35s 防抖 + `saveNow`、`ShareLink` 导出、恢复默认、`ui-tuning.json`（Documents，App 层 FileManager）——路径清晰；`UITuningFilePersistence.swift:22-35` 原子写；`VisualTuningCodec` 校验 schema；失败文案在 `FailureCopy`。基本合理。
- **面板标识（测试风险）**：`tuning.panel` 挂在一个普通 `VStack` 上（`PlayerTuningOverlay.swift:147`），未加 `.accessibilityElement(children: .contain)`；仓库里可被 `element()` 稳定找到的容器（如 `discover.section.*`、`player.heartbeat.strip`）都有 `.accessibilityElement(children: .contain)`，或标识挂在 Text/Button 上。若 SwiftUI 不为该 VStack 生成可查元素，`TuningUITests.swift:24,56,65,76` 会直接红。**建议**：加 `.accessibilityElement(children: .contain)`，或测试改断言 `tuning.title`/`tuning.mode.cover`。
- **正式包移除 define 后 `TuningUITests` 会红**：`TuningUITests.swift:21-22` 无条件断言 `player.tuning` 存在；`JZ_UI_TUNING` 删除后入口不编译，但测试仍会被 `xcodebuild test` 执行，且 G31 只管产品代码、不管 `UITests`。**阶段 2 正式包前必须**二选一：给 `TuningUITests` 加编译/运行门（如环境变量 `XCTSkip` 或从 scheme 排除），或正式包 CI 不跑它。否则“去 define + 全量 UI 0 失败”无法同时成立。
- 其它小项：`ShareLink(item: store.exportJSON())` 每次重绘都编码一次 JSON（拖滑块时高频；数据小，无功能问题，可缓存）；`ChromeTuningPreview` 固定高 226（`TuningSections.swift:170`），行高/迷你条/底栏都调大时会挤压/裁剪（极端值）；`DownloadRow` 不读取 `chrome.rowArtworkSide/Radius`（固定 48/8，见 §2.6），全局“行封面”滑块只影响 `SongRow`，与指南“列表行”表述略有落差（指南 §5 已注明下载行 48）。
- 真页实时刷新：视图读 `tuning?.values.*` 均发生在 body 求值内，`@Observable` 可跟踪；`@Bindable` 写嵌套 struct 会触发 `values` 变更。推演可行，但**真机手势/实时生效未验**。

### 2.3 开屏与启动屏（`SplashView` / `SplashTimeline` / `JZMusicApp`）

- 时间轴/画面：`SplashTimeline.total=1.50`、`startDelay=0.08`、`exit=1.16–1.50`、`reduceMotionHold 0.35 + fade 0.30 = 0.65`；`SplashView` 首帧 t=0 为空白纸（与 LaunchScreen 纯纸底同图），圆孔揭开、点击 0.18s 快速揭开、Reduce Motion 静态淡出、`finished`/`revealNotified` 双守卫、`onFinished` 只交棒一次——状态机本身清楚，未发现死循环/重复回调。
- `forceLight` 交接：`JZMusicApp.swift:57,103-113` 在 `onRevealStart` 时把 `splashRevealing=true`，`RootShellView.swift:107` 立刻交还用户外观；暗色用户不会先看到浅色首页再跳深色。自然退场/跳过/Reduce Motion 均走同一 `notifyRevealStart`；合理。
- 冷启动一次：`@State showSplash` 只在 init 由 `JZ_SKIP_SPLASH`（仅 DEBUG）决定，回前台不改；合理。
- **风险：冷启动深链 `/player` 可在开屏之上弹 fullScreenCover**。`RootShellView` 的 `runSystemRouting` 与 `AppIntentRouter.handle/route` 只等 `LaunchGate`（启动任务就绪），**不等开屏结束**；`playFavorites` 已不直接开页，但深链 `.player` 会 `player.openPlayer()`（`AppIntentRouter.swift:97-100,138-147`），触发 `showsPlayer=true`。此时若开屏尚未结束，fullScreenCover 可能盖在 Splash 上（或至少开屏期间已切到播放页）。旧版 `JZMusicHelperApp.swift:47-52` 曾用 `LaunchGate.shared.waitForSplash()` 挡住冷启动 Intent；v3 的 `LaunchGate` 无开屏语义。**建议**：把开屏完成纳入冷启动路由门（或 `runSystemRouting` 等 `showSplash == false`），并补一条冷启动深链用例。
- **测试缺口**：`SplashUITests` 只测 HOLD+点击、SKIP 直进；**自然退场自动进首页、Reduce Motion 0.65s、退后台再回不重播**无 UI 用例，只有时间轴单测/代码推演。C3 的“冷启动可见→自动进首页/点跳过”只覆盖了后者；证据索引基本如实写“真机待做”，但 `SplashUITests` 2 条不足以覆盖 C3 全句。
- LaunchScreen/Info/图标/IPA：已实测（§5），通过。C2 的“真机桌面图标/0–2s 无黑闪”仍未验（如实）。

### 2.4 播放页 · 封面态 / 进度 / 手势 / 保留标识

- 布局/视觉：深色固定、模糊 46/0.85 + 三停渐变（`PlayerBackdrop.swift`）、22 圆角/描边/阴影、白 64 圆播放键、4 快捷、事实胶囊、顶栏「正在播放」/「歌词」「封面」「⋯」；结构完整。
- **双击封面进歌词**：`CoverPane.swift:98-104` 用 `.onTapGesture(count: 2)` + `isButton` trait + 自定义 action；`PlayerUITests.enterLyrics()` 改 `doubleTap()`。推演可行；**但 `player.cover` 是带 button trait 的非 Button 元素，XCUITest 双击是否稳定触发 SwiftUI count:2 手势没有实测**；若红，3 条 `enterLyrics` 用例（`PlayerUITests.swift:55,80,121`）一起红。建议以 run85 结果为准，必要时给 cover 外层加透明可访问 Button 或改用快速「歌词」键做测试兜底（产品仍保留双击）。
- **双击歌词/黑底回封面未实现**：全仓只有 `LyricsPane.swift:63-64` 的 `metaRow`（歌名/meta/偏移文本那一行）有 `.onTapGesture(count: 2)`；`LyricsList` 的歌词区/背景/`PlayerScreen` 均无。P7-A 写的是“双击歌词/黑底回封面”，FR-TRACE 第 586/591 行却标“已落码/已落：双击歌词”。**结论：P7 部分完成；文档虚报**（见 §3.3）。最小修：在 `LyricsList` 的 `ScrollView`/`ZStack` 背景加 count:2 手势（注意与行 Button、滚动/点行 seek 的手势优先级，必要时用 `simultaneousGesture`/仅空白区）。
- 下滑收起：`PlayerScreen.swift:181-200` minDistance 20，translation >56 或 predicted >170，回弹 spring 0.32/0.86；歌词态/调参态 `including: .none` 关闭；`dragOffset` 仅纵向占优时跟手；合理。**残余手势冲突**：进度条自身 `DragGesture(minimumDistance: 0)` 与页面 `simultaneousGesture` 可同时识别；从进度条起手向下拖超过 20/56 可能一边 seek 一边收起（旧版也是 canvas + progress 同时识别，属沿袭；建议真机验证或让进度条优先/排除纵向）。
- 进度条：自绘、白 0.20 轨 + 白已播 + 12 圆点、拖动预览/松手 seek、±10% 触觉、a11y 可调 ±5s；`player.position` 与 `-剩余` 保留。**默认粗细是 3pt（`VisualPolicies.swift:159`），不是 C7/测试指南/FR-TRACE 写的 2pt**；旧版代码实际是 4pt（`NowPlayingView.swift:978-990`）。属数值漂移（§3.8）。
- 失败/解析中：`ProgressPane` 显示 `player.resolving`/`player.failure` + `player.retry`，播放键/迷你条转圈；`coverReservedHeight` 预留失败/心动高度；合理。
- 保留 `player.*`：逐项核对通过（`favorite/download/showQueue/more/close/title/artist/cover/mode/prev/playpause/next/position/duration/failure` 均在）；`player.duration` 语义改为 `-剩余`，现有 UI 用例只比较 `position`，未发现断言冲突。
- 数值漂移：**歌手默认 18（`VisualPolicies.swift:147`）**，P5/FR-TRACE 写“歌手 20”，旧版 `FontRole.playerArtist = .title3`（20pt，`ios/JZMusicHelper/Views/Tokens.swift:144`）；`VisualPoliciesTests.swift:54,56` 把 18/3 写成“旧版实际”，把漂移钉死。建议统一为拍板值（歌手 20、进度 2pt 或明确改判为 3/4 并改文档/测试）。

### 2.5 歌词态

- 居中/当前三档 22/28/34/其他 17+55%/行距 3/上下渐隐/点行 seek+触觉/偏移 ±200 夹 ±2000/4s 自动回位/字号三档同步/「偏移 0ms」/空加载失败重试：代码均在（`LyricsPane.swift`、`LyricsList.swift`、`LyricLineRow.swift`、`PlayerModel.swift:251-263,327-357`）。
- 逐字：`TimelineView(.animation(minimumInterval: 1/30, paused: !isPlaying))` + 140ms 混色 + Reduce Motion 退化整行；推演合理。**小缺口**：暂停时改偏移/拖动位置，`LyricLineRow` 的 `model.offsetMs/position` 只在 `wordHighlightedLine()` 里读，而 `paused` 的 TimelineView 不再 tick；标签/索引会更新，当前行逐字颜色可能不刷新到下次播放（边缘；可把 `offsetMs`/`position` 在 body 显式读一下或暂停时用静态整行）。
- `LyricsList` 自动回位：手动拖动/点行置 `manual`，`onEnded`/点行重置 4s 定时；「回到当前」取消定时并滚回；切歌因 phase 进入 loading 会销毁重建 `LyricsList`，初始 `.task(id: count)` 能重新居中。未发现“切歌同歌词行数”卡旧位置的问题（phase 切换重建）。
- 双击歌词/黑底：见 §2.4，缺失。

### 2.6 行/收藏/下载/大标题

- `SongRow`：始终显示 52 封面（`artworkURL ?? track.coverURL`）+ 平台胶囊 + 副行“歌手 · 专辑” + 行高 72 + 亮带/0.30s；`rowAccessibilityLabel` 口径保留（“title artistLine”/榜单“第 N 名…”）。**平台胶囊 `.accessibilityHidden(true)`，且行 label 不含平台/时长**；需求 NFR-UI-001 写的是“歌名，歌手，平台，时长”合并朗读——阶段 1 未达（FR-TRACE 已标“阶段 1 部分/阶段 2 走查”，可接受但应明确告知）。收藏行/搜索行/最近行封面与行高生效；发现详情行也一起变高/加胶囊（原已带封面），需靠 run85 回归固定 `maxSwipes` 的用例。
- `FavoriteButton`：触觉统一在按钮内，四处调用点无重复；心跳 `symbolEffect` + `contentTransition` + bouncy 0.26；`FavoriteButton.swift:35-37` 的 `symbolEffect(.bounce)` **未用 reduceMotion gate**（只有 `.animation` 被 nil），Reduce Motion 是否 100% 静音符号弹跳取决于系统行为，FR-TRACE NFR-UI-004 已把“收藏”列为已 gate，偏乐观（§2.8）。
- `JZRowButton`：见 §3.1（0.30s 延迟与编辑选中/重试/测试竞态）；亮带填充是 `Palette.primaryText`（`RowButton.swift:61`），对应旧版 `Color.primary`（`ios/.../Components.swift:728-729`），而不是文档写的“主色/朱砂”；若老板要朱砂亮带需改这里并明确。`jzPressSubtle` 定义但全仓未使用。
- `DownloadRow` 重写：`downloads.row` 在真正 Button 上、label “title artistLine”；状态行（`downloads.row.status`/`.progress`/`.redownload`）是兄弟，标识/独立点击保留；左滑取消/删除/重试、`contextMenu` 编辑/对齐仍在；编辑态 `downloads.row.select` 保留；48 封面、无平台胶囊、主行 72 + 状态行约 20 与计划一致。**未发现标识/布局层面的确定回归**；但编辑选中受 0.30s 延迟影响（§3.1），`rowArtworkSide/Radius` 不参与调参（§2.2）。**长按菜单没有 UI 用例**（`ImportMetadataUITests.swift:119-123` 只断言未长按时入口不存在），`JZRowButton` 的 Button + 外层 `.contextMenu` 组合需真机确认（按钮动作不应在长按松手时误触发）。
- 页面大标题：发现/收藏/下载/识曲/设置/关于/最近播放均 34pt `pageTitle`，标识（`screen.*`）保留；`FavoritesScreen` 文案仍是「我喜欢的音乐」（未改成拍板的「我的收藏」+96 头图；FR-TRACE 第 651 行已如实登记，阶段 2）。
- 下载角标：`RootShellView.swift:86-87` 用 `downloads.activeCount`；`AppContainer.startDownloadTasks` 启动即 `downloads.start()`；但 **`activeCount` 只数 `.queued/.downloading`（`DownloadModel.swift:277-280`）**，`DownloadStatus.isActive` 与下载页“进行中”组还含 `.resolving/.awaitingConfirmation/.verifying`（`Download.swift:41-50,60-67`）。出现“下载页在进行中、底栏无角标/数量少”的第二套口径。最小修：`items.filter { $0.status.isActive }.count`（或复用 `DownloadListQuery` 分组），并补一条单测 + UI 用例（FR-APP-007 已承认无 badge 用例）。
- `AppContainer` 启动订阅下载：幂等、无网络副作用；唯一注意是演示模式在启动时即载入 7 条下载（含 1 条 downloading），所有 UI 用例底栏都会有角标；目前无用例断言“无角标”，未发现冲突。

### 2.7 壳/TabBar/MiniPlayer/根样式

- `JZTabBar`：58pt、顶线、底部安全区铺纸底、胶囊 `matchedGeometryEffect`、仅选中出字、实心图标+bounce、角标 99+、`Haptics.tabChanged`、`tab.<id>`、`isSelected`、完整 label（收藏→我的收藏）、每格整宽/58 高命中区；Reduce Motion 下胶囊不滑动/不 bounce。与旧版 `AppRouter.Tab` 的 symbol/filled/accessibilityTitle 逐项一致。未发现确定缺陷；唯一关联缺口是角标数据源 `activeCount`（§2.6）。无角标 UI 用例（FR-TRACE 已登记）。
- `MiniPlayerBar`：浮卡（surface、圆角 12、高 56、左右 8、底部 2pt 进度、阴影）、打开区 + 收藏/上一首/播放/下一首四键、触觉、解析中转圈、`player.mini*` 标识（新增 `player.mini.prev`）、助眠页隐藏；进场动画由 `RootShellView` + 自身双驱动。与旧版布局一致；打开键 label 仍是“打开播放页”（旧 v3 同），`prev` 在队列首曲不置灰（旧版无 prev；一般 `previous()` 会安全处理，建议真机确认边界）。
- `RootShellView` 根 `.buttonStyle(.jzPress)`：与旧版 `RootTabView.swift:69` 的 `.buttonStyle(.press)` 同思路；只影响**未显式指定 style** 的 Button，显式 `.plain`（112 处）不受影响。潜在风险：
  1. `DownloadRow` 左滑按钮（`DownloadRow.swift:186-207`）未显式 `.buttonStyle`，若环境样式传入 `swipeActions` 可能变成无底色/无 role 红的自绘样式；现有用例只查存在/点击，不查观感，**需真机看左滑/确认弹层**。
  2. 其余系统弹层按钮大多已 `.plain`/`.bordered`/`.jzPrimaryButton`，未发现确定破版；但根样式是“面”级改动，必须随全量 UI + 真机走查。
- `RootShellView` 的 `.animation(miniAnimation, value: player.current != nil)` 包住整棵内容树；mini 出现时可能连带内容/TabBar 布局一起动画（旧版也有 mini 进出，但建议真机看是否有整页跳动）。
- `tint`/`forceLight`/`badge`/`uiTuning` 均按计划；未发现逻辑回退。

### 2.8 Reduce Motion / 按压 / 触觉覆盖（P8 / C5 / NFR-UI-004）

- **Reduce Motion 未全覆盖**（部分已被 FR-TRACE 承认，部分未列）：
  - `PlayerScreen.swift:162-177` 封面↔歌词永远 `withAnimation(panelSwap)`；`194-197` 下滑回弹永远 spring。
  - `QuickActionsRow.swift:129-140` `.contentTransition(.symbolEffect(.replace))`、`.symbolEffect(.bounce)`、`.animation(.snappy)` 全未 gate。
  - `FavoriteButton.swift:35-36` `.contentTransition/.symbolEffect(.bounce)` 未 gate（只有 `.animation` nil）。
  - `ControlPane.swift:54-65,127-136` symbol replace / `.snappy` 未 gate。
  - 已 gate：开屏、TabBar、RowButton、LyricsList（滚动/逐字/渐隐）、Mini 进出、Root mini、侧栏/识曲舞台（既有）。
  - 未 gate 的 `withAnimation` 是确定的；`symbolEffect` 是否被系统自动降级不确定。NFR-UI-004 本身写“阶段 1 部分”，但 FR-TRACE U18/P8 第 600 行把“收藏/识曲”列入已 gate，偏乐观。
- **触觉只接了 6 种**：`Haptics.swift:17-27` 定义 11 种；实际调用只有 `tabChanged/favorite/playbackToggle/trackChange/lyricSeek/scrubTick`（13 处 + PlayerScreen prepare）。`refresh`、`listeningStart`、`success`、`warning`、`error` **全仓无调用**；对应旧版刷新（`DiscoverView.swift:714`、`BiliChartView.swift:573`）、识曲 4 拍（`RecognizeStage.swift:275-285`）、助眠 ~15 处、下载开始（`DownloadFlow.swift:243`）均未接。C5 写“刷新/识曲/下载开始”，测试指南第 15 行写“刷新等有轻触觉”——**当前不成立**；FR-TRACE 第 587/600 行已承认“阶段 2”，但指南与 C5 口径应同步改。另 `Haptics.prepare()` 只在 PlayerScreen，冷启动先点 Tab 未 prepare（小；建议 App 启动/根 appear 也 prepare）。
- **按压覆盖不全**：根 `.jzPress` 只命中未显式 `.plain` 的按钮；FR-TRACE 第 652 行已承认约 112 处 `.plain`（含收藏/下载 header 的播放全部/随机/定位、编辑、更多、设置、助眠等）无按压缩放/压暗。C5/测试指南“按钮按下去缩到 0.95/压暗 0.78”是过度概括。`jzPressSubtle` 无使用。阶段 2 逐屏替换可接受，但本包不要声称“全局按压已对齐”。
- `JZPressSurface`：最短可见 0.16s、按下/松手 spring、Reduce Motion 用 opacity `min(dim,0.7)`（旧版同款）；`releaseTask` 未在 onDisappear 取消（无害）；未发现状态机死锁。
- 行亮带：18% alpha、52%→100% 0.16s、停到 0.18s、0.17s 淡出、动作 0.30s；与旧版数值一致；**颜色是 `Color.primary`/`Palette.primaryText`**，不是朱砂（见 §2.6）。

### 2.9 其它运行时推演（已排除/低风险）

- `SongRow` 永远给封面后，无 `coverURL` 的演示行显示纸面+音符占位（`RemoteImage` 默认），不崩；`DiscoverListScaffold` 骨架 44 vs 真行 52 已知（计划 §6）。
- `TuningPanel` 变更实时性与 `@Observable` 推演可行；校验范围未做（手改 JSON 可越界，Slider 只影响调参体验，不崩数据）。
- `SplashView` 的 `start`/`skipStart`/`finished` 双触发守卫、Reduce Motion 分支、hold 分支均合理；`onTap` 在 reduceMotion 直接 finish（无淡出）可接受。
- `LaunchScreen` 纯纸底无图、固定浅色：IPA 包内 NIB 实测只有 `LaunchPaper 0.98/0.973/0.953` 无图片；与 `Palette.splashPaper` 同色；**但颜色有 4 份手工副本**（`AppearancePolicies`、`LaunchPaper.colorset`、`LaunchScreen.storyboard`、`Palette.splashPaper`），G30/G32 只校其中部分；建议 `Palette.splashPaper` 从 `AppearanceTheme.light.background` 派生，避免下次改色漂移（低）。

---

## 3 Top 风险（按严重度；file:line + 推演依据 + 最小修法）

### 3.1【高】行点击 0.30s 延迟无条件套到所有行动作，编辑选中/重试变慢，且两条编辑用例存在竞态

- 依据：`RowButton.swift:103-107` 任何 `action()` 都 `Task.sleep(0.30s)`；注释第 6 行“连点只执行最后一次”只在**同一行实例**内取消，跨行不取消（旧版 `RowTap.afterHighlight` 是全局单个 pending，且只包 play/open）。`DownloadsScreen.swift:282-285` 编辑态点行只是 `model.toggleSelection`；`DownloadsScreen.swift:287-296` 失败/缺文件点行是重试/重下；这些都不是“点歌/开页”。
- 用例竞态：`DownloadsUITests.swift:126-134` 点两行后**立刻**点 `downloads.deleteSelected`（编辑栏一出现就存在，未选中时 disabled）；`ImportMetadataUITests.swift:91-102` 点两行后**立刻**开 `downloads.more`，而 `downloads.writebackSelected` 只在 `selection` 非空时生成。若 XCUITest `tap()` 在 0.30s Task 完成前返回（尤其第二行），就会点 disabled 按钮 / 菜单项不存在 → 红。若 tap 等动画（亮带 0.33s）结束则可能刚好躲过——**属高概率脆弱点，不是必然**，run85 结果可验证。
- 最小修：给 `JZRowButton` 加 `delaysAction: Bool`（默认 true 仅用于 play/open），`DownloadsScreen.tap` 在编辑/重试/缺文件分支传 false（或把延迟下沉到 `onSelect`/`onPlay` 调用点）；测试侧补“等待 `selectedCount` 变成 2 / `deleteSelected.isEnabled`”更稳（不改业务断言）。

### 3.2【高】调参包与审查代码不同源 + `TuningUITests`/正式包切换未闭环

- 依据：IPA = `0fb8ecfe`；当前产品 = `8ef4af87`（`3682208e` 只加工具/闸/文档）。差异：`RootShellView.swift:108-112` 显式 `.uiTuning(tuningStore)`（0fb8ecfe 无）、`PlayerScreen.swift:80-82` 的 `allowsHitTesting` 位置（0fb8ecfe 为 `root` 外置，overlay 仍可点，推演等价）。
- 推演：run85 调参**大概率可用**（iOS 17 环境继承 + 同一 cover 一直依赖 `remoteImageLoader`），但**无实测**；若环境不继承，`player.tuning` 不出现，`TuningUITests.swift:21-22` 直接红，调参功能对老板等于没有。
- `TuningUITests` 还有两个独立红点：(a) `tuning.panel` 容器标识未加 `.accessibilityElement(children: .contain)`（`PlayerTuningOverlay.swift:147` vs `TuningUITests.swift:24,56,65,76`）；(b) 正式包移除 `JZ_UI_TUNING` 后测试仍会跑且必红（`TuningUITests.swift:21-22`；G31 不覆盖 UITests）。
- 最小修：① 用 HEAD 重打并重跑（首选），或先确认 run85 `TuningUITests` 绿再作为 pre-hardening 包发；② 给 `tuning.panel` 加 container accessibility 或改断言 `tuning.title`；③ 正式包前给 `TuningUITests` 加 skip/排除，或加 `#if` 门。

### 3.3【高】P7/P12“双击歌词/黑底回封面”未实现，但 FR-TRACE 已标“已落码”

- 依据：`LyricsPane.swift:63-64` 只在 `metaRow`（歌名/meta/偏移文本行）有 count:2；`LyricsList.swift`（歌词区/ScrollView）与 `PlayerScreen.swift`（整页/黑底）均无 count:2；`PlayerScreen` 在歌词态还关闭了 dismiss 手势。`FR-TRACE.md:586`（P7 落点“LyricsPane 双击回封面”+状态“已落码”）、`FR-TRACE.md:591`（P12“已落：双击歌词”）与代码不符。
- 影响：老板若按 P7/旧版肌肉记忆双击歌词区/黑底，无反应；独立裁判会判虚报；指南未写这一点，老板可能当 bug 报。
- 最小修：在歌词内容区/黑底加双击回封面（仅空白区或与行 Button 协调，避免单击点行 seek 被延迟）；若阶段 1 不做，必须把 FR-TRACE P7/P12 改成“阶段 1 仅封面双击 + 顶栏封面/快捷歌词；双击歌词/黑底留阶段 2”，并在测试指南说明。

### 3.4【中高】触觉只接了 6/11 种；C5/指南“刷新等有触觉”不实

- 依据：`Haptics.swift:17-27`；全仓调用点只有 13 处，`refresh/listeningStart/success/warning/error` 零调用；旧版对应刷新、识曲 4 拍、助眠、下载开始。`FR-TRACE.md:587` 承认阶段 2，但 `v3-UI-test-guide.md:15` 写“刷新等有轻触觉”，C5 写“刷新/识曲/下载开始”。
- 影响：老板测识曲/助眠/下拉刷新时“没手感”，与“11 种触觉全按旧版”预期不符；测试包卖点打折。
- 最小修：本包至少接 `Haptics.refresh()`（发现/榜单 refreshable 入口，2 处）、下载开始/成功 1 处；识曲/助眠可留阶段 2 但**改指南/C5 口径**，不要写已接；`Haptics.prepare()` 在 App/根启动也调一次。

### 3.5【中】Reduce Motion 未覆盖播放页/歌词转场/快捷心跳等

- 依据：`PlayerScreen.swift:162-177,194-197`；`QuickActionsRow.swift:129-140`；`FavoriteButton.swift:35-36`；`ControlPane.swift:54-65,127-136`。确定的未 gate `withAnimation(panelSwap)` 与回弹 spring；symbolEffect 是否被系统自动降级不确定。FR-TRACE NFR-UI-004 已诚实写“Player panelSwap/下滑回弹/快捷心跳未 gate”，但 P8/U18 第 600 行又写“收藏已 gate”，两处口径打架。
- 影响：开启“减弱动效”后封面↔歌词仍弹簧、收藏/快捷仍弹；NFR-UI-004 不能过。
- 最小修：PlayerScreen/Lyrics 用 `@Environment(\.accessibilityReduceMotion)`：换面板改 `.easeOut(0.15)`/无动画，回弹改无动画或短淡；QuickActions/Favorite/Control 的 `.symbolEffect` 用 `reduceMotion ? nil/不应用` 或确认系统自动降级后补文档；统一 FR-TRACE 口径。

### 3.6【中】下载角标 `activeCount` 漏掉 resolving/awaitingConfirmation/verifying

- 依据：`DownloadModel.swift:277-280` 只数 queued/downloading；`Download.swift:41-50` 的 `isActive` 与 `DownloadGroup.group(for:)` 把 5 态都归 active；下载页“进行中”组也含这 5 态。实例：选低档触发 `.awaitingConfirmation` 或校验中 → 下载页显示进行中，底栏无角标/少 1。
- 影响：FR-APP-007/C4 的“下载进行中角标”在等待确认/校验阶段失真；两套 active 口径违反单一源。
- 最小修：`activeCount = items.filter { $0.status.isActive }.count`（或复用分组），补 `DownloadModel` 单测 + 一条角标 UI 用例。

### 3.7【中】冷启动深链 `/player` 可能在开屏之上打开；开屏路由门缺位

- 依据：`AppIntentRouter.swift:97-100,138-147` 只等 `LaunchGate`（启动任务）；`JZMusicApp.swift:90` 早于开屏结束 mark ready；`RootShellView.swift:128-135,156-165` 的 `runSystemRouting` 不等开屏；`AppIntentRouter.route(.player)` 调 `player.openPlayer()` → fullScreenCover。旧版 `ios/JZMusicHelper/JZMusicHelperApp.swift:47-52` 有 `LaunchGate.waitForSplash()`。release 冷启动经 Widget/深链进 `/player` 时，用户可能看不到完整开屏，或全屏页盖在 Splash 上。
- 影响：破坏“冷启动一次开屏”体验；现有 `SystemSurfaceUITests` 都带 `JZ_SKIP_SPLASH=1`，测不到。
- 最小修：让冷启动路由（Intent/深链）等 `showSplash == false`，或 `LaunchGate` 增加 splash 阶段；补一条 Release/Debug 都可用的 `jzmusic://player` 冷启动用例（不 skip splash 时先断言 splash 再断言 player）。

### 3.8【中】调参默认值/文档/单测三处数值漂移（歌手 18 vs 20；进度 3pt vs 2pt；封面 337 vs 287）

- 歌手：`VisualPolicies.swift:147` 18；`VisualPoliciesTests.swift:54` 钉 18；P5/U40/FR-TRACE 第 603 行写“歌手 20”；旧版 `FontRole.playerArtist = .title3`（20pt）。
- 进度：`VisualPolicies.swift:159` 3；`VisualPoliciesTests.swift:56` 钉 3；C7/指南/FR-TRACE 写 2pt；旧版代码 4pt（`NowPlayingView.swift:980-991`）。
- 封面：C7 写“393×852≈337”；代码上限 290、实际约 287；计划 §6 已解释取 290 的偏差，但 C7 未改，指南写 287。
- 影响：老板按“旧版实际/拍板值”验收时对不上；调参虽可改，默认即验收基准；单测把漂移说成“旧版实际”，后续会被当基线。
- 最小修：先定唯一口径（建议按旧版实际+拍板：歌手 20；进度按拍板 2pt 或旧版 4pt 二选一，别留 3；封面在 C7 写“≈287，上限 290，偏差见 §6”），同步改 `VisualPolicies`、`VisualPoliciesTests`、FR-TRACE/C7/指南。

### 3.9【中】按压覆盖不全 + 根 `.buttonStyle` 的残留风险

- 依据：`RootShellView.swift:96-97` 根 `.jzPress`；112 处 `.plain` 覆盖（FR-TRACE 652 行承认）；`jzPressSubtle` 未用；`DownloadRow.swift:186-207` 左滑按钮未显式 style。旧版 `RootTabView.swift:69` 同样根 `.press`，所以根思路有先例、不是越界；但“按钮都有按压”不实。swipe action 若继承自绘 style，可能丢系统红底/导致观感异常（未实测）。
- 最小修：本包先把关键 header（收藏/下载/搜索）和左滑按钮显式 `.jzPress`/`.plain` 定住；阶段 2 按 U13 逐屏替换；真机必看左滑/确认弹层；指南改“核心按钮已有按压，其余阶段 2”。

### 3.10【中】证据/文档口径超前或互斥

- `FR-TRACE.md:586,591` 双击歌词/黑底已落码（实际未做）；`v3-UI-test-guide.md:15` 刷新触觉、按钮全按压；`v3-UI-test-guide.md:75` 长按收藏行出下载菜单/下载行长按编辑也**无用例**（只能真机验）；`v3-UI-phase2-plan.md:3` 写“阶段 1 测试包已交付”（run85 UI 仍在跑、裁判未出）；`v3-UI-plan.md:3` 仍写“测试包构建中”；S1 索引“静态闸 25”是 run85 时点（当前 28，G30–G32 为 3682208e 后加，run85 没跑过它们）。**并发修正**：FR-TRACE 在 16:53 已补记 G30–G32 已落码、run85 为 25 闸、触觉缺口（第 7 条）——这部分不再算缺口；但 `v3-UI-phase2-plan.md:52-54` 仍把 G30–G32 列在“建议”而未标已落码，需同步；S1 索引仍宜注明“25 闸是 run85 时点”。
- 最小修：以 run85 结果回填后统一：区分“run85 时点（25 闸）”与“当前 HEAD（28 闸）”；phase2 改“待 run85 绿+交付”并同步 G30–G32 已落码；P7/P12 修正；指南与 C5 同步触觉/按压口径；G30–G32 的本地运行记录保留，CI 重跑排到阶段 2。
- `tools/dev/device_system_evidence.py:223,1387,1506`、`tools/dev/scenarios/mtc/M8_SYS_ABOUT.json:53`、`M5_SET_A.json:55` 仍钉 `2.5.0 (1)`；M8-S1 人工段要并入新包重跑前必须改，否则脚本自红（非产品问题）。

### 3.11【低】无障碍/调参小缺口

- `SongRow` 平台胶囊 `accessibilityHidden(true)` 且行 label 只有“歌名 歌手”（`SongRow.swift:183-195,206-214`），未含 NFR-UI-001 要求的平台/时长；阶段 2 全量 VO 走查前至少知道。
- `QuickActionsRow` 已收藏 label 是“已收藏”（`QuickActionsRow.swift:59`），旧版是“取消收藏”（`ios/.../NowPlayingView.swift:875`）；对 VoiceOver 来说“已收藏”不表达可取消动作；现有 `FavoritesUITests.swift:22` 等已钉“已收藏”，若改需同步测试（建议阶段 2）。
- `TuningPanel` 导出 JSON 重绘时重复编码（perf 小）；`DownloadRow` 不随 `rowArtworkSide/Radius` 调参；`ChromeTuningPreview` 固定 226 极端值可能裁剪——均不阻塞，调参后落码时处理。
- `Splash` 纸色 4 份手工副本（低；建议派生）。

---

## 4 UI 用例兼容性（静态推演；不改测试，只诊断）

统计确认 **118 条**（Discover 37 / Sleep 12 / Recognize 12 / Settings 11 / Downloads 8 / Heartbeat 8 / SystemSurface 8 / Favorites 5 / ImportMetadata 5 / Player 5 / SearchFocus 3 / Splash 2 / JZMusicHelper 1 / Tuning 1）。所有非 Splash 套件均带 `JZ_SKIP_SPLASH=1`（逐文件核过；Heartbeat 的重启用 `RESET=0` 时仍保留 SKIP；Sleep 的重启数组已带 SKIP）。

| 套件 | 高风险用例 | 原因（file:line） | 判断 |
|---|---|---|---|
| Downloads | `testEditModeMultiDeleteNeedsConfirm` | 两行 tap 后立刻点 `deleteSelected`；行动作 0.30s 后才 toggle；按钮在未选中时 disabled（`DownloadsUITests.swift:126-134`，`RowButton.swift:103-107`，`DownloadsScreen.swift:282-285`） | **最可能红/最脆**；取决于 XCUITest tap 是否等亮带动画结束 |
| ImportMetadata | `testBatchWritebackEntryOpensSheetAndShowsReport` | 两行 tap 后立刻开菜单；`writebackSelected` 只在 selection 非空时出现（`ImportMetadataUITests.swift:91-102`，`DownloadsScreen.swift:162-175`） | 同上，可能红（若第二行选中未落地） |
| Tuning | 唯一用例 | `tuning.panel` 容器标识（`PlayerTuningOverlay.swift:147`）；run85 无显式 `.uiTuning` 透传；Slider 可见性（`TuningUITests.swift:24,41-48,56,65,76`） | **高关注**；run85 这条结果直接决定调参可用性 |
| Player | `testLyricsLineSeekAndBackToCurrent` / `testOffsetButtonsChangeOffset` / `testFontSizeSyncsBetweenSettingsAndPlayer` | 三处都依赖 `enterLyrics()` 的 `cover.doubleTap()`（`PlayerUITests.swift:332-338`）触发 count:2；若 XCUITest 对非 Button 元素双击不触发则三条一起红 | 中；run85 可验证 |
| Splash | 两条 | `splash.root` 有 `.accessibilityElement(children:.ignore)`，应能找到；HOLD 1.5s 后仍存在；SKIP 直进（`SplashUITests.swift:27-55`） | 预计绿；未覆盖自然退场/Reduce Motion/回前台 |
| Heartbeat | 模式/禁用断言 | `player.mode` label 已改成“播放模式：X”；`prev/next` 按 `hasPrevious/hasNext` 禁用（`ControlPane.swift:68,83,97`，`PlayerModel.swift:102-116`）；`HeartbeatStrip` 理由 lineLimit 1 可能视觉截断但 AX label 应仍完整 | 预计绿；理由条变一行需真机看 |
| Favorites | 5 条 | 心形在 FavoriteButton 内即时动作（无 0.30s）；行 label 仍是“title artist”；`favorites.row` 仍在 Button 上 | 预计绿 |
| Discover | 37 条（尤其固定 `maxSwipes`/`revealAndTap`） | 标题 22→34、体 15→17、行 44→72、平台胶囊/封面都在；home 行/队列 label 未变（B 站行是自定义行），但详情页更高、滚动预算未增；`search.result.row` label 仍含歌名 | 大面可能绿，个别固定滑动次数用例可能红/超时 |
| Settings | 11 条 | 版本断言已更新 2.5.1 (2)；标题/字号变大，`reveal` 多滑；无逻辑改动 | 预计绿；滚动预算需看 run85 |
| Sleep / Recognize / SystemSurface / SearchFocus / JZMusicHelper | — | 仅受全局字号/标题/TabBar 高度/行高影响；SystemSurface 的 `screen.*` 仍是 Text；Recognize 双击封面不涉及；JZMusicHelper 五 Tab 仍是 `screen.*` staticText | 预计绿；布局敏感项看 run85 |

**结论**：`Downloads`/`ImportMetadata` 的编辑选中竞态、`Tuning`、`Player` 双击是四个最需要先看 run85 日志的点；`Discover`/`Settings`/`Sleep`/`Recognize` 若红，优先怀疑滚动预算/高度变化，不是业务断言。

---

## 5 已验证（只列我实际跑/读到的）

- `git diff 09ae8149..8ef4af87 --stat`：120 文件；JZCoreKit 改动仅允许的 4 源文件+3 测试；`ios/`、JZDomain/Adapters/Platform/Audio 无改动。
- 本地 `python tools/gates/run_all.py`：**28 闸 + 28 考试全绿（56 项，125.1s）**；`python tools/ios/check_pbxproj_v3.py`：通过（132 对象 / 3 target）。
- IPA（`evidence/v3-UI-S1/ipa/JZ-Music-v2.5.1-0fb8ecf-r85-ios-unsigned.ipa`，5,781,998 B，sha256 `d61b4993…b552`）解包核验：版本 2.5.1 (2)、`UILaunchStoryboardName(+~ipad)=LaunchScreen`、无 `UILaunchScreen`、`LaunchScreen.storyboardc` 在包内、`AppIcon60x60@2x`/iPad 图标在包内、二进制含 `ui-tuning.json`/`UI 调参`/`双击封面看歌词`。
- 编译后的 LaunchScreen NIB 只有 `LaunchPaper 0.98/0.973/0.953`，无 imageView（纯色纸底）。
- `AppIcon.png`：1024×1024 RGB、无 alpha；sha256 与旧版 `ios/JZMusicHelper/Assets.xcassets/AppIcon.appiconset/AppIcon.png` 完全一致（纸底黑耳机）。
- UI 用例数：118（14 个文件；`SplashUITests` 2、`TuningUITests` 1 已加入 pbxproj 与目标）。
- run85 CI：gates/logic/ipa success；**simulator 仍 in_progress（16:52 查询）**——本审查没有 118 条 UI 的实测结果，也没有真机证据。

---

## 6 未验/局限与证据、文档缺口

**未验（必须如实写）**：桌面图标观感、冷启动 0–2s 逐帧/跳过/Reduce Motion/回前台、触觉/按压缩放/亮带/0.30s 手感、Tab 胶囊/角标、Mini 4 键、双击封面/下滑/拖动、歌词逐字/4s 回位、调参面板真实手势/落盘/重开/导出/UI 刷新、浅/暗观感、新旧并排截图/录屏、`ui-tuning.json` USB 拉取。事实：本机无 Xcode/手机；这些只能真机测（S1 索引已如实列）。

**文档/证据（在 16:52 快照）**

- 已有改进（应肯定）：`docs/ios/IOS-UI-DESIGN.md` 顶部已标旧稿作废；需求 D-10/D-12、FR-APP-001/002/003/005/006/007/009、FR-SRCH-009/013、FR-LYR-004/011、FR-FAV-002、NFR-UI-001~006 已回填并区分“已落码/未验”；`FR-TRACE.md` 增设 UI 对齐片表与 6 门；`v3-UI-phase2-plan.md`、`judge-request.md`、G30–G32、`ui_tuning_diff.py` 已加入；S1 索引已补“截图覆盖缺口”。这些大多在 `8ef4af87` 之后（`4e3b93cf`/`3682208e` 及工作区未提交文档），提交/证据需归到对应 commit。
- 仍需改（详见 §3.3/§3.10）：P7/P12 双击歌词虚报；P8/U18 “收藏已 gate”与 NFR-UI-004 冲突；C5/指南“刷新触觉/按钮全按压”过宽；歌手 20/进度 2pt/封面 337 与代码/测试不一致；`phase2-plan` 仍把 G30–G32 列在“建议”且第 3 行“阶段 1 测试包已交付”与 run85 未完成/裁判未出冲突；`v3-UI-plan.md` 状态行仍“构建中”；S1 索引 25 闸需注明是 run85 时点（FR-TRACE 已注明，S1 索引/phase2 未同步）；P8 第 587 行“11 种触觉”应写“定义 11 种、阶段 1 接 6 种”。
- 阶段 2 正式包前必须补：`TuningUITests` 在移除 `JZ_UI_TUNING` 后的 skip/排除（否则 F2“UI 0 失败”过不了）；`device_system_evidence.py`/`M5_SET_A.json`/`M8_SYS_ABOUT.json` 的 2.5.0 版本号更新；M8-S1 人工段旧证据标注作废并整批重跑；`G30–G32` 进 CI（当前只在本地/新 commit，run85 未跑）；6 道 UI 门最终走查；AX5/VoiceOver/Reduce Motion 全量走查。
- 交付定位：当前证据只够支撑“**测试包/调参包（WIP）**”，不够“最终验收/裁判 PASS”；S1 索引自己也写“不是最终验收”。裁判请求（`judge-request.md`）在 run85 结果回来后再判更稳。

**阶段 2 前后文档顺序建议**：先回填 run85 真实 UI 结果与截图（`simulator/`）→ 修 P7/P12/数值/口径 → 重打/回归 → 调参落码去 define + TuningUITests 门 + G31 正式态 → 阶段 2 逐屏；FR-TRACE/NFR-UI/需求/旧稿标注主体已在本次并发更新中补上，剩下的是把上述虚报/时序/数字对齐。

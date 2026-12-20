# v3-UI 对齐片 · 阶段 1 施工计划（老板已拍板 P1–P14 全按推荐）

> 状态（2026-12-20 16:20）：**阶段 1 代码已落 + 测试包构建中**（测试包 v2.5.1 build 2；CI run 85）——基础令牌 + 图标/启动屏/开屏 + TabBar/MiniPlayer + 按压/亮带/触觉 + 播放页（封面/歌词）+ 搜索·收藏·下载行补封面 + 测试包「UI 调参」；出测试包给老板真机测试/调参。
> 首轮 CI（run 84）抓到的两处编译错已修：`Typography.subheadline`→`subtitle`；`UIFont.TextStyle.caption`→`caption1`（UIKit 无 `.caption`，只有 `.caption1/.caption2`）。
> 依据：老板 12-20 15:30 回复：`P1–P14 全部按推荐`、`16 条非 A 默认接受`、`同意开工`、目标确认（保留 v3 现有功能与 5 Tab，只把观感/动效/手感/交互对齐旧版）。
> 清单与依据：[`v3-UI-ALIGN-INVENTORY.md`](v3-UI-ALIGN-INVENTORY.md)（P1–P14 / U01–U71）；调研附件 [`ui-align-research/`](ui-align-research/)。
> 调参三项按上一条推荐执行：**App 内调参模式**；第一版 = 播放页封面 + 歌词 + 全局（底栏/迷你条/列表行）；**USB 直连拉 `Documents/ui-tuning.json`**（兜底：分享/复制导出）。
> 阶段 2（待阶段 1 老板调参定稿后）：发现/详情、搜索、收藏、下载/本地库、识曲、助眠、设置/关于/弹窗的逐屏视觉；P6 点行自动开播放页、P12 其余交互、Tab 保活；全量回归/证据/最终包；之后 iPad（M8-S2）→ M9。**阶段 2 草案见 [`v3-UI-phase2-plan.md`](v3-UI-phase2-plan.md)（逐屏范围/判据/新闸/顺序/风险，2026-12-20 16:40）。**

---

## 0 三张单子（改动边界）

### 允许改（仅这些）
- **JZCoreKit**：`Policies/AppearancePolicies.swift`（浅色回到纸墨朱砂）；新增 `Policies/VisualPolicies.swift`（按压/动效/调参数据）、`Policies/SplashTimeline.swift`（三拍时间轴）；对应测试 `AppearanceThemeTests`、`VisualPoliciesTests`、`SplashTimelineTests`。
- **JZUI**：`DesignTokens`（语义字号/尺寸/圆角/色板）、`ButtonStyles`（`.jzPress`/`.jzPressSubtle`）、新增 `Haptics`、`TuningFont`、`RowButton`（行亮带+0.30s）、`TuningStore`（调参状态/端口）；`JZTabBar` 重做。
- **JZFeatures（仅展示层）**：`Player/*`（播放页/歌词/控制/进度/弹层/调参入口）、`Shell/RootShellView`（tint/底栏徽标/开屏宿主/底色）、`Shell/AppTab`（图标表）、`Library/SongRow|FavoriteButton|FavoritesScreen|RecentPlaysScreen`（封面/行高/按压/亮带）、`Search/SearchResultRow`（封面/行高）、`Download/DownloadRow`（封面/状态点/行高）、页面大标题（发现/收藏/下载/识曲/设置/关于/最近播放）用 `Typography.pageTitle`。
- **App**：`JZMusicApp`/`AppContainer`（注入调参存储/开屏）、`App/UITuningFilePersistence.swift`（FileManager 只在 App 层）、`App/Resources/*`（AppIcon、LaunchScreen、AccentColor、Launch 资产）、`Info.plist`、`Version.xcconfig`（2.5.1 / build 2）、`project.pbxproj`（仅新增 storyboard 资源）。
- **Package.swift**：仅在测试包阶段给 `JZUI`/`JZFeatures` 加 `.define("JZ_UI_TUNING")`；**正式包前移除**。正式包口径（按裁判 R7 校正）：调参入口/面板不编译；`TuningStore` 的 `scheduleSave`/`saveNow`/`loadIfNeeded` 被 `#if` 排除（运行时不读不写 `ui-tuning.json`）；`UITuningFilePersistence` 仍编译但无 I/O 副作用（`ui-tuning.json` 字面量可能仍在包内，不以字符串不存在验收）；正式包实际构建 + `TuningUITests` 正式分支在阶段 2/正式包前实测。
- **测试/文档/证据**：`ios-v3/UITests/*`（只改 UI 预期：开屏跳过 env、双击封面、新增用例）、`tools/dev/test_baseline.txt`、`docs/dev/*`、`evidence/v3-UI-S1/*`。

### 不许动
- 底层逻辑：搜索/取流/播放队列/下载/本地库/迁移/存储/系统路由/鉴权等（`JZCoreKit` 除上述 3 个 UI 政策文件与测试外；`JZDomain`/`JZMusicAdapters`/`JZPlatform`/`JZAudio` 不改）。
- 旧版 `ios/`（冻结，只读参考）。
- 既有数据格式、设置键、无障碍标识符（除经批准的 UI 行为变化：双击封面、播放页布局、行补封面）。
- 既有错误文案（M8 审计版；只改视觉样式）。
- iPad 布局（M8-S2）。

### 影响面（共享组件）
- `Typography.body/caption/subtitle/sectionTitle` 全 App 生效（15→17 / 12→13 / 13→15 / 18→20）→ 全部页面排版会略变大；**必须跑全量 UI 测试 + 真机主流程**。
- `Palette` 浅色变朱砂 + `AccentColor` 明暗两值 + 根 `.tint` → 所有页面/系统控件主色变化；设置页危险色需同步改红（阶段 2 统一，阶段 1 先保证不清空红=朱砂误导：见 C5 注）。
- `JZTabBar`/`MiniPlayerBar`/`SongRow`/`FavoriteButton`/`Player*` → 所有 Tab/列表/播放流程。
- 开屏覆盖层 → 冷启动所有用例（加 `JZ_SKIP_SPLASH=1` 测试缝；单独用例验开屏）；旧 M8-S1 人工证据因 UI 变化作废，并入新包整批重跑（不单独补旧包）。

---

## 1 阶段 1 判据（先写后做；C = criteria）

> 验证方式：`G`=WSL `verify.sh`（闸+逻辑）/ `CI`=GitHub Actions 四 job / `UI`=模拟器 UI 用例 / `DEV`=USB 真机 + 截图/录屏（老板测试可用）。

| # | 判据 | 通过标准 | 验证 |
|---|---|---|---|
| **C1 浅色主题** | 浅色令牌 = 纸 `#FAF8F3` / 浮纸 `#FFFDF8` / 朱砂 `#B03A2E` / 墨 `#2E2A24` / 弱字 `#746C60`；暗色不变；对比度达标 | `AppearanceThemeTests` 绿（含新增“不是青绿”断言）；`AccentColor` 素材有 light+dark 两值；根层 `.tint(Palette.accent)` | G / CI |
| **C2 图标 + 启动屏** | `AppIcon.appiconset` 有 1024 无 alpha PNG（旧版耳机）；`LaunchScreen.storyboard` 纸底（无图、固定浅色）；`Info.plist` 用 `UILaunchStoryboardName` 且无空 `UILaunchScreen`；pbxproj 登记 storyboard | 静态检查 + CI 包内 `Assets.car`/资源存在；真机桌面图标=耳机、冷启动无纯黑/白闪（DEV 录屏） | G / CI / DEV |
| **C3 开屏** | 三拍动画（`SplashTimeline.total=1.50s` + 起拍 0.08s；落笔→戴罩→出声→圆孔揭开）；固定浅色；点即跳过；冷启动一次、回前台不重播；Reduce Motion 0.65s 静态；开屏期间首页不可点/不可读（不可点：`allowsHitTesting(false)`，`SplashUITests` 验 `isHittable==false`；不可读：`accessibilityHidden`+整树 AX 折叠，**XCUITest 对 SwiftUI 隐藏树不敏感 → 真机 VoiceOver 待验**） | `SplashTimelineTests` 绿；`SplashUITests`（3 条：HOLD+点击、冷启动 `/player` 深链等开屏、SKIP 直进）；`JZ_SKIP_SPLASH=1` 时 UI 测试直接进首页；DEV 录屏 0–2s 逐帧无黑/白闪 | G / CI / DEV |
| **C4 TabBar** | 58pt 纸底+顶线、底部安全区铺纸底；选中朱砂 10% 胶囊滑动、仅选中出文字、图标换实心+bounce；下载进行中角标；`Haptics.tabChanged()`；`isSelected` + 完整标签；`tab.<id>` 标识保留；Reduce Motion 不滑动 | `JZTabBar` 代码自检 + UI 测试五 Tab 可点；DEV 截图（浅/深）与切 Tab 录屏 | CI / UI / DEV |
| **C5 按压/亮带/触觉** | `.jzPress`：scale 0.95/dim 0.78/最短 0.16s（Tab 0.93/0.70；卡片 `.jzPressSubtle` 0.985/0.92——定义存在、**当前 0 处使用**，阶段 2 定落点）；`JZRowButton` 行亮带 18% **主文字色**（旧版实例 `Color.primary`；非朱砂；浅色≈墨/深色≈白）52%→100%/0.16s + 0.17s 淡出 + **点歌/开页**动作延后 0.30s（编辑态选中/失败重试/重下立即；`delaysAction`）；**跨行快速连点只留最后一次未落（R5，阶段 2 修）**；触觉：Tab/收藏/播放暂停/切歌/模式/歌词跳句/进度拖动/迷你条（行点击不给；**刷新/识曲/助眠/下载开始等阶段 2 接**）；Reduce Motion 退化（Player 封面↔歌词/下滑回弹/快捷心跳/模式播放键 replace 已 gate） | 代码 + UI 用例（点行后 0.30s 内起播/开页；Tab 选中）；DEV 录屏看亮带；不崩 | G / CI / UI / DEV |
| **C6 MiniPlayer** | 浮卡（纸浮/深色 surface、圆角 12、高 56、左右 8、底部 2pt 进度线）；收藏/上一首/播放/下一首 4 键；按压/触觉；解析中 spinner；进出动画；助眠页隐藏；保留 `player.mini`/`player.mini.toggle`/`player.mini.favorite`/`player.mini.next`，新增 `player.mini.prev` | UI 用例（收藏同步、打开播放页/播放键、助眠隐藏；**上一首/下一首点击、解析中 spinner 无专门用例**）；DEV 截图 | CI / UI / DEV |
| **C7 播放页·封面态** | 深色沉浸（黑底 + 封面模糊 46/0.85 + 三停渐变）；封面按屏宽/安全区高算（393×852≈287；旧版实测≈272、旧公式全屏≈337 系误算；圆角 22、阴影；默认上限 290、调参 220–290）；歌名 28 粗 / 歌手 20 中；双击封面进歌词（提示「双击封面看歌词」+ 快捷「歌词」键）；下滑 ≥56/预测 ≥170 收起；4 快捷（收藏/下载/歌词/音源）+ 事实胶囊 + 模式/队列带文字 + **4pt 白进度带**/12pt 圆点/拖动预览 + 白 64 圆播放键；解析中/失败状态；顶栏「正在播放」；保留现有 `player.*` 标识（`player.favorite/download/showQueue/more/close/title/artist/cover/mode/prev/playpause/next/position/duration/failure`）；`enterLyrics` 改双击/快捷键 | `PlayerUITests` 更新后绿；DEV 截图（浅/深外观下播放页都深色）+ 录屏（双击/下滑/拖动/切歌） | CI / UI / DEV |
| **C8 歌词态** | 居中排版；当前行按字号三档（22/28/34）粗体白（逐字 30fps/140ms 混色）；其他行 17、白 55%（对比度）；行距 3；上下渐隐；顶栏「歌词」+「封面」+⋯；歌名 + 行数·来源·逐字 + 对齐标签；慢一点/归零/快一点（±200ms，夹 ±2000ms，按歌记忆）+「回到当前」+ 字号三档按钮；点行 seek + 触觉；手动浏览 4s 自动回当前；空/加载/失败/重试；保留 `player.lyrics*` 标识与「偏移 0ms」文案 | `PlayerUITests`（偏移/字号/回到当前/点行 seek）绿；DEV 录屏（逐字流动、偏移、自动回位） | CI / UI / DEV |
| **C9 行补封面/行高** | 收藏/最近/搜索/下载行显示封面（52/48）+ 平台胶囊（有平台）+ 行高 72 + 亮带/按压；搜索封面来自既有 `coverURL`（不新增请求）；保留现有行标识与朗读标签 | 相关 UI 用例绿；DEV 截图（收藏/搜索/最近/下载） | CI / UI / DEV |
| **C10 UI 调参（测试包）** | 入口：播放页顶栏「调参」按钮（仅 `JZ_UI_TUNING` 编译）；面板：封面/歌词/全局三模式；**分组滑块/选择器**（封面/歌词/全局三块；无「点页面元素选中」交互——按实现口径登记）；调字体族/字号/字重/位置/间距/尺寸/背景；实时生效（真实播放页 + 全局预览）；保存写 `Documents/ui-tuning.json`（0.35s 自动 + 立即保存）；「导出 JSON」分享（无自动化用例）；「恢复默认」= 三组全清并立即保存（无确认/撤销；R6，阶段 2 改按模式/确认）；正式包：入口/面板不编译、运行时不读不写盘（见 §0 口径）；调参值读自 `VisualTuningValues`，生产默认 = 旧版参数 | 编译通过（`JZ_UI_TUNING`）；UI 用例：入口→调字号→退出重进仍生效（或至少不崩）；DEV：调完拉 `ui-tuning.json` 可读；正式构建（去 define）通过 | CI / UI / DEV |
| **C11 回归** | 逻辑测试 ≥1530 全绿；静态闸全绿（含 G12/G19/G02 等；新增 Haptics/TuningFont 的 UIKit 逃逸只在 JZUI 组件）；旧 `ios/` 无改动；UI 全量 0 failed/0 skipped（现有 115 + 新增开屏/调参用例）；`git diff -- ios-v3/Packages/JZCoreKit/Sources/JZCore` 仅 `AppearancePolicies` + 新 VisualPolicies/SplashTimeline；不碰 Domain/Adapters/Platform/Audio | WSL `verify.sh` 绿；CI 四 job 绿；diff 审查 | G / CI |
| **C12 交付** | 测试包（2.5.1 **build 3**；含调参入口）；给老板：安装方式 + 测试清单 + 调参说明（怎么进/怎么调/怎么导出）；证据：新截图（明/暗 × 播放页/歌词/Tab/列表/开屏）+ 录屏（开屏/按压/Tab/播放页手势/收藏心跳）+ 对照旧版；读取调参 JSON 并落码的流程 | IPA artifact + 真机安装 + 截图/录屏；老板可测试 | CI / DEV |

**不做（阶段 1；登记到阶段 2/后续）**：P6 点行自动开播放页；Tab 保活（U21）；发现/搜索/收藏/下载/识曲/助眠/设置/关于/详情/弹层的逐屏视觉（U25–U71 中未列阶段 1 的项）；搜索定位/隐藏无源；我的歌单/导入歌单；疑似重复；Toast 体系；长按/左滑；iPad。

---

## 2 阶段 1 文件分工（并行 Agent 用；写范围互斥）

| 归属 | 文件 |
|---|---|
| **lead（已做/持续）** | `JZCore/AppearancePolicies` + `VisualPolicies` + `SplashTimeline` + 测试；`JZUI/{DesignTokens,ButtonStyles,Haptics,TuningFont,RowButton,TuningStore}`；`App/UITuningFilePersistence`；`Package.swift` define；调参 UI；测试/CI/出包/证据 |
| **splash agent** | `App/Resources/Assets.xcassets/*`（AppIcon/AccentColor/LaunchPaper/LaunchInk）、`LaunchScreen.storyboard`、`Info.plist`、`project.pbxproj`（storyboard 资源）、`Version.xcconfig`；`JZUI/SplashView.swift` + `SplashMarkPath.swift`；`RootShellView` 的开屏宿主/force light（与 chrome agent 协调，RootShellView 由 chrome agent 主改 → 开屏挂到 `JZMusicApp` 或 `SplashHost` 由 splash agent 提供、lead 接线） |
| **player agent** | `JZFeatures/Player/*`（PlayerScreen/CoverPane/ControlPane/ProgressPane/LyricsPane；新增 PlayerBackdrop/PlayerTopBar/QuickActions 等）；读 `UITuningStore` 调参值；`MoreMenu` 保留既有 sheet 标识与条目（含 `sheet.more.source/download/close`），仅加 detent/样式；不碰 `MiniPlayerBar`（chrome agent） |
| **chrome agent** | `JZUI/JZTabBar`；`JZFeatures/Shell/{RootShellView,AppTab}`；`Player/MiniPlayerBar`；`Library/{SongRow,FavoriteButton,FavoritesScreen,RecentPlaysScreen}`；`Search/{SearchResultRow,SearchScreen?}`（只改行封面/行视觉，不改逻辑）；`Download/{DownloadRow,DownloadHeader}`（封面/行高/状态点）；页面大标题（Discover/Favorites/Downloads/Recognize/Settings/About/Recent）→ `Typography.pageTitle`；`DownloadModel.activeCount`（纯计算投影） |
| **tuner（lead 或后派）** | `JZFeatures/Player/PlayerTuningOverlay.swift`（面板/模式/元素/滑块/导出/恢复）；`PlayerScreen` 接入 1 行 hook；`App/Tuning*` 持久化 |
| **测试（lead）** | `UITests`：`JZ_SKIP_SPLASH=1`（全部测试 setUp）、`enterLyrics()` 改双击、开屏用例、调参用例（可选）、Tab/Mini 新标识用例；`tools/dev/test_baseline.txt` |

---

## 3 调参数据流（阶段 1 落地）

1. `AppContainer` 构造 `FileUITuningPersistence`（Documents/ui-tuning.json，只有 App 层能碰 FileManager）与 `UITuningStore(persistence:appVersion:build:)`，`JZMusicApp` 通过 `.uiTuning(store)` 注入。
2. 所有相关视图用 `@Environment(\.uiTuning) private var tuning` 读 `tuning?.values.player / .lyrics / .chrome`，缺省回落 `VisualTuningValues.default`。
3. 调参面板改 `tuning.values` → 视图实时重绘；`onChange(of: tuning.values)` 调 `scheduleSave()`（0.35s 防抖）；「完成」时 `saveNow()`。
4. 老板调完：我 `py -3.14 tools/dev/device_download_files.py pull Documents/ui-tuning.json .tmp_tune/ui-tuning.json` 读数；或老板「导出 JSON」发我。
5. 落码：`py -3.14 tools/dev/ui_tuning_diff.py <json> --swift` 先出「字段 当前默认→调参值 + 当前默认行」对照；再 `py -3.14 tools/dev/apply_ui_tuning.py <json>`（dry-run）确认 → `--apply` 写回 `JZCore.PlayerVisualTuning/LyricVisualTuning/ChromeVisualTuning` 默认值并同步 `VisualPoliciesTests.testTuningDefaultsMatchOldAppLayout` 的默认值快照（保留 CRLF、只改有差异字段）；跑 `swift test` + `run_all.py`；改 `Package.swift` 移除两处 `JZ_UI_TUNING`（G31 转正式态；`TuningUITests` 自动转无入口断言）；重建正式包；补对照截图。

---

## 4 阶段 2（后续，老板调参定稿后）

- 逐屏视觉：发现（卡片节奏/3 行分页/品牌标）、详情/榜单/歌单/歌手/新歌、搜索（胶囊框/范围胶囊/联想浮层/行徽章/平台胶囊/定位/骨架）、收藏（96 渐变头图/我的收藏/空态/滚动记忆/定位高亮）、下载（96 头图/摘要/歌手胶囊/行/管理入口/弹层形态）、识曲、助眠、设置/关于、弹层统一、空/失败/骨架/Toast、危险色。
- 交互：P6 点行自动开播放页（含 UI 用例更新；Recognize 例外按老板/旧版再核）；Tab 保活；收藏滚动记忆；定位高亮/滑行；下拉刷新/搜索定位；`P12` 余项。
- 文档：FR-TRACE 补 FR-APP-001/002/003/005/006/007/009 + NFR-UI 1–6 行；V1 验收门新增 6 道 UI 门；更新需求（开屏时长、收藏标题、点行开页、歌词当前行）；`IOS-UI-DESIGN.md` 旧稿作废标注；架构「原型已评审」更正；M8-S1 人工段并入新包重跑；旧证据归档。
- iPad（M8-S2）复用同一套令牌；M9。

---

## 5 证据与风险

- **证据目录**：`evidence/v3-UI-S1/`（CI run.json/jobs、IPA、simulator 截图、真机截图/录屏、调参 JSON、对照图、judge 请求）。
- **风险**：
  1. 本机无 Xcode → UI 代码靠 CI 编译；预计 2–4 轮 CI 修编译/测试（先推小步：base → 各组件 → 集成）。
  2. 全局字号变大/行变高可能让个别 UI 用例滚动次数不够 → 更新用例的滑动次数/等待，不改业务断言。
  3. 开屏 + 双击封面 + 播放页大改会影响 `PlayerUITests`/`DiscoverUITests`/`FavoriteUITests`；逐项按新 UX 更新预期。
  4. 「样式与旧版对齐」不等于「像素级复刻」：以旧版实际截图 + 老板调参定稿为准；不出现白闪/黑闪、不截断、不重叠优先级更高。
  5. 调参包与正式包必须分开：正式包前移除 `JZ_UI_TUNING` 并跑静态检查（入口/读写盘不编译）。
- **未验证边界**：真机图标/开屏逐帧/手感（触觉、亮带、Tab 胶囊、双击、下滑）需真机（老板测试或我用 USB 复测）才能写「已验」。
- **独立裁判（`evidence/v3-UI-S1/judge-stage1.md`，build3）**：结论 **有条件可交付**——条件= run86 全量 119/0/0 + 回填日志/截图 + 证明 `TuningUITests` 走调参测试分支（`tuning/{cover,lyrics,chrome}.png`）。处置：R8 文档按 19:20 修订；R3 Heartbeat 10s 已入 `v3/ui-stage2`；**R4 下载行命中区 / R5 跨行连点 / R6 恢复默认 → 阶段 2 修**；R2/R7 正式包分支与隔离口径 → 阶段 2/正式包前实测；R10/R11 清理项入阶段 2；真机项保持未验。

---

## 6 阶段 1 实现落点与偏差（实现时定稿）

- **LaunchScreen 纯纸底（U02 的调整）**：P3-A 选了三拍动画，第一帧是空白纸；若 LaunchScreen 带整只耳机标，会先出现完整耳机再消失重画。故 LaunchScreen = `LaunchPaper` 纯纸底（与 SplashView 首帧同图），旧静态版才带标；开屏期间整窗强制浅色，退场开始时（圆孔揭开/淡出）交还用户外观（暗色用户不会先看到浅色首页再跳深色）。
- **封面边长实测**：旧版截图实测封面约 272pt（`720×1561` 里约 498px 宽）；旧公式在 393×852 安全区高度下 ≈273；v3 当前 `PlayerLayout.coverSide` 同屏 ≈287（更接近旧观感）。`PlayerVisualTuning.coverMaxSide` 默认 290、调参范围 220–290（再大也会被高度公式压回 ~287）。失败/心动条从可用高度扣 76/48（`PlayerLayout.failureReserve/heartbeatReserve`）。
- **调参面板高度**：封面/歌词 340pt（393×852 上歌名/歌手露在面板上方，可边拖边看；快捷/进度/控制行在面板下方，收起预览）；全局 508pt（真实组件预览固定在上方：1 行列表 + 迷你条 + 底栏）。面板挡住时点右上 ▾ 收起看整页，再点底部「继续调参」回来。
- **下载行（2026-12-20 收窄）**：主行 52 + 状态行约 20 = **总高约 72**（对齐旧版约 72–74；原主行 72+状态 20=92 偏高，导致编辑多选/左滑用例里目标行被顶出视野）；只补 48 封面，不加平台胶囊（旧版下载行无平台标）；5 态文件点未做（v3 无对应真值源；保持「文件丢失」文案 + 重新下载）。
- **下载角标**：App 启动任务里 `await downloads.start()`（幂等），冷启动即订阅，底栏角标启动就准。
- **`JZRowButton` 0.30s 延迟（2026-12-20 收窄）**：只对「点歌/开页」延迟——SongRow 全部（收藏/最近/搜索/发现列表）与 DownloadRow 的**已完成行非编辑态**；**编辑态选中、失败重试、重下/进行中行立即执行**（`delaysAction`；旧版 `RowTap` 也只用于播放/开页；否则连点两行选不中、菜单里 `writebackSelected` 不出现）。心形/播放键等兄弟按钮即时。`revealAndTap` 自带 0.4s settle。
- **默认值按旧版实际代码校正（2026-12-20）**：歌手 20pt 中（旧 `FontRole.playerArtist=.title3.medium`；原 18 是误值）；进度轨高 4pt（旧 `progressBar height:4`；原 3 是折中；旧设计稿 2pt 是旧稿值）；封面默认上限 290（实测 287）；`VisualPoliciesTests` 同步钉住。
- **下载角标口径**：`DownloadModel.activeCount = items.filter { $0.status.isActive }.count`（与「进行中」分组/`DownloadStatus.isActive` 同一真值源：queued/resolving/awaitingConfirmation/downloading/verifying）；启动 `downloads.start()` 即订阅。
- **冷启动 Intent/深链等开屏**：`launchGate` 改为「启动任务完成 + 开屏结束」两者都满足才放行（`noteLaunchTasksFinished`/`noteSplashFinished`；旧版 `waitForSplash` 同款），冷启动 `jzmusic://player` 不再盖在开屏上；`JZ_SKIP_SPLASH=1` 在启动任务里立即记开屏完成；`SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash` 钉住。
- **P7 双击范围**：阶段 1 = 双击封面进歌词 + 顶栏「封面」/快捷「歌词·封面」/歌词 meta 行双击回封面；**双击歌词区/黑底回封面**阶段 2 补（与点行 seek/滚动冲突要单独处理）；文档（FR-TRACE P7/P12）按此如实写。
- **调参面板**：`tuning.panel` 容器加 `.accessibilityElement(children: .contain)`（XCUITest/VoiceOver 可命中，内部控件仍独立）；`TuningUITests` 走入口→三模式→拖圆角→保存→重开保留→恢复默认；`JZ_TUNING_RESET=1` 仅 DEBUG 首启清脏值。**正式包**（无 `JZ_UI_TUNING`）里该用例自动转为「无调参入口/面板/保存/导出」正向断言（不 skip；见 G31）。
- **发现页骨架封面 44 vs 真行 52**：阶段 2 统一（`DiscoverListMetrics` 不在本片写范围）。
- **`TuningFont` 动态字号**：走 `UIFontMetrics`；底栏/行未受 SwiftUI `.dynamicTypeSize(...xxLarge)` 上限约束；默认字号精确。极端 AX 字号下若溢出，阶段 2 补上限/滚动兜底。

## 7 状态行

- 2026-12-20 15:45：阶段 1 开工。已落：浅色朱砂令牌 + 对比度测试；`VisualPolicies`（按压/动效/调参数据）；`SplashTimeline`（三拍 1.50s）；JZCore 测试 **1530 全绿**（WSL 实测）。
- 2026-12-20 16:20：阶段 1 代码全部落码（splash / player / chrome / tuner）；首轮 CI（run 84）抓到 2 处编译错（`Typography.subheadline`、`UIFont.TextStyle.caption`）已修；run 85（0fb8ecfe）gates/logic 绿，ipa/simulator 构建中；测试包 v2.5.1 build 2 出包后给老板真机测试/调参。
- 2026-12-20 17:18：run 85 gates/logic/ipa 绿、simulator 全量 UI 仍在跑（build 2 已确认有探针暴露的问题，将被 build 3 取代）。**高风险探针 run 1（probe/ui-stage1，35 条）29 过 / 6 败**：下载行总高 92（主行 72+状态行 20）把「稻香/温柔/七里香」顶出视野（编辑多选/左滑 3 条 + 导入编辑 1 条）；开屏 `accessibilityHidden` 对 XCUITest 不可靠（Splash 1 条）；调参面板缺 `.contain` 子节点折叠（Tuning 1 条）。**收口**：下载行总高约 72（主行 52+状态 20）、`JZRowButton` 仅点歌/开页延迟（`delaysAction`）、开屏 AX 折叠、调参面板 `.contain`、`activeCount=isActive`、歌手 20/进度 4pt、ReduceMotion 补齐、冷启动深链等开屏（`SplashUITests` 第 3 条 → UI 119 条）、`TuningUITests` 正式包自动转隔离断言；探针 run 2（`probe/ui-stage1` 0b5d4641）验证中；修正包 **v2.5.1 build 3**（run 86）待 run 85 全量结果后合并推送。独立代码审查 `evidence/v3-UI-S1/review-stage1.md` 已回（可交付但有条件，Top 风险均已收口或如实降级）；需求/FR-TRACE/架构/旧稿回填完成（28 闸+28 考全绿）；`judge-request.md` 已备。

- 2026-12-20 19:20：build3（89759f93/run86）gates/logic(rerun)/ipa 绿、UI 119 条进行中；**独立裁判：有条件可交付（唯一条件 run86 全量 0/0 + 回填 + Tuning 三张截图）**；探针 run4 13/13；R8 文档已修（S1 索引/指南/计划/phase2/FR-TRACE）；R4/R5/R6 列阶段 2；`v3/ui-stage2`（P6）run88 进行中。

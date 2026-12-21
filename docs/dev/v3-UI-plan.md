# v3-UI 对齐片 · 阶段 1 施工计划（老板已拍板 P1–P14 全按推荐）

> 状态（2026-12-21 更新；阶段 1 历程见 §7）：**阶段 1 + 阶段 2 收尾已落码；最终被验 commit `881bdb21` 已推 `v3/m5-library`（含 `e990a095` + 条件收口 `7dfb7caf` + 测试侧收口 `6aeb414c`/`8c115cce`/`881bdb21`；run99 起产品代码未变），run #102（run id 50697816641）四 job 全绿**：gates ✅（28 闸 + 28 考 + pbxproj + 旧线冻结 + 篡改自检）/ logic ✅（1536/0，基线 1536）/ ipa ✅（CI 内 audit 16/16）/ simulator ✅（**136 条 UI / 0 failed / 0 skipped**；5389.0s）。阶段 1 测试包 v2.5.1 build 3（`89759f93`/run86）119 条 UI = 117 过 / 2 败，未单独重跑；**首轮裁判对 run #98 有条件 PASS（`evidence/v3-UI-S2/judge-stage2.md` §0–§6，审计轨迹）；第二轮复审 PASS（§8，2026-12-21；C1–C5 全部闭合、最终包可交付）**；C1/C2/C4/R11 收口 `7dfb7caf` 经 run #102 验证通过；**已交付**——最终包 run #102（`JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`；sha256 `e5c0bbff…`；5,932,234 B）于 2026-12-21 10:10:36 发 IPA 发布群（`file message om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36C979D89FB20D0F79C51CABD3`；群 `oc_7415e1f3f566578d75b858996e5b39e8`）；真机 0 验（保持「未验」）；非阻断残留（U21 同型边缘、R14 `check_ipa_identity` 人工、`SplashUITests` 3 条、`logs` 已 `-f` 入库）见 §6 与 FR-TRACE 诚实缺口 18；证据/进度以 [`evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md`](../../evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md) §1.1 与 [`v3-UI-phase2-plan.md`](v3-UI-phase2-plan.md) §5 10:15 行为准。**「已落码」≠「已验收」；交付口径=判据全过 + 裁判 PASS（真机未验项如实保留）。**
> 首轮 CI（run 84）抓到的两处编译错已修：`Typography.subheadline`→`subtitle`；`UIFont.TextStyle.caption`→`caption1`（UIKit 无 `.caption`，只有 `.caption1/.caption2`）。
> 依据：老板 12-20 15:30 回复：`P1–P14 全部按推荐`、`16 条非 A 默认接受`、`同意开工`、目标确认（保留 v3 现有功能与 5 Tab，只把观感/动效/手感/交互对齐旧版）。
> 清单与依据：[`v3-UI-ALIGN-INVENTORY.md`](v3-UI-ALIGN-INVENTORY.md)（P1–P14 / U01–U71）；调研附件 [`ui-align-research/`](ui-align-research/)。
> 调参三项按上一条推荐执行：**App 内调参模式**；第一版 = 播放页封面 + 歌词 + 全局（底栏/迷你条/列表行）；**USB 直连拉 `Documents/ui-tuning.json`**（兜底：分享/复制导出）。
> 阶段 2：**收尾批已落码并交付；最终被验 `881bdb21` 的 run #102 四绿（136 条 UI / 0 failed / 0 skipped；gates 28+28+pbxproj+旧线冻结+篡改自检 / logic 1536/0 基线 1536 / ipa CI audit 16/16）；第二轮复审 PASS（`judge-stage2.md` §8，2026-12-21；C1–C5 全部闭合、最终包可交付）；已交付（最终包 10:10:36 发 IPA 发布群；`om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36…`）；首轮裁判对 run #98 有条件 PASS（§0–§6，审计轨迹）；C1/C2/C4/R11 收口 `7dfb7caf` 经 run #102 验证通过；真机 0 验**——发现/详情、搜索、收藏、下载/本地库、识曲、助眠、设置/关于/弹窗逐屏视觉（U21/U25/U52/U47/U56–U61/U63/U65–U67/U12/U18、正式包配置 2.5.2(4)）；P6 点行自动开播放页、P12 其余交互、Tab 保活已落；**未做**：**U42 0.34 缓冲段**、U26 榜单 96 品牌标、U28 其余空/骨架、U57、U59 部分（恢复自动/来源/原文件名/绿蓝图例）、U68 其余弹层 detent、U19 其余 Toast 来源、U23 侧栏、U13 剩余 `.plain`（约 78 处）、U14/U15/U16/U34/U37/U33/U58/U44/U69/U70 其余；**U21 同型边缘**（播放诊断页/搜索历史切 Tab 重入仍可能不重读；已知限制、下一包补）；N01–N03/N08（含 iPad）不纳入；**测试覆盖缺口（R8/R9）、截图覆盖缺口（R10）、搜索范围条 AX5 溢出（R3）见 §4 与 FR-TRACE 诚实缺口 13–18**。之后 iPad（M8-S2）→ M9。**阶段 2 计划见 [`v3-UI-phase2-plan.md`](v3-UI-phase2-plan.md)（逐屏范围/判据/新闸/顺序/风险；状态以 §5 10:15 行 + S2 索引 §1.1 为准）。**

---

## 0 三张单子（改动边界）

### 允许改（仅这些）
- **JZCoreKit**：`Policies/AppearancePolicies.swift`（浅色回到纸墨朱砂）；新增 `Policies/VisualPolicies.swift`（按压/动效/调参数据）、`Policies/SplashTimeline.swift`（三拍时间轴）；对应测试 `AppearanceThemeTests`、`VisualPoliciesTests`、`SplashTimelineTests`。
- **JZUI**：`DesignTokens`（语义字号/尺寸/圆角/色板）、`ButtonStyles`（`.jzPress`/`.jzPressSubtle`）、新增 `Haptics`、`TuningFont`、`RowButton`（行亮带+0.30s）、`TuningStore`（调参状态/端口）；`JZTabBar` 重做。
- **JZFeatures（仅展示层）**：`Player/*`（播放页/歌词/控制/进度/弹层/调参入口）、`Shell/RootShellView`（tint/底栏徽标/开屏宿主/底色）、`Shell/AppTab`（图标表）、`Library/SongRow|FavoriteButton|FavoritesScreen|RecentPlaysScreen`（封面/行高/按压/亮带）、`Search/SearchResultRow`（封面/行高）、`Download/DownloadRow`（封面/状态点/行高）、页面大标题（发现/收藏/下载/识曲/设置/关于/最近播放）用 `Typography.pageTitle`。
- **App**：`JZMusicApp`/`AppContainer`（注入调参存储/开屏）、`App/UITuningFilePersistence.swift`（FileManager 只在 App 层）、`App/Resources/*`（AppIcon、LaunchScreen、AccentColor、Launch 资产）、`Info.plist`、`Version.xcconfig`（阶段 1 为 2.5.1 / build 2；**阶段 2 收尾 `e990a095` 已升 2.5.2 / build 4**）、`project.pbxproj`（仅新增 storyboard 资源）。
- **Package.swift**：仅在测试包阶段给 `JZUI`/`JZFeatures` 加 `.define("JZ_UI_TUNING")`；**正式包前移除**（**`e990a095` 已移除两处 define，G31 正式态 0 define**；**run #102 ipa ✅（CI 内 audit 16/16）、`TuningUITests` 正式分支通过**）。正式包口径（按裁判 R7 校正）：调参入口/面板不编译；`TuningStore` 的 `scheduleSave`/`saveNow`/`loadIfNeeded` 被 `#if` 排除（运行时不读不写 `ui-tuning.json`）；`UITuningFilePersistence` 仍编译但无 I/O 副作用（`ui-tuning.json` 字面量可能仍在包内，不以字符串不存在验收）；正式包实际构建 + `TuningUITests` 正式分支在阶段 2/正式包前实测。
- **测试/文档/证据**：`ios-v3/UITests/*`（只改 UI 预期：开屏跳过 env、双击封面、新增用例）、`tools/dev/test_baseline.txt`、`docs/dev/*`、`evidence/v3-UI-S1/*`。

### 不许动
- 底层逻辑：搜索/取流/播放队列/下载/本地库/迁移/存储/系统路由/鉴权等（`JZCoreKit` 除上述 3 个 UI 政策文件与测试外；`JZDomain`/`JZMusicAdapters`/`JZPlatform`/`JZAudio` 不改）。
- 旧版 `ios/`（冻结，只读参考）。
- 既有数据格式、设置键、无障碍标识符（除经批准的 UI 行为变化：双击封面、播放页布局、行补封面）。
- 既有错误文案（M8 审计版；只改视觉样式）。
- iPad 布局（M8-S2）。

### 影响面（共享组件）
- `Typography.body/caption/subtitle/sectionTitle` 全 App 生效（15→17 / 12→13 / 13→15 / 18→20）→ 全部页面排版会略变大；**必须跑全量 UI 测试 + 真机主流程**。
- `Palette` 浅色变朱砂 + `AccentColor` 明暗两值 + 根 `.tint` → 所有页面/系统控件主色变化；设置页危险色需同步改红（阶段 2 已落 `Palette.danger` + `JZDangerButton` + 系统确认；下载删确认等其余删除入口仍未统一；阶段 1 先保证不清空红=朱砂误导：见 C5 注）。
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
| **C5 按压/亮带/触觉** | `.jzPress`：scale 0.95/dim 0.78/最短 0.16s（Tab 0.93/0.70；卡片 `.jzPressSubtle` 0.985/0.92——定义存在、仍 0 处使用，`e990a095` 未新增落点）；`JZRowButton` 行亮带 18% **主文字色**（旧版实例 `Color.primary`；非朱砂；浅色≈墨/深色≈白）52%→100%/0.16s + 0.17s 淡出 + **点歌/开页**动作延后 0.30s（编辑态选中/失败重试/重下立即；`delaysAction`）；**跨行快速连点只留最后一次已落（R5，`JZRowActionGate`；阶段 2 首批）**；触觉：Tab/收藏/播放暂停/切歌/模式/歌词跳句/进度拖动/迷你条（行点击不给；阶段 2 已接识曲四拍/助眠 11 处/下载开始；**刷新仍未接**）；Reduce Motion 退化（Player 封面↔歌词/下滑回弹/快捷心跳/模式播放键 replace 已 gate） | 代码 + UI 用例（点行后 0.30s 内起播/开页；Tab 选中）；DEV 录屏看亮带；不崩 | G / CI / UI / DEV |
| **C6 MiniPlayer** | 浮卡（纸浮/深色 surface、圆角 12、高 56、左右 8、底部 2pt 进度线）；收藏/上一首/播放/下一首 4 键；按压/触觉；解析中 spinner；进出动画；助眠页隐藏；保留 `player.mini`/`player.mini.toggle`/`player.mini.favorite`/`player.mini.next`，新增 `player.mini.prev` | UI 用例（收藏同步、打开播放页/播放键、助眠隐藏；**上一首/下一首点击、解析中 spinner 无专门用例**）；DEV 截图 | CI / UI / DEV |
| **C7 播放页·封面态** | 深色沉浸（黑底 + 封面模糊 46/0.85 + 三停渐变）；封面按屏宽/安全区高算（393×852≈287；旧版实测≈272、旧公式全屏≈337 系误算；圆角 22、阴影；默认上限 290、调参 220–290）；歌名 28 粗 / 歌手 20 中；双击封面进歌词（提示「双击封面看歌词」+ 快捷「歌词」键）；下滑 ≥56/预测 ≥170 收起；4 快捷（收藏/下载/歌词/音源）+ 事实胶囊 + 模式/队列带文字 + **4pt 白进度带**/12pt 圆点/拖动预览 + 白 64 圆播放键；解析中/失败状态；顶栏「正在播放」；保留现有 `player.*` 标识（`player.favorite/download/showQueue/more/close/title/artist/cover/mode/prev/playpause/next/position/duration/failure`）；`enterLyrics` 改双击/快捷键 | `PlayerUITests` 更新后绿；DEV 截图（浅/深外观下播放页都深色）+ 录屏（双击/下滑/拖动/切歌） | CI / UI / DEV |
| **C8 歌词态** | 居中排版；当前行按字号三档（22/28/34）粗体白（逐字 30fps/140ms 混色）；其他行 17、白 55%（对比度）；行距 3；上下渐隐；顶栏「歌词」+「封面」+⋯；歌名 + 行数·来源·逐字 + 对齐标签；慢一点/归零/快一点（±200ms，夹 ±2000ms，按歌记忆）+「回到当前」+ 字号三档按钮；点行 seek + 触觉；手动浏览 4s 自动回当前；空/加载/失败/重试；保留 `player.lyrics*` 标识与「偏移 0ms」文案 | `PlayerUITests`（偏移/字号/回到当前/点行 seek）绿；DEV 录屏（逐字流动、偏移、自动回位） | CI / UI / DEV |
| **C9 行补封面/行高** | 收藏/最近/搜索/下载行显示封面（52/48）+ 平台胶囊（有平台）+ 行高 72 + 亮带/按压；搜索封面来自既有 `coverURL`（不新增请求）；保留现有行标识与朗读标签 | 相关 UI 用例绿；DEV 截图（收藏/搜索/最近/下载） | CI / UI / DEV |
| **C10 UI 调参（测试包）** | 入口：播放页顶栏「调参」按钮（仅 `JZ_UI_TUNING` 编译）；面板：封面/歌词/全局三模式；**分组滑块/选择器**（封面/歌词/全局三块；无「点页面元素选中」交互——按实现口径登记）；调字体族/字号/字重/位置/间距/尺寸/背景；实时生效（真实播放页 + 全局预览）；保存写 `Documents/ui-tuning.json`（0.35s 自动 + 立即保存）；「导出 JSON」分享（无自动化用例）；「恢复默认」= 三组全清并立即保存（无确认/撤销；R6 已在阶段 2 首批改为只重置当前块）；正式包：`e990a095` 已移除 `JZ_UI_TUNING`（G31 正式态 0 define；入口/面板不编译、运行时不读不写盘；**run #102 ipa ✅（CI 内 audit 16/16）、`TuningUITests` 正式分支通过**）；调参值读自 `VisualTuningValues`，生产默认 = 旧版参数 | 编译通过（`JZ_UI_TUNING`）；UI 用例：入口→调字号→退出重进仍生效（或至少不崩）；DEV：调完拉 `ui-tuning.json` 可读；正式构建（去 define）通过 | CI / UI / DEV |
| **C11 回归** | 逻辑测试 ≥1530 全绿；静态闸全绿（含 G12/G19/G02 等；新增 Haptics/TuningFont 的 UIKit 逃逸只在 JZUI 组件）；旧 `ios/` 无改动；UI 全量 0 failed/0 skipped（现有 115 + 新增开屏/调参用例）；`git diff -- ios-v3/Packages/JZCoreKit/Sources/JZCore` 仅 `AppearancePolicies` + 新 VisualPolicies/SplashTimeline；不碰 Domain/Adapters/Platform/Audio | WSL `verify.sh` 绿；CI 四 job 绿；diff 审查 | G / CI |
| **C12 交付** | 测试包（2.5.1 **build 3**；含调参入口）；给老板：安装方式 + 测试清单 + 调参说明（怎么进/怎么调/怎么导出）；证据：新截图（明/暗 × 播放页/歌词/Tab/列表/开屏）+ 录屏（开屏/按压/Tab/播放页手势/收藏心跳）+ 对照旧版；读取调参 JSON 并落码的流程 | IPA artifact + 真机安装 + 截图/录屏；老板可测试 | CI / DEV |

**不做（阶段 1；登记到阶段 2/后续）**：P6 点行自动开播放页；Tab 保活（U21）；发现/搜索/收藏/下载/识曲/助眠/设置/关于/详情/弹层的逐屏视觉（U25–U71 中未列阶段 1 的项）；搜索定位/隐藏无源；我的歌单/导入歌单；疑似重复；Toast 体系；长按/左滑；iPad。（**阶段 2 收尾状态**：P6、Tab 保活 U21、逐屏视觉主体、搜索定位、Toast 体系部分、收藏滚动记忆已落码；**仍未做/不纳入**：隐藏无源 N03、我的歌单/导入歌单 N01、疑似重复 N02、长按/左滑 N04/N05、iPad M8-S2/N08；U42 0.34 缓冲段；U26/U28 余项/U57/U59 部分/U68 其余 detent/U19 其余 Toast/U23/U13 剩余 `.plain` 约 78 处/U14/U15/U16/U34/U37/U33/U58/U44/U69/U70 其余；测试覆盖缺口 R8/R9、截图覆盖缺口 R10。）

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
5. 落码：`py -3.14 tools/dev/ui_tuning_diff.py <json> --swift` 先出「字段 当前默认→调参值 + 当前默认行」对照；再 `py -3.14 tools/dev/apply_ui_tuning.py <json>`（dry-run）确认 → `--apply` 写回 `JZCore.PlayerVisualTuning/LyricVisualTuning/ChromeVisualTuning` 默认值并同步 `VisualPoliciesTests.testTuningDefaultsMatchOldAppLayout` 的默认值快照（保留 CRLF、只改有差异字段）；跑 `swift test` + `run_all.py`；改 `Package.swift` 移除两处 `JZ_UI_TUNING`（G31 转正式态；`TuningUITests` 自动转无入口断言）；重建正式包；补对照截图。（2026-12-20 状态：老板调参 JSON 未到 → 按现存默认值（=旧版实测参数）定稿；`JZ_UI_TUNING` 已由 `e990a095` 移除、`Version.xcconfig` 2.5.2(4)；**正式包已出（run #102 IPA，CI 内 `audit_ipa_v3.py` 16/16）；无 tuning 截图（正式包无调参入口，`TuningUITests` 正式分支通过）**）

---

## 4 阶段 2（收尾批已落码；状态见头注、`v3-UI-phase2-plan.md` §5 04:10 行与 S2 索引）

> 2026-12-21 收尾状态：下列逐屏视觉/交互/文档主体已落码（`e990a095` + 条件收口 `7dfb7caf` + 测试侧收口 `6aeb414c`/`8c115cce`/`881bdb21`）；**最终 run #102 四绿（`881bdb21`；gates 28+28+pbxproj+旧线冻结+篡改自检 / logic 1536/0 基线 1536 / ipa CI audit 16/16 / simulator 136 条 UI 0 failed 0 skipped；5389.0s）**；**首轮裁判对 run #98 有条件 PASS（§0–§6，审计轨迹）；第二轮复审 PASS（§8，2026-12-21；C1–C5 全部闭合、最终包可交付）；已交付（最终包 10:10:36 发 IPA 发布群）**；C1/C2/C4/R11 收口 `7dfb7caf` 经 run #102 验证通过；**未做**：U42 0.34 缓冲段、U26 榜单 96 品牌标、U28 其余空/骨架视觉、U57、U59 部分（恢复自动/来源/原文件名/绿蓝图例）、U68 其余弹层 detent、U19 其余 Toast 来源、U23 侧栏、U13 剩余 `.plain`（约 78 处）、U14/U15/U16/U34/U37/U33/U58/U44/U69/U70 其余、**U21 同型边缘（播放诊断页/搜索历史切 Tab 重入，已知限制、下一包补）**；**测试覆盖缺口 R8/R9、截图覆盖缺口 R10 见「诚实缺口」14/15；非阻断残留见 §6 与诚实缺口 18**；**未验**：真机 0 验（无 USB：触觉/亮带/开屏录屏/AX5 大字/VoiceOver/新旧并排截图/录屏/M8-S1 人工段；**搜索范围条 AX5 溢出**、**音量 sheet 220 小屏/AX5**、真实封面播放页、隐藏 Tab VoiceOver 等 R12 风险）。**验证轨迹**：run98 134/0/0 → run99（`7dfb7caf`）136/2 → `6aeb414c` → run100 logic 1536/1 → `8c115cce` → run101 136/1 → `881bdb21` → **run102 136/0/0**（均测试辅助/同步，产品代码自 run99 未变；r102 二进制与 r99/r101 相同、与 r98/r94 不同）。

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
- **独立裁判（`evidence/v3-UI-S1/judge-stage1.md`，build3）**：结论 **有条件可交付**——条件= run86 全量 119/0/0 + 回填日志/截图 + 证明 `TuningUITests` 走调参测试分支（`tuning/{cover,lyrics,chrome}.png`）。处置：R8 文档已按 19:20 修订；R3 Heartbeat 10s 已入 `v3/ui-stage2`；**R4 下载行命中区 / R5 跨行连点 / R6 恢复默认已落码（阶段 2 首批）**；R11 清理已落；R2/R7 正式包分支与隔离口径：`e990a095` 已移除 `JZ_UI_TUNING`，**run #102 ipa ✅（CI 内 audit 16/16）、`TuningUITests` 正式分支通过**（`ui-tuning.json` 字面量仍在二进制但正式态无 I/O，R7 允许）；R10 其余项按 `v3-UI-phase2-plan.md` §4.7 回填；真机项保持未验；**阶段 2 最终 CI run #102 四绿；首轮裁判对 run #98 有条件 PASS（§0–§6，审计轨迹）；第二轮复审 PASS（`judge-stage2.md` §8，2026-12-21；C1–C5 全部闭合、最终包可交付）；C1/C2/C4/R11 收口 `7dfb7caf` 经 run #102 验证通过；已交付（最终包 10:10:36 发 IPA 发布群）**。

---

## 6 阶段 1 实现落点与偏差（实现时定稿）

- **LaunchScreen 纯纸底（U02 的调整）**：P3-A 选了三拍动画，第一帧是空白纸；若 LaunchScreen 带整只耳机标，会先出现完整耳机再消失重画。故 LaunchScreen = `LaunchPaper` 纯纸底（与 SplashView 首帧同图），旧静态版才带标；开屏期间整窗强制浅色，退场开始时（圆孔揭开/淡出）交还用户外观（暗色用户不会先看到浅色首页再跳深色）。
- **封面边长实测**：旧版截图实测封面约 272pt（`720×1561` 里约 498px 宽）；旧公式在 393×852 安全区高度下 ≈273；v3 当前 `PlayerLayout.coverSide` 同屏 ≈287（更接近旧观感）。`PlayerVisualTuning.coverMaxSide` 默认 290、调参范围 220–290（再大也会被高度公式压回 ~287）。失败/心动条从可用高度扣 76/48（`PlayerLayout.failureReserve/heartbeatReserve`）。
- **调参面板高度**：封面/歌词 340pt（393×852 上歌名/歌手露在面板上方，可边拖边看；快捷/进度/控制行在面板下方，收起预览）；全局 508pt（真实组件预览固定在上方：1 行列表 + 迷你条 + 底栏）。面板挡住时点右上 ▾ 收起看整页，再点底部「继续调参」回来。
- **下载行（2026-12-20 收窄）**：主行 52 + 状态行约 20 = **总高约 72**（对齐旧版约 72–74；原主行 72+状态 20=92 偏高，导致编辑多选/左滑用例里目标行被顶出视野）；只补 48 封面，不加平台胶囊（旧版下载行无平台标）；阶段 2 收尾（`e990a095`）已落 6pt 文件状态点（只读现有 `item.status/fileMissing/fileFacts/container` 真值，不造第二套）；旧版 5 态不硬做；保持「文件丢失」文案 + 重新下载。
- **下载角标**：App 启动任务里 `await downloads.start()`（幂等），冷启动即订阅，底栏角标启动就准。
- **`JZRowButton` 0.30s 延迟（2026-12-20 收窄）**：只对「点歌/开页」延迟——SongRow 全部（收藏/最近/搜索/发现列表）与 DownloadRow 的**已完成行非编辑态**；**编辑态选中、失败重试、重下/进行中行立即执行**（`delaysAction`；旧版 `RowTap` 也只用于播放/开页；否则连点两行选不中、菜单里 `writebackSelected` 不出现）。心形/播放键等兄弟按钮即时。`revealAndTap` 自带 0.4s settle。
- **默认值按旧版实际代码校正（2026-12-20）**：歌手 20pt 中（旧 `FontRole.playerArtist=.title3.medium`；原 18 是误值）；进度轨高 4pt（旧 `progressBar height:4`；原 3 是折中；旧设计稿 2pt 是旧稿值）；封面默认上限 290（实测 287）；`VisualPoliciesTests` 同步钉住。
- **下载角标口径**：`DownloadModel.activeCount = items.filter { $0.status.isActive }.count`（与「进行中」分组/`DownloadStatus.isActive` 同一真值源：queued/resolving/awaitingConfirmation/downloading/verifying）；启动 `downloads.start()` 即订阅。
- **冷启动 Intent/深链等开屏**：`launchGate` 改为「启动任务完成 + 开屏结束」两者都满足才放行（`noteLaunchTasksFinished`/`noteSplashFinished`；旧版 `waitForSplash` 同款），冷启动 `jzmusic://player` 不再盖在开屏上；`JZ_SKIP_SPLASH=1` 在启动任务里立即记开屏完成；`SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash` 钉住。
- **P7 双击范围**：阶段 1 = 双击封面进歌词 + 顶栏「封面」/快捷「歌词·封面」/歌词 meta 行双击回封面；**双击歌词区/黑底回封面**已落码（`c6d88bbb`，随 `853189d6` 推；用歌词空白背景/加载空态/黑底双击，避开点行 seek/滚动冲突；`PlayerUITests.testDoubleTapLyricsHeaderReturnsToCover`）；文档（FR-TRACE P7/P12）已按此回填；最终 run #102 四绿（136/0/0）；真机未验。
- **调参面板**：`tuning.panel` 容器加 `.accessibilityElement(children: .contain)`（XCUITest/VoiceOver 可命中，内部控件仍独立）；`TuningUITests` 走入口→三模式→拖圆角→保存→重开保留→恢复默认；`JZ_TUNING_RESET=1` 仅 DEBUG 首启清脏值。**正式包**（无 `JZ_UI_TUNING`）里该用例自动转为「无调参入口/面板/保存/导出」正向断言（不 skip；见 G31）。
- **发现页骨架封面 44 vs 真行 52**：**未统一**（U28 其余空/骨架视觉未做；`DiscoverListMetrics` 不在阶段 1 写范围）。
- **`TuningFont` 动态字号**：走 `UIFontMetrics`；底栏/行未受 SwiftUI `.dynamicTypeSize(...xxLarge)` 上限约束；默认字号精确。**极端 AX 字号溢出/滚动兜底未在真机验证（AX5 走查未做，未验）**；`e990a095` 本轮范围无 `.font(.system(size:))`；**搜索范围条是固定 HStack**（不滚动：曾尝试外层横向滚动视图，因 `search.scope` 容器 id 继承/盖住子胶囊 `search.scope.<raw>` 而回退，`search.scope` 容器 id 已移除；标准字号 4 胶囊 + 定位同排可放下，`intent-search.png`；**AX5 大字号横向溢出未验（R3）**）。
- **U21 重入（C4/R5，`7dfb7caf`）**：保活后已 push 的详情页（发现栈里的「最近播放」）切 Tab 返回不重读的回归已修——`Shell/TabReentrySignal.swift` 的 `\.tabReentryTick` 环境信号 + `RootShellView` 已访问 Tab 重入自增并下发 + `RecentPlaysScreen.onChange(of: tabReentryTick)` 重读 `store.recentPlays()`；新用例 `DiscoverUITests.testRecentPageRefreshesAfterTabReentry`（最近页→设置清空最近播放→切回发现：仍在最近页、旧行消失、空态、0 首→返回首页 section 消失）。**已落码 + 新用例；run #102 已验证通过（`testRecentPageRefreshesAfterTabReentry` 51.1s passed）；已交付**。**同型边缘（已知限制、下一包补）**：`\.tabReentryTick` 目前只接「最近播放」；推入的播放诊断页、搜索历史在切 Tab 返回后仍可能不重读（只读/边缘页，不改数据；详见 FR-TRACE 诚实缺口 18 / 指南 §1.3）。
- **下载面板把手（R11，`7dfb7caf`）**：把手真可下拉关闭（视觉 36×4、热区 20pt、阈值 32pt 收 `DownloadPanelMetrics`；`sheet.download.handle` 可访问元素，label「下拉关闭下载面板」+ hint + VoiceOver `accessibilityAction` 关闭）；关闭方式 = 下拉把手 / 「关闭」/「取消」/ 遮罩 / 完成态 1.8s 自动收起；新用例 `DownloadsUITests.testDownloadPanelDragHandleDismisses`（拖拽关 + 「关闭」路径回归）；旧「拖动条仅装饰」限制已删（历史注）。**已落码 + 新用例；run #102 已验证通过（`testDownloadPanelDragHandleDismisses` 20.4s passed）；已交付**。
- **U42 0.34 缓冲段未做（R4）**：`ProgressPane` 只有轨/已播/12pt 圆点；Player 层无缓冲真值，按「不造第二源」不画；登记进未做清单（FR-TRACE 诚实缺口 13 / 指南 §1.3）。
- **R8/R9 测试覆盖缺口（未补）**：mini 上一首/下一首点击与解析中 spinner、收藏导出 JSON、歌词 4s 自动回位/逐字/偏移夹取直接断言、播放页下滑收起、badge UI、开屏自然退场/Reduce Motion/回前台、`Favorites` 重启后滚动恢复、About 实际版本显示值、卡内自绘滑杆 AX adjust/VoiceOver、调参入口（正式包无入口，仅依赖入口不存在）。详见 FR-TRACE 诚实缺口 14 / 指南 §1.3。
- **R10 截图覆盖缺口**：run102 的 simulator 67 png **未覆盖**设置主页、编辑页、批量写回、存储自检、播放诊断、音源详情、下载面板（run98 同为 67 png、同一覆盖缺口）；不以「67 张」暗示全屏覆盖。
- **CI 加固（C1/C2/R14，`7dfb7caf`；run #102 已验证通过）**：旧线冻结假绿修（`tools/dev/check_ios_frozen.sh` 首行非注释取 BASE、`git rev-parse` 校验 commit、`git diff` 不再 `|| true`；`tools/dev/check_ios_frozen_selftest.sh` 轻量临时提交篡改 `ios/` 必红、干净树必绿、须列被篡改文件；`verify.sh` 与 gates job 接入）；UI 步骤加 `Test Case '.*' skipped` 红闸 + 通用 `Executed [0-9]+ tests?, with 0 failures`；`ipa` job 加 `audit_ipa_v3.py`（CI 内 16/16，`build/ipa-audit.json` 入 artifact）；`min_tests=1536`（run #102 logic 1536/0）；simulator timeout 140→160。**R14 部分闭合**：`check_ipa_identity` 仍人工、`ipa` job 仍 `needs: logic`（非阻断，后续包）。
- **R13 文档小错**：M5 场景 `2.5.2`、M8 场景 `2.5.2 (4)`；`device_system_evidence.py` 功能钉值已同步 `2.5.2`/`4`（`7dfb7caf`；L223 的 `2.5.0 (1)` 是 `UNVERIFIED_TITLES` 清单标题，保留）；`SplashUITests` 实际 **3 条**（FR-TRACE P3 已改 3）；`simulator-r98/r102/logs` 已 `-f` 补入库（各 67 png + 7 log = 74/74）。
- **第二轮复审 PASS 与交付（2026-12-21）**：`judge-stage2.md` §8 **PASS**（最终被验 `881bdb21` / run #102 / r102 IPA；C1–C5 全部闭合；未发现越界/第二套真值/虚报/阻断漏项；最终包可交付、可发 IPA 群；首轮 §0–§6 保留作审计轨迹）；**最终包已发 IPA 发布群**：2026-12-21 10:10:36，`file message om_x100b7dbce4d6bca4c14d2948805ff3f`，`name=JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`，md5 `192C1C36C979D89FB20D0F79C51CABD3`（5,932,234 B；sha256 `e5c0bbff…`）；群 `oc_7415e1f3f566578d75b858996e5b39e8`（音乐软件开发 = IPA 发布群）；`lark_fetch` 复核 `[12-21 10:10:41] file id=om_x100b7dbce4d6bca4c14d2948805ff3f`；**已交付**。C5 提交树（`HEAD=origin=4606434c`；`git diff 881bdb21..HEAD -- ios-v3` 为空）随本轮 `[skip ci]` 收尾提交；`ipa/`、`ci/*.zip` 按 `.gitignore` 不入库（记 sha256）。
- **已知限制（§8.6-3，非阻断，下一包补）**：U21 同型边缘——`\.tabReentryTick` 只接 `RecentPlaysScreen`；`PlaybackDiagnosticsScreen` `.task` 只跑一次（`syncTabOnReentry(.settings)` 只刷 `settingsModel`，不刷 `diagnosticsModel`）、`SearchScreen` 只在 `.task(id:)` 读历史（清空历史后返回保活搜索页历史胶囊可能旧）→ 播放诊断页/搜索历史切 Tab 返回后仍可能不重读；只读/边缘页、不改数据；下一包统一接 `.onChange(of: tabReentryTick)`。

## 7 状态行

- 2026-12-21 10:15：**第二轮复审 PASS（`judge-stage2.md` §8，2026-12-21；最终被验 `881bdb21` / run #102 / r102 IPA；C1–C5 全部闭合；最终包可交付、可发 IPA 群）→ 已交付**：最终包 `JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（5,932,234 B；sha256 `e5c0bbff…`）于 **2026-12-21 10:10:36** 发 IPA 发布群（`file message om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36C979D89FB20D0F79C51CABD3`；群 `oc_7415e1f3f566578d75b858996e5b39e8`；`lark_fetch` 复核 `[12-21 10:10:41] file id=om_x100b7dbce4d6bca4c14d2948805ff3f`）。C5 提交树已核（`HEAD=origin=4606434c`；`git diff 881bdb21..HEAD -- ios-v3` 为空）；§8/发送记录/`simulator-r98/r102/logs`（`-f` 补入）随本轮 `[skip ci]` 收尾提交入库。首轮有条件 PASS（§0–§6）保留作审计轨迹；非阻断残留：U21 同型边缘（播放诊断/搜索历史重入）、R14 `check_ipa_identity` 仍人工、`SplashUITests` 3 条；**真机未验项保持「未验」**。
- 2026-12-21 09:55（历史行，已被 10:15 行取代）：**最终结果——最终被验 commit `881bdb21` 的 run #102（run id 50697816641；`v3/m5-library`）四 job 全绿**：gates ✅（28 闸+28 考+pbxproj+旧线冻结+篡改自检；日志含「✔ 旧线冻结自检：篡改 ios/ 后判定报红（抓得住）」、无 bad revision）/ logic ✅（1536/0，基线 1536）/ ipa ✅（CI 内 audit 16/16，`build/ipa-audit.json` 入 artifact）/ simulator ✅ **136 条 UI / 0 failed / 0 skipped**（5389.0s；67 png + 7 log；无 tuning 截图）。最终 IPA `JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（5,932,234 B；sha256 `e5c0bbff…`；`ipa-audit-r102.json` 16/16）；主二进制 `1a60bbb59f9bca2d` 19,413,656 B = 与 r99/r101 相同、与 r98/r94 不同；simulator 工件 15,414,651 B → `simulator-r102/`；日志 `ci/run102-simulator-uitest.log`。**C1–C5 已闭合（run #102 验证）；首轮裁判对 run #98 有条件 PASS；当时复审待回填（历史；见 10:15 行）；不写复审 PASS/已交付**。验证轨迹：run98 134/0/0 → run99（`7dfb7caf`）136/2 → `6aeb414c` → run100 logic 1536/1 → `8c115cce` → run101 136/1 → `881bdb21` → run102 136/0/0（均测试辅助/同步，产品代码自 run99 未变）。
- 2026-12-21 04:10（历史行，已被 10:15 行取代）：**首轮裁判（`judge-stage2.md`）对 run #98 给「有条件 PASS」（C1–C5）**；C1/C2/C4/R11 收口已落码 `7dfb7caf`（旧线冻结假绿修+自检、UI 0-skip 闸、基线 1536、IPA 审计入 CI；U21 最近播放重入修复+新用例 `testRecentPageRefreshesAfterTabReentry`；下载面板把手可下拉关闭+新用例 `testDownloadPanelDragHandleDismisses`；最终全量验证结果待回填）；C3 文档更正本轮完成；C5 文档/证据提交与裁判复审待回填；**不写 PASS/已交付**；run #98/134 条/run98 IPA 等原结论不变，统一待复审后回填。
- 2026-12-20 15:45：阶段 1 开工。已落：浅色朱砂令牌 + 对比度测试；`VisualPolicies`（按压/动效/调参数据）；`SplashTimeline`（三拍 1.50s）；JZCore 测试 **1530 全绿**（WSL 实测）。
- 2026-12-20 16:20：阶段 1 代码全部落码（splash / player / chrome / tuner）；首轮 CI（run 84）抓到 2 处编译错（`Typography.subheadline`、`UIFont.TextStyle.caption`）已修；run 85（0fb8ecfe）gates/logic 绿，ipa/simulator 构建中；测试包 v2.5.1 build 2 出包后给老板真机测试/调参。
- 2026-12-20 17:18：run 85 gates/logic/ipa 绿、simulator 全量 UI 仍在跑（build 2 已确认有探针暴露的问题，将被 build 3 取代）。**高风险探针 run 1（probe/ui-stage1，35 条）29 过 / 6 败**：下载行总高 92（主行 72+状态行 20）把「稻香/温柔/七里香」顶出视野（编辑多选/左滑 3 条 + 导入编辑 1 条）；开屏 `accessibilityHidden` 对 XCUITest 不可靠（Splash 1 条）；调参面板缺 `.contain` 子节点折叠（Tuning 1 条）。**收口**：下载行总高约 72（主行 52+状态 20）、`JZRowButton` 仅点歌/开页延迟（`delaysAction`）、开屏 AX 折叠、调参面板 `.contain`、`activeCount=isActive`、歌手 20/进度 4pt、ReduceMotion 补齐、冷启动深链等开屏（`SplashUITests` 第 3 条 → UI 119 条）、`TuningUITests` 正式包自动转隔离断言；探针 run 2（`probe/ui-stage1` 0b5d4641）验证中；修正包 **v2.5.1 build 3**（run 86）待 run 85 全量结果后合并推送。独立代码审查 `evidence/v3-UI-S1/review-stage1.md` 已回（可交付但有条件，Top 风险均已收口或如实降级）；需求/FR-TRACE/架构/旧稿回填完成（28 闸+28 考全绿）；`judge-request.md` 已备。

- 2026-12-20 19:20：build3（89759f93/run86）gates/logic(rerun)/ipa 绿、UI 119 条进行中；**独立裁判：有条件可交付（唯一条件 run86 全量 0/0 + 回填 + Tuning 三张截图）**；探针 run4 13/13；R8 文档已修（S1 索引/指南/计划/phase2/FR-TRACE）；R4/R5/R6 列阶段 2；`v3/ui-stage2`（P6）run88 进行中。
- 2026-12-20 23:00（历史行）：**阶段 2 收尾批已落码（本地 `e990a095`，52 文件，未推 v3）**：U21 Tab 保活、U25 三榜单 3 行/页 + 圆点、U52 收藏滚动记忆、U47/U68/U56/U59/U60/U61/U63/U65–U67/U12/U18；`JZ_UI_TUNING` 从 `Package.swift` 移除（G31 正式态 0 define）、`Version.xcconfig` 2.5.2(4)、M5/M8 场景版本钉值同步；本机 28 闸+28 考绿（111.0s）。**最终全量 CI 尚未跑完（run94 / probe 见 S2 索引）、独立裁判待回填、真机 0 验**。详见 `v3-UI-phase2-plan.md` §5 23:00 行与 `evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md`。
- 2026-12-21 03:05：**最终结果——最终候选 `9b820ede` 的 run #98（run id 50652652267；`v3/m5-library`）四 job 全绿**：gates ✅（28 闸 + 28 考 + pbxproj + 旧线冻结）/ logic ✅（JZCoreKit 1536 条 / 0 失败）/ ipa ✅ / **simulator ✅ 134 条 UI / 0 failed / 0 skipped（6469.7s）**。最终 IPA `evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-9b820ed-r98-ios-unsigned.ipa`（5,924,455 B；sha256 `259d8584…`；`audit_ipa_v3.py` 全 ✅；主二进制与 r94 不同）；simulator 工件 `v3-simulator-evidence` 15,413,238 B（74 条目 = 67 png + 7 log）→ `evidence/v3-UI-S2/simulator-r98/`；全量日志 `evidence/v3-UI-S2/ci/run98-simulator-uitest.log`；无 tuning 截图（正式包无调参入口，`TuningUITests` 正式分支通过）。**独立裁判尚未出（`evidence/v3-UI-S2/judge-stage2.md` 为准）；真机 0 验**。详见 `v3-UI-phase2-plan.md` §5 03:05 行与 S2 索引 §1.1。

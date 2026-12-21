# v3-UI 对齐片 · 阶段 2 计划（阶段 2 收尾已落码并交付；run #102 四绿；第二轮复审 PASS；C1–C5 全部闭合）

> 状态（2026-12-21 更新；最新见 §5 10:15 行）：**阶段 2 收尾已落码并交付；最终被验 commit `881bdb21` 已推 `v3/m5-library`（含 `e990a095` + 条件收口 `7dfb7caf` + 测试侧收口 `6aeb414c`/`8c115cce`/`881bdb21`；run99 起产品代码未变），run #102（run id 50697816641）四 job 全绿**：gates ✅（28 闸 + 28 考 + pbxproj + 旧线冻结 + 篡改自检）/ logic ✅（JZCoreKit 1536 条 / 0 失败，基线 1536）/ ipa ✅（CI 内 audit 16/16）/ simulator ✅（**136 条 UI / 0 failed / 0 skipped**；5389.0s）。**首轮裁判（`evidence/v3-UI-S2/judge-stage2.md` §0–§6）对 run #98（`9b820ede`，134/0/0）为有条件 PASS（审计轨迹）；第二轮复审 PASS（§8，2026-12-21；C1–C5 全部闭合、最终包可交付）；已交付——最终包 run #102（`JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`；sha256 `e5c0bbff…`；5,932,234 B）于 2026-12-21 10:10:36 发 IPA 发布群（`file message om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36C979D89FB20D0F79C51CABD3`；群 `oc_7415e1f3f566578d75b858996e5b39e8`）；C1/C2/C4/R11 收口 `7dfb7caf` 经 run #102 验证通过；C3 文档更正完成；C5 提交树已核（`HEAD=origin=4606434c`；`git diff 881bdb21..HEAD -- ios-v3` 为空；§8/发送记录随本轮 `[skip ci]` 收尾提交入库）；真机 0 验**；证据/进度以 [`evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md`](../../evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md) §1.1 为准。阶段 1 测试包（build 3 / run86）119 条 UI = 117 过 / 2 败，未单独重跑；阶段 1 独立裁判「有条件可交付」的条件改由阶段 2 全量结果（run #102 四绿）收口。**阶段 2 收尾正式包已通过独立裁判复审、已交付；真机未验项保持「未验」（不写成已验）。**
> 依据：[`v3-UI-ALIGN-INVENTORY.md`](v3-UI-ALIGN-INVENTORY.md)（U01–U71、K01–K12、N01–N09、P14 六门）、[`v3-UI-plan.md`](v3-UI-plan.md)（边界/判据/调参数据流）。
> 原则不变：**只动观感/动效/手感/纯前端交互；不改底层逻辑、不动 `ios/`、不丢 v3 新增（K01–K12）与既有测试标识/流程；旧设计稿已作废项不抄（N04–N07）**。

---

## 0 开工前提（缺一不开工）

1. 老板调参 JSON 已落码：`PlayerVisualTuning`/`LyricVisualTuning`/`ChromeVisualTuning` 默认值定稿；`JZ_UI_TUNING` 从 `Package.swift` 移除；正式包不编译调参入口/不读写 `ui-tuning.json`。
2. 阶段 1 UI 回归绿（**119 条**，run86）或红项已修；`simulator/` 截图已导出并归档到 `evidence/v3-UI-S1/`；`judge-stage1.md` 补裁为可交付。
3. M8-S1 人工段与本片合并：新包整批重跑（不补旧包）；旧证据在最终报告标注作废/替代。

> 2026-12-21 收尾状态：前提 1 已落码（`e990a095` 移除 `JZ_UI_TUNING`、`Version.xcconfig` 2.5.2(4)、M5/M8 场景版本钉值同步），run #102 ipa ✅（CI 内 audit 16/16）+ `TuningUITests` 正式分支通过；老板调参 JSON 未到 → 按现存默认值（=旧版实测参数）定稿。前提 2 已由最终 run #102 四绿收口（136 条 UI / 0 failed / 0 skipped；见 S2 索引 §1.1）；**首轮裁判对 run #98 有条件 PASS（§0–§6，审计轨迹）；第二轮复审 PASS（§8，2026-12-21；C1–C5 全部闭合、最终包可交付）；C1/C2/C4/R11 收口 `7dfb7caf` 经 run #102 验证通过；已交付——最终包 10:10:36 发 IPA 发布群（`om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36…`）**。前提 3 的 M8-S1 人工段真机 0 验（无 USB）；`device_system_evidence.py` 功能钉值已随 `7dfb7caf` 同步 `2.5.2`/`4`（见 §4.8）；`simulator-r98/r102/logs` 已 `-f` 补入库（见 §4.9）。

---

## 1 阶段 2 范围（按屏拆；每屏一个可独立验证的提交）

| # | 屏/面 | U 项 | 主要文件（JZFeatures，展示层） | 关键点 | 风险/注意 |
|---|---|---|---|---|---|
| 2.1 | 发现页 + 详情 | U25–U29、U31、U24（保留月亮） | `Discover/Home/*`、`Discover/Shared/*`、`artist/playlist` 详情 | 热歌/B站 3 行分页 + 圆点；品牌标 96；定位滑行+高亮+Toast；刷新/失败/骨架视觉；行已 52/72；保留现有逻辑/标识 | 分页是纯前端切片（不改数据）；定位要滑行 7 行/0.38s/1.6s 高亮；测试 `DiscoverUITests` 大量行定位/顺序断言 |
| 2.2 | 搜索 | U32–U34、U36、U37、U38（P6） | `Search/*` | 胶囊搜索框 + 4 范围胶囊 + 联想浮层（≤8/≤330）+ 5 行骨架；结果行徽章（数据缺→本轮可不做，其余封面/平台/心形/行高/亮带）；定位；流式历史；点结果行自动开播放页（P6） | 搜索焦点/键盘用例 `SearchFocusUITests`；自动加载保留（U36 C）；无源/隐藏不做（N03） |
| 2.3 | 收藏 / 最近 | U51–U53、U38（P6） | `Library/*` | 96 渐变头图「我的收藏」+ 头图内「我喜欢的音乐」；播放全部/随机/搜索/定位；空态；行亮带/定位高亮/滚动记忆；点行开页（**P6 已落码，`v3/ui-stage2`**）；最近页行心形常显 | 滚动记忆用 `SceneStorage`/视图状态（不改库）；P6 自动开页已改 `FavoritesUITests`（收藏行/搜索行自动开）与 `DiscoverUITests` 严格 helper；保留 `screen.favorites`/`favorites.count`/`playAll`/`shuffle`/`locate`/`search` 标识 |
| 2.4 | 下载 / 本地库 / 编辑 / 导入 | U55–U60、U38 | `Download/*`、`Import/*`、`LocalLibrary/*` | 96 头图 + 摘要（曲数/时长/体积/路径）+ 歌手胶囊条；行质量行/文件状态点（**先在 DownloadModel/Item 暴露真值，不造第二套**）；工具栏 5 项视觉；编辑/自检/批量写回视觉（封面预览/颜色图例/危险色）；下载音质弹层至少过渡/圆角/遮罩 | 下载/编辑/写回流程 M5 已验 → 只换视觉；左滑/长按/编辑多选用例多；`Apply` 改动影响 `DownloadsUITests`/`ImportMetadataUITests`/`SettingsUITests`；**R4 整行命中区（状态条/勾选圈可点）、R5 跨行连点只留最后一次**；改行高后 `revealRow` 可见带要复核 |
| 2.5 | 识曲 | U61–U62 | `Recognize/*` | 标题/舞台/结果卡行式（64 封面/徽章/依据）/其他版本/历史视觉；触觉 4 拍；结果入场 spring 0.42/0.86；图标 replace | 保留三拍舞台/Reduce Motion/测试标识；触觉别与 `RecognizeUITests` 的等待撞（只加反馈） |
| 2.6 | 助眠 / 侧栏 | U23、U63–U64 | `Sleep/*`、`Shell/SidebarOverlay` | 侧栏圆角 20/阴影/纸浮；预设卡 148×78、2 列瓦片 74、52 色块、滑杆、底栏混音条（46 朱砂圆）、音量 sheet 220；触觉/分类切换/按压 | 不改 SleepEngine/资产/仲裁；`SleepUITests` 多；侧栏影响发现页 |
| 2.7 | 设置 / 关于 / 诊断 | U65–U67、U70 | `Settings/*` | 大标题 34；卡片/开关/危险红/系统确认；关于页/诊断页套旧版视觉；保留 11 组/新开关/说明行 | 保留 `SettingsUITests` 11 组/9 下线项/外观/字号/数据清理断言；危险色别与朱砂混淆 |
| 2.8 | 弹层 / 状态 / Toast / 危险动作 | U19、U47、U68、U69、U70、U71 | `Player/{MoreMenu,QueueSheet,SourceSheet}`、`Download/DownloadPanel`、`Support/*` | 队列 medium/large + 纸底；更多=系统 Menu（或小 detent）保留 v3 入口；下载弹层 1.8s 自动关/过渡；空/失败/骨架/Toast 统一；危险动作红+系统确认 | 保留 `sheet.more.*`/`sheet.queue*`/`sheet.source*`/`sheet.download*` 标识与流程；错误文案保持 v3（U71 B） |
| 2.9 | 无障碍 / Reduce Motion 收尾 | U12、U18、6 门 | 全 JZUI/JZFeatures | VoiceOver 关键控件/hint/action；AX5 不截断；44pt；Tab 选中 trait；封面可进歌词；Reduce Motion 全动效降级；对比度 | 新增/更新 UI 用例（AX 大字号扫、Tab trait、封面 action） |

**不做**：N01 我的歌单/导入歌单（IMP）、N02 疑似重复、N03 搜索无源/已隐藏、N04 长按慢铺、N05 全局长按/左滑、N06 已作废设计、N07 旧开屏多套时长、N08 iPad（M8-S2）、N09 猜你喜欢/编辑精选。**保留**：K01–K12（5 Tab、模块顺序、关于页+导出诊断、下载通知开关、深链、3 处 contextMenu、月亮入口、字号三档、文案、识曲舞台、M5/M8 已验流程、空/失败逻辑）。

---

## 2 判据（阶段 2 新增；先写后做）

**逐屏门（每屏过）**
- D1：U 表本屏所有 A/已接受 C 项逐条有落点；B/不纳入项明确未动（diff 证明）。
- D2：既有测试标识/文案/流程不变（diff + 相关 UI 用例绿）；新增/变更的纯前端交互（P6 自动开页、定位、Toast、滚动记忆）有用例。
- D3：截图对照（明/暗 × 本屏；旧版参考 `evidence/v3-UI-S1/old/` 或 `docs/dev/ui-align-research/shots/`），无截断/重叠/白闪；AX5 大字号不重叠；Reduce Motion 降级。
- D4：共享组件（Tab/Mini/行/心/按钮/弹层）回归不破。

**片级门**
- F1：老板调参落码 + `JZ_UI_TUNING` 移除；**正式包实际构建**：无调参入口/面板/保存/导出；`TuningStore` 不读不写盘（`load/save/schedule` 被 `#if` 排除）；`TuningUITests` 正式分支通过；`UITuningFilePersistence` 若仍编译须在证据里标明「无 I/O 副作用、`ui-tuning.json` 字面量允许在包内」——**不以 IPA 字符串不存在验收**（R7）；或彻底用 `JZ_UI_TUNING` 隔离 persistence/panel 后再按包内字符串验收。
- F2：逻辑测试 ≥ 当前基线 + 新增策略测试；静态闸（含新 UI 闸）；旧线冻结；全量 UI 0 失败 0 skip。
- F3：6 道 UI 验收门（P14 / 清单 §7）：令牌门、图标/开屏门、动效/反馈门、无障碍门、视觉走查门、出包资源门。
- F4：证据包 `evidence/v3-UI-S2/`（CI 四绿、simulator 截图、真机截图/录屏、调参前后对照、旧/新并排）+ 独立裁判 PASS。
- F5：文档回填：FR-TRACE（FR-APP-001/002/003/005/006/007/009、NFR-UI 1–6、FR-SRCH-009/013、FR-APP-005 等）；需求文档（开屏时长、收藏标题、点行开页、歌词当前行、偏移 ±200/±2000、4s 回位、Tab 保活）；架构「原型已评审」更正；旧设计稿作废标注（D-10/D-12/N-*）；计划状态；M8-S1 人工段合并/旧证据标注。
- F6：最终测试包（正式版：移除调参开关；版本号按发布定）+ 交付（交付即验证完毕：判据全过 + 裁判 PASS）；之后 iPad M8-S2 → M9。（2026-12-21 状态：`e990a095` 已移除调参开关、`Version.xcconfig` 2.5.2(4)；**最终包 2.5.2(4) 已出（run #102 IPA，CI 内 `audit_ipa_v3.py` 16/16）、最终 CI 四绿；第二轮复审 PASS（§8）；最终包 2026-12-21 10:10:36 发 IPA 发布群（`om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36…`）；已交付**——不要求老板实机验收；老板使用反馈不列为交付前置；真机项如实未验）

**新增 UI 闸（G30–G32 已于 2026-12-20 16:47 `3682208e` 先行落码，28 闸+28 考全绿；G33 按需）**
- G30 资源门（已落码）：`AppIcon.appiconset` 含 1024 PNG（RGB 无 alpha）；`LaunchScreen.storyboard` 存在、`launchScreen="YES"`、引用 `LaunchPaper`、纯纸底无 imageView；Info 有 `UILaunchStoryboardName(+~ipad)`、无空 `UILaunchScreen`；`LaunchPaper` 固定浅色纸 `#FAF8F3`；pbxproj Resources 挂 storyboard；缺则红。
- G31 调参隔离门（已落码）：`JZ_UI_TUNING` 只在 `JZMusicUI/Package.swift` 的 JZUI/JZFeatures 两个 target（正式态 0 个 / 测试包态 2 个）；入口/面板/读写盘都在 `#if JZ_UI_TUNING`；其它 Package/xcconfig/pbxproj/App 源码不得出现开关；删两处 define 即关闭。
- G32 主色单源门（已落码）：`AppearancePolicies` 浅色 accent=朱砂、暗色=珊瑚朱、`accent==accentFill`；`AccentColor` 明暗两值与 `AppearanceTheme` 一致；`DesignTokens` 从 `AppearanceTheme.palette` 动态取色；根 `.tint(Palette.accent)` 在位；无旧青绿。
- （按需）G33 动效/触觉门：关键组件必须走 `PressTiming`/`MotionPolicies`/`Haptics`，不得散落魔法时长；**危险色红令牌门**可并入 G32 或另立（U70 已落 `Palette.danger`；独立危险色令牌门仍未单立，按需）。

---

## 3 执行顺序（建议；每步可独立回退）

1. **阶段 1 收尾**：UI 全量绿 → 截图/录屏归档 → 评审 Top 风险修 → 老板调参落码 → 去 `JZ_UI_TUNING` → 出「阶段 1 定稿包」（可选，或直接并入阶段 2 最终包）。
2. **2.8 弹层/状态/Toast/危险色**（共享层先定，后面各屏复用）→ **2.7 设置/关于**（危险色/系统确认先落）→ **2.2 搜索**（P6/定位/联想）→ **2.3 收藏/最近**（96 头图/滚动记忆/定位）→ **2.4 下载/本地库**（96 头图/行质量/状态点真值/弹层）→ **2.1 发现/详情**（分页/品牌标/定位/骨架）→ **2.5 识曲** → **2.6 助眠/侧栏**。
3. **✅ P6 点行自动开页（已落码；随 `853189d6` 推、`e990a095` 收尾；最终 run #102 四绿（136/0/0）；真机未验；2026-12-20）**（旧版实测口径）：
   - **点行 → 起播并自动开播放页**（搜索/收藏/最近/下载/发现各列表/榜单/歌单/歌手/识曲结果与历史；旧 `SongListPlay.play` + `router.showPlayer = true`）；
   - **播放全部 → 也自动开播放页**（旧 `LibraryView`/`DownloadsTabView`/`BiliChartView` 的 playAll 都 `showPlayer = true`）；
   - **随机 → 不自动开播放页**（旧 `replaceQueue(shuffle:true)`/`shufflePlay` 只起播；留在列表看 MiniPlayer）；
   - v3 调用点：`PlayerModel.play(from:tapped:origin:)`（Discover + RootShellView 的搜索/收藏/下载）可集中 `openPlayer()`；`playAll` 在 RootShellView 三个闭包 + Discover `onPlayAll`；`shuffleAll` 保持不打开；识曲 `RecognizeModel.playMain/other/history` 需回传 `onOpenPlayer`（旧 `RecognizeView.play` 也 `showPlayer=true`）；
   - **无例外**：Recognize 旧版也自动开播放页；单独提交 + 更新预期。
   - **测试影响（2026-12-20 预扫）**：`RecognizeUITests` 5 处 `XCTAssertFalse(player.close)`（L158/190/230/312/468）要翻成 true 并改后续打开播放页的辅助；`DiscoverUITests` 的 `openPlayerAndAssertTitle` 已兼容自动弹出（L1993 起），多数 row/playAll 用例预计只受「helper 少点一次 mini」影响；`FavoritesUITests`/`DownloadsUITests`/`ImportMetadataUITests` 不点非编辑行（无影响）；`SystemSurfaceUITests` L97 `playFavorites` 不自动弹：**保持**——P6 只在 UI 调用点（RootShellView/Discover/Recognize 按钮闭包）自动开页，Intent 的 `playAll`/起播不自动开；`PlayerUITests`/`HeartbeatUITests` 不点行（无影响）；`SleepUITests` 不点歌曲行（无影响）。
4. **✅ P7 余项：双击歌词区/黑底回封面（已落码，`c6d88bbb`，随 `853189d6` 推；2026-12-20）**（阶段 1 只有封面双击 + 顶栏「封面」/快捷/歌词 meta 双击；双击歌词行与「点行 seek」冲突，故用背景/加载空态/黑底双击并加用例 `testDoubleTapLyricsHeaderReturnsToCover`）；同时保留顶栏「封面」与快捷键；最终 run #102 四绿（136/0/0）；真机未验。
5. **✅ Tab 保活（已落码，`e990a095`；随最终被验 `881bdb21` 推上）**：`RootShellView` `visitedTabs` + ZStack 保活 + 0.26 交叉淡变/首访 0.22 淡入（Reduce Motion 直切）+ 重入补位（discover `start`/downloads `refreshFilePresence`/recognize `loadHistory`/settings `refresh`）+ 隐藏页 `allowsHitTesting(false)`/AX 折叠；`SystemSurfaceUITests` 1 条断言按 XCUITest 隐藏树限制改验 `search.entry` 不可点；不做无关重构；最终 run #102 四绿（136/0/0）；真机未验。
6. **无障碍/Reduce Motion 收尾 + 新闸 + 文档 + 证据 + 裁判 + 最终包**：U12/U18 范围内 44pt/标签/hint/value/Reduce Motion 已落码（`e990a095`），文档回填主体完成、C3 更正完成；**证据包已归档（run #102 工件/日志/截图，见 S2 索引 §1.1）；首轮裁判对 run #98 有条件 PASS（§0–§6，审计轨迹）；第二轮复审 PASS（§8，2026-12-21；C1–C5 全部闭合、最终包可交付）；C1/C2/C4/R11 收口 `7dfb7caf` 经 run #102 验证通过（旧线冻结闸+自检、UI 0-skip 闸、基线 1536、IPA 审计入 CI、最近播放重入修复+新用例、下载面板把手+新用例）；C5 提交树已核（`HEAD=origin=4606434c`；§8/发送记录随本轮 `[skip ci]` 收尾提交入库）；最终包 10:10:36 发 IPA 发布群 → 已交付；真机走查未验**。

---

## 4 风险（阶段 2）

1. **P6 自动开页（已落码；随 `853189d6` 推、`e990a095` 收尾；最终 run #102 四绿 136/0/0）**：改动用例——`RecognizeUITests` 5 处「不自动弹」已翻成 true（识曲无例外）；`DiscoverUITests` `openPlayerAndAssertTitle` 改为**严格等 `player.close`**（不再经 MiniPlayer 兜底）+ 新增「随机不自动开」；`FavoritesUITests` 新增收藏行/搜索行自动开；`DownloadsUITests` 新增已完成行自动开；`ImportMetadataUITests` 仅编辑态（无影响）；`SystemSurfaceUITests` `playFavorites` 走 `shuffleAll` 保持不自动弹；`TuningUITests` 经 mini 打开（无影响）。风险：个别 Discover 用例假设「点行后仍在列表」需按 run88 结果核对。
2. **Tab 保活**可能让页面 `task/onAppear` 只跑一次（刷新/搜索重入/睡眠路径）→ 需核对各页 `onAppear`/`task(id:)` 语义；风险最高，单独提交 + 单独回滚点；若成本过高，可按老板口径只保「已访问 Tab 的滚动/搜索输入」，详情栈仍用值路由。（2026-12-20 状态：已按此落码——重入补位 discover `start`/downloads `refreshFilePresence`/recognize `loadHistory`/settings `refresh`；隐藏页 `allowsHitTesting(false)`/AX 折叠；`e990a095`；最终 run #102 四绿（136/0/0）；真机未验）。**2026-12-21 `7dfb7caf`（C4/R5）**：保活后已 push 详情页（发现栈「最近播放」）切 Tab 返回不重读已修——`Shell/TabReentrySignal.swift` 的 `\.tabReentryTick` 环境信号 + `RootShellView` 重入自增并下发 + `RecentPlaysScreen.onChange(of: tabReentryTick)` 重读 `store.recentPlays()`；新用例 `DiscoverUITests.testRecentPageRefreshesAfterTabReentry`（最近页→设置清空→切回发现：仍在最近页、旧行消失、空态、0 首→返回首页 section 消失）；**已落码 + 新用例，run #102 已验证通过（51.1s passed）**。
3. **96 头图/大标题**改变各页首屏高度 → 依赖滑动的 UI 用例需核对 `maxSwipes`；只改用例滚动，不改业务断言。
4. **下载文件状态点**若需 5 态，先在 `DownloadItem`/`DownloadModel` 暴露现有真值（文件缺失/对齐/体积），不造第二套状态；与 G18 单一源一致。
5. **定位/Toast/滚动记忆**是纯前端状态，但别写进 `LibraryStore` 等真值源；放视图/`SceneStorage`；与 G17/G18/G21/G22 保持绿。
6. **时间**：全量 UI ~100 分钟/轮；阶段 2 每步先跑门禁/小集（模拟器本地无 Mac）只能靠 CI → 合并提交、减少全量轮次；预期 2–4 轮全量。
7. **裁判 R2/R3/R7/R8/R9/R10/R11/R12 收口（阶段 2/正式包前）**：正式包实际构建+Tuning 正式分支（R2）；`UITuningFilePersistence`/panel 口径或隔离（R7）；Heartbeat 10s（R3，已在 `v3/ui-stage2`）；文档口径（R8）；C6 mini prev/next、C10 导出、C8 4s/逐字/夹取、C7 下滑、C4 角标/`isSelected` 用例（R9）；进度缓冲段、`jzPressSubtle`、`DesignTokens.playerArtist=18`、`RowButton`/`VisualPolicies` 注释、`SplashUITests` 头注释（R10/R11）；probe2–4 日志归档 + launchGate 登记（R12）；R6 恢复默认改按模式/确认；R4 下载行整行命中区；R5 跨行连点全局 pending。（2026-12-20 收尾状态：R4/R5/R6 已落码（阶段 2 首批）；R3 已落；R8 文档口径已按本轮回填；R11 清理已落；R2/R7 的正式包实际构建与 `TuningUITests` 正式分支已随 run #102 通过（`JZ_UI_TUNING` 0 define；`ui-tuning.json` 字面量仍在二进制但正式态无 I/O，R7 允许）；**R9/R10/R12 的测试/截图/真机缺口已逐项登记（见 §4.9 与 FR-TRACE 诚实缺口 14/15）；R1/R2 旧线冻结假绿与基线 1536 已由 `7dfb7caf` 收口并经 run #102 验证；R14 IPA 审计/0-skip 闸已入 CI 并经 run #102 验证（**R14 部分闭合：`check_ipa_identity` 仍人工、`ipa` job 仍 `needs: logic`，非阻断，后续包**）；首轮裁判 `judge-stage2.md` 对 run #98 为有条件 PASS（§0–§6，审计轨迹）；**第二轮复审 PASS（§8，2026-12-21；C1–C5 全部闭合、最终包可交付）；已交付（最终包 10:10:36 发 IPA 发布群）**）
8. **M8-S1 人工段并入新包前**：M5 场景 `M5_SET_A.json` = `2.5.2`、M8 场景 `M8_SYS_ABOUT.json`（L53）= `2.5.2 (4)`（`e990a095` 起）；**`tools/dev/device_system_evidence.py` 的功能钉值已随 `7dfb7caf` 同步为 `2.5.2`/`4`（`_good_report` 与 `_good_manual_text`；L223 的 `2.5.0 (1)` 是 `UNVERIFIED_TITLES` 清单标题，保留）**；同时按 P14-A 把 M8-S1 人工段（Widget/快捷指令/车载/通知/导出诊断/深链/关于页）并入最终包整批重跑；真机 0 验（run #102 仍为模拟器；`simulator-r98/r102/logs` 已 `-f` 补入库）；`device_system_evidence.py:223` 标题仍「本轮不 bump；SettingsUITests 硬编码 2.5.0 (1)」（功能钉值已同步 `2.5.2`/`4`；M8 重跑前可校正，保留顺序/标题）。
9. **U42 缓冲段 / 测试与截图覆盖缺口 / 文档口径（R3/R4/R8/R9/R10/R12/R13，裁判 C3）**：
   - **U42 0.34 缓冲段未做（R4）**：`ProgressPane` 只有轨/已播/12pt 圆点；Player 层无缓冲真值，按「不造第二源」不画；若做须先让 `PlayerModel`/`PlaybackEngine` 暴露既有缓冲真值。
   - **R8/R9 测试覆盖缺口（未补）**：mini 上一首/下一首点击与解析中 spinner、收藏导出 JSON、歌词 4s 自动回位/逐字/偏移夹取直接断言、播放页下滑收起、badge UI、开屏自然退场/Reduce Motion/回前台、`Favorites` 重启后滚动恢复、About 实际版本显示值、卡内自绘滑杆 AX adjust/VoiceOver、调参入口（正式包无入口，仅依赖入口不存在）。详见 FR-TRACE 诚实缺口 14 / test-guide §1.3。
   - **R10 截图覆盖缺口**：run102 的 67 png 未覆盖设置主页、编辑页、批量写回、存储自检、播放诊断、音源详情、下载面板（run98 同为 67 png、同一覆盖缺口）；不以「67 张」暗示全屏覆盖。
   - **R3 口径更正**：搜索范围条是固定 HStack（曾试横向 ScrollView 因 `search.scope` 容器 id 盖住子胶囊标识回退；容器 id 已移除；标准字号 4 胶囊 + 定位同排可放下；**AX5 横向溢出未验**）。
   - **R12 真机走查重点（未验）**：音量 sheet 220 小屏/AX5 压开关层、范围条 AX5 溢出、真实封面播放页、隐藏 Tab VoiceOver、M8-S1 人工段未重跑、最近播放重入（已修，真机复核）、下载把手拖拽手感。
   - **R13 文档小错**：`requirements` 旧证据路径已改 `work/superseded-ab0d0f40/`；M5 场景 `2.5.2`、M8 场景 `2.5.2 (4)`；`device_system_evidence.py` 功能钉值已同步（见上）；`SplashUITests` 实际 **3 条**（FR-TRACE P3 已改 3）；`simulator-r98/r102/logs` 已 `-f` 补入库（各 67 png + 7 log = 74/74）。
   - **U21 同型边缘（§8.6-3，已知限制、下一包补，非阻断）**：`\.tabReentryTick` 目前只接 `RecentPlaysScreen`；推入的**播放诊断页**（`PlaybackDiagnosticsScreen` `.task` 只跑一次；`syncTabOnReentry(.settings)` 只刷 `settingsModel` 不刷 `diagnosticsModel`）与**搜索历史**（`SearchScreen` 只在 `.task(id:)` 读历史；设置清空历史后返回保活搜索页，历史胶囊可能旧）切 Tab 返回后仍可能不重读；只读/边缘页、不改数据；下一包统一接 `.onChange(of: tabReentryTick)`。详见 FR-TRACE 诚实缺口 18 / test-guide §1.3。

---

## 5 状态行

- 2026-12-21 10:15：**第二轮复审 PASS（`judge-stage2.md` §8，2026-12-21；最终被验 `881bdb21` / run #102 / r102 IPA；C1–C5 全部闭合；最终包可交付、可发 IPA 群）→ 已交付**：最终包 `JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（5,932,234 B；sha256 `e5c0bbff…`）于 **2026-12-21 10:10:36** 发 IPA 发布群（`file message om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36C979D89FB20D0F79C51CABD3`；群 `oc_7415e1f3f566578d75b858996e5b39e8`；`lark_fetch` 复核 `[12-21 10:10:41] file id=om_x100b7dbce4d6bca4c14d2948805ff3f`）。C5 提交树已核（`HEAD=origin=4606434c`；`git diff 881bdb21..HEAD -- ios-v3` 为空）；§8/发送记录/`simulator-r98/r102/logs`（`-f` 补入）随本轮 `[skip ci]` 收尾提交入库。首轮有条件 PASS（§0–§6）保留作审计轨迹；非阻断残留：U21 同型边缘（播放诊断/搜索历史重入）、R14 `check_ipa_identity` 仍人工、`SplashUITests` 3 条；**真机未验项保持「未验」**。详见 `evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md` §1.1。
- 2026-12-21 09:55（历史行，已被 10:15 行取代）：**最终结果——最终被验 commit `881bdb21` 的 run #102（run id 50697816641；`v3/m5-library`）四 job 全绿**：gates ✅（28 闸+28 考+pbxproj+旧线冻结+篡改自检；日志含「✔ 旧线冻结自检：篡改 ios/ 后判定报红（抓得住）」、无 bad revision）/ logic ✅（1536/0，基线 1536）/ ipa ✅（CI 内 audit 16/16，`build/ipa-audit.json` 入 artifact）/ **simulator ✅ 136 条 UI / 0 failed / 0 skipped（5389.0s）**。最终 IPA `evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（5,932,234 B；sha256 `e5c0bbff79d509af1dcf6f299b4b13272cac80ce61328957cfa8e576f7dd11f2`；artifact 5,876,273 B；`ipa-audit-r102.json` 16/16）；主二进制 `1a60bbb59f9bca2d` 19,413,656 B = 与 r99/r101 相同、与 r98 `01c6e93a…`/r94 `e5134b02…` 不同；simulator 工件 15,414,651 B（sha256 `4cb7e6c2…`；74 条目 = 67 png + 7 log）→ `simulator-r102/`；日志 `ci/run102-simulator-uitest.log`；无 tuning 截图（`TuningUITests` 正式分支 passed）。**C1–C5 已闭合（run #102 验证）；首轮裁判对 run #98 有条件 PASS；当时复审待回填（历史；见 10:15 行）；不写复审 PASS/已交付**。验证轨迹：run98 134/0/0 → run99（`7dfb7caf`）136/2 → `6aeb414c` → run100 logic 1536/1 → `8c115cce` → run101 136/1 → `881bdb21` → run102 136/0/0（均测试辅助/同步，产品代码自 run99 未变）。C5：docs+证据+裁判文件随后 `[skip ci]` 提交；`ipa/`、`ci/*.zip` 按 `.gitignore` 不入库（记 sha256），`simulator-r98/`、`simulator-r102/` 入库；`git diff 881bdb21..HEAD -- ios-v3` 为空。详见 `evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md` §1.1。
- 2026-12-21 04:10（历史行，已被 10:15 行取代）：**首轮裁判（`judge-stage2.md`）对 run #98 给「有条件 PASS」（C1–C5）**；C1/C2/C4/R11 收口已落码 `7dfb7caf`（旧线冻结假绿修+自检、UI 0-skip 闸、基线 1536、IPA 审计入 CI；U21 最近播放重入修复+新用例 `testRecentPageRefreshesAfterTabReentry`；下载面板把手可下拉关闭+新用例 `testDownloadPanelDragHandleDismisses`；最终全量验证结果待回填）；C3 文档更正本轮完成；C5 文档/证据提交与裁判复审待回填；**不写 PASS/已交付**；run #98/134 条/run98 IPA 等原结论不变，统一待复审后回填。详见 `evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md` §1.1。
- 2026-12-21 03:05（历史行，已被 10:15 行取代）：**最终结果——最终候选 `9b820ede` 的 run #98（run id 50652652267；`v3/m5-library`）四 job 全绿**：gates ✅（28 闸 + 28 考 + pbxproj + 旧线冻结）/ logic ✅（JZCoreKit 1536 条 / 0 失败）/ ipa ✅ / **simulator ✅ 134 条 UI / 0 failed / 0 skipped（6469.7s）**。工件 `v3-simulator-evidence` 15,413,238 B（sha256 `396bc91ad06d7ac0…`；74 条目 = 67 png + 7 log）→ `evidence/v3-UI-S2/simulator-r98/`；全量日志 `evidence/v3-UI-S2/ci/run98-simulator-uitest.log`；无 tuning 截图（正式包无调参入口，`TuningUITests` 正式分支通过）。最终 IPA `evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-9b820ed-r98-ios-unsigned.ipa`（5,924,455 B；sha256 `259d8584cc454150f87a329f7131fd04e37f5cb4ebb9c14252cdf6f274f1ca5a`）；`audit_ipa_v3.py` 全 ✅；主二进制与 r94 不同（`01c6e93a…` 19,372,496 B vs `e5134b02…` 19,150,976 B）；`JZ_UI_TUNING` 0 define（`ui-tuning.json` 字面量仍在二进制但正式态无 I/O，R7 允许）。**独立裁判尚未出（`evidence/v3-UI-S2/judge-stage2.md` 为准）**；**真机 0 验**；**在独立裁判 PASS 前不写「阶段 2 完成/已交付/裁判 PASS」**。
- 2026-12-21 01:45（历史行，已被 10:15 行取代）：**最终候选 `9b820ede` → run98（iOS v3，run id 50652652267）**：gates ✅ / logic ✅（1536 条，`HeartbeatEngineTests` 等待放宽转绿）/ ipa ✅；**simulator 跑中**。最终包已归档 `evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-9b820ed-r98-ios-unsigned.ipa`（5,924,455 B；sha256 `259d8584…`），`audit_ipa_v3.py` 全 ✅、主二进制与 r94 不同。红项收口链（run94 133/9 → probe5 134/12 → probe7/8 定位 → run97 logic 抖动 → run98）逐条见 S2 索引 §1.1。**simulator 四绿前不写阶段 2 完成。**
- 2026-12-20 23:00：**阶段 2 收尾批已落码（本地 `e990a095`，未推 v3）**：U21 Tab 保活（ZStack + 0.26 交叉淡变 + 首访 0.22 + 重入补位 + AX 折叠；SystemSurface 1 条断言按 XCUITest 隐藏树限制改验不可点）；U25 三榜单 3 行/页 + 圆点（`DiscoverPagedRows`，点行仍整列队列；`DiscoverUITests` 分页改写）；U52 收藏滚动记忆（SceneStorage + ScrollView/LazyVStack + `scrollPosition(id:)`；新用例 `FavoritesScrollMemoryUITests` + `JZ_DEMO_FAVORITES_*` 测试钩子）；U47/U68 更多/音源 medium/large + 拖动条 + 纸底、下载面板过渡/圆角/纸底；U56 文件状态点；U59 编辑封面预览/对齐图例/两行对照；U60 下载面板过渡；U61 识曲历史/其他版本/结果卡视觉；U63 助眠视觉；U65–U67 设置/关于/诊断视觉；U12/U18 范围无障碍；**正式包配置**：`JZ_UI_TUNING` 移除（G31 正式态 0 define）、`Version.xcconfig` → 2.5.2(4)、M5/M8 场景版本钉值同步。本机 28 闸+28 考绿（111.0s）、48 个改动 Swift 文件 tree-sitter 语法 0 ERROR。**`probe/ui-stage2`**（只含 probe 分支的 `.github/workflows/ui-probe.yml`，4 子集并行）运行中；**v3 全量待推**；run94（`853189d6`）simulator 仍在跑。老板调参 JSON 未到 → 按现存默认值（=旧版实测参数）定稿。
- 2026-12-20 22:12：run94（`853189d6`）gates/logic/ipa 已绿、simulator 跑中；ipa 产物归档 `evidence/v3-UI-S2/ipa/JZ-Music-v2.5.1-853189d-r94-ios-unsigned.{zip,ipa}`（Info.plist 实测 2.5.1(3)，仍是 build 3 版本号）；新建 `.tmp_run_result.ps1`（按 run 号抓 jobs/日志/失败用例/artifact 列表，`-Download` 抓 simulator 工件）备用。
- 2026-12-20 22:05：**run86 simulator 产物终于抓全**（`curl -C -` 断点续传）：`evidence/v3-UI-S1/ci/r86-simulator-evidence.zip`（16,773,018 字节，与 artifact API `size_in_bytes` 一致；sha256 `87bf7ba95bed3b02…`；`testzip` 无坏块）→ 解压 `evidence/v3-UI-S1/simulator/`（68 png + 7 log，含 `launch/splash.png`、`tuning/{cover,lyrics,chrome}.png`、`build/v3-uitest.log`（`Executed 119 tests, with 2 failures`）、`build/a1-drill-result.log`）。S1 索引已改：裁判条件 2（日志/截图回填）满足；条件 1（run86 0 failed）仍不满足。run94（`853189d6`）仍在跑（gates ✅，logic in_progress）。本机 28 闸+28 考在 `853189d6` 树复跑全绿（113.1s）。
- 2026-12-20 21:53：把本地 10 笔推上（`77d15672..853189d6`）→ **run94 排队**；run93（`77d15672`）gates/logic/ipa 绿，simulator 未跑完即被 run94 并发取消（无 UI 结论）。现远端 = 本地 = `853189d6`，本地无未推代码；等 run94 出全量 UI 结果后回填 S2 索引/证据并处理红。
- 2026-12-20 21:51：本机新落（未推）：**U18 动效门审计**——全仓扫 `.animation/withAnimation/.transition` 未引用 Reduce Motion 的文件只剩 `DownloadRow.swift`（`DownloadHeader` 歌手胶囊选中 spring）与 `JZMusicApp.swift`（开屏 `.transition(.opacity)` 无动画上下文）；修前者（`MotionPolicies.chipSelectResponse/Damping` 0.28/0.86 + `reduceMotion ? nil : spring`）。G01/G06/G12 + parse 绿。**run93 simulator 仍在跑**（gates/logic/ipa 已绿）。
- 2026-12-20 21:46：本机新落（未推，小批）：**搜索联想浮层过渡**（`MotionPolicies.suggestionPopResponse/Damping` 0.34/0.90；`SearchScreen` 以 `suggestions.count` 触发 `.animation`，面板 `.transition(.opacity + move(top))`，Reduce Motion 只淡 `reduceMotionFade`）；**关于页版本号 / 诊断页条数等宽数字**（U66）。G01/G06/G12 + parse 绿。
- 2026-12-20 21:43：本机新落（未推）：**下载面板 1.8s 自动收起**（`624a1c1f`：`DownloadModel.scheduleAutoDismissIfNeeded`，仅在本次下载进入 downloading/verifying/completed 后起 1.8s 计时（`MotionPolicies.downloadPanelAutoDismissSeconds` 首次接入）；失败/待确认/选档不关；`closePanel` 取消计时）；`apply` 里调用，监听流更新即触发。G01/G06/G12 + parse 绿。
- 2026-12-20 21:40：**已推 13 笔 → run93 pending**（再推前不动远端）。本机新落（未推，小批）：U24 发现搜索胶囊右侧「四家一起找」（`DiscoverCopy.searchCapsuleHint`）+ U28 失败三角 `Palette.warning`（旧版橙三角；首页失败行/歌单子行/列表失败态三处）；`swift test` 1536/0。**推迟的决定**：U25 首页热歌/B 站「3 行/页 + 圆点」会打破现断言「首页 21 行存在」的 DiscoverUITests（`waitForHomeRows(... expected: 21)` 等 4-6 处），需连同用例一起改，单独一批做。
- 2026-12-20 21:36：把本地 13 笔合批推上 `v3/m5-library`（`b5f9b4c3..77d15672`）→ **run93 pending**；run92（`b5f9b4c3`）simulator 未跑完即被同分支并发取消（其 gates/logic/ipa 已绿 = `b5f9b4c3` 编译通过）。推前本机 28 闸+28 考全绿（109.7s）。推送内容：搜索联想条数去重、队列弹层 detent、助眠触觉 + 按压/分类动画、最近行心形、设置清空系统 `.alert` + 用例重写、识曲结果卡对齐、S2 证据索引、文档。
- 2026-12-20 21:34：本机新落（未推）：**U61 识曲结果卡对齐**（64 封面 + 行内 32pt `play.circle.fill` 朱砂播放键（44 命中区）+ 17pt semibold 标题；`JZUI.Typography.cardPlaySymbol`）；新建 `evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md`（阶段 2 证据索引：已推/未推提交、逐项落地、未验清单）。G01/G06/G12 绿。
- 2026-12-20 21:30：本机新落（未推）：**U70 清空二次确认系统化**（`57be08a4`：`SettingsScreen` 用 `.alert(alertTitle, isPresented:)` + `requestClear` 标题快照；确认键 `role: .destructive` 系统红；删自绘 `SettingsConfirmOverlay`（`SettingsClearCopy` 文案入 SupportViews）；`SettingsUITests` 4 组 + `RecognizeUITests` 1 组用例重写为 `app.alerts` + 新 `answerClearAlert(containing:confirm:)` 助手）。闸 28+28 绿（108.4s）。**已知口径变更**：`settings.confirm*` 标识随自绘遮罩一起删除，文档/旧用例不再引用。
- 2026-12-20 21:25：本机新落（未推）：**U29 最近播放行心形常显**（`2507a1a7`：`DiscoverHomeSections` 传 `favorites` → `RecentPlaysScreen` 行给 `recent.row.favorite` + 用例）；**U63/U64 助眠按压与切换动画**（`da988431`：Sleep 14 处 `.plain`→`.jzPress`；分类条/声音网格按 `SleepMetrics.stateAnimation` 过渡，Reduce Motion 直切）。G01/G06/G12 单跑绿。run92 仍 in_progress。
- 2026-12-20 21:22：本机新落（未推，等 run92）：**U47/U68 队列弹层** medium/large + 拖动条 + 纸底（`84fa575f`，`PlayerScreen` 的 `.sheet`）；**U64 助眠触觉**按旧版补齐 11 处（定时/关定时、整类下载/清缓存、应用组合/删组合、开层/关层、重置混音、保存组合；`f40f2c1c`）。闸 28+28 绿（106.0s）。**未做**：U63 助眠视觉/按压/分类动画；更多/音源 sheet detent；系统确认。
- 2026-12-20 21:16：run91（`d3d23e85`）**ipa 编译失败**：`DiscoverListScaffold.swift:276 cannot find 'locateNotice' in scope`（删了 `locateNotice` 状态但漏了 noMatch「清空搜索」里的一处赋值）→ 修（`b5f9b4c3`），与搜索页视觉、危险色/遮罩批次一并推送 → **run92 排队**（`b5f9b4c3`；run91 取消）。本机另落 `c5980505`（联想条数复用 `SearchPagingPolicy.suggestionLimit`，删掉页面里重复的 8）——未推，等 run92 结果后合批。
- 2026-12-20 21:14：本机新落（未推）**U70/U68 危险色/遮罩批次**（`af2a665b`：`Palette.danger` 系统红 + `JZDangerButton`；设置清空胶囊红字/红 10% 底、确认清空与下载批量删确认改红；设置/下载确认/下载面板遮罩统一 0.45）；闸 28+28 绿（108.5s）。**未做**：设置/关于其它视觉、系统 `.alert` 确认（仍自绘遮罩，需同步改设置 UI 用例）、队列/更多/音源 sheet detent。run91 仍在 simulator。
- 2026-12-20 21:08：run91（`d3d23e85`）gates/logic 已绿、simulator/ipa 进行中。**本机新落（未推，等 run91 后合批）**：搜索页 U32/U34/U36/U37（`bb8da068`：胶囊搜索框、4 范围胶囊替换系统 Picker、联想浮层 ≤8/≤330、5 行骨架、结果态定位接 `JZListLocator`、到底文案「已经到底了 · 共 N 首」；`SystemSurfaceUITests` 范围选中判定适配胶囊；`SearchFocusUITests` 改走 JZ_DEMO + 新 2 条用例）。本机闸 28+28 全绿（107.8s）。
- 2026-12-20 21:04：**run89（旧 `v3/ui-stage2` @`cec84bf9`）= 122 过 / 2 败**：B 站第 5 行（该分支没有小步拖动修法，已预期）+ **R4 新用例** `testStatusLineAndSelectionCircleAreTappable` 断言写错文案（状态行是 `FailureCopy.downloadDone`「下载完成」，用例写「已完成」）→ 已改用例（`d3d23e85`）。因为 run90（`8cf3a0c5`）同样含这条错用例，**推送 `d3d23e85` 取消 run90、重跑 run91**（合并树 + U62/下载触觉 + P7 + Toast/ListLocate 定位 + R4 用例文案）。本机：28 闸+28 考全绿、JZCoreKit **1536/0**（新增 ListLocate 5 条；同专辑同时长不得算同一录音的坑已由单测钉住）。**定位引擎已统一到 `JZCore.ListLocate`（发现列表/收藏共用）**；搜索/下载的定位接入待做。
- 2026-12-20 20:46：`v3/ui-stage2` 已并入 `v3/m5-library`（merge `8cf3a0c5`：P6、R4/R5/R6/R11、收藏/下载 96 头图、B 站小步拖动）+ run86 元数据/口径；**run90 已推送验证**（`8cf3a0c5`，与 run89/`cec84bf9` 并行；run89 仅作早期信号）。本地已落、**未推（等 run90 结果后合批）**：U62 识曲四拍触觉 + 结果卡入场 0.42/0.86 + 舞台图标 replace/stagePop + 下载开始触觉（`4905f2fc`）；**P7 双击歌词空白/头部/黑底回封面 + 用例**（`c6d88bbb`）；本机 28 闸+28 考全绿（113.4s），JZCoreKit **1531/0**（首轮 1531/1 未捕获到红例、次轮全过——CI logic 复核）。
- 2026-12-20 20:40：**run86 出结果——gates/logic/ipa 绿，UI 119 条 = 117 过 / 2 败**（`testBilibiliUnresolvedSeedKeepsRowAndMessage` 第 5 行：`reveal` 快速 swipeUp 甩过目标行 → 小步拖动 `d7fe07aa`；`testNeteaseSubRowCloseKeepsSquareNeteaseSource` 查询超时 204.6s，run85 同例过 → 按抖动记）。`launch/splash.png` + `tuning/*.png` 已产出。**阶段 1 不再单独重跑**，以 `v3/ui-stage2` 并入后的全量 0/0 收口。阶段 2 分支已含：P6、R4/R5/R6/R11、收藏 U51（`fd08dc15`）、下载 U55（`d6db7314`：96 渐变头图 + 曲数·时长·体积摘要 + 歌手胶囊条 + JZCore 时长投影/单测）、按钮 `.jzPress`、B 站小步拖动；本地未推（run89 还在跑，避免同分支并发取消）。
- 2026-12-20 16:40：草案写入；等阶段 1 调参反馈 + UI 全量绿。阶段 1 测试包：[`evidence/v3-UI-S1/`](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md)；老板指南：[`v3-UI-test-guide.md`](v3-UI-test-guide.md)。
- 2026-12-20 19:20：阶段 1 build3（89759f93/run86）gates/logic(rerun)/ipa 绿、UI 119 条进行中；**独立裁判：有条件可交付**（唯一条件 run86 0/0 + 回填 + Tuning 三张截图）；裁判 R4/R5/R6 列阶段 2 首批补丁；R8 文档已修。`v3/ui-stage2`（P6，6fb6ae85）run88 进行中；**其余阶段 2 待 build3 全绿 + 老板调参后开工**。

- 2026-12-20 19:15：**阶段 2 首批补丁落码（`v3/ui-stage2`，合并到 run89 验证）**：P6（见下）+ **R4** 下载行整行命中区（状态条可点、编辑勾选圈 44pt Button；同一 `JZRowActionGate`；文件丢失行状态文字不抢「重新下载」）+ **R5** 跨行连点全局只留最后一次（`JZRowActionGate`，旧 `RowTap.pending` 同款）+ **R6** 调参「恢复默认」改为只重置当前这一块 + **R11** 清理（`DesignTokens.playerArtist 20` 注释、`RowButton`/`VisualPolicies` 亮带注释、`SplashUITests` 头注释）+ 新增 `testStatusLineAndSelectionCircleAreTappable`。
- 2026-12-20 18:50：**P6 阶段 2 首批已落码**（`v3/ui-stage2` 分支，待全量回归）：`PlayerModel.play`/`playAll` 起播成功自动开播放页、`shuffleAll` 不开；识曲 `RecognizeModel.play*` 返回成功 + `RecognizeScreen.onOpenPlayer`；新增/改动用例：Discover 严格 helper + 随机不自动开、Downloads 点行、Favorites 点行/搜索行、识曲 5 处；Heartbeat 慢机抖动 timeout 4s→10s。
- 2026-12-20 17:22：阶段 1 探针 run1（35 条）29 过 / 6 败，根因已收口（下载行 92→约 72、行延迟仅点歌/开页、开屏 AX 折叠、调参面板 contain、歌手 20/进度 4、ReduceMotion 补齐、冷启动深链等开屏）；探针 run2 验证中；run85 全量 UI 仍在跑（build 2 有已知问题，将被 build 3 取代）；独立审查 `evidence/v3-UI-S1/review-stage1.md`、文档回填（需求/FR-TRACE/架构/旧稿）、28 闸+28 考全绿已完成。**阶段 2 仍未开工**；等 build 3 全量绿 + 裁判 + 老板调参 JSON。

---

## 6 当前交接点（2026-12-20 22:16，会话接续用）

> **历史快照注（2026-12-20）**：本节是 22:16 的交接快照，保留当时事实不改；其后 23:00 收尾批 **`e990a095`** 已落码（U21/U25/U52/U47/U56–U61/U63/U65–U67/U12/U18 + 正式包配置；后随最终候选 `9b820ede` 推上），§6.3 所列 U25/U21/U52/U47/U68/U56/U12/U18 与「去调参开关/升版」均已在 `e990a095` 完成；最终被验 commit `881bdb21` 的 **run #102 四绿（136 条 UI / 0 failed / 0 skipped）**、**首轮裁判对 run #98 有条件 PASS（§0–§6，审计轨迹）；第二轮复审 PASS（§8，2026-12-21；C1–C5 全部闭合、最终包可交付）；已交付（最终包 2026-12-21 10:10:36 发 IPA 发布群：`om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36C979D89FB20D0F79C51CABD3`）**、**真机 0 验**；首轮 run98（`9b820ede`，134/0/0）证据保留。最新状态以 **§5 10:15 行** 与 [S2 证据索引](../../evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md) §1.1/§2/§3 为准；**仍未做/已知限制**：U42 缓冲段、U26/U28 余项、U57、U59 部分、U68 其余 detent、U19 其余 Toast、U23、U13 剩余 `.plain`、U14/U15/U16/U34/U37/U33/U58/U44/U69/U70 其余；R8/R9 测试缺口、R10 截图缺口；**U21 同型边缘（播放诊断页/搜索历史切 Tab 重入仍可能不重读；下一包补）**；R14 `check_ipa_identity` 仍人工（非阻断）。

> 状态（22:16 历史快照）：**当时阶段 2 进行中，未交付**。证据索引：[`evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md`](../../evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md)（随每轮更新）。判据、逐项落地、未验与风险都写在那里；本节只写「停在哪、怎么续」。

### 6.1 停在哪

- 远端 `origin/v3/m5-library` = **`853189d6`**（21:52 推），run94 正在验证：**gates ✅ / logic ✅ / ipa ✅；simulator 跑中**（约 21:57 起，通常 ~90 分钟）。
- 本地领先 4 笔，全部是证据/文档（**无代码**）：`19152df9`、`bea55fab`（run86 产物归档 36MB）、`76e04eac`、`e7317072`（run94 IPA 归档）；本地工作树干净。
- 已归档：`evidence/v3-UI-S1/ci/r86-simulator-evidence.zip` + `evidence/v3-UI-S1/simulator/`（run86，68 截图+7 日志）；`evidence/v3-UI-S2/ipa/JZ-Music-v2.5.1-853189d-r94-ios-unsigned.{zip,ipa}`（run94 IPA，Info.plist 实测 2.5.1(3)）。
- 上一轮 CI 结论：run92/run93 的 simulator 都被同分支后续推送并发取消（无 UI 结论；它们的 gates/logic/ipa 均绿）。run94 是**首次覆盖目前全部已落内容**的全量 UI。

### 6.2 怎么取 run94 结果（命令）

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .tmp_run_result.ps1 -RunNumber 94            # jobs 状态 + artifacts 列表
pwsh -NoProfile -ExecutionPolicy Bypass -File .tmp_run_result.ps1 -RunNumber 94 -Download  # 完成后抓 simulator 工件
```
- simulator 完成后：job 日志存 `evidence/v3-UI-S2/ci/run94-simulator.log`，脚本直接打印 `Executed N tests` 与失败用例行；工件续传下载到 `evidence/v3-UI-S2/ci/run94-simulator-evidence.zip`（网络易超时，失败就 `curl -C -` 重试到字节数 = artifact `size_in_bytes`）。
- 绿：解压到 `evidence/v3-UI-S2/simulator-r94/`，S2 索引 §1 改结论 + 挑 `launch/splash`、`tuning/*`、收藏/下载/搜索新页截图；`evidence/v3-UI-S2/` 补 `ci/`。红：按失败用例名归类（此轮首次验：系统 `.alert` 用例、队列 medium detent、助眠 `.jzPress`、最近行多心形、识曲结果卡、U24/U28、下载面板自动收起、联想过渡）。

### 6.3 还没做的（按建议顺序）

1. **run94 收口**（见 6.2）；若红先修再推（推前 `run_all.py` 28+28，本机已 113.1s 通过于 `853189d6` 树）。
2. **老板调参 JSON**（未到）：到后落码 → 去 `JZ_UI_TUNING` 开关（正式包隔离 R7）→ bump `Version.xcconfig`（现 2.5.1(3)；测试未硬编码版本串）→ 出正式包 → 证据 → 独立裁判。测试指南 §6「下一版（未发）」已写清 build 3 之后的阶段 2 行为变化；发下一版前把 §6 合进正文并改头部版本。
3. **剩余视觉/行为**：U25 首页热歌/B 站「3 行/页 + 圆点」（需同步改 `DiscoverUITests` 的 `waitForHomeRows(expected: 21/20)` 与「第 5 名」断言，`TabView(.page)` 方案见旧 `DiscoverView.PagedRows`）；U21 Tab 保活（现有用例断言非当前 Tab 的 `screen.*` 不存在，风险最高）；U52 收藏滚动位置记忆；U47/U68 更多=系统 Menu / 音源 sheet detent；U56 下载行质量行/状态点；U12/U18 无障碍全量走查（AX5 大字/44pt/Reduce Motion 真机）；U19 其余 Toast 来源（收藏 2.4s、发现 flash 1.4s）。
4. **阶段 2 证据包**：`evidence/v3-UI-S2/` 目前只有索引 + run94 IPA + run86/run94 索引用；需补 run94 四绿日志/工件/截图、真机段（M8-S1 真机清单，最终包集中跑）、独立裁判文件（阶段 1 裁判为「有条件可交付」，条件见 `evidence/v3-UI-S1/judge-stage1.md`）。

### 6.4 不要做 / 坑

- **有 run 在跑时不要推该分支**（`cancel-in-progress` 会取消它并丢掉 UI 结论）；一次推送只带一个可验证集合。
- 删/改符号前先 grep 全仓旧名归零（run91 教训：`locateNotice` 残留导致 ipa 编译红）。
- `settings.confirm*` 标识已随自绘遮罩删除（系统 `.alert`）；`settings.confirm.title` 的对应断言在 `SettingsUITests.answerClearAlert` / `RecognizeUITests`。
- 同一事实保持单一真源：定位用 `JZCore.ListLocate`；时长投影 `DownloadListQuery.completedSeconds`；联想条数 `SearchPagingPolicy.suggestionLimit`；动效用 `MotionPolicies`。
- 旧版 `ios/` 只读；本会话未动。

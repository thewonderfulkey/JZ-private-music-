# v3-UI 对齐片 · 阶段 2 计划（待阶段 1 调参定稿 + UI 回归绿后开工）

> 状态（2026-12-20 16:40）：**草案**。阶段 1 测试包已交付（`evidence/v3-UI-S1/`）；等老板真机测试/调参 → 阶段 1 调参落码、UI 全量绿；然后按本文件推进阶段 2。
> 依据：[`v3-UI-ALIGN-INVENTORY.md`](v3-UI-ALIGN-INVENTORY.md)（U01–U71、K01–K12、N01–N09、P14 六门）、[`v3-UI-plan.md`](v3-UI-plan.md)（边界/判据/调参数据流）。
> 原则不变：**只动观感/动效/手感/纯前端交互；不改底层逻辑、不动 `ios/`、不丢 v3 新增（K01–K12）与既有测试标识/流程；旧设计稿已作废项不抄（N04–N07）**。

---

## 0 开工前提（缺一不开工）

1. 老板调参 JSON 已落码：`PlayerVisualTuning`/`LyricVisualTuning`/`ChromeVisualTuning` 默认值定稿；`JZ_UI_TUNING` 从 `Package.swift` 移除；正式包不编译调参入口/不读写 `ui-tuning.json`。
2. 阶段 1 UI 回归绿（118 条）或红项已修；`simulator/` 截图已导出并归档到 `evidence/v3-UI-S1/`。
3. M8-S1 人工段与本片合并：新包整批重跑（不补旧包）；旧证据在最终报告标注作废/替代。

---

## 1 阶段 2 范围（按屏拆；每屏一个可独立验证的提交）

| # | 屏/面 | U 项 | 主要文件（JZFeatures，展示层） | 关键点 | 风险/注意 |
|---|---|---|---|---|---|
| 2.1 | 发现页 + 详情 | U25–U29、U31、U24（保留月亮） | `Discover/Home/*`、`Discover/Shared/*`、`artist/playlist` 详情 | 热歌/B站 3 行分页 + 圆点；品牌标 96；定位滑行+高亮+Toast；刷新/失败/骨架视觉；行已 52/72；保留现有逻辑/标识 | 分页是纯前端切片（不改数据）；定位要滑行 7 行/0.38s/1.6s 高亮；测试 `DiscoverUITests` 大量行定位/顺序断言 |
| 2.2 | 搜索 | U32–U34、U36、U37、U38（P6） | `Search/*` | 胶囊搜索框 + 4 范围胶囊 + 联想浮层（≤8/≤330）+ 5 行骨架；结果行徽章（数据缺→本轮可不做，其余封面/平台/心形/行高/亮带）；定位；流式历史；点结果行自动开播放页（P6） | 搜索焦点/键盘用例 `SearchFocusUITests`；自动加载保留（U36 C）；无源/隐藏不做（N03） |
| 2.3 | 收藏 / 最近 | U51–U53、U38（P6） | `Library/*` | 96 渐变头图「我的收藏」+ 头图内「我喜欢的音乐」；播放全部/随机/搜索/定位；空态；行亮带/定位高亮/滚动记忆；点行开页；最近页行心形常显 | 滚动记忆用 `SceneStorage`/视图状态（不改库）；P6 自动开页影响 `FavoritesUITests`/`DiscoverUITests`/`RecognizeUITests`（P6 例外待核）；验证标题文案用例 |
| 2.4 | 下载 / 本地库 / 编辑 / 导入 | U55–U60、U38 | `Download/*`、`Import/*`、`LocalLibrary/*` | 96 头图 + 摘要（曲数/时长/体积/路径）+ 歌手胶囊条；行质量行/文件状态点（**先在 DownloadModel/Item 暴露真值，不造第二套**）；工具栏 5 项视觉；编辑/自检/批量写回视觉（封面预览/颜色图例/危险色）；下载音质弹层至少过渡/圆角/遮罩 | 下载/编辑/写回流程 M5 已验 → 只换视觉；左滑/长按/编辑多选用例多；`Apply` 改动影响 `DownloadsUITests`/`ImportMetadataUITests`/`SettingsUITests` |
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
- F1：老板调参落码 + `JZ_UI_TUNING` 移除；正式包无调参入口/无 `ui-tuning.json` 读写（IPA 字符串/包内核验）。
- F2：逻辑测试 ≥ 当前基线 + 新增策略测试；静态闸（含新 UI 闸）；旧线冻结；全量 UI 0 失败 0 skip。
- F3：6 道 UI 验收门（P14 / 清单 §7）：令牌门、图标/开屏门、动效/反馈门、无障碍门、视觉走查门、出包资源门。
- F4：证据包 `evidence/v3-UI-S2/`（CI 四绿、simulator 截图、真机截图/录屏、调参前后对照、旧/新并排）+ 独立裁判 PASS。
- F5：文档回填：FR-TRACE（FR-APP-001/002/003/005/006/007/009、NFR-UI 1–6、FR-SRCH-009/013、FR-APP-005 等）；需求文档（开屏时长、收藏标题、点行开页、歌词当前行、偏移 ±200/±2000、4s 回位、Tab 保活）；架构「原型已评审」更正；旧设计稿作废标注（D-10/D-12/N-*）；计划状态；M8-S1 人工段合并/旧证据标注。
- F6：最终测试包（正式版：移除调参开关；版本号按发布定）+ 老板验收；之后 iPad M8-S2 → M9。

**新增 UI 闸（建议在阶段 2 落地，先写红）**
- G30 资源门：`AppIcon.appiconset` 必须含 1024 PNG 且 Contents.json 指向；`LaunchScreen.storyboard` 存在、Info 有 `UILaunchStoryboardName`、无空 `UILaunchScreen`；开屏/启动纸底 asset 存在；缺则红。
- G31 调参隔离门：正式构建（无 `JZ_UI_TUNING`）不得出现调参入口/`ui-tuning.json` 字符串（脚本可检查 `Package.swift` 无 `.define("JZ_UI_TUNING")` + IPA 字符串；测试包例外参数）。
- G32 主色单源门：JZFeatures/JZUI 不得硬编码青绿/旧色值；`AccentColor` 明暗与 `AppearanceTheme` 一致；危险色单独红令牌。
- （按需）G33 动效/触觉门：关键组件必须走 `PressTiming`/`MotionPolicies`/`Haptics`，不得散落魔法时长（可在评审后补）。

---

## 3 执行顺序（建议；每步可独立回退）

1. **阶段 1 收尾**：UI 全量绿 → 截图/录屏归档 → 评审 Top 风险修 → 老板调参落码 → 去 `JZ_UI_TUNING` → 出「阶段 1 定稿包」（可选，或直接并入阶段 2 最终包）。
2. **2.8 弹层/状态/Toast/危险色**（共享层先定，后面各屏复用）→ **2.7 设置/关于**（危险色/系统确认先落）→ **2.2 搜索**（P6/定位/联想）→ **2.3 收藏/最近**（96 头图/滚动记忆/定位）→ **2.4 下载/本地库**（96 头图/行质量/状态点真值/弹层）→ **2.1 发现/详情**（分页/品牌标/定位/骨架）→ **2.5 识曲** → **2.6 助眠/侧栏**。
3. **P6 点行自动开页**：集中在共享调用点（`SongRow`/Discover rows/Rows）与 `RootShellView`；单独提交 + 更新受影响 UI 用例（Recognize 例外按旧版/老板口径再核，默认保持识曲结果不自动弹？——开工前对照旧版 `RecognizeView` 再定，写进判据）。
4. **Tab 保活**：单独提交（壳结构），单独回归；先做「已访问 Tab 保活 + 0.26 交叉淡变/首访 0.22」，不做无关重构。
5. **无障碍/Reduce Motion 收尾 + 新闸 + 文档 + 证据 + 裁判 + 最终包**。

---

## 4 风险（阶段 2）

1. **P6 自动开页**会改多条 UI 用例（Discover/Favorites/Downloads/Import/SystemSurface 等）→ 先改共享调用点、再按新行为更新预期；Recognize 例外先对照旧版；每步跑相关用例，最后全量。
2. **Tab 保活**可能让页面 `task/onAppear` 只跑一次（刷新/搜索重入/睡眠路径）→ 需核对各页 `onAppear`/`task(id:)` 语义；风险最高，单独提交 + 单独回滚点；若成本过高，可按老板口径只保「已访问 Tab 的滚动/搜索输入」，详情栈仍用值路由。
3. **96 头图/大标题**改变各页首屏高度 → 依赖滑动的 UI 用例需核对 `maxSwipes`；只改用例滚动，不改业务断言。
4. **下载文件状态点**若需 5 态，先在 `DownloadItem`/`DownloadModel` 暴露现有真值（文件缺失/对齐/体积），不造第二套状态；与 G18 单一源一致。
5. **定位/Toast/滚动记忆**是纯前端状态，但别写进 `LibraryStore` 等真值源；放视图/`SceneStorage`；与 G17/G18/G21/G22 保持绿。
6. **时间**：全量 UI ~100 分钟/轮；阶段 2 每步先跑门禁/小集（模拟器本地无 Mac）只能靠 CI → 合并提交、减少全量轮次；预期 2–4 轮全量。

---

## 5 状态行

- 2026-12-20 16:40：草案写入；等阶段 1 调参反馈 + UI 全量绿。阶段 1 测试包：[`evidence/v3-UI-S1/`](../../evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md)；老板指南：[`v3-UI-test-guide.md`](v3-UI-test-guide.md)。

# 阶段 2 落点速查（旧版代码 → v3 文件；开工前先读，避免重新盘点）

> 配套：`docs/dev/v3-UI-phase2-plan.md`（范围/判据/风险）、`docs/dev/v3-UI-ALIGN-INVENTORY.md`（U 表逐项）。
> 本文只记「旧版在哪、长什么样、v3 要保留哪些标识」，不是新需求；冲突以需求文档/U 表为准。

## 1 收藏页 96 渐变头图（U51/U52）

- **旧版**：`ios/JZMusicHelper/Views/LibraryView.swift`
  - `stickyListHeader`（L172-179）：`header` + `SongHeaderSearch`（占位「搜歌名 / 歌手 / 专辑」，显示过滤后/总数）。
  - `header`（L183-233）：`HStack` = 96×96 圆角卡（`LinearGradient(vermilion 0.85 → 0.45, topLeading→bottomTrailing)` + `heart.fill` 34pt 白；`accessibilityHidden`）+ 右侧 `VStack`：`Text("我喜欢的音乐")` `.title3.bold`、`Text("N 首 · 收藏即得")` `.footnote.secondary`、疑似重复胶囊（有重复时：`rectangle.stack.badge.minus` + `疑似重复 N 首`，vermilion 10% 底/25% 边，minHeight 28）；下方 `PlayAllButtons`（播放全部/随机）。
  - 导航标题：`.navigationTitle("我的收藏")`（L150）。旧版无「定位」按钮（v3 保留 `favorites.locate`，按 v3 功能保留）。
- **v3 现状**：`JZFeatures/Library/FavoritesScreen.swift` 固定 header：`screen.favorites`（Text「我喜欢的音乐」34pt）+ `favorites.count` + `favorites.playAll/shuffle/locate`（capsule 按钮）+ `favorites.search`（G07：必须在 List 外、不能条件包裹）。
- **阶段 2 目标**：
  - 大标题 34「我的收藏」（保留 `screen.favorites` 在 Text 上；U51 拍板文案）→ 头图行：96 渐变卡（`heart.fill`）+ 「我喜欢的音乐」+ `favorites.count`（「N 首」）；`favorites.playAll/shuffle/locate` 保留（可放头图下方一行）；`favorites.search` 保留。
  - 疑似重复：v3 未做（N02），本片不新增；旧代码仅作参考。
  - 空态：`favorites.empty` 保留；头图仍显示（0 首）。
- **测试注意**：`FavoritesUITests` 用 `screen.favorites`、`favorites.count`、`favorites.row`、`favorites.empty`、`favorites.search`、`playAll/shuffle/locate`；头图变高后 `reveal`/`waitForExistence` 以可见为准；`testEmptyFavoritesShowsGuidance` 清空循环用 `favorites.row.favorite`，头图高不影响（行仍可达）。`RecentPlaysScreen` 不在本块。

## 2 下载页 96 渐变头图 + 摘要（U55/U56）

- **旧版**：`ios/JZMusicHelper/Views/DownloadsTabView.swift`
  - `header`（L1008-1082）：`HStack` = 96×96 圆角卡（`LinearGradient(vermilion 0.85→0.45)` + `arrow.down.circle.fill` 34pt 白）+ 右侧 `VStack`：「我的下载」`.title3.bold` + `headerSummary`（`.footnote.secondary`，`lineLimit(2)`：曲数·时长·体积·已显示）+ 播放全部/随机胶囊（`.footnote`，minHeight 34，paperElevated 底/10% 边；`finished.isEmpty` 时 disabled；播放全部→`playAll`，随机→`playAll(shuffle:true)` 只起播不自动开）。
  - 下方：文件夹图标 + `DownloadLocation.currentPathText` + `·` + `DownloadPathRules.foldersSummary`（caption2 tertiary，单行）；`artistFilterBar`（歌手胶囊横滑）。
  - 旧头图下 `sectionHeader`：「已下载（N · 已显示 M）」等分组标题；行高约 72（封面 44-48 + 标题/副行 + 右侧「时长/音质·体积」两行）。
- **v3 现状**：`JZFeatures/Download/DownloadRow.swift` 的 `DownloadHeader`（L296+）：`screen.downloads`（Text「下载」34）+ `downloads.count`/`downloads.size` + `downloads.saveLocation`/`downloads.path`/`downloads.edit` + `downloads.playAll`/`downloads.shuffle`/`downloads.artistFilter`/`downloads.unresolved` + `downloads.search`；列表 `DownloadsScreen.sectionList`（3 组：进行中/已完成/失败）；行 `DownloadRow`（R4 已扩整行命中区）。
- **阶段 2 目标**：
  - 96 渐变卡（`arrow.down.circle.fill`）+「我的下载」+ 摘要（`downloads.count`/`downloads.size` 保留，摘要可合并显示「N 首 · 时长 · 体积」）；`downloads.playAll/shuffle` 保留（可放头图右侧/下方，disabled 逻辑沿用）；`downloads.saveLocation`/`downloads.path` 保留（保存位置胶囊 + 路径单行）；`downloads.edit`、`downloads.unresolved`、`downloads.artistFilter`、`downloads.search` 保留（v3 功能，不可删）。
  - **文件状态点 5 态**：先看 `DownloadItem`/`DownloadModel` 现有真值（`fileMissing`/`status`/`failure`/`actualQuality`/体积），不造第二套；缺真值的态不做。
  - 行内质量/状态：保持 `downloads.row.status`/`.progress`/`.redownload` 标识；不嵌套按钮；R4 命中区保留。
- **测试注意**：`DownloadsUITests` 用 `screen.downloads`/`downloads.count/size/saveLocation/path/edit/playAll/shuffle/artistFilter/unresolved/search/row/row.status/row.progress/row.redownload/group.*/deleteSelected/deleteConfirm`；`ImportMetadataUITests` 用 `downloads.more`/`downloads.import/storageAudit/writebackSelected/row.edit/row.alignment`。头图变高后 `revealRow` 可见带（当前 `top=250/bottom=app.height-180`）要按新 header 高度复核（必要时改用「滚到 `isHittable` + 连续调整」或按 header 底边动态算）。
- **旧「我的下载」摘要**：`headerSummary`（L1166+）读 `finished` 数/时长/体积/已显示；v3 `DownloadModel.completedCount/completedBytes` 已有；时长可由 `playableTracks` 计算（纯前端投影，不造新源）。

## 3 搜索页（U32-U34/U36-U38）

- **旧版**：`ios/JZMusicHelper/Views/SearchTabView.swift`（行点击 `RowTap.afterHighlight` + `showPlayer=true`，L425-429）；搜索框/范围/历史/联想见 `docs/dev/v3-UI-ALIGN-INVENTORY.md` U32–U38 与旧截图 `old/search*.jpg`。
- **v3 现状**：`JZFeatures/Search/*`（`SearchScreen`、`SearchHeader`、`SearchResultRow`）；标识：`search.entry`/`search.field`/`search.submit`/`search.clear`/`search.scope`/`search.status`/`search.failed`/`search.result.row`/`search.result.favorite`/`search.history.*`（以旧测试为准）；`SearchFocusUITests` 守焦点；G07 禁 TextField 进 List/条件。
- **阶段 2**：胶囊搜索框 + 4 范围胶囊 + 联想浮层（≤8/≤330ms）+ 5 行骨架；结果行徽章（数据缺→不做）；定位（U34）+ 无源（N03 不做）；G07/焦点用例必过。
- **注意**：P6 已落码（搜索行 auto-open 已由 `FavoritesUITests.testTappingSearchResultRowAutoOpensPlayer` 覆盖；`SystemSurfaceUITests` 搜索 Intent 不自动开）。

## 4 设置 / 关于（U65–U67/U70）

- **v3 现状**：`Settings/SettingsScreen.swift`（11 组；`reveal` 滑动；`settings.<id>` 标识）、`SettingsModel`、`AboutScreen`/`DiagnosticsScreen`；`SettingsUITests` 11 组/9 下线项/外观/字号/数据清理；关于页/诊断入口 `about.*`。
- **阶段 2**：大标题 34 已有；补危险红令牌（与朱砂区分）+ 系统确认（危险动作：清空歌词缓存/播放缓存/数据清理/取消收藏等；保留标识与流程，先查测试对 `deleteConfirm`/`alert` 的断言）；关于/诊断套旧版视觉（保留结构/文案/导出诊断）。
- **注意**：`SettingsSectionStorage.swift`/`SettingsSection*` 拆分；G06 类型行数；`FailureCopy` 错误文案保持；`SettingsUITests` 的 `reveal` 上限。

## 5 通用注意（本轮踩过的坑）

1. **行高/头图变高 → 测试滚动辅助**：`revealRow`（Downloads）要滚到 `isHittable`+可见带；Discover 用 `reveal`/`revealAndTap`（按 `midY` 判方向）；改高度后先跑对应套件。
2. **根 `.buttonStyle(.jzPress)` 会传进 `swipeActions`**：左滑按钮/系统弹层按钮必须显式 `.buttonStyle(.automatic)`（或 `.plain`，按旧版）；新增 `swipeActions` 同步。
3. **XCUITest 对 SwiftUI `accessibilityHidden` 隐藏树不敏感**：开屏「不可读」只能真机 VoiceOver 验；模拟器验 `isHittable`；不要把「树里看不到」当验收。
4. **Menu 弹出项在可点前已入 AX**：等 `isHittable` 再 tap（`ImportMetadataUITests.openMoreMenu`）。
5. **`JZRowActionGate`**：行延迟全局只留最后一次（R5）；新增行内命中区（状态条/勾选圈）复用同一 gate。
6. **行高/字号来自调参**：`ChromeVisualTuning`（`rowMinHeight/rowArtworkSide/rowTitleSize...`）从 `UITuningStore` 或 `VisualTuningValues.default` 取；不许硬编码（G12/G01）。

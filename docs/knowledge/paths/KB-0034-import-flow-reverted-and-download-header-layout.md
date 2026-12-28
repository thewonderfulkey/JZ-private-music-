# KB-0034 · 导入入口第三次反转（T49）：恢复「导入页 → 选择文件」，否决直达选择器与 App 内文件夹入口；下载页定位/多选/搜索框移到头图下方

- **类型**：rule
- **领域**：下载页 / 本地导入 / 界面布局
- **关键词**：导入本地音乐, 导入页, 选择文件, ImportSheet, 从 JZ 音乐文件夹导入, AppFolderImportSheet, downloads.importAppFolder, autoPick, 直达系统选择器, pickAndBeginImport, 下载页头部, 定位, 多选, 搜索框, 我的下载, 收藏页排版, 固定头部, T49
- **状态**：active
- **首次发现**：2026-12-28
- **关联**：需求 `docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`；计划 `docs/dev/v3-M8-17-plan.md`；历史提交 `de729c31`（T31）、`ca6884fd`/`382823a1`（T36）、`48b6f78e`（T48）；KB-0026、KB-0012；闸 G33 R4、G36 R15/T49；UI `DownloadsUITests.testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`、`testImportSheetChooseFileOpensSystemPicker`、`testHeaderActionsAndSearchSitBelowBanner`

## 现象

- 2026-12-28 下午老板对 r22（2.5.13 (16)）反馈：「点击导入音乐还是无法导入」，要求恢复「减少一层链路」之前的版本——先新开一个导入 UI，再点「选择文件」，然后导入；并明确「三个点只留导入本地音乐，把从 JZ 音乐文件夹导入去掉，这是重复设计」。
- 同一轮布局反馈：下载页除三点菜单外，定位、多选、搜索框都应在「我的下载」头图下方，而不是上方（r21 截图里搜索框在头图上方、定位/多选在导航栏右上，参考收藏页排版）。

## 取证

- T31 提交 `de729c31` 的说明写「导入本地音乐直达系统文件选择器（autoPick；取消自动关 sheet）」= 老板说的「减少一层链路」；其父提交 `de729c31^` 的 `ImportSheet` 无 autoPick，下载页入口只做 `showsImport = true`；当时 UI 用例断言「点入口打开导入弹层 → 关闭回页」。
- T36（`ca6884fd`/`382823a1`）把下载页入口改成 `beginImport → pickAndBeginImport` 直达系统选择器；T43（`3841c608` 起）继续保留直达并把 `DownloadMoreMenu` 换成应用内浮层；T48（`48b6f78e`）再加「从 JZ 音乐文件夹导入」第二入口。
- r21 真机截图 `evidence/v3-M8-16/device/r21/01-downloads.png`、`02-menu.png`：搜索框位于头图上方的 `safeAreaInset`，定位/多选位于右上 toolbar，菜单有两项导入。
- 历史事实（KB-0026 2026-12-28）：系统选择器 `asCopy:true` 选 App 内 `Download_backup` 690 首（27GB）仍可能长时间不回调；恢复旧交互不代表此风险消失，T49 按老板要求恢复 T31 前链路并保留该风险记录。

## 根因

- 导入入口经过 T31（autoPick）→ T36（直达选择器）→ T48（App 内第二入口）多次叠层；老板实测「点导入仍无法导入」，且 App 内入口与「导入本地音乐」构成重复设计。根因不是导入引擎（`ImportEngine`/`LocalDedupe` 未改），而是**呈现链路的入口口径与老板最终需要的单入口不一致**：老板要的是先稳定呈现导入页、由用户在页内点「选择文件」再弹系统选择器。
- 布局上，下载页搜索框放在 `safeAreaInset(.top)`（头图上方），定位/编辑放在 `.topBarTrailing`；收藏页是固定 header（标题 → 头图 → 按钮行 → 搜索框 → 列表），两页口径分裂。

## 有效解法（现在怎么做）

1. **导入入口（T49 口径）**：下载页三点菜单/空态 CTA 只置 `showsImport = true`，先打开 `ImportSheet`（标题「导入本地音乐」、关闭、「选择文件导入」区、「选择文件」按钮）。页内「选择文件」调用 `model.pickAndBeginImport()` → `pickFiles()` → `DocumentPickerLive` 系统多选选择器（`[.audio, .item]` + `asCopy:true` + 多选不变）→ 选中后 `beginImport(urls)` → 同一条 `ImportEngine.importFiles`；进度/结果在本页显示；取消留在本页不报错。
2. **去掉重复入口**：删除 `AppFolderImportSheet.swift`、`DownloadMoreMenu` 的 `onImportAppFolder` / `downloads.importAppFolder`、空态 `downloads.empty.importAppFolder`、`LocalLibraryModel.folderCandidates/folderCandidatesLoaded/refreshFolderCandidates`、`LocalLibraryServing.appFolderCandidates` 与 `LocalLibrary` 实现、`LocalImportCopy` 的 `appFolder*` 文案、T48 两条 Core 断言；保留选中歌曲时的「写回所选」既有菜单项。
3. **下载页固定头部（参考收藏页 `FavoritesScreen`，2026-12-28 晚按老板「排版太丑、搜索框以上全部重排」再迭代）**：`ScrollViewReader → VStack { header; List }`；header 顺序 = `Text("下载")`（`downloads.title`）→ `DownloadHeader` **surface 头图卡片**（80 渐变头图 + 我的下载 + 摘要，头图里不再堆按钮）→ `DownloadActionBar` **四等宽统一操作条**（同一 surface 圆角容器、44pt 命中、细分隔线：播放全部强调色 / 随机 / 定位 / 多选，编辑态「多选」变「完成」并高亮）→ `DownloadSearchRow`（44pt surface 搜索框）→ 列表；三点按钮只留在 `.topBarLeading`，删除 `.topBarTrailing` 与 `.safeAreaInset(.top)`。搜索框保持固定、不放进 List/if 块（G07）；搜索聚焦时只折叠头图与操作条，搜索框保留。
   - 无效初版（r23）：把定位/多选做成两枚胶囊靠右悬浮在头图下方、播放全部/随机仍留在头图内，导致上下两排控件割裂、右侧大片空白、头图与按钮间距失衡——老板明确说「排版太丑」。教训：动作控件要收进同一条操作条、等宽等重（主操作强调色），头图只放身份与摘要。
4. **不动的部分**：`DocumentPickerLive` 的 Inbox 清理/呈现逻辑、`ImportEngine`/`LocalDedupe`/`IdentityEngine`、下载状态机、收藏页、旧线 `ios/`、用户 680 首库与 `Download_backup`。

## 无效/错误尝试（避免重走）

- T31 `autoPick`（先出现导入页再自动弹选择器）被 T36 否定为“中间页没去掉”。
- T36/T43 下载页直达系统选择器（`pickAndBeginImport` 从菜单/浮层入口直接调）被老板 2026-12-28 反馈仍无法导入；不要再把入口改回直达或给菜单项加 `pickAndBeginImport`。
- T48「从 JZ 音乐文件夹导入」被老板明确判为重复设计；不要再恢复 `AppFolderImportSheet`、`downloads.importAppFolder` 或空态第二按钮。
- 不要把搜索框放回 `.safeAreaInset(.top)` 或把定位/多选放回 `.topBarTrailing`；不要在条件块里包搜索框（G07 会红/真机丢焦点）。

## 防再犯（闸 / 结构约束）

- G33 R4：`ImportSheet` 保持单一 `import.pickFiles`，禁 `.fileImporter`/直接 UIKit/`autoPick`/App 内入口；`DownloadMoreMenu` 只允许 `downloads.import`（及选中时写回），禁 `downloads.importAppFolder`；`DownloadsScreen` 必须有 `ImportSheet(`、`downloads.empty.import`，禁 `AppFolderImportSheet`/`showsFolderImport`/第二按钮；`LocalLibraryServing` 禁 `appFolderCandidates`/`appFolderAudioFiles`/`claimAppFolderFiles`；`AppFolderImportSheet.swift` 若存在即红；红绿考试覆盖。
- G36 R15/T49：`DownloadsScreen` 必须 `showsImport = true` + `ImportSheet(model: library)`，禁 `pickAndBeginImport`/`autoPick`/`func beginImport`；`ImportSheet` 必须 `pickAndBeginImport()` 且禁 `autoPick`；头部必须 `header(proxy: proxy)` → `DownloadHeader(` → `headerActionRow(proxy: proxy)` → `DownloadSearchRow(`，禁止 `ToolbarItemGroup(placement: .topBarTrailing)`；`TEST_NAMES` 钉住两条新 UI 用例。
- UI：`testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`（开导入页 + 无 `downloads.importAppFolder`）、`testEmptyDownloadsShowsImportCallToAction`（空态开导入页 + 无第二按钮）、`testImportSheetChooseFileOpensSystemPicker`（页内点选择文件才弹选择器）、`testHeaderActionsAndSearchSitBelowBanner`（三点在头图上方、播放全部/随机/定位/多选四枚操作同在头图卡片下方同一行（midY 误差 ≤2）、搜索框在操作条下方），`testEditModeSelectAllSelectsVisibleRows` 保留编辑态定位可用。
- 闸补充：G36 R15/T49 要求 `DownloadsScreen` 有 `header(proxy:)` → `DownloadHeader(` → `DownloadActionBar(` → `DownloadSearchRow(`，`DownloadHeader` 必须有 `struct DownloadActionBar` + `DownloadHeaderMetrics.actionBarHeight` + 四个 `downloads.playAll/shuffle/locate/edit` 标识；红例覆盖丢标识、丢统一容器、定位/多选回右上 toolbar、搜索框离开固定头部。

## 检索提示（下次遇到什么先看这张）

- 「点导入还是没反应 / 导入入口怎么又直达选择器了 / 为什么要先开导入页 / 从 JZ 音乐文件夹导入又出现了 / 导入菜单多了一项」
- 「下载页搜索框怎么在头图上面 / 定位多选怎么在右上角 / 下载页参考收藏页排版 / 头部固定」
- 先看 `DownloadsScreen.swift` 的 `header` 与 `showsImport`、`ImportSheet.swift` 的 `pickAndBeginImport`，再跑 G33/G36 红绿考试与两条导入 UI 用例；不要改 `DocumentPickerLive` 参数去“修”入口问题。

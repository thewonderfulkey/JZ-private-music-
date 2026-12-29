# KB-0026 · M8-12 口径变更集：播放加载只留转圈 / 搜索四段条 / 下载页入口收窄 / 体积最大适用单位 / 保存位置只在设置页

- **类型**：rule
- **领域**：播放页 / 搜索 / 下载页 / 文案
- **关键词**：正在加载音源, 进度条下面小字, 加载只留转圈, ProgressPane, resolvingRow, PlayerCopy, 搜索四按钮, 综合 歌名 歌手 专辑, 分段条, 朱砂胶囊, search.scope, search.scope.<raw>, 容器标识盖住, 下载页左侧导入按钮, downloads.importEntry, 三点菜单, 存储自检, 补全进度, downloads.storageAudit, downloads.completion, 下载歌手筛选删除, 保存位置, downloads.saveLocation, downloads.path, 文件大小, 1500M, GB, ByteText, 最大适用单位, 1024 进制, ByteText.text, 0 B
- **状态**：active
- **首次发现**：2026-12-26
- **关联**：`docs/dev/v3-M8-12-plan.md` T16/T20/T22/T23/T24；`JZFeatures/Player/ProgressPane.swift`、`PlayerStyle.swift`；`JZFeatures/Search/SearchHeader.swift`；`JZFeatures/Download/DownloadsScreen.swift`、`DownloadHeader.swift`、`DownloadModel.swift`；`JZCore/DownloadQueries.swift`、`JZCore/Policies/DownloadPolicies.swift`；闸 G36 R11/R13、G33；KB-0005（下载歌手筛选入口已删）

## 现象（用户可观察）

- **T16**：切非缓存歌曲时，播放页暂停键已转圈，但进度条下还有一行「正在加载音源…」小字——老板要求不要这行，加载只留暂停键转圈。
- **T20**：搜索页「综合/歌名/歌手/专辑」四个独立描边胶囊看着杂乱，要求重新设计排版。
- **T22**：下载页左上角有导入按钮，太占位置；三点菜单里的「存储自检 / 补全进度」也不再需要（导入保留在菜单里）。
- **T23**：下载页体积显示「25823 MB」这类固定 MB 文案，要求按最大适用单位换算（例如 1500M 显示 GB）。
- **T24**：下载页头显示保存位置/路径，要求下载页不显示；设置页的保存位置保留。

## 取证（怎么确认为真）

- T16：旧包 `.tmp-m812/bp-6.png` 可见进度条下「正在加载音源…」；源码 `ProgressPane.resolvingRow/resolvingText` 与 `PlayerCopy.loadingSource`。
- T20：`SearchHeader.scopePills` 旧实现为 4 个独立描边胶囊；历史 UI 用例依赖 `search.scope.<raw>`（`SearchFocusUITests`/`SystemSurfaceUITests`）与容器标识曾盖住每段标识的旧坑（见注释与 KB 历史）。
- T22/T24：旧包 `.tmp-m812/downloads-top.png` 可见「保存位置」行、路径行、左侧导入按钮；源码 `DownloadHeader.locationRow/artistBar`、`DownloadsScreen` toolbar `downloads.importEntry`、`moreMenu` 的 `downloads.storageAudit`/`downloads.completion`。
- T23：旧 `ByteText.megabytes` 固定输出 MB（`DownloadHeader` 显示 25823 MB）。
- 历史查重：KB-0005（歌手筛选弹层，本轮追加入口删除）；KB-0013（网易列表分页，无关）；未查到 ByteText 最大单位或搜索分段条旧卡 → 归类：需求变更（口径收窄/重设计），非回归。

## 根因（为什么）

- 旧实现按当时需求保留的入口/文案与本轮老板新口径不一致：加载小字重复表达、四个独立胶囊视觉零散、下载页信息与入口过载、固定 MB 单位不直观。
- 下载页与设置页共用 `DownloadSaveLocationSheet`/`DownloadBreadcrumb`：只需删除下载页展示，不能误删设置页能力。
- 体积换算此前只除以 1024²（MB），没有按量级选单位。

## 有效解法（现在怎么做）

- **T16**：`ProgressPane.statusRow` 只在 `.failed` 显示失败行；删 `resolvingRow/resolvingText` 与 `PlayerCopy.loadingSource`；加载态只由 `ControlPane` 播放键转圈表达（失败仍有提示+重试）。
- **T20**：`SearchHeader.scopePills` 改为统一圆角容器（`Palette.surface` + 0.8 透明描边）内 4 段等宽；选中段朱砂胶囊（`Palette.accent`）+ `Palette.onAccent` 字，未选段次色字，44pt 命中（`SearchLayout.hitTarget`），保留 `search.scope.<raw>` 每段标识与 `.isSelected` trait；容器**不得**挂 `search.scope`（会继承覆盖子段标识）。
- **T22**：`DownloadsScreen` toolbar 删 `downloads.importEntry`；`moreMenu` 只留 `downloads.import` 与选中时的 `downloads.writebackSelected`，删 `downloads.storageAudit`/`downloads.completion`/`pendingCompletion`；`StorageAuditSheet.swift` 保留（后端能力不删，暂无调用点）；空态 `downloads.empty.import` 保留。
- **T23**：`ByteText.text(_ bytes: Int64)` 按 1024 进制选最大适用单位（TB/GB/MB/KB/B），B 无小数；当前单位下 <10 一位小数、≥10 整数：1MB→「1.0 MB」、1500MB→「1.5 GB」、25823MB→「25 GB」、0→「0 B」；`DownloadPolicies` 新增 KB/GB/TB 常量；所有调用点（DownloadHeader/DownloadRow/DownloadPanel/StorageAuditSheet/SettingsSectionStorage/SleepCopy）与断言同步；删 `ByteText.megabytes`。
- **T24**：`DownloadHeader` 删 `locationRow`（`downloads.saveLocation`/`downloads.path`）与 `DownloadBreadcrumb` 调用；`DownloadsScreen` 删保存位置 sheet/`showsSaveLocation`；`DownloadSaveLocationSheet`/`DownloadBreadcrumb` 仍由 `SettingsScreen` 与 `DownloadPanel` 使用（设置页保存位置保留）。

## 防再犯（闸 / 结构约束）

- G36 R11：下载页头必须有 `DownloadSearchRow` + `downloads.search`；禁止 `onArtistFilter/artistBar/locationRow/DownloadBreadcrumb/selectedArtist` 与 `downloads.artistFilter/artistClear/saveLocation/path`；`DownloadsScreen` 禁止 `showsArtistPicker`/`DownloadArtistPickerSheet`/`showsStorageAudit`/`StorageAuditSheet`/`showsSaveLocation`/`pendingCompletion`/`downloads.importEntry`；必须有 `downloads.more` + `downloads.import`；`DownloadArtistPickerSheet.swift` 若重新出现即红。
- G36 R13：`ProgressPane` 禁止 `resolvingRow/resolvingText/loadingSource` 与 `player.resolving` 字符串；`PlayerStyle` 禁止 `loadingSource`；`SearchHeader` 必须含 `Palette.accent`/`Palette.onAccent`/`SearchLayout.hitTarget` 与 `search.scope.<raw>` 标识，禁止容器 `accessibilityIdentifier("search.scope")`；`DownloadQueries` 必须含 `func text(_ bytes: Int64) -> String` 与 "TB"/"GB"/"KB" 单位表、禁止 `func megabytes(`；`DownloadHeader` 必须用 `ByteText.text(`。
- G33：`DownloadBreadcrumb.text(for:` 单源只要求 `DownloadPanel` 与 `SettingsSectionDownloadsData`；移除 `DownloadHeader` 的路径最小缩放/优先级要求；考试红例同步。
- 单测：`DownloadReducerTests.testByteTextUsesPolicyScale`（1MB/15MB/0B/1.5GB/25GB/1KB/1TB）、`SleepCopyTests.testGridFooterCopy`（0 B/1.0 MB/10 MB）、UI `DownloadsUITests.testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent`、`testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`、`testGroupsCountSizeAndRowsAppear`（体积格式正则）、`SettingsUITests`（清空后「已缓存 0 首 · 0 B」）。

## 检索提示（下次遇到什么先看这张）

- 「播放页加载那行小字再出现」「搜索 4 个范围按钮样式 / search.scope 标识丢了」「下载页又冒出导入按钮/存储自检/补全进度/保存位置」「体积又是 MB / 1500M 要显示 GB」「下载页删入口时别把设置页保存位置删了」→ 先看这张。
- 再次改下载页入口时：先看 G36 R11 的白名单/黑名单；再次改 ByteText：保持唯一入口 `ByteText.text`，调用点不得自行换算。

## 追加（2026-12-26 晚 · M8-13 下载页口径：T28/T30/T31）

- **T28 全选移到底栏**：批量态 toolbar 不再放全选（只留定位 + 编辑/完成）；`DownloadDeleteBar` 正常态 = 已选 N 首 + 次级描边胶囊「全选/取消全选」（checkmark.circle，`Palette.accent`，minHeight 44）+ 主按钮「删除所选」；保留标识 `downloads.selectAll` / `downloads.selectedCount` / `downloads.deleteSelected`。
- **T30 确认删除即时关闭 + 进度**：确认弹层 `onConfirm` 先 `asksDelete = false` 再异步 `model.deleteSelected()`；`DownloadModel` 新增只读投影 `DownloadDeleteProgress(done,total,fraction)` → `deleteProgress` / `isDeleting`（同源），删除中底栏显示 `ProgressView(value:)` + 「正在删除 x/y」（标识 `downloads.deleteProgress` / `.text`），完成清选择、退出编辑、refresh 后隐藏进度；`deleteSelected` 有重入保护、ids 先快照（apply/prune 会继续裁 selection）。
- **T31 导入直达系统选择器**：菜单「导入本地音乐」/空态 CTA → `ImportSheet(model: library, autoPick: true)`，在 `jzOnTransitionCompleted`（转场结束后）自动调用一次 `model.pickFiles()` 弹 `UIDocumentPicker`；`LocalLibraryModel.pickFiles()` 改为 `@discardableResult -> FilePickOutcome`（兼容旧调用）；取消选择自动 `onClose()` 回下载页、不写错误文案；选中后留在 sheet 显示既有进度/报告；页内「选择文件」保留用于追加选择。
- 闸/测试：G36 R14 锚点（`autoPickIfNeeded`、`ImportSheet(model: library, autoPick: true)`、`FilePickOutcome`、`DownloadDeleteProgress`、`asksDelete = false` 先于 Task、`DownloadDeleteBar` 标识）；红例覆盖全选留回 toolbar、确认层等删除完才关、无进度投影、不自动弹选择器。

## 追加（2026-12-27 · T36：导入直达系统选择器，彻底去掉 autoPick 中间页）

- 老板复核：点击「导入本地音乐」后**仍然先出现导入页**，再弹系统选择器；T31 的 `autoPick` 只是自动弹，但中间页仍在，属于没修彻底。
- 新口径（覆盖上面 T31 的 autoPick 实现，不删历史）：
  - 下载页菜单/空态 CTA → `beginImport(library)` → `library.pickAndBeginImport()` → **直接**弹 `UIDocumentPicker`；取消留在下载页；**只有选中文件或选择器失败后才打开 `ImportSheet`**（选中 → 进度/结果；失败 → 展示 alertText）。
  - `ImportSheet` 删掉 `autoPick`/`didAutoPick`/`jzOnTransitionCompleted`/`autoPickIfNeeded`；它已不是“点导入后的首选界面”，只是选中后的进度/结果页；页内追加选择按钮同样走 `pickAndBeginImport()`。
  - `LocalLibraryModel` 职责拆清：`pickFiles()` 只负责弹选择器并返回 `.picked/.cancelled/.failed`（不再 await 导入）；`pickAndBeginImport()` 选中后调用 `beginImport(urls)`；`beginImport` 同步置好首帧进度后启动后台 `Task`，与 `importFiles` 共用 `prepareImport`/`finishImport` 状态机和同一个 Domain 导入引擎（不新建第二套导入实现）。
- 防再犯：G36 R15/T36 要求 `DownloadsScreen.beginImport` + `pickAndBeginImport()` + `ImportSheet(model: library)`，禁止 `autoPick` / `jzOnTransitionCompleted` / `ImportSheet(model: library, autoPick: true)`；要求 `LocalLibraryModel` 具备 `prepareImport`/`finishImport` 与 `service.importFiles(urls)`。
- 测试：`DownloadsUITests` 两条导入用例仍断言点入口直接出现系统选择器，并新增 `import.close` 不应先出现的断言；模拟器取消回页仍由真机证据覆盖。
- 选择器退场竞态（`DocumentPickerLive`）：选中文件后系统选择器 dismiss 是异步的；若立刻回调 `.picked`，下载页会同时弹 `ImportSheet`（结果页），两张 sheet 呈现/退场撞车（KB-0022 同类）。现在 `DocumentPickerLive` 在选中后等 `dismiss(animated:completion:)` 的 completion 完成再 `finish(.picked(picked))`，并用 `dismissingPick` 标记拦截交互式关闭抢先回调 `.cancelled`；取消路径仍直接 `.cancelled`。
- **菜单退场竞态（CI UI #39 实测，2026-12-27）**：从 SwiftUI `Menu` 的 action 里直接 `present(UIDocumentPickerViewController)` 时，菜单本体是高于 `normal` 层的临时窗口、还在退场；此时从主窗口 present 会被 UIKit **忽略**且不报错（模拟器慢 runner 上菜单入口不弹选择器，而空态 Button 入口正常；真机 r19 一次通过但仍属时序问题）。
  - **最终有效解法**：`DocumentPickerLive.pickAudioFiles()` 先 `await Self.waitForTransientOverlaysToDismiss()`——等待场景里 `windowLevel > .normal`、可见且有 rootVC 的临时窗口消失（30ms 步进、最长 1.5s 兜底；无临时窗口零等待），再走 r19 原来的宿主选择（key window 顶层 VC，含 SwiftUI sheet）与 `present`（被占用 0.3s×3 重试、1s 未挂上检查）。即“先等菜单窗口退场，再挂选择器”，不改呈现路径本身。
  - **无效尝试（r20，已回退）**：改成「只从主窗口 `windowLevel == .normal` 的呈现链取宿主 + 以 `presentingViewController != nil` 判挂上 + 0.7s 重试/每次重取宿主」。在模拟器上反而把原本能过的空态 CTA 也弄失败，菜单用例报 “Lost connection to the application”（UI #40 = 24/2）。教训：多个并发 present 尝试会把系统选择器的远端呈现弄乱；不要把“重放 present + 换宿主”当修法，也不要把 `presentingViewController` 当唯一挂上判据去反复重试。
  - 防再犯补充：G36 R15/T36 增加锚点（`windowLevel > .normal`、`func waitForTransientOverlaysToDismiss() async`、`await Self.waitForTransientOverlaysToDismiss()`）与红例（等待条件反过来 / 没接入 `pickAudioFiles`）；`DownloadsUITests.testEmptyDownloadsShowsImportCallToAction` 与 `testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent` 两个端到端闸（空态/菜单入口都必须直接出现系统选择器、不得先出现 `import.close`）。
  - 检索提示：「SwiftUI Menu 里弹系统选择器没反应 / 菜单入口不弹 picker 空态按钮可以 / 选文件器连接丢失」→ 看本小节；不要用重试 present。
- 检索提示：「导入本地音乐又先出现导入页」「autoPick 还在吗」「导入进度在哪看」→ 看本小节；中间页的问题出在结构（先建 sheet 再弹 picker），不是再加一个定时器。

## 追加（2026-12-27 · T43：1.5s 菜单退场等待被推翻；选择器 Inbox 同名残留导致不再回调）

- 延迟根因：`DocumentPickerLive.waitForTransientOverlaysToDismiss()` 把 `scene.windows` 里**所有** `level > .normal` 的可见窗口当菜单窗口（键盘/文本特效/系统常驻窗口也满足），一直轮询到 1.5s 上限 → 真机从菜单点到选择器约 2.0s。上一轮把它写成 residual 放过是错的（见 KB-0030：症状掩盖）。
- 真机（2026-12-27）新发现：`tmp/com.jz.musichelper-Inbox/` 有 2026-12-24 遗留的 98 个 `asCopy` 临时副本；选「Download_backup 全选 690」或单选同名文件后点「打开」都**没有 `picker.callback`**（系统按原名复制进 `<bundle>-Inbox`，同名已存在时不回调），退出选择器后新选择器还出现 `picker.failed not-presented` / 空白 sheet。
- 有效解法（已落码）：
  - 下载页三点菜单改**应用内浮层** `DownloadMoreMenu`（同一窗口，无系统 Menu 临时窗口；保留 `downloads.more` / `downloads.import` / `downloads.writebackSelected`）；点「导入本地音乐」即关浮层并直接 present 选择器。
  - 删除 `waitForTransientOverlaysToDismiss()` 与 `TimeBudget.pickerOverlayDismissTimeout/Poll` —— 零等待。
  - present 前清空选择器 Inbox：`LocalLibraryPolicies.Import.clearPickerInboxes(temporaryURL:documentsURL:)` 只删 `tmp/*-Inbox/` 与 `Documents/Inbox/` 里的临时副本（源文件不动），`import.log` 记 `picker.inbox-cleanup removed=N`。
- 防再犯：G36 R15/T43 禁 `waitForTransientOverlaysToDismiss` / `windowLevel > .normal` / `pickerOverlayDismissTimeout` 与下载页 `Menu {`；正向锚点 `clearPickerInboxes` / `picker.inbox-cleanup` / `DownloadMoreMenu`；单测 `PickerInboxCleanupTests`。
- 检索提示：「导入点不动 / 选择器不回调 / 全选备份导入失败 / 弹出空白 sheet / 点导入有延迟」→ 看本小节。

## 追加（2026-12-27 · 选择器 present 确认：不能用 1s 看门狗或同步 presentingViewController 判“没挂上”）

- 现象：T43 去掉 1.5s 退场等待（r24）真机 0.6s 弹出；CI UI targeted #44 在慢模拟器上两条导入用例失败（点空态 CTA / 菜单导入后 90s 选择器未出现），而 r22 通过。
- 根因：r24 present 后的 1s `presentingViewController == nil` 看门狗在慢模拟器上过早判失败（结果页抢先出现，选择器没能留在界面）；r25 试图“同步/下一主队列轮次确认挂上，被忽略就下一帧重试”，真机把 12 次重试跑在同一主队列轮次里全部误判（`picker.retry ignored-present ×12` → `failed not-presented`）——presentingViewController 的建立可能晚于调用瞬间/多个主队列轮次，不能用它过早判失败或重放 present（r20 教训）。
- 有效修法（9d277a5e，r26）：present 只调用一次（零等待、不重放）；`TimeBudget.pickerPresentConfirmTimeout = 5s` 看门狗只在“始终没挂上”时兜底（挂上即结束）；5s 仍没挂上才有限重试一次；被其它 modal 占用 50ms×3 有限重试；`topViewController` 取 key/normal 层可见窗口兜底。G36 T43 反锚定不变。
- 验证：真机 r26 14:42:55 安装，点击后 t1 11.905 / t2 12.309 / t3 13.085 选择器完全展开；选 1 首 `picker.callback 1` + `import.done imported=0 dup=1`；UI targeted #46（DownloadsUITests 11 条）通过；CI verify-fast #50、IPA #26。
- 检索提示：「选择器不弹 / UI 里 import 用例失败 / present 被忽略 / 看门狗 not-presented」→ 看本小节；不要用 1s 过期判挂上，不要重放 present。

## 追加（2026-12-28 · asCopy 选 App 自己 Documents 里的 690 首：无回调 → 取消 → 再点空白 sheet）

- 现象（r27 / 2.5.12 (15) 真机，12-28 08:47 录屏，群里 08:49 那条 `media` 视频）：下载页 → 三点菜单「导入本地音乐」→ 系统选择器 → `JZ 音乐/Download_backup` → 全选 690 → 点「打开」后选择器自己退回浏览/选择态（看不到任何导入进度）→ 用户下滑取消；回到下载页没有进度/报告；再点导入 → 出现空白 sheet（无标题无内容）一直不动，下滑关掉后再点仍是空白。
- 取证（实测，不是推断）：
  - 设备 `Documents/诊断/import.log`（摘录已存 `evidence/v3-M8-16/device/import-log-2026-12-28.txt`）：`00:47:16Z`、`00:47:54Z`、`00:48:34Z` 三次 `picker.presented`，全部以 `picker.dismissed` + `picker.outcome cancelled` 结束，**没有 `picker.callback`**（即没有选中任何文件，`LocalLibraryModel.beginImport` / `ImportEngine` 从未启动）；后两次 present 前的 `picker.inbox-cleanup removed=64`、`removed=131` 说明上一次选择确实让系统往 `tmp/<bundle>-Inbox` 复制了部分文件（64→131 还在增长：用户取消后系统仍在后台继续复制）。
  - 录屏逐帧：全选在 30.0s（全勾）→ 30.1s 选择器变成「浏览」态、勾全部消失（看起来“打开了没反应”）→ 31.0s 回到选择态且「打开」可点、无勾选 → 36.8s 下滑关闭 → 50.1–55.7s 空白 sheet（开关一下后回下载页）。
  - 对照 12-27：`13:31:39Z` present → 11 分钟后才 `dismissed`（同样没有 callback，期间只留下 64 个 Inbox 副本，`13:45:49Z` 清掉）；同一构建 `13:47:01Z` present → `13:47:32Z` `picker.callback 690` 成功（`import.acquire.done files=688 fail=2`、`import.done imported=0 dup=688 fail=2`，全程 45s）。→ 同样是选 690 首，系统复制有时几十秒完成、有时长时间不回调：偶发，不是必现。
  - 设备 `FSFreeBytes=267,971,862,528`（约 250 GiB 空闲）：排除磁盘空间不足；三个 `JetsamEvent`（08:13/08:28）的最重进程是 QQ/微信/京东，与本 App 无关。
  - 旧版（`ios/`，冻结线）对照：`DownloadsTabView.ImportBrowserView` 明确写着「点打开后像没反应多半是系统在复制…一次选 150 首以内最稳」+ 有「从 JZ 音乐文件夹导入 / 全选本页 / 扫描整个 JZ 音乐」的 App 内直导（不经系统选择器、直接读自己 Documents）。v3 在 2026-12-24 C 方案里删掉了 App 内列表、只留系统选择器（KB-0012 / 需求 V1/V2）。
- 根因（当前确认到这一层）：`UIDocumentPickerViewController(asCopy: true)` 选中的每个文件都要由系统先复制进 App 的 `tmp/<bundle>-Inbox`，**复制完成后**才回调 `didPickDocumentsAt`；选 690 首 App 自己容器里的文件（约 27GB）等于让系统先整批复制一遍。复制未完成时：App 收不到 URL（进度页无从出现 → “没反应”）；用户下滑取消只拿到 `.cancelled`（`presentationControllerDidDismiss`），系统后台复制仍继续并留下部分 Inbox 副本；此时再次 present 选择器会得到空白 sheet（与 T43 记录过的空白 sheet 同类），且 T43 的 present 前清空 Inbox 会删掉正在写的半成品。**不是导入引擎/去重卡的**——`import.picked`/`import.acquire.start` 在 08:47–08:48 一条都没有。
- 状态：修复方案等老板拍板（2026-12-28）：A=恢复旧版 App 内文件夹直导入（绕开系统整批复制，单独入口保留 T36 直达选择器）；B=坚持系统选择器单入口，只能改等待/重入/清理时序，系统复制 690 首耗时与不回调的风险仍在。
- 检索提示：「导入全选没反应 / 选完 690 首选择器自己回来 / 再点导入空白 sheet / picker.callback 没有 / On My iPhone JZ音乐 Download_backup」→ 先看本小节；不要把这归成导入引擎/去重 bug（先查 import.log 有没有 `import.picked`）。

## 追加（2026-12-28 · 有效解法：恢复 App 内文件夹导入入口，绕开 asCopy 整批复制；r21 真机已验）

- 修法（老板 2026-12-28 拍板 A）：下载页三点菜单加第二项「从 JZ 音乐文件夹导入」（`downloads.importAppFolder`）+ 空态第二入口（`downloads.empty.importAppFolder`）；新 `AppFolderImportSheet` 只读 Domain 候选（`LocalLibraryServing.appFolderCandidates()` ← `ImportEngine.appFolderAudioFiles()`：扫描 App Documents 音频并排除已认领路径），多选/全选/「全部导入 N 首」/「导入所选 N 首」；导入仍走 `LocalLibraryModel.beginImport(urls)` → `ImportEngine.importFiles(urls)` 同一条 staged 路径（复制进 `Cache/ImportStaging` → 读标签 → `LocalDedupe` 身份去重 → 新的 `commitNew` 落库）；选择页 dismiss 后下载页在 `onDismiss` 里 `beginImport` + 打开 `ImportSheet` 显示进度/报告（两张 sheet 不并发）。系统选择器入口不变（T36/T43）。
- 真机 r21（2.5.13 (16)，`48b6f78e`，fast-ipa run #21，IPA audit 16/16，09:41:05 安装）：菜单 →「从 JZ 音乐文件夹导入」→「共 688 首」（Download_backup 690 个里 688 首音频；2 个 `.json` 不列；不含 Download/Music 680）→「全部导入 688 首」→ 进度 160/688 → 618/688 → 报告「跳过重复 688 首」；「全选」→「导入所选 688 首」同样进度 123/688 → 跳过重复 688；「关闭」回下载页。`import.log`：第一次导入完整日志（01:43:18–01:43:32Z）`import.picked total=688 external=688`、`import.acquire.done files=688 fail=0`、`import.done imported=0 dup=688 fail=0`，期间无 `picker.presented`/`picker.inbox-cleanup`；第二次（导入所选 688）由截图 09/10/11 与 `container-state.json` 尾部（01:46:15Z/01:46:26Z `import.done imported=0 dup=688 fail=0`）佐证，其完整 import.log 未单独归档（设备 10:47 后断开）；容器 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / `Data/Downloads.json` 680（`evidence/v3-M8-16/device/r21/`：`05-folder-sheet.png`、`06-import-progress.png`、`07-import-mid.png`、`08-import-report.png`、`09-select-all.png`、`10-selected-progress.png`、`11-selected-report.png`、`12-folder-close-back.png`、`import-log-after.txt`、`container-state.json`）。系统选择器仍直达（菜单第一项误触时打开「我的 iPhone」文件选择器：`01:42:12Z picker.presented` → `01:42:33Z picker.cancelled`；对应截图 `03-folder-sheet.png` 实为系统选择器，不是 App 内页）。
- 闸/测试：G33 R4 反转为双入口（系统选择器仅 App 外；App 内 `AppFolderImportSheet` 只读 Domain 候选 + 下载页 `beginImport(pendingFolderURLs)` 同一引擎；仍禁 `.folder`/`asCopy:false`/单选/`claimAppFolderFiles` 二套/文件系统/选择器）；G36 TEST_NAMES 加 `testMoreMenuAppFolderImportOpensFolderSheet`；Core +2：`testAppFolderImportFlowStagesCandidatesAndDedupesAtEnd`、`testAppFolderImportWithEmptyLibraryImportsEveryCandidate`。
- 未验/边界：空库全套 680 新歌真机导入未复验（不能清老板 680 首库；逻辑测试覆盖 + 12-25 系统选择器同引擎已验 680 导入/8 重复/2 不支持）；系统选择器选 App 内文件仍会走 asCopy 整批复制（App 内入口已替代这条场景，系统选择器推荐给 App 外文件）。

## 追加（2026-12-28 晚 · T49 口径变更：导入回到 T31 前；下载页固定头部控件下移）

> **SUPERSEDED**：上面的 2026-12-28 T48 追加（App 内文件夹导入第二入口）与 T31/T36 的「下载页入口直达选择器」口径作废；T43 的 `DownloadMoreMenu` 应用内菜单样式保留，但点「导入本地音乐」只打开 `ImportSheet`。

- **导入**（老板原话：「恢复下载tab之前新开一个UI然后点击选择文件，然后导入」「三个点只留导入本地音乐，把从JZ音乐文件夹导入去掉，这是重复设计」）：
  - 菜单（未选中只有「导入本地音乐」，选中时保留写回）/空态 CTA → `showsImport = true` → `ImportSheet`；页内「选择文件」`pickAndBeginImport()` → 系统选择器（参数不变）→ 选中即导入，同页进度/结果；取消留在页内。
  - 移除 `AppFolderImportSheet`、菜单/空态 App 内入口、`LocalLibraryServing.appFolderCandidates`、`LocalLibraryModel.folderCandidates/refreshFolderCandidates`、`LocalImportCopy.appFolder*` 与 T48 两条 Core 断言。
  - 详见 KB-0034 与需求 `docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`。
- **下载页布局**（老板原话：「除了那三个点，定位、多选、搜索框都应该在我的下载那个图片的下面，而不是上面，你可以参考我的收藏那个UI排版」；随后 2026-12-28 下午追加「排版太丑了，定位和多选怎么放的那么丑，把搜索框以上的部分全部重新编排」）：
  - **⚠ 以下 r24/r25 口径已被 T50/T51 取代（最终见 KB-0034 追加：收藏页同款胶囊行 + 多选移导航栏右上 + 逐帧平滑收缩）**：`DownloadsScreen` 改为收藏页同款固定头部：`VStack { header; List }`；header = `下载` 标题（`downloads.title`）→ `DownloadHeader` surface 头图卡片（80 渐变头图 + 我的下载 + 摘要）→ `DownloadActionBar` 四等宽统一操作条（历史，已被胶囊行取代）→ `DownloadSearchRow`（44pt surface 搜索框）→ 列表。
  - 导航栏左上三点（`.topBarLeading`）；r24/r25 曾删除 `.topBarTrailing`，**T51 后多选位于 `.topBarTrailing`（与三点同一行）**；删除 `.safeAreaInset(.top)` 搜索框；搜索框不在 List/if 里（G07）；搜索聚焦时折叠头图与操作条、搜索框保留。
  - 编辑态按钮文案 `多选` ↔ `完成`（编辑态「完成」强调色）；底栏全选/删除/进度、左滑、行契约不变。
  - **滚动收缩（r25 历史，已被 T50 逐帧连续收缩取代）**：`List` 通过 iOS 18+ `onScrollGeometryChange` 取 `contentOffset.y + contentInsets.top`；r25 用 >36pt/<8pt 阈值与 `DownloadHeader(compact: true)`（`headerCollapsed` 布尔）——老板判「太生硬，超过一定程度直接变没」后改成 `DownloadHeaderScrollPolicy.progress(offset)` 逐帧连续插值（`headerCollapse`，无阈值/无 withAnimation），见 KB-0034 追加；iOS 17 无 API 时保持展开态；搜索聚焦仍折叠头图/操作条、搜索框保留。
- **⚠ 防再犯（r24/r25 历史；最终锚点见 KB-0034 追加）**：G33 R4、G36 R15/T49；UI `testHeaderActionsAndSearchSitBelowBanner` 原校验四枚操作同排（最终改为三胶囊同排定位靠右、多选与三点同一行、AX 唯一）；`testHeaderCollapsesWhileScrollingAndKeepsControls` 原校验滚动后标题隐藏（最终改为先验证 40pt 慢滚中间态标题仍在、再滚到紧凑条、回顶恢复）；`testEditModeSelectAllSelectsVisibleRows` 保留编辑态可用。

## 追加（2026-12-28 17:16 录屏 + import.log · T53）

- 再证：`asCopy:true` 选 App 内 `Download_backup` 690 个时，点打开后系统复制无进度；用户下滑取消留下 64 个 Inbox 半成品（`picker.dismissed` + `outcome cancelled`），17:16:07 再点「选择文件」写 `picker.presented` 但画面 4s+ 未出现选择器（5s 看门狗未到），用户切桌面重开 App（非崩溃）后恢复；17:16:19 presented → 17:16:29 `picker.callback 690` → 17:16:45 `import.done imported=0 dup=688 fail=2`（2 个 `.json` 非音频）。
- T53 修的是 App 侧反馈缺口（等待态/取消提示/连续进度/首帧 acquiring），不改 `DocumentPickerLive` 参数/看门狗；系统复制等待与偶发不弹仍是 iOS 限制（见 KB-0012 追加）。

## 追加（2026-12-29 · T67 下载弹窗形态口径：全宽贴底 + 整屏不透明背板）— SUPERSEDED：被下方「2026-12-29 11:2x 第二次修订」取代（现行=0.45 半遮盖 + 面板不透明 + 三档分组列表）

- 老板原话：「在播放页点击下载弹出来的 UI 小弹窗太丑了，还是要求和底部严丝合缝连接起来不要透明，要求就是下载弹窗弹出来之后不要让我还能看见后面的东西」。
- **旧口径被体验推翻**：U60/U68（v2.5.2）把下载面板做成自绘底部浮卡（Radius.sheet 四周圆角 + 左右/底部 Spacing.l 留白 + Color.black.opacity(0.45) 半透明遮罩）；录屏 12-29_100003_2197953687.mov.mov 可见卡片悬空、背后播放页图标/播放键透出。T35/T41 的「全宽贴底 + 仅上圆角 + 完全不透明」口径扩展到下载面板。
- 修法：DownloadPanelLayer 改 ZStack(alignment: .bottom)，背板用 Palette.background.ignoresSafeArea()（完全不透明，仍可点空白关闭）+ DownloadPanel(model:) 全宽无左右/底部留白；DownloadPanel 背景改 UnevenRoundedRectangle(topLeadingRadius: Radius.sheet, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: Radius.sheet) 填 Palette.background + 顶部 0.5pt 描边 + .ignoresSafeArea(edges: .bottom)；内部 Palette.surface 音质行不变。关闭/取消/下拉把手/点空白/1.8s 自动收起与 Reduce Motion 过渡不变。
- 防再犯：G36 T67 锚点（DownloadEntry 必须 ZStack(alignment: .bottom) + 不透明 Palette.background.ignoresSafeArea() + 面板全宽；禁 Color.black.opacity( 与左右/底部 Spacing.l 留白；DownloadPanel 必须 UnevenRoundedRectangle 上下圆角/ignoresSafeArea(edges:.bottom)；禁 RoundedRectangle(cornerRadius: Radius.sheet）+ 3 条红例。

## 追加（2026-12-29 11:2x · 第二次修订，取代上面 T67「整屏不透明背板」口径）

- 老板追加原话（11:2x）：弹窗「还是太丑」——要求对齐播放页的多歌手选择弹层（`PlayerArtistSheet`）：「像那个多歌手选择一样的，半遮盖，然后底部严丝合缝的，然后面板本身是不透明的」；三档按钮「重新设计重新排版」。
- 最终口径（**v2，现行**）：`DownloadEntry` 用 `ZStack(alignment:.bottom)` + `Color.black.opacity(0.45)` 半遮盖（上方页面仍可见但被压暗，点遮罩空白关闭；不再是整屏不透明盖住页面）；`DownloadPanel` 仍全宽贴底、仅上圆角 `Radius.sheet`、填 `Palette.background`、`ignoresSafeArea(edges:.bottom)`（面板区域内不透明）；三档由三块大按钮改为「选择音质」分组列表：`Palette.surface` 卡片 + 0.5pt 分隔线 + 每行 40pt 徽标（128K/320K/FLAC）+ 档位名 + `FailureCopy.qualityHint` 一句说明 + 下载箭头，整行可点，保留 `sheet.download.tier.<raw>` 与关闭/取消/下拉把手/点遮罩关闭。
- 旧 U60/U68 浮卡仍被否；上面「整屏不透明背板」的写法与 G36 旧锚点已被本轮覆盖（G36 T67 锚点已按 v2 更新：要求 `Color.black.opacity(0.45)`，禁 `Palette.background.ignoresSafeArea()` 整屏背板）。
- 真机证据：`evidence/v3-M8-21/device/r30-03-panel-v2.png`（v2 面板）、`r30-04/06/07`（遮罩/关闭按钮/下拉把手关闭）、`r30-05`（重开）；r30 = 2.5.21 (26) `78521f5e`，UI 代码与最终 r34 `4ce077c8` 相同（r30→r34 UI 未改）。

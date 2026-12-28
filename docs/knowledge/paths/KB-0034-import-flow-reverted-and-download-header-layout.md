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
- 历史事实（KB-0026 2026-12-28）：系统选择器 `asCopy:true` 选 App 内 `Download_backup` 690 首仍可能长时间不回调；恢复旧交互不代表此风险消失，T49 按老板要求恢复 T31 前链路并保留该风险记录。

## 根因

- 导入入口经过 T31（autoPick）→ T36（直达选择器）→ T48（App 内第二入口）多次叠层；老板实测「点导入仍无法导入」，且 App 内入口与「导入本地音乐」构成重复设计。根因不是导入引擎（`ImportEngine`/`LocalDedupe` 未改），而是**呈现链路的入口口径与老板最终需要的单入口不一致**：老板要的是先稳定呈现导入页、由用户在页内点「选择文件」再弹系统选择器。
- 布局上，下载页搜索框放在 `safeAreaInset(.top)`（头图上方），定位/编辑放在 `.topBarTrailing`；收藏页是固定 header（标题 → 头图 → 按钮行 → 搜索框 → 列表），两页口径分裂。

## 有效解法（现在怎么做）

1. **导入入口（T49 口径）**：下载页三点菜单/空态 CTA 只置 `showsImport = true`，先打开 `ImportSheet`（标题「导入本地音乐」、关闭、「选择文件导入」区、「选择文件」按钮）。页内「选择文件」调用 `model.pickAndBeginImport()` → `pickFiles()` → `DocumentPickerLive` 系统多选选择器（`[.audio, .item]` + `asCopy:true` + 多选不变）→ 选中后 `beginImport(urls)` → 同一条 `ImportEngine.importFiles`；进度/结果在本页显示；取消留在本页不报错。
2. **去掉重复入口**：删除 `AppFolderImportSheet.swift`、`DownloadMoreMenu` 的 `onImportAppFolder` / `downloads.importAppFolder`、空态 `downloads.empty.importAppFolder`、`LocalLibraryModel.folderCandidates/folderCandidatesLoaded/refreshFolderCandidates`、`LocalLibraryServing.appFolderCandidates` 与 `LocalLibrary` 实现、`LocalImportCopy` 的 `appFolder*` 文案、T48 两条 Core 断言；保留选中歌曲时的「写回所选」既有菜单项。
3. **下载页固定头部（参考收藏页 `FavoritesScreen`，2026-12-28 晚按老板「排版太丑、搜索框以上全部重排」再迭代）**：**⚠ 以下为 r24/r25 历史口径，四等宽操作条与 36/8 阈值收缩已被 T50/T51 否决（最终口径见下方「追加（T50/T51）」小节：收藏页同款胶囊行 + 多选导航栏右上 + 逐帧连续收缩）**。`ScrollViewReader → VStack { header; List }`；header 顺序 = `Text("下载")`（`downloads.title`）→ `DownloadHeader` **surface 头图卡片**（80 渐变头图 + 我的下载 + 摘要，头图里不再堆按钮）→ `DownloadActionBar` **四等宽统一操作条**（历史，已被胶囊行取代）→ `DownloadSearchRow`（44pt surface 搜索框）→ 列表；三点按钮只留在 `.topBarLeading`（历史；T51 后多选移 `.topBarTrailing`），删除 `.safeAreaInset(.top)`。搜索框保持固定、不放进 List/if 块（G07）；搜索聚焦时只折叠头图与操作条，搜索框保留。
   - 无效初版（r23）：把定位/多选做成两枚胶囊靠右悬浮在头图下方、播放全部/随机仍留在头图内，导致上下两排控件割裂、右侧大片空白、头图与按钮间距失衡——老板明确说「排版太丑」。教训：不要自己发明新样式；**T51 最终按老板要求直接复用收藏页同款胶囊按钮行（播放全部/随机/定位）+ 多选移导航栏右上**（四等宽条也被老板否决）。
   - 固定头部过高（r24 老板追加反馈：「带图标的一行占地面积太大，滑动时搜索框以上不会自动缩小，只能显示一半歌曲列表」）→ **r25 追加滚动收缩（历史，已被 T50 否决）**：`List` 用 iOS 18+ `onScrollGeometryChange` 读取 `contentOffset.y + contentInsets.top`；偏移 >36 进入紧凑态（隐藏大标题、头图卡片变单行摘要条），操作条与搜索框保持可用；偏移 <8（回顶）恢复展开；36/8 回差防抖。**r25 后老板判「超过一定程度直接变没了，不够丝滑，要每一帧滑动逐渐变小」→ 改逐帧连续收缩（T50，见下方追加）**。iOS 17 无该 API 时保持展开（不崩溃）。搜索聚焦仍折叠头图与操作条、保留搜索框。
4. **不动的部分**：`DocumentPickerLive` 的 Inbox 清理/呈现逻辑、`ImportEngine`/`LocalDedupe`/`IdentityEngine`、下载状态机、收藏页、旧线 `ios/`、用户 680 首库与 `Download_backup`。

## 无效/错误尝试（避免重走）

- T31 `autoPick`（先出现导入页再自动弹选择器）被 T36 否定为“中间页没去掉”。
- T36/T43 下载页直达系统选择器（`pickAndBeginImport` 从菜单/浮层入口直接调）被老板 2026-12-28 反馈仍无法导入；不要再把入口改回直达或给菜单项加 `pickAndBeginImport`。
- T48「从 JZ 音乐文件夹导入」被老板明确判为重复设计；不要再恢复 `AppFolderImportSheet`、`downloads.importAppFolder` 或空态第二按钮。
- 不要把搜索框放回 `.safeAreaInset(.top)`；不要在条件块里包搜索框（G07 会红/真机丢焦点）。
- 不要把**定位**放回 `.topBarTrailing`（T51 最终：定位在胶囊行最右）；**多选在 T51 后移导航栏右上 `.topBarTrailing`**，不要再把多选塞回操作行（r24 四等宽条已被老板否决）。
- 不要用 `accessibilityHidden` 去消歧交叉淡变两层的同名 AX 标识（r27 实测无效，UI #56 真红）；要让非激活层标识带 `.expanded`/`.compact` 后缀，只有激活层暴露正式标识，并用 UI 唯一性断言钉住（`286c2520`）。

## 防再犯（闸 / 结构约束）

- G33 R4：`ImportSheet` 保持单一 `import.pickFiles`，禁 `.fileImporter`/直接 UIKit/`autoPick`/App 内入口；`DownloadMoreMenu` 只允许 `downloads.import`（及选中时写回），禁 `downloads.importAppFolder`；`DownloadsScreen` 必须有 `ImportSheet(`、`downloads.empty.import`，禁 `AppFolderImportSheet`/`showsFolderImport`/第二按钮；`LocalLibraryServing` 禁 `appFolderCandidates`/`appFolderAudioFiles`/`claimAppFolderFiles`；`AppFolderImportSheet.swift` 若存在即红；红绿考试覆盖。
- **⚠ 以下 G36 R15/T49 与 UI 断言为 r24/r25 历史锚点，已被 T50/T51 最终锚点取代（最终锚点见下方追加：禁 `compact: Bool`/`headerCollapsed`/36-8 阈值，要求 `collapse: CGFloat`、胶囊行、多选 `.topBarTrailing`、`DownloadHeaderScrollPolicy`）**。G36 R15/T49（历史）：`DownloadsScreen` 必须 `showsImport = true` + `ImportSheet(model: library)`，禁 `pickAndBeginImport`/`autoPick`/`func beginImport`；`ImportSheet` 必须 `pickAndBeginImport()` 且禁 `autoPick`；头部必须 `header(proxy: proxy)` → `DownloadHeader(` → `headerActionRow(proxy: proxy)` → `DownloadSearchRow(`，禁止 `ToolbarItemGroup(placement: .topBarTrailing)`（**此条被 T51 反转：多选就在 topBarTrailing**）；`TEST_NAMES` 钉住两条新 UI 用例。
- **⚠ 历史 UI 口径（r24/r25）**：`testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`（开导入页 + 无 `downloads.importAppFolder`）、`testEmptyDownloadsShowsImportCallToAction`（空态开导入页 + 无第二按钮）、`testImportSheetChooseFileOpensSystemPicker`（页内点选择文件才弹选择器）、`testHeaderActionsAndSearchSitBelowBanner`（历史断言四枚操作同在头图下方同一行；**最终断言三胶囊同排、定位靠右、多选与三点同一行、AX 唯一**），`testEditModeSelectAllSelectsVisibleRows` 保留编辑态可用。
- **⚠ 历史闸补充（r24/r25）**：G36 R15/T49 曾要求 `DownloadsScreen` 有 `header(proxy:)` → `DownloadHeader(model: model, compact: headerCollapsed)` → `DownloadActionBar(` → `DownloadSearchRow(`，`DownloadHeader` 必须有 `compact: Bool`/`compactBar`/`summaryLine` 与 `DownloadActionBar`（`DownloadHeaderMetrics.actionBarHeight` + 四个标识）；`DownloadsScreen` 必须有 `onScrollGeometryChange` + `headerCollapsed` 驱动收缩；红例覆盖丢标识、丢统一容器、定位/多选回右上 toolbar、搜索框离开固定头部、头部不随滚动收缩/写死收缩、紧凑头丢摘要条。**T50/T51 后最终锚点相反：禁 `compact: Bool`/`headerCollapsed`/阈值，要求 `collapse: CGFloat` + `DownloadHeaderScrollPolicy` + 胶囊行 + 多选 `.topBarTrailing`，见下方追加的 G36 R15/T50/T51 与 9 条新红例。**
- **⚠ 历史 UI（r25）**：`testHeaderCollapsesWhileScrollingAndKeepsControls` 原断言滚动后标题消失、摘要条/定位/多选/搜索框仍可点、搜索框上移 ≥40pt；**最终（T50/T51）改为：40pt 慢滚时大标题仍在且搜索框已上移（中间态），继续滚到紧凑条、按钮/搜索框可点、回顶恢复**。

## 追加（2026-12-28 晚 · T50/T51：阈值瞬时切换改逐帧连续收缩；四等宽条改收藏页同款胶囊行 + 多选移导航栏右上）

- **老板对 r25 的两条反馈**：①「下载tab的UI确实会随着向下滑动逐渐隐藏那个下载图标，但是不够丝滑，太生硬了，超过一定程度直接变没了，而不是每一帧滑动，逐渐变小，直到小到一定程度再变没」（确认口径：只缩大标题「下载」+ 我的下载头图卡片，胶囊操作行/搜索框保持 44pt 可用；终态保留单行摘要条 + 操作行 + 搜索框）；②「我不喜欢你设计的那4个按钮的重新排版，你可以参考我的收藏，把播放全部、随机、定位做的和我的收藏一样，多选放到右上角和三个点保持在同一行」。
- **根因/教训**：① 用 `headerCollapsed` 布尔 + `withAnimation` 阈值切换（>36/<8）不是老板要的“滚动联动、逐帧渐变”——回差阈值只是二值开关；② 四等宽统一操作条是“自己发明的新样式”，老板早就说了参考收藏页，收藏页 `FavoritesScreen.headerButton` 的口径就是 surface Capsule + caption 字 + 水平 12/垂直 8 内边距、左二（播放全部/随机）+ Spacer + 右一定位。
- **有效解法**：
  - 唯一策略 `DownloadHeaderScrollPolicy`（`ios-v3/.../JZCore/Policies/DownloadHeaderScrollPolicy.swift`）：`progress(offset: Double)` = clamp(offset / 120, 0, 1)；`lerp` 几何插值；`smoothstep` 交叉淡变（两端导数为 0）。UI 只消费策略，不得另写判定。
  - `DownloadsScreen`：`onScrollGeometryChange` → `updateHeaderCollapse` 每帧 `headerCollapse = policy.progress(offset)`（无阈值、无 withAnimation）。大标题「下载」：`@ScaledMetric(relativeTo: .largeTitle)` 行高 × (1−collapse) 连续压缩 frame + scaleEffect(1−collapse, anchor: .bottomLeading) + opacity 末段(0.7→1) smoothstep 淡出；`collapse==1` 时由 `if headerCollapse < 1` 移除。段距（标题底/头图底/操作行底/顶部）用 `collapseSpacing` 逐帧 lerp（展开 Spacing.m → 紧凑 Spacing.s）。
  - `DownloadHeader(model:collapse:)`：`collapse` 0...1 连续插值——头图边长 80→28、圆角 Radius.card→Radius.artwork、水平内边距 12→0、垂直内边距 (32−28)/2；大图标 34pt 随边长 scale，末段(0.72→1) 交叉淡成紧凑 `arrow.down`；卡片背景/描边在末段(0.62→1) 溶解成页面背景；紧凑单行（「我的下载」· 摘要）定义流式高度，展开两行用 overlay 叠放（不影响布局高度，随头图高度居中），两态文字按进度交叉淡变（0.35→0.85 淡出 / 0.5→0.95 淡入）。两套文字各带 `screen.downloads`/`downloads.count` 标识。**r27 首版只靠 `accessibilityHidden(collapse < 0.5)` / `accessibilityHidden(collapse >= 0.5)` 二选一隐藏**，但 XCUITest 仍同时查到两个 `screen.downloads` → UI #56 `Multiple matching elements found` 实红；**r28（`286c2520`）改为：按 `collapse >= 0.5` 只让激活的那份使用正式 AX 标识，另一份加 `.expanded`/`.compact` 后缀**，并在 UI 用例断言 `screen.downloads`/`downloads.count` 在 AX 中各恰好 1 个。教训：交叉淡变的两层视图不能只靠 `accessibilityHidden` 消歧 AX 标识，必须让非激活层的标识本身不同名。
  - `DownloadActionBar`：删除四等宽条/44pt 统一容器，改成收藏页同款胶囊行：HStack(spacing: Spacing.s) { 播放全部, 随机, Spacer(minLength: Spacing.s), 定位 }；按钮 = caption 字 + surface + Capsule + padding h12/v8；标识保留 `downloads.playAll`/`shuffle`/`locate`。
  - 多选：`DownloadsScreen` `.toolbar` 新增 `ToolbarItemGroup(placement: .topBarTrailing) { editButton }`（与左上 `.topBarLeading` 三点同一行），文案「多选/完成」、编辑态强调色，标识 `downloads.edit`；原 `DownloadActionBar` 不再含多选。
- **防再犯（闸/考试）**：G36 R15/T50/T51——`DownloadsScreen` 必须 `onScrollGeometryChange` + `headerCollapse` + `DownloadHeaderScrollPolicy.progress` + `DownloadHeader(model: model, collapse: headerCollapse)`，禁 `headerCollapsed`/`collapseAt`/`expandAt`/`withAnimation…headerCollapse`；`DownloadHeader` 必须 `collapse: CGFloat`、`compactLine`、`summaryLine`、policy.lerp/smoothstep、双 accessibilityHidden 二选一 + 仅激活那份暴露正式标识（另一份 `.expanded`/`.compact` 后缀），禁 `compact: Bool`/`if compact`/`downloads.edit`；`DownloadActionBar` 必须 `struct DownloadActionBar` + `Capsule()` + `Typography.caption` + `Spacer(minLength: Spacing.s)` + 三个动作标识；`DownloadsScreen` 必须双 ToolbarItemGroup + `private var editButton` + `downloads.edit`；红绿考试新增 9 条红例（含胶囊回退矩形、多选塞回操作行、多选不在右上、阈值布尔、withAnimation 跳变、重复 AX 暴露等）。Core 3 条 `DownloadHeaderScrollPolicyTests`，基线 1817→1820。
- **验证**：没有 r26 真机包、也没有录屏；实际证据是 r27/r28 不同滚动偏移的真机截图（`evidence/v3-M8-17/device/r28-01/02/03/04/06*.png`，展开→中间态→继续缩小→紧凑单行摘要条→回顶恢复）、CI UI targeted #57（run `52252732077`，head `286c2520`，14 tests/0 failures）的 `testHeaderCollapsesWhileScrollingAndKeepsControls`（`dragListSteady(40)` 验证中间态标题仍在且搜索框上移，再滚到紧凑条、按钮/搜索框可点、回顶恢复）与 `testHeaderActionsAndSearchSitBelowBanner`（多选与三点同一行、三胶囊同排且定位靠右、AX 唯一性），以及 Core `DownloadHeaderScrollPolicyTests` 3 条 + 本地 gates `gates-r28.log` 66/66。注意 `run_ui_tests.sh` 的 AX 环境失败分类（见 KB-0015 追加）：`kAXErrorCannotComplete` 动作层失败且无 XCTAssert 时按环境失败自动重试一次。

## 检索提示（下次遇到什么先看这张）

- 「点导入还是没反应 / 导入入口怎么又直达选择器了 / 为什么要先开导入页 / 从 JZ 音乐文件夹导入又出现了 / 导入菜单多了一项」
- 「下载页搜索框怎么在头图上面 / 定位多选怎么在右上角 / 下载页参考收藏页排版 / 头部固定」
- 先看 `DownloadsScreen.swift` 的 `header` 与 `showsImport`、`ImportSheet.swift` 的 `pickAndBeginImport`，再跑 G33/G36 红绿考试与两条导入 UI 用例；不要改 `DocumentPickerLive` 参数去“修”入口问题。

## 追加（2026-12-28 晚 · T52/T53：滚动收缩 240pt + ease-out + 只重算头部；导入即时等待/取消/连续进度）

> **⚠ SUPERSEDED（T52）**：上面 T50 小节里的 `progress = clamp(offset / 120, 0, 1)` 线性 120pt 行程与「`@State headerCollapse` 每帧驱动」口径已被 T52 取代（老板对 r28 反馈「缩小一点都不丝滑……是不是因为没有补帧」）。最终口径见下；旧数值仅留作历史。

- **T52 滚动**：`DownloadHeaderScrollPolicy.collapseDistance = 240`；`progress(offset) = easeOut(clamp(offset/240))`，`easeOut(t) = t*(2-t)`（开头跟手、结尾柔和）；仍无阈值/withAnimation。每帧只重算头部：`@Observable DownloadHeaderScrollState`（`collapse` 只读、`update(offset:)`）+ `DownloadHeaderContainer` 读 `state.collapse`；`DownloadsScreen` body 不读 collapse，List/680 行不再每帧重算。详见 KB-0035。
- **T53 导入即时反馈**：`LocalLibraryModel` 暴露 `isPicking`（选择器在途，可观察）与 `pickerCancelled`（取消后置真；开始下一次选择/导入/重开导入页清除）；`ImportSheet` 在 `isPicking` 时显示「正在等待系统选择文件…」（`import.picker.waiting`）+ 多文件复制提示并禁用按钮；取消显示「已取消选择，未导入任何文件」（`import.picker.cancelled`）；选择器 5s 看门狗失败沿用 `alertText`；`beginImport`/`importFiles` 首帧 `.acquiring`；`ImportProgress.totalFraction` 两阶段合并（取回 0→50%、导入 50%→100%）连续不归零。
- **T53 根因证据（2026-12-28 17:16 录屏 + 设备 import.log）**：选 690 首点打开后系统整批复制 → 17:16:04 `picker.dismissed + outcome cancelled`（Inbox 残留 64）→ 17:16:07 `picker.presented` 但画面 4s+ 无选择器（5s 看门狗未到）→ 用户切桌面重开 → 17:16:19 presented → 17:16:29 callback 690 → 17:16:45 import.done（dup=688 fail=2 两个 `.json`）。取消后 App 页空白、再点选择文件无等待态、进度首帧错阶段 + 进度条归零，是 App 侧补上的反馈缺口；系统复制等待本身仍是 iOS 限制，不谎称已解决。
- **闸/测试**：G36 R15/T52/T53 锚点 + 红绿考试新红例；Core 1823（+3：ScrollPolicy +2、totalFraction +1）；`DownloadsUITests` 14 条保持；真机 r30 证据见 `evidence/v3-M8-18/`。

## 追加（2026-12-28 夜 · T60/M8-20：**搜索聚焦不再折叠头图/操作行**——推翻 M8-7 #6 口径）

- **老板 2026-12-28 23:34 原话**：「我的收藏是很完美的！在图标进行缩放的时候无论我什么时候点击搜索都很顺畅，但是下载tab我在点击搜索的时候会给我卡一下，且不会显示图标，我想要让下载tab在进行搜索操作的时候和在我的收藏tab进行搜索时变得一样，很顺畅，点击搜索后不用隐藏图标，直接搜即可」。录屏：`tools/notify/inbox/12-28_233349_1125733595.mov.mov`（30.77s；收藏页 t=6/12/18 搜索时大标题+心形卡+按钮行保留；下载页 t=25s 点搜索后只剩搜索框、t=27s 恢复）。
- **根因**：`DownloadsScreen.swift` 的 `DownloadHeaderContainer` 里 `if !focus.wrappedValue { DownloadHeader(...); DownloadActionBar(...) }`（M8-7 #6 旧口径：聚焦折叠页头给键盘让位）。`@FocusState` 一变就整块卸载头图卡/操作行并让上方布局高度突变（~150pt）→ 图标消失 + 点击瞬间卡一下。收藏页 `FavoritesHeaderContainer` 没有焦点条件，所以顺滑、图标常驻。
- **有效解法（结构上消除）**：删除该 `if !focus.wrappedValue` 条件，`DownloadHeader` 与 `DownloadActionBar` 始终渲染（与收藏页同构）；`@FocusState searchFocused` 只保留 `.focused(focus)` / `.onSubmit` 收键盘 / 定位与离开页清焦点，不再控制头部显隐。旧 M8-7 #6 口径在 `docs/requirements/2026-12-23-播放歌词与界面反馈修复.md` 顶部标 SUPERSEDED，新需求 `docs/requirements/2026-12-28-下载页搜索交互对齐收藏页.md`（R1–R4）。
- **防再犯**：G36 R15/T60 锚点——`DownloadsScreen.swift` **禁止** `focus.wrappedValue` / `if !focus` 条件；必须始终有 `DownloadHeader(model: model, collapse: headerCollapse)`、`DownloadActionBar(`、`DownloadSearchRow(model: model, focus: focus)`；`DownloadHeader.swift` 必须保留 `TextField(...$model.query)` + `.focused(focus)`；新增 2 条红例；`TEST_NAMES` 钉住 `DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites`（搜索聚焦与输入后大标题/头图/播放全部/随机/定位仍在、`screen.downloads` 唯一、过滤仍生效）。
- **教训（通用）**：不要为了让键盘多露两行而在焦点变化时条件卸载整块头部——视觉上图标消失、交互上布局跳变；与同类页面（收藏页）对齐时，先找差异的**条件渲染分支**，而不是加动画/延时去“抹平”跳变。若确需收缩，也只能走既有连续 `collapse` 进度，不做焦点布尔开关。
- **检索提示**：「下载页点搜索图标没了 / 下载搜索卡一下 / 搜索时头图消失 / 搜索聚焦折叠头部 / 下载页搜歌和收藏页不一样」→ 看 `DownloadHeaderContainer` 是否又按 focus 条件隐藏；跑 G36 + `DownloadsUITests.testSearchKeepsHeaderBannerAndActionBarLikeFavorites`。

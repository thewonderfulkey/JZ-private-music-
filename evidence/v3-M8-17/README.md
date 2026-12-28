# v3-M8-17 证据包（T49 + T50/T51：恢复导入旧链路 + 去 App 内重复入口 + 下载页头部重排 / 逐帧平滑收缩 / 收藏页胶囊按钮行 / 多选右上）

- 轮次：v3-M8-17（分支 `fix/m811`，基线 `d08d614a`；产品提交链 `1787e66a`（导入链路/去菜单）→ `262b01bc`（头部重排：头图卡片 + 四等宽操作条）→ `47f1c9a3`（阈值收缩）→ `847bce71`（T50/T51：逐帧连续收缩 + 收藏页同款胶囊行 + 多选移导航栏右上）→ `4f4deee7`（仅 `Version.xcconfig` 改回 LF）→ `286c2520`（修复展开/紧凑两套文字重复暴露 AX 标识）；**最终产品提交 = `286c2520`**）
- 版本：r23 = 2.5.14 (17)（旧布局，被老板否）；r24 = 2.5.15 (18)（头图卡片 + 四等宽操作条）；r25 = 2.5.16 (19)（阈值切换收缩，被老板判「不够丝滑」）；r27 = 2.5.17 (20) `4f4deee7`（T50/T51 首版，UI #56 实红：AX 重复标识）；**最终包 r28 = 2.5.17 (20)**（fast-ipa run #28；#26 因 CRLF 失败）
- 需求：`docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`；计划：`docs/dev/v3-M8-17-plan.md`；KB-0034 / KB-0026 / KB-0012 / KB-0015
- 来源（老板 2026-12-28 六轮连续反馈）：
  1. 「恢复下载tab之前新开一个UI然后点击选择文件，然后导入吧…因为现在点击导入音乐还是无法导入，所以你三个点只留“导入本地音乐”即可，把“从JZ音乐文件夹导入”去掉，这是重复设计」
  2. 「下载tab中除了那三个点，定位、多选、搜索框都应该在我的下载那个图片的下面…参考我的收藏那个UI排版」
  3. r23 真机后：「虽然已经放到了下面，但是排版太丑了，定位和多选怎么放的那么丑，把搜索框以上的部分全部重新编排，整体看起来要好看，可以去网络上找相关UI设计的skill」
  4. r24 真机后：「下载那带图标的一行占地面积太大了，滑动的时候搜索框以上（连带搜索框）并不会自动缩小，只能显示一半歌曲列表…当从顶部向下滑动的时候自动将搜索框以上（连带搜索框）的部分缩小，但是还得显示，因为还需要正常操作这些按钮」
  5. r25 后：「下载tab的UI确实会随着向下滑动逐渐隐藏那个下载图标，但是不够丝滑，太生硬了，超过一定程度直接变没了，而不是每一帧滑动，逐渐变小，直到小到一定程度再变没会变得丝滑一些，是否理解我的意思」
  6. 同轮：「另外我不喜欢你设计的那4个按钮的重新排版，你可以参考我的收藏，把播放全部、随机、定位做的和我的收藏一样，多选放到右上角和三个点保持在同一行」
- 已确认口径（ask_user_question；随后追加按钮改收藏页同款胶囊 + 多选移右上）：只收缩「下载」大标题 + 我的下载头图卡片；胶囊操作行与 44pt 搜索框保持原大小可用；收缩终态保留单行摘要条 + 操作行 + 搜索框。

## 0 根因 / 历史口径

- 导入问题不是引擎 bug：T31 `de729c31` 把「入口 → ImportSheet → 页内选择文件 → 系统选择器」改成 `autoPick`（“减少一层链路”）；T36 `ca6884fd`/`382823a1` 改成下载页入口 `pickAndBeginImport` 直达选择器；T43 `3841c608` 换应用内菜单；T48 `48b6f78e` 又加「从 JZ 音乐文件夹导入」第二入口。老板实测 r22 仍无法导入、且 App 内入口重复，要求回到 T31 前。
- r22 设备 `import.log` 尾部（`device/baseline-container.json`，12-28 11:44–11:45 本地）再次出现 `picker.presented → dismissed → outcome cancelled`（无 callback）与 `picker.inbox-cleanup removed=69`，支持直达入口仍会撞系统选择器呈现/复制的判断。
- T31 前版本（`de729c31^`）的 `ImportSheet` 无 autoPick、下载页入口只 `showsImport = true`，旧 UI 用例正是「点入口打开导入弹层 → 关闭回页」；本轮恢复该口径。
- 布局三次迭代：r23 两枚胶囊靠右悬浮被否 → r24 四等宽统一操作条 → r25 阈值切换滚动收缩（>36 隐藏大标题、<8 回顶）→ 老板反馈「不够丝滑」「不喜欢四等宽按钮」→ T50/T51：滚动偏移逐帧映射连续进度插值（唯一策略 `DownloadHeaderScrollPolicy`），操作行改为收藏页同款胶囊（播放全部/随机靠左、定位靠右），多选移到导航栏右上与三点同一行。教训：不要自己发明新样式（收藏页已有参考样式）；不要用阈值布尔开关冒充“滚动联动”。
- r27/UI #56 实红：展开两行与紧凑单行两套文字同时渲染做交叉淡变时，两套都挂着 `screen.downloads`/`downloads.count` 等标识，XCUITest 报 Multiple matching elements（AX 重复）。修法：按 `collapse >= 0.5` 只让激活那套暴露正式标识，另一套用 `.expanded`/`.compact` 后缀；UI 断言唯一性。

## 1 实现（最终 `286c2520`）

- **导入（单入口，T49）**：`DownloadsScreen` 三点菜单（未选中仅「导入本地音乐」；选中时保留「写回所选」）/空态 CTA → `showsImport = true` → `ImportSheet`（「导入本地音乐」+ 关闭 + 「选择文件导入」+「选择文件」）；页内「选择文件」→ `LocalLibraryModel.pickAndBeginImport()` → `DocumentPickerLive`（`[.audio,.item]` + `asCopy:true` + 多选不变）→ 选中后 `beginImport` → 同一条 `ImportEngine.importFiles`；取消留在导入页、不报错；关闭回下载页。
- **删除重复设计**：删除 `AppFolderImportSheet.swift`、`DownloadMoreMenu` 第二项、空态 `downloads.empty.importAppFolder`、`LocalLibraryModel.folderCandidates/...`、`LocalLibraryServing.appFolderCandidates` 与 `LocalLibrary` 实现、`LocalImportCopy.appFolder*`、T48 两条 Core 断言。
- **下载页固定头部（收藏页结构，T50/T51 终版）**：
  - 导航栏：左上三点 `.topBarLeading`；右上「多选/完成」`.topBarTrailing`（`editButton`，编辑态变「完成」并高亮），与三点同一行。
  - 展开态：`下载`（`downloads.title`）→ `DownloadHeader` surface 头图卡片（80 渐变头图 + 「我的下载」`screen.downloads` + 摘要）→ `DownloadActionBar` **收藏页同款胶囊行**（`HStack(spacing: Spacing.s)`：播放全部 / 随机靠左、`Spacer(minLength: Spacing.s)`、定位靠右；caption 字 + surface + `Capsule()` + 横 12/纵 8 内边距，与 `FavoritesScreen.headerButton` 一致；标识 `downloads.playAll`/`shuffle`/`locate`）→ `DownloadSearchRow` 44pt surface 搜索框（`downloads.search`）→ List。
  - **逐帧连续收缩（T50）**：唯一策略 `JZCore/Policies/DownloadHeaderScrollPolicy.swift`（`progress(offset) = clamp(offset/120, 0, 1)`、`lerp`、`smoothstep`）。`DownloadsScreen` 的 `onScrollGeometryChange` 每帧把内容偏移映射为 `headerCollapse`（无阈值布尔开关、无 `withAnimation` 跳变）。大标题「下载」：`@ScaledMetric(.largeTitle)` 行高 ×(1−collapse) 连续压缩 frame + `scaleEffect(1−collapse, anchor: .bottomLeading)` + 末段（0.7→1）smoothstep 淡出；`collapse == 1` 时移除。段距逐帧 lerp（展开 `Spacing.m` → 紧凑 `Spacing.s`）。`DownloadHeader(model:collapse:)`：头图 80→28、圆角 `Radius.card`→`Radius.artwork`、水平内边距 12→0、垂直内边距 (32−28)/2；大图标随边长缩放、末段（0.72→1）交叉淡成紧凑 `arrow.down`；卡片背景/描边末段（0.62→1）溶解进背景；紧凑单行定义流式高度，展开两行 overlay 叠放（不影响布局高度）并交叉淡变（0.35→0.85 淡出 / 0.5→0.95 淡入）；两套文字用 `accessibilityHidden(collapse < 0.5)` / `accessibilityHidden(collapse >= 0.5)` 并配合“仅激活那份暴露正式标识”（`screen.downloads`/`downloads.count`/`downloads.duration`/`downloads.size`；另一份带 `.expanded`/`.compact` 后缀）避免 AX 重复。操作行与搜索框保持原大小可用；iOS 17 无 `onScrollGeometryChange` 保持展开。
  - 搜索聚焦仍折叠头图与操作行（搜索框不进 if 块，G07）；空库同样保留头图。
- **历史候选**：r23 `1787e66a` 首版（被否）；r24 `262b01bc` 头图卡片 + 四等宽条；r25 `47f1c9a3` 阈值收缩（>36/<8 + withAnimation）与四等宽条，被老板 12-28 两条反馈否决；r27 `4f4deee7` T50/T51 首版（UI #56 因 AX 重复标识失败）；r23–r27 仅作历史证据。
- **保留不动**：`DocumentPickerLive` 系统选择器参数/Inbox 清理/呈现逻辑、`ImportEngine`/`LocalDedupe`/`IdentityEngine`、`DownloadModel` 状态机、`DownloadRow`/`SongRow`、收藏页、旧线 `ios/`、用户 680 首库与 `Download_backup` 690 个文件。
- **CI 工具（本轮附带）**：`tools/dev/run_ui_tests.sh` 的 `classify()` 新增 `ax_environment_only`——日志仅含 XCUITest AX 动作层失败（`Failed to (failed to) scroll to visible` + `kAXErrorCannotComplete` / `Timed out while evaluating UI query`）、没有任何 `XCTAssert` 时归 `env_failed` 自动重试一次（真实断言失败不重试）；`--selftest` 9 例。

## 2 验收判据对账（用户可观察）

| ID | 判据 | 结果 | 证据 |
|---|---|---|---|
| R1 | 三点菜单未选中时只有「导入本地音乐」，无「从 JZ 音乐文件夹导入」；空态只有一个导入按钮 | PASS（真机 r24/r25/r27/r28；CI UI #57；G33/G36） | `device/r28-07-menu.png`、`device/r24-02-menu.png`；UI `testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent` / `testEmptyDownloadsShowsImportCallToAction`；`ci/ui-targeted-57-v3-uitest.log` |
| R2 | 导入入口先开「导入本地音乐」页（关闭/选择文件），不直达系统选择器；关闭回下载页 | PASS（r28 真机；r24/r25/r27 同代码路径） | `device/r28-07-menu.png` → `r28-08-import-sheet.png` → `r28-14-back-downloads.png`；UI 断言 `import.pickFiles`/`import.close`（CI #57） |
| R3 | 导入页点「选择文件」才弹系统多选选择器；选中后本页显示进度/结果；取消留在本页不报错 | PASS（最终包 r28 真机：选择导入 `r28-11-import-result.png`「导入结果 跳过重复 1 首」；`device/r28-import-log-tail.txt` 08:14:14Z presented → 08:15:23Z callback → import.done imported=0 dup=1 fail=0；取消 `r28-12-picker-cancel.png` → 点 X → `r28-13-after-cancel.png` 回导入页无报错；取消链路日志：`device/r28-cancel-log-tail.txt` 只有 08:16:07Z `picker.cancelled` / `picker.outcome cancelled` 两行（无 import.* 事件），其 08:15:54Z `picker.inbox-cleanup` / `picker.presented` 两行在 `device/r28-import-log-tail.txt`（尾）与 `device/r28-after-container.json` 的 `import.log.tail`） | UI `testImportSheetChooseFileOpensSystemPicker`（CI #57）；KB-0026 |
| R4 | 展开态：导航栏左上三点 + 右上「多选」同一行；标题 → 头图卡片 → 收藏页同款胶囊行（播放全部/随机靠左、定位靠右同一行）→ 搜索框 → 列表 | PASS（r28 真机 `device/r28-01-expanded.png`；UI #57 `testHeaderActionsAndSearchSitBelowBanner`：多选与三点都在头图上方同一行、三胶囊同排、定位靠右、搜索框在操作行下方，且 `screen.downloads`/`downloads.count` 在 AX 中唯一；G36 R15/T51） | `device/r28-01-expanded.png`；`ci/ui-targeted-57-v3-uitest.log`；`tools/gates/g36_m8_10_contracts.py` |
| R5 | 编辑态导航栏右上「多选」→「完成」并高亮，底栏全选/删除/进度、左滑、行契约不回归 | PASS（r28 真机 `device/r28-05-compact-edit-topright.png`：收缩态点右上多选→「完成」强调色+底栏全选/删除；UI #57 `testEditModeSelectAllSelectsVisibleRows` / `testEditModeMultiDeleteNeedsConfirm` / `testSwipeEditSitsLeftOfDelete` 通过） | `device/r28-05-compact-edit-topright.png`；`ci/ui-targeted-57-v3-uitest.log` |
| R6 | 用户 680 首库与 `Download_backup` 690 个文件不被改动 | PASS：r28 真机导入重复文件（dup=1）与取消选择后，目录计数 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 与 baseline 一致；`Downloads.json.records` = 680 见 `r28-after-container.json`（`baseline-container.json` 对 Downloads.json 仅记 `"parsed"`，无 records 字段）；import.log 8293 → 8364 行仅本轮操作日志 | `device/baseline-container.json`、`r28-after-container.json`、`r28-import-log-tail.txt`、`r28-cancel-log-tail.txt` |
| R7 | 列表滚动时头部随偏移逐帧连续收缩（不是阈值瞬间切换）：大标题与头图卡片连续变小、末段淡出/并入单行摘要条；回顶逐帧放大恢复；胶囊操作行与搜索框保持原大小可点可输入 | PASS（r28 真机：`r28-01-expanded.png` → `r28-02-header-mid.png`（中间态：大标题/头图卡片/头图缩小，卡片底仍可见）→ `r28-03-header-compact.png`（继续缩小到很小）→ `r28-04-header-compact-clean.png`（大标题消失、并入单行摘要条，胶囊行/搜索框仍在）→ `r28-06-scrollback-expanded.png`（回顶恢复展开）；UI #57 `testHeaderCollapsesWhileScrollingAndKeepsControls`：40pt 慢滚后大标题仍在且搜索框已上移，再滚到紧凑条、按钮/搜索框可点、回顶恢复；Core `DownloadHeaderScrollPolicyTests` 3 条；G36 R15/T50 与 9 条新红例） | `device/r28-01/02/03/04/06*.png`；`ci/ui-targeted-57-v3-uitest.log`；`ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/DownloadHeaderScrollPolicy.swift` |

判据补充：G33 R4（单入口/禁 App 内入口）/ G36 R15(T49+T50+T51) 在源码与红绿考试中固化；Core 1820/0（基线 1820）；依赖指纹以最终产品提交 `286c2520` 为准。

## 3 CI / 本地判据 / 包

- 本地（最终产品树 `286c2520`）：
  - `python tools/gates/run_all.py` → **33 闸 + 33 场考试 66/66 绿**（`local/gates-r28.log`；含 G36 新锚点 + 红绿考试、G01/G07/G12/G33/G37）。
  - WSL `verify.sh --core-only` → **1820 tests / 0 failures**（`local/core-tests-r27.log`；新增 `DownloadHeaderScrollPolicyTests` 3 条，`tools/dev/test_baseline.txt` min_tests 1817→1820；Core 自 847bce71 后未改，r28 只改 JZMusicUI/UITests）。
  - `python tools/dev/kb.py check` → 34 张通过。
- CI（最终产品提交 `286c2520`）：
  - verify-fast **#59**（run `52252727570`）success：gates / logic / adapters 全 success；日志 `ci/logs-52252727570/`，run/jobs JSON `ci/verify-fast-59-*`。
  - ui-targeted **#57**（run `52252732077`，scope `DownloadsUITests`，14 条）= **14 tests / 0 failures / `TEST SUCCEEDED`**：`ci/ui-targeted-57-run.json`、`-jobs.json`、`ci/logs-52252732077/`、`ci/ui-targeted-57-v3-uitest.log`（工作流只在 failure 时上传 artifact，成功 run 无 artifact 包；该日志即 ui-targeted job 完整日志 `0_ui-targeted（受影响子集）.txt`，含 14 条 `passed` 与 `Executed 14 tests, with 0 failures` / `** TEST SUCCEEDED **`）。
  - fast-ipa **#28**（run `52252736412`）success → **最终包 r28** `ipa/JZ-Music-v2.5.17-286c252-r28-ios-unsigned.ipa`（6,928,123 B，sha256 `a93147aa985e39e732718e539a511ba600027f70725950aa9ba7a78b5c946af7`，主二进制 22,952,264 B `7c03d0d354405017eba2fc19c19944f9fc81bbd5d7becff3f25f2cc9929251d8`，audit 16/16，版本 2.5.17 / 20）；日志 `ci/logs-52252736412/`。
  - 历史/候选（非最终，供对账）：**r27**（`4f4deee7`）：verify-fast #58（`52244972679`）success、fast-ipa #27（`52244976345`）success → `ipa/JZ-Music-v2.5.17-4f4deee-r27-ios-unsigned.ipa`（6,928,287 B，sha256 `765536af…`），但 ui-targeted **#56**（`52246072863`）**failure** = `testHeaderActionsAndSearchSitBelowBanner` 报 `Multiple matching elements found`（AX 里两个 `screen.downloads`）——真实缺陷，已在 `286c2520` 修复并加 UI 唯一性断言；**#26**（`52243508237`，`847bce71`）failure = 出包闸「包内版本 2.5.17 != 2.5.17」根因 `Version.xcconfig` CRLF 致 VERSION 带 `\r`（`4f4deee7` 改回 LF）；ui #53/#54（`47f1c9a3`）failure = 模拟器 AX 动作层 `kAXErrorCannotComplete`（未到断言，`run_ui_tests.sh` 已补分类）；#55 被 #56 concurrency 取消；verify #57（`52243500379`，`847bce71`）success；verify #56 / fast-ipa #25（`47f1c9a3`）success；r25/r24/r23 候选 IPA 留在 `ipa/`。
- 真机安装：`device/install-r28.log`（全能签 pipeline，**16:10:45 Installation succeed**，r28 = 2.5.17 (20) `286c2520`；`device/JZ 音乐_2.5.17_20261228161018.ipa` 7,122,319 B）。设备 iPhone 15 / iOS 27.2.1（`00008120-0014286E36C2601E`），USB 在线。
- 真机验证（最终包 r28）：
  - 布局/按钮：`r28-01-expanded.png`（三点左上 + 多选右上同行、头图卡片、胶囊行播放全部/随机靠左 + 定位靠右、搜索框）。
  - 平滑收缩：`r28-01` → `r28-02-header-mid.png`（慢滚约 50pt，中间态）→ `r28-03-header-compact.png`（继续滚，头图/标题很小、仍可见）→ `r28-04-header-compact-clean.png`（滚过 120pt，大标题消失、紧凑摘要条 + 胶囊行 + 搜索框）→ `r28-06-scrollback-expanded.png`（回顶恢复展开）。中间态/末态由滚动偏移直接驱动（无阈值跳变）。
  - 编辑态：`r28-05-compact-edit-topright.png`（收缩态点右上「多选」→「完成」高亮 + 底栏全选/删除）；点回「完成」恢复。
  - 导入链路：`r28-07-menu.png`（仅一项）→ `r28-08-import-sheet.png` → `r28-09-picker.png` → `r28-10-picker-selected.png` → `r28-11-import-result.png`（跳过重复 1 首）；`r28-import-log-tail.txt` 08:14:14Z→08:15:23Z；取消 `r28-12-picker-cancel.png` → `r28-13-after-cancel.png` 回导入页无报错；取消日志 `r28-cancel-log-tail.txt` = 08:16:07Z cancelled 两行，08:15:54Z presented 在其前一行（`r28-import-log-tail.txt` 尾 / `r28-after-container.json` 的 import.log.tail）；`r28-14-back-downloads.png` 关闭回下载页。
  - 容器：`r28-after-container.json` 目录计数 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0、`Downloads.json.records` 680、import.log 8364 行；目录计数与 `baseline-container.json` 一致（baseline 对 Downloads.json 仅记 `"parsed"` 无 records 字段，import.log 8293 行）。手机停在下载页（展开态）。
  - 注：r28 复验首次点「选择文件」时操作者误入 `Download` 子目录后取消（未选文件、未导入；该次取消无单独归档日志，不作为 R3 证据）；重新按可见列表进入 `Download_backup` 后导入成功（08:14:14Z→08:15:23Z，R3 证据）。

## 4 允许改 / 未动 / 风险

- 允许改：`DownloadHeader.swift`、`DownloadsScreen.swift`、`ImportSheet.swift`、`DownloadMoreMenu.swift`、`LocalLibraryModel.swift`、`JZCore/LocalImportCopy.swift`、`LocalLibraryModels.swift`、`LocalLibrary.swift`、`ImportEngineTests.swift`、`DownloadsUITests.swift`、`JZCore/Policies/DownloadHeaderScrollPolicy.swift`、`JZCoreTests/DownloadHeaderScrollPolicyTests.swift`、`tools/gates/g33*`/`g36*`、`tools/dev/run_ui_tests.sh`、`tools/dev/test_baseline.txt`、`Version.xcconfig`、需求/计划/知识库/CHANGELOG/证据。
- 未动：旧线 `ios/`；`DocumentPickerLive` 系统选择器路径与参数；`ImportEngine`/`LocalDedupe`/`IdentityEngine`；`LocalImportSourceLive` acquire/清理；`DownloadModel` 状态机；`DownloadRow`/`SongRow`；收藏页；用户 680 首库与 `Download_backup` 690 个文件。
- 未验 / 风险：
  1. **系统选择器 `asCopy:true` 选 App 自己 Documents 的 690 首（27GB）仍可能长时间不回调**（KB-0026）：真机验证了单首重复文件完整链路与取消，**未验证 690 首批量**；建议遇大批量无回调按 KB-0026 处理，不要归因导入引擎。
  2. 真机验证用已入库重复文件，没有向老板 680 首库新增歌曲；新歌首次入库路径由 Core 断言（1820/0，沿用 12-25 真机 690 选 680 导入 / 8 重复 / 2 不支持证据）覆盖。建议如需现场看新歌入库用独立设备/空库环境。
  3. **滚动收缩依赖 iOS 18+ `onScrollGeometryChange`**：目标部署 iOS 17；iOS 17 上头部保持展开态（不崩溃、无收缩）。真机与 CI 模拟器均为 iOS 18+。建议如要覆盖 iOS 17，补 GeometryReader/PreferenceKey 兼容实现。
  4. 模拟器 AX 动作层 `kAXErrorCannotComplete` 环境抖动（CI #53/#54 同型）：已把「仅 AX 动作失败且无 XCTAssert」归 `env_failed` 自动重试一次（`run_ui_tests.sh`，selftest 9 例）；若再出现断言失败仍按 `test_failed` 不重试。建议保留失败 run 日志（`ci/logs-*`），以最终绿 run 为准。
  5. 候选历史：r25（`47f1c9a3`，阈值收缩 + 四等宽条）被老板否决；r27（`4f4deee7`，T50/T51 首版）AX 标识重复（UI #56 实红）；r24/r23 更早。最终只认 r28（2.5.17 (20) `286c2520`）；其他真机证据只作历史。
  6. 真机未拍录屏，逐帧观感由 4 张不同滚动偏移截图 + 回顶 + UI 中间态断言 + Core 策略单测证明；建议如需更细逐帧可另拍录屏（不改产品）。

## 5 独立双裁判（T44 双裁判制）

- 功能裁判：**PASS**（R1–R7 全 PASS、0 MUST_FIX；`judge/verdict-functional.json`；round1 归档 `judge/verdict-functional-round1.json`）。
- 证据对账裁判：round1 **FAIL**（7 项 MUST_FIX，归档 `judge/verdict-evidence-round1.json`：KB-0015 把 #54 写成绿；KB-0034 的 r26/录屏表述；KB-0034/KB-0026 旧 T49 口径未标 SUPERSEDED；plan 未回填；取消日志引用错位；需求旧句；R6 baseline 缺 `Downloads.json.records`）→ 已逐项修正；round2 **FAIL**（2 项 MUST_FIX，归档 `judge/verdict-evidence-round2.json`：plan/HANDOFF 硬编码 manifest 文件数；plan/HANDOFF 预写双裁判 PASS 与状态不符）→ 已修正（不硬编码文件数；状态按实际回填）→ round3 **PASS**（must_fix=[]，归档 `judge/verdict-evidence-round3.json`，`judge/verdict-evidence.json` 为最终判决；manifest 哈希一致（files 以 manifest.json 为准）、criteria 14/14、CI #59/#57/#28、audit 16/16、真机 r28、gates 66/66、Core 1820/0、kb 34 张均核对通过）。
- 请求：`judge/judge-request-evidence.md`、`judge/judge-request-functional.md`；裁判为未参与开发的独立子 Agent。

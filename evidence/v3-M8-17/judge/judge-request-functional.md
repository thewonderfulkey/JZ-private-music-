# 功能裁判请求（v3-M8-17 / T49 + T50/T51，最终包 r28）

你是**功能裁判**（站在老板的角度找反例；只读，不改产品/证据，只写你的判决文件）。

## 老板原话与目标（2026-12-28，对 r22 = 2.5.13 (16) 的六轮连续反馈）
1. 「恢复下载tab之前新开一个UI然后点击选择文件，然后导入吧，恢复成那个版本，我说减少一层链路那个时候之前的那个版本，因为现在点击导入音乐还是无法导入，所以你三个点只留“导入本地音乐”即可，把“从JZ音乐文件夹导入”去掉，这是重复设计」。
2. 「下载tab中除了那三个点，定位、多选、搜索框都应该在我的下载那个图片的下面，而不是上面，你可以参考我的收藏那个UI排版」。
3. 「我看虽然已经放到了下面，但是排版太丑了，定位和多选怎么放的那么丑，你可以连带着把搜索框以上的部分全部重新编排，整体看起来要好看，可以去网络上找相关UI设计的skill」。
4. 「我的下载那带图标的一行占地面积太大了，但是当滑动的时候搜索框以上（连带搜索框）并不会自动缩小，导致只能显示一半的歌曲列表，非常影响用户体验，所以我想要当从顶部向下滑动的时候自动将搜索框以上（连带搜索框）的部分缩小，但是还得显示，因为还需要正常操作这些按钮」。
5. 「下载tab的UI确实会随着向下滑动逐渐隐藏那个下载图标，但是不够丝滑，太生硬了，超过一定程度直接变没了，而不是每一帧滑动，逐渐变小，直到小到一定程度再变没会变得丝滑一些，是否理解我的意思」。
6. 「另外我不喜欢你设计的那4个按钮的重新排版，你可以参考我的收藏，把播放全部、随机、定位做的和我的收藏一样，多选放到右上角和三个点保持在同一行」。

已确认口径（ask_user_question）：只收缩「下载」大标题 + 我的下载头图卡片，胶囊操作行/搜索框保持原大小可用；收缩终态保留单行摘要条 + 操作行 + 搜索框。

## 你要核对（逐条判据找反例）
读：`docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`（R1–R7）、`evidence/v3-M8-17/README.md`、`docs/dev/v3-M8-17-plan.md`、代码提交 `1787e66a` / `262b01bc` / `47f1c9a3` / `847bce71` / `4f4deee7` / `286c2520`（`git show`；重点 `DownloadsScreen.swift`、`DownloadHeader.swift`、`ImportSheet.swift`、`DownloadMoreMenu.swift`、`LocalLibraryModel.swift`、`DownloadHeaderScrollPolicy.swift`、`DownloadsUITests.swift`、`tools/gates/g33*`/`g36*`、`tools/dev/run_ui_tests.sh`）、KB-0034 / KB-0026 / KB-0012 / KB-0015。
看真机截图（本地）：`evidence/v3-M8-17/device/` 下 `r28-01-expanded.png`、`r28-02-header-mid.png`、`r28-03-header-compact.png`、`r28-04-header-compact-clean.png`、`r28-05-compact-edit-topright.png`、`r28-06-scrollback-expanded.png`、`r28-07-menu.png`、`r28-08-import-sheet.png`、`r28-09-picker.png`、`r28-10-picker-selected.png`、`r28-11-import-result.png`、`r28-12-picker-cancel.png`、`r28-13-after-cancel.png`、`r28-14-back-downloads.png`、`r28-import-log-tail.txt`、`r28-cancel-log-tail.txt`、`r28-after-container.json`、`baseline-container.json`、`install-r28.log`；CI UI 日志 `ci/ui-targeted-57-v3-uitest.log`（历史 `ui-targeted-53/54/56` 可作背景）。

逐条判断 R1–R7 是否被证据支撑、有没有反例：
1. **R1** 菜单（未选中）/空态只有导入本地音乐、无 App 内入口；**R2** 入口先开 ImportSheet（不直达选择器）、关闭回页；**R3** 页内点「选择文件」才弹系统多选选择器、选中后同页进度/结果、取消留在页内（r28 `r28-08`→`r28-09/10`→`r28-11`；`r28-12`→`r28-13` 取消回页；logs）；
2. **R4** 展开态：导航栏左上三点 + 右上「多选」同一行；标题 → 头图卡片 → 收藏页同款胶囊行（播放全部/随机靠左、定位靠右同一行）→ 搜索框 → 列表；对照 `FavoritesScreen.headerButton` 是否一致；**R5** 编辑态右上「多选/完成」高亮 + 底栏/左滑不回归；**R7** 逐帧滚动联动：`DownloadHeaderScrollPolicy.progress` 连续进度（无 36/8 阈值、无 withAnimation 跳变）驱动标题高度/缩放/淡出与头图 80→28/圆角/间距/字号交叉淡变，`r28-01`→`r28-02`→`r28-03`→`r28-04`→`r28-06` 能否证明中间态渐进、操作行与 44pt 搜索框保持可点可输入；iOS 17 保持展开是否已如实登记；
3. **R6** 用户 680 首库 / `Download_backup` 690 个文件不动（r28 容器/logs）；
4. 是否有症状掩盖（加等待/定时器/重试/只改文案/阈值瞬间切换）；是否有第二套导入或去重引擎；是否越界（`DocumentPickerLive`/引擎/状态机/收藏页/旧线 `ios/` 未动）；`run_ui_tests.sh` 的 AX 环境失败自动重试口径是否只覆盖“无 XCTAssert 的 AX 动作错误”而未吞掉真实断言失败（可读脚本与 selftest）；
5. 判据是否只来自用户可观察结果、是否与老板六轮原话一一对应；候选历史（r23–r27、CI #26/#53/#54/#55/#56）是否如实记录未冒充最终；
6. 把已知未验项写成 residual 仍判 PASS 是否成立（系统选择器 `asCopy:true` 选 690 首未验、新歌首次入库未验、iOS 17 未验、未拍录屏仅 4 张滚动偏移截图+UI 中间态断言）——若你认为必须真机补验，写 `must_fix` 并说明理由。

如认为存在必须修的问题写 `must_fix`；仅记录性说明写 `notes`。

## 输出
写到 `evidence/v3-M8-17/judge/verdict-functional.json`（UTF-8 JSON）：
```json
{"role":"functional","round":"v3-M8-17","verdict":"PASS|FAIL","must_fix":["..."],"criteria":{"R1":"PASS|FAIL|未验","R2":"...","R3":"...","R4":"...","R5":"...","R6":"...","R7":"..."},"notes":["..."]}
```
并在最终回答里原样给出该 JSON。只保留一个 verdict；有 must_fix 则 verdict=FAIL。不要修改其它文件。

# HANDOFF · v3-M8-19 / 2.5.19 (22)（2026-12-28，产品 head `e9faaa70`）

## 0 一句话状态
本轮目标：① T54 把下载 tab 的头部滚动收缩「这一套」移植到其他合适歌曲列表；② T55 查导入本地歌曲全选卡在系统选择器 4–10 秒的根因并找办法（老板要求先真机验证 asCopy:false 外部文件；达不到预期就停下商讨）。
当前状态：**T54 已落码并编译/真机验证（verify-fast #64 success、fast-ipa #32 → r32 已装；ui-targeted #60 收尾时仍 in_progress，未完成不宣称全绿）**；**T55 已验证并失败（asCopy:false 对外部文件同样不回调）→ 按老板要求停下，导入产品未改，等待 A/B 拍板**。未完成/待拍板：T55 导入方向；ui-targeted #60 结果；歌手页等未拍真机（共享代码 + 闸/UI 覆盖）。

## 1 本轮目标与非目标
- 要做什么：下载页头部收缩机制共享化后移植到酷我热歌/网易热歌/B 站榜/最新单曲/歌单详情/歌手页/已导入歌单/收藏页；导入卡顿取证 + asCopy:false 真机验证。
- 明确不做：不改导入入口/选择器产品参数（验证只在 diag 分支）；不落码 A 方案（老板未批准，先验证）；不导入到发现首页/歌单广场/歌手大全/搜索页/最近播放；不动 Core 引擎/播放/搜索/网络/行组件/旧线 `ios/`；不清理用户数据。

## 2 任务台账（逐项；唯一真源 = `docs/dev/v3-M8-19-plan.md`）
- [完成] T54a 需求/口径/计划；历史查重；判据 R1–R7：需求 `docs/requirements/2026-12-28-列表头部收缩移植与导入卡顿验证.md`、本计划；KB-0035/KB-0034/KB-0012/KB-0026 已查。
- [完成] T54b 共享滚动收缩：`Discover/Shared/HeaderScrollCollapse.swift`（`HeaderScrollCollapseState` + `HeaderScrollCollapseObserver` + `HeaderCollapseTextBlock`，onGeometryChange 实测高度）；`DownloadsScreen` 切共享类型（行为/布局不变）。
- [完成] T54c 发现列表骨架/标题/hero：`DiscoverListScaffold` hero builder + 状态 + observer + `CollapsingHero`；`DiscoverListTitleHeader`、`PlaylistDetailHero`(112→28)、`ArtistDetailHero`(88→28)、`ImportedPlaylistHero`(96→28)；B 站只缩标题保留 tabs/期数；7 个 screen 传 collapse。
- [完成] T54d 收藏页：`FavoritesHeaderContainer` + `FavoritesBanner`（大标题压缩淡出、96→28 心形、两态文字）；按钮行/搜索固定；`songList` 挂 observer。
- [完成] T54e 闸/考试：G36 T52 改共享锚点；T54 锚点 + 13 条新红例；fake 源同步；G36 gate + 考试全过；G23 误伤改名 `expandedBlockHeight` 后通过。
- [完成] T54f UI 用例：`DiscoverUITests.testChartHeaderCollapsesWithScroll`（40pt 慢滚→紧凑→回顶）。
- [进行中] T54g 版本/CI/真机：`Version.xcconfig` 2.5.19 (22)；head `e9faaa70`；verify-fast **#64** success；fast-ipa **#32** success → r32（6,958,857 B sha `6410dbf0…` main 23,068,096 B `78bfb7fb…` audit 16/16）；r32 真机装 20:42:10 并截图验证酷我热歌/B 站/酷我歌单/收藏/下载回归（`evidence/v3-M8-19/device/r32-*.png`）；**ui-targeted #60（run 52292667128，scope Discover/Downloads/Favorites）收尾时仍 in_progress（预计 Intel runner 90–120 分钟）**（`evidence/v3-M8-19/ci/ui60-*` 待补；工作流 timeout 240 分钟）。
- [完成] T55a 19:15 录屏 + `import.log` 取证：`evidence/v3-M8-19/device/import-log-1915.txt`、`import-log-1915-timeline.txt`、`recording-frames/`；确认卡在 asCopy:true 系统复制（presented→callback 10s；点打开→回调约 4–6s）。
- [完成] T55b 老板口径：先真机验证 asCopy:false 外部文件；失败即停商讨（未批准 A 落码）。
- [完成（失败）] T55c asCopy:false 外部验证：diag 分支 `diag/asCopy-inplace` `5f535d15`（2.5.20/23，fast-ipa #33 success）；外部文件 `jz-probe-song.mp3`（用户库内已有曲 3.6MB）放「蛋蛋不语」Documents；r32(asCopy:true) 基线：外部文件打开同秒 callback 1 → 跳过重复 1 首（records 680）；r33(asCopy:false)：打开后 46s 无 callback、选择器停住 → 下滑取消（dismissed/cancelled）→ 已取消提示；证据 `evidence/v3-M8-19/diag/`（`import-log-r33-diag-tail.txt`、d2/d4/d5/d6/d7/d8 png）。外部文件已删、r32 已装回（`device/reinstall-r32-after-diag.log`）。**结论：asCopy:false 对外部文件也不回调，产品导入未改。**
- [进行中] T55d KB/证据/收尾：KB-0035/KB-0012 已更新（35 张，check 通过）；`evidence/v3-M8-19/README.md` + CHANGELOG 已写；本 HANDOFF 写入；待 ui-targeted #60 结果回填 + 提交 push；**导入 A/B 未拍板**（T55 未完成）。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. **T55 导入方向等老板拍板（阻塞）**：A = 导入页内保留「选择文件」+ 增加 App 自己 `JZ音乐` 文件夹直导（复用 T38/T48 已验证 Domain `appFolderAudioFiles`/`claimAppFolderFiles`，不复制、立即有进度；只解决 App 内文件如 `Download_backup` 690 首）；B = 保持系统选择器单入口现状（外部批量/App 内 690 首仍等系统复制 4–10s）。老板已明确「没达到预期需要停下接着商讨方案」；**未拍板前不要改导入入口/选择器参数，不要再试 asCopy:false**。
2. **ui-targeted #60**：run `52292667128`（head e9faaa70，scope `DiscoverUITests DownloadsUITests FavoritesUITests`）收尾时 in_progress；完成后抓日志到 `evidence/v3-M8-19/ci/ui60-*`；若红先按日志定位（注意新 UI 用例 `testChartHeaderCollapsesWithScroll` 与 Favorites/Downloads 回归），不要盲目出最终包。
3. 真机未拍：歌手页、已导入歌单详情、最新单曲（共享 `DiscoverListTitleHeader`/`ArtistDetailHero`/`ImportedPlaylistHero` + 闸 + UI 套件覆盖；建议下一轮顺手看一眼）。
4. 文档：`docs/dev/v3-M8-19-plan.md` T54g/T55d 状态回填；`evidence/v3-M8-19/README.md` 中 ui60 结果占位回填；docs/evidence 提交 push。

## 4 当前分支 / worktree / 版本
- 当前本地分支：`fix/m811`（另有本地/远端 `diag/asCopy-inplace` 验证分支，**不合并**）；产品 head **`e9faaa70`** 已 push；docs/evidence 收尾提交 **`a3f7e03e`** 已 push（`[skip ci]`；含需求/计划/CHANGELOG/HANDOFF/KB-0035/KB-0012/evidence/v3-M8-19；diag 的本地 gates 日志已移除）。工作区只剩既有未跟踪杂物。
- 版本：`Version.xcconfig` = **2.5.19 (22)**；候选 r32 IPA：`evidence/v3-M8-19/ipa/JZ-Music-v2.5.19-e9faaa7-r32-ios-unsigned.ipa`（sha256 6410dbf0…，audit 16/16）。
- 手机：iPhone 15 / iOS 27.2.1，USB 在线；已装回 **r32 = 2.5.19 (22)**（21:13:00 Installation succeed）；库 records 680 / Download_backup 690（基线测试后未变）；外部测试文件已清理（蛋蛋不语 Documents `jz-*` 0）。
- diag 验证包：`evidence/v3-M8-19/diag/ipa/JZ-Music-v2.5.20-5f535d1-r33-ios-unsigned.ipa`（2.5.20/23，未合并；不要发群）。

## 5 已验证据 / 判据
- 本地：G36 gate + 考试全过；G23 修复后通过；`kb.py check` 35 张；`check_pbxproj_v3.py`/旧线冻结通过。`run_all.py` 全量在 diag 分支只红 G33（预期，因 asCopy:false），产品以 CI verify-fast #64 为准。
- CI（head e9faaa70）：verify-fast **#64**（run 52296952314）success（gates/logic/adapters，`evidence/v3-M8-19/ci/logs-52296952314/`）；fast-ipa **#32**（run 52292655187）success（`ci/logs-52292655187/`、`ipa/`）；ui-targeted #60 进行中。
- 真机 r32：`evidence/v3-M8-19/device/`（r32-chart-expanded/mid40/compact/restored、r32-bili-expanded/compact、r32-playlist-expanded/compact、r32-favorites/compact、r32-downloads-expanded/compact；install-r32-sign.log）。
- T55：`device/import-log-1915.txt` + timeline + recording-frames；`device/import-baseline-asCopyTrue/`（r32 外部文件同秒回调、跳过重复 1 首、records 680）；`diag/`（r33 asCopy:false 外部文件 46s 无回调 → 取消，`import-log-r33-diag-tail.txt` + d2/d4/d5/d6/d7/d8 png）。
- 独立裁判：未做（本轮不是最终出包交付；导入方案待拍板）。

## 5b 本轮 KB
- 开工查：KB-0035/KB-0034/KB-0012/KB-0026 已读。
- **KB 本轮：已更新 KB-0035（T54 共享化与覆盖范围/闸/UI）、KB-0012（T55 19:15 录屏与日志 + r33 asCopy:false 外部文件失败 + A/B 方向）；`kb.py check` 35 张通过。**

## 6 允许改 / 未动文件 / 风险
- 允许改：上述 T54 文件（`Discover/Shared/HeaderScrollCollapse.swift`、`DiscoverListScaffold.swift`、`DiscoverListControls.swift`、7 个榜单/详情 screen + 3 个 hero、`FavoritesScreen.swift`、`DownloadsScreen.swift` 共享类型、`DiscoverUITests.swift`、`g36*`、`Version.xcconfig`、需求/计划/CHANGELOG/HANDOFF/KB/evidence）。
- 未动：`DocumentPickerLive`（产品分支仍 asCopy:true）、`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`/`LocalLibraryModel`/`ImportSheet` 入口、播放/搜索/网络引擎、行组件、旧线 `ios/`、用户 680 首库与 `Download_backup` 690 个文件。
- 风险与未知（每条给建议）：
  1. ui-targeted #60 未完成（不宣称 UI 全绿）。建议：先等结果；红就先定位是测试环境 AX 超时还是产品回归（看日志分类）。
  2. asCopy:false 本机不可用已两次实测（App 内 12-23、外部 r33）；导入 4–10s 系统复制等待仍在。建议：按老板 A/B 拍板再做；想解决 JZ音乐 690 首就 A，外部文件无已验证秒回路径。
  3. 歌手页/已导入歌单/最新单曲未真机拍。建议：下一轮真机快速看一眼收缩观感。
  4. iOS 17 无 onScrollGeometryChange 保持展开（与下载页既有口径一致）。建议：若老板要求 iOS 17 支持另补兼容实现。
  5. 真机只拍了终态/中间态截图，未逐帧量测每个列表；策略/行程与下载页同一套 + 下载页既有逐帧实测。建议：如老板对某页观感有意见，单独录屏量测。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 读 `docs/dev/v3-M8-19-plan.md` 与 `evidence/v3-M8-19/README.md`，确认 `git log --oneline -3`（e9faaa70 已 push）与 ui-targeted #60 结果（run 52292667128；完成后抓日志回填 `ci/ui60-*`）。
2. 先做：向老板确认导入 A/B（或按老板已给的答复执行）；T55 未拍板前不改导入。若老板选 A，先走需求/闸（G33 R4/G36 T49 需要配套改）再落码，复用 `ImportEngine.appFolderAudioFiles()/claimAppFolderFiles()` 与同一导入状态机，不新造第二套引擎。
3. 回填 T54g/T55d 状态、补 ui60 证据、提交 docs/evidence 并 push（docs-only 末尾 `[skip ci]`）。

## 8 旧会话 goal 状态
- 本会话未创建 goal（无 active/paused goal）；无需暂停；无自动续跑。旧会话收尾后不再续跑。

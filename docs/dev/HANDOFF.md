# HANDOFF · v3-M8-17 / 2.5.17 (20)（2026-12-28，最终产品提交 `286c2520`）

## 0 一句话状态
本轮目标：T49（恢复「导入页 → 选择文件 → 导入」单入口、去掉 App 内文件夹重复入口、下载页头部重排）+ 老板 r25 后追加 **T50**（头部随滚动逐帧平滑收缩，删除阈值切换）+ **T51**（播放全部/随机/定位改收藏页同款胶囊行、多选移到导航栏右上与三点同一行）。
完成度：**全部完成**（产品与功能验证）；最终产品提交 `286c2520` 已 push；最终包 **r28 = 2.5.17 (20)** 已生成、audit 16/16、真机 16:10:45 安装并完成 r28-01..14 验证；CI verify-fast **#59**、ui-targeted **#57**（14/0/TEST SUCCEEDED）、fast-ipa **#28** 全 success；本地 gates-r28 **66/66**、Core **1820/0**、KB 34 张；manifest 已生成（判据 14/14）；功能裁判 PASS（R1–R7 全 PASS、0 MUST_FIX）；证据对账 round1 FAIL（7 项）→ round2 FAIL（2 项）均已修正 → round3 **PASS**（0 MUST_FIX）；双裁判均 PASS；docs/evidence 收尾提交随本文件一并 push（产品 HEAD `286c2520`）。

## 1 本轮目标与非目标
- 要做什么（老板 2026-12-28 六轮反馈）：
  1. 恢复 T31 前导入交互：先开「导入本地音乐」页 → 点「选择文件」→ 导入；三点菜单只留「导入本地音乐」；去掉「从 JZ 音乐文件夹导入」；
  2. 定位/多选/搜索框移到「我的下载」头图下方（参考收藏页）；随后重排搜索框以上；再后要求滚动时自动收缩但仍显示可操作；
  3. r25 后：「超过阈值直接变没太生硬，要每一帧滑动逐渐变小，小到一定程度再变没」→ T50 逐帧连续收缩（确认：只缩「下载」大标题+头图卡片，胶囊操作行/搜索框保持原大小可用，终态保留单行摘要条+操作行+搜索框）；
  4. 「不喜欢四等宽按钮重排，参考收藏页把播放全部/随机/定位做的和我的收藏一样，多选放到右上角和三个点保持在同一行」→ T51。
- 明确不做：不改 `DocumentPickerLive` 参数/清理/呈现逻辑；不改 `ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`；不改 `DownloadModel` 状态机、`DownloadRow`/`SongRow`、收藏页、旧线 `ios/`；不动用户 680 首库与 `Download_backup` 690 个文件；不恢复 App 内文件夹入口、`.folder`/`asCopy:false`/单选/旧认领 UI；不恢复四等宽操作条、不把多选放回操作行、不用阈值开关/`withAnimation` 跳变。

## 2 任务台账（逐项；唯一真源 = `docs/dev/v3-M8-17-plan.md` + handoff_tasks）
- [完成] T49a 需求/口径/计划 — 需求 `docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`（R1–R7 + 六轮反馈原话）、T48 需求 SUPERSEDED、计划 `docs/dev/v3-M8-17-plan.md`。
- [完成] T49b 导入单入口恢复 + 去 App 内重复入口 — `1787e66a`：`DownloadsScreen.swift`（入口/空态 `showsImport`）、`ImportSheet.swift`（`pickAndBeginImport`）、`DownloadMoreMenu.swift`、`LocalLibraryModel.swift`、`LocalLibraryCopy/Models/Library`，删 `AppFolderImportSheet.swift`、T48 两条 Core 断言；保留选中写回。
- [完成] T49c/T49d（r25 历史，已被 T50/T51 取代）— `262b01bc` 四等宽条、`47f1c9a3` 阈值收缩（>36/<8 + withAnimation）；r25 真机 `device/r25-01..09` 历史。
- [完成] T50a 需求口径（平滑收缩+胶囊行+多选右上，ask_user_question 确认）。
- [完成] T50b Core 策略 — `JZCore/Policies/DownloadHeaderScrollPolicy.swift`（progress=clamp(offset/120)、lerp、smoothstep）+ `DownloadHeaderScrollPolicyTests` 3 条；`tools/dev/test_baseline.txt` 1817→1820；WSL `verify.sh --core-only` = **1820/0**（`evidence/v3-M8-17/local/core-tests-r27.log`；Core 自 847bce71 后未改）。
- [完成] T50c UI 代码 — `847bce71` + `286c2520`：`DownloadHeader.swift`（连续 morph：80→28、圆角/内边距/字号交叉淡变、卡片末段溶解、AX 标识按 activation 二选一防重复）、`DownloadsScreen.swift`（`onScrollGeometryChange` 每帧 `headerCollapse = policy.progress(offset)`、大标题 `@ScaledMetric(.largeTitle)` 行高 ×(1−collapse) + scale + 淡出、段距 lerp、胶囊行、导航栏右上 `editButton` 多选/完成）。
- [完成] T50d 测试/闸 — G36 R15/T50/T51 锚点 + 9 条新红例；`DownloadsUITests` 14 条（新布局断言 + `dragListSteady(40)` 中间态→紧凑→回顶 + AX 唯一性断言）；`tools/dev/run_ui_tests.sh` 新增 `ax_environment_only`（仅 AX 动作层失败且无 XCTAssert → env_failed 自动重试一次；selftest 9/9 绿）；CI UI **#57** 14/0。
- [完成] T50e 版本/CI/出包 — `Version.xcconfig` 2.5.17 (20)（LF）；本地 `gates-r28.log` 66/66（547.4s）；CI verify-fast **#59**（52252727570）success；fast-ipa **#28**（52252736412）success → r28；ui-targeted **#57**（52252732077）success。
- [完成] T50f / T49g 真机/证据/双裁判/提交 — r28 真机 16:10:45 安装；证据 `device/r28-01..14`、`install-r28.log`、`r28-import-log-tail.txt`、`r28-cancel-log-tail.txt`、`r28-after-container.json`；`ipa/audit-r28.json` 16/16；`manifest.json`（判据 14/14）；功能裁判 PASS；证据对账 round1 FAIL（7 项）→ round2 FAIL（2 项）→ round3 **PASS**（0 MUST_FIX）；docs/evidence 收尾提交随本文件 push。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
- 无。本轮已交付：产品 `286c2520`、最终包 r28、双裁判 PASS（功能 + 证据对账 round3）、manifest 已重建（判据 14/14）、KB `kb.py check` 34 张、docs/evidence 收尾提交已 push 到 `origin/fix/m811`。
- 下一轮从老板新反馈开始；本轮无遗留项。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；产品 HEAD **`286c2520`** 已 push（链：`1787e66a` → `262b01bc` → `47f1c9a3` → `847bce71` → `4f4deee7` → `286c2520`）；未提交：`CHANGELOG.md`、`docs/dev/v3-M8-17-plan.md`、`docs/dev/HANDOFF.md`、`docs/requirements/2026-12-28-恢复导入旧链路与下载页头部排版.md`、`docs/knowledge/paths/KB-0015/KB-0026/KB-0034*.md`、`docs/knowledge/index.json`、`evidence/v3-M8-17/**`（含 r28 设备/CI 归档/scripts/裁判请求与判决/gates log/manifest）。
- 版本/最终包：`Version.xcconfig` = **2.5.17 (20)**（LF）；**最终包 r28** `evidence/v3-M8-17/ipa/JZ-Music-v2.5.17-286c252-r28-ios-unsigned.ipa`（6,928,123 B，sha256 `a93147aa985e39e732718e539a511ba600027f70725950aa9ba7a78b5c946af7`，main 22,952,264 B `7c03d0d354405017eba2fc19c19944f9fc81bbd5d7becff3f25f2cc9929251d8`，audit-r28 16/16，fast-ipa #28 / run `52252736412`）；历史候选 r27/r25/r24/r23 在 `ipa/` 仅作历史。
- 手机：iPhone 15 / iOS 27.2.1 / UDID `00008120-0014286E36C2601E`，USB 在线；装 **r28 = 2.5.17 (20)**（16:10:45 Installation succeed，`device/install-r28.log`；签名包 `device/JZ 音乐_2.5.17_20261228161018.ipa` 7,122,319 B）；当前停在下载页展开态；容器 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / Downloads.json.records 680 / import.log 8364 行（`device/r28-after-container.json`）。

## 5 已验证据 / 判据
- 本地：`local/gates-r28.log` 66/66（547.4s）；Core **1820/0**（`local/core-tests-r27.log`；基线 1820）；KB 34 张（`kb.py check` 通过）。
- CI（最终 `286c2520`）：verify-fast **#59**（`52252727570`）success；ui-targeted **#57**（`52252732077`，`DownloadsUITests` 14 条）= **14 tests / 0 failures / `TEST SUCCEEDED`**；fast-ipa **#28**（`52252736412`）success → r28。
- 真机 r28：`device/r28-01-expanded.png`（三点左上+多选右上同行、头图卡片、胶囊行播放全部/随机靠左+定位靠右、搜索框）、`r28-02-header-mid.png`、`r28-03-header-compact.png`、`r28-04-header-compact-clean.png`、`r28-05-compact-edit-topright.png`、`r28-06-scrollback-expanded.png`、`r28-07-menu.png`、`r28-08-import-sheet.png`、`r28-09-picker.png`、`r28-10-picker-selected.png`、`r28-11-import-result.png`（跳过重复 1 首）、`r28-12-picker-cancel.png`、`r28-13-after-cancel.png`、`r28-14-back-downloads.png`；日志 `r28-import-log-tail.txt`（08:14:14Z→08:15:23Z dup=1 fail=0；尾部含 08:15:54Z cancel presented）、`r28-cancel-log-tail.txt`（08:16:07Z cancelled 两行）；容器 `r28-after-container.json` 目录计数与 baseline 一致。
- 独立裁判：功能裁判 **PASS**（R1–R7 全 PASS、0 MUST_FIX；`judge/verdict-functional.json`，round1 归档 `verdict-functional-round1.json`）；证据对账 round1 **FAIL**（7 项 MUST_FIX：KB-0015 #54 写成绿、KB-0034 r26/录屏、KB-0034/KB-0026 旧口径未标 SUPERSEDED、plan 未回填、取消日志引用错位、需求旧句、R6 baseline 字段）→ 已逐项修正；round2 **FAIL**（2 项 MUST_FIX：manifest 文件数 375→379、plan/HANDOFF 预写裁判 PASS 与状态不符）→ 已修正（不硬编码文件数、状态按实际回填不预写 PASS）；round1/round2/round3 判决归档 `judge/verdict-evidence-round1.json`、`-round2.json`、`-round3.json`；最终 `judge/verdict-evidence.json` = **PASS**（must_fix=[]）。
- 历史：UI #56（`52246072863`，4f4deee7）failure = AX 重复标识实红（286c2520 修）；UI #53/#54（47f1c9a3）failure = 模拟器 AX 动作层 `kAXErrorCannotComplete`；fast-ipa #26 CRLF 失败（4f4deee7 修）；#55 被取消。

## 5b 本轮 KB
- 开工前已查：`kb.py search 导入`、`kb.py search 下载页`（命中 KB-0026/KB-0012/KB-0034/KB-0005）；已读 KB-0026/KB-0012/KB-0034。
- **KB 本轮：已更新 KB-0034（T50/T51 逐帧连续收缩 + 收藏页同款胶囊行 + 多选右上；r28 `286c2520` AX 唯一标识修复与 r27 `accessibilityHidden` 无效教训；旧 T49 四等宽/阈值/compact 口径标 SUPERSEDED）、KB-0015（#53/#54 均失败的事实 + `run_ui_tests.sh` `ax_environment_only` 分类修复 + selftest 9 例）、KB-0026/KB-0012（T49 口径追加 / 旧滚动口径标 SUPERSEDED）；`kb.py check` 34 张通过。**

## 6 允许改 / 未动文件 / 风险
- 允许改：`DownloadHeader.swift`、`DownloadsScreen.swift`、`ImportSheet.swift`、`DownloadMoreMenu.swift`、`LocalLibraryModel.swift`、`JZCore/LocalImportCopy.swift`、`LocalLibraryModels.swift`、`LocalLibrary.swift`、`ImportEngineTests.swift`、`DownloadsUITests.swift`、`JZCore/Policies/DownloadHeaderScrollPolicy.swift`、`JZCoreTests/DownloadHeaderScrollPolicyTests.swift`、`tools/gates/g33*`/`g36*`、`tools/dev/run_ui_tests.sh`、`tools/dev/test_baseline.txt`、`Version.xcconfig`、需求/计划/知识库/CHANGELOG/证据。
- 未动：旧线 `ios/`；`DocumentPickerLive` 系统选择器参数/清理/呈现；`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`；`DownloadModel` 状态机；`DownloadRow`/`SongRow`；收藏页；用户 680 首库与 `Download_backup` 690 个文件。
- 风险与未知（每条给建议）：
  1. 系统选择器 `asCopy:true` 选 App 内 690 首（27GB）仍可能长时间不回调（KB-0026，未验）；建议按 KB-0026 处理，不归因导入引擎。
  2. 新歌首次入库真机未验（用重复文件避免污染 680 首库）；由 Core 1820/0 + 12-25 同引擎证据覆盖；建议需现场看新歌入库用独立空库设备。
  3. 滚动收缩依赖 iOS 18+ `onScrollGeometryChange`；iOS 17 保持展开（不崩溃、无收缩）；建议要覆盖 iOS 17 再补 GeometryReader/PreferenceKey。
  4. 模拟器 AX 动作层 `kAXErrorCannotComplete` 抖动（#53/#54 同型）已有 `run_ui_tests.sh` 环境失败自动重试一次（仅无 XCTAssert 的 AX 动作错误）；建议最终以 #57 绿 run 为准并保留历史失败日志。
  5. 真机未拍录屏，逐帧观感由 4 张不同滚动偏移截图（r28-01/02/03/04）+ 回顶 r28-06 + UI 中间态断言证明；建议如需更细逐帧可另拍录屏（不改产品）。

## 7 新会话第一件事（≤3 条）
1. 读本 HANDOFF、`docs/dev/v3-M8-17-plan.md`、`evidence/v3-M8-17/README.md`；确认旧会话已停、goal 无。
2. 本轮已交付完成，无未完成项；确认 `git log --oneline -3` 中 `docs(v3-M8-17)` 收尾提交已在 `origin/fix/m811` 上。
3. 下一轮按老板新反馈走 `private-music-dev-loop`。

## 8 旧会话 goal 状态
- goal：无；旧会话由自动交接触发停止；新会话确认旧会话已停，同一任务只允许一个活跃会话。

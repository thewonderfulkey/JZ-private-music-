# HANDOFF · v3-M8-18 / 2.5.18 (21)（2026-12-28，最终产品提交 `d597d183`）

## 0 一句话状态
本轮目标：T52 下载页滚动收缩手感（240pt 行程 + ease-out + 每帧只重算头部）+ T53 导入本地音乐即时反馈（选择器等待态/取消提示/首帧 acquiring/两阶段连续总进度）。
完成度：**代码/本地/CI/真机/证据均完成**；最终产品提交 `d597d183` 已 push；最终包 **r30 = 2.5.18 (21)**（fast-ipa #30，IPA 6,935,008 B / sha256 `9758cda4…` / main 22,970,128 B `644996a2…` / audit 16/16）；CI verify-fast **#61** / ui-targeted **#58**（14/0/TEST SUCCEEDED）/ fast-ipa **#30** 全 success；本地 gates 66/66、Core 1823/0、KB 35 张；真机 r30 已装（18:33:17 Installation succeed）并完成滚动同法对照（17.4→40.4Hz、头图宽度变化 14→42 次）与导入反馈/连续进度/容器不变验证；功能裁判 **PASS**（R1–R7 全 PASS、0 MUST_FIX）；证据对账 round1 FAIL（5 项文档/证据一致性）已逐项修正 → **round2 PASS**（must_fix=[]）；双裁判均 PASS，唯一最终包 r30。

## 1 本轮目标与非目标
- 要做什么（老板 2026-12-28 17:19 对群里 17:17 的 91s 录屏、r28 = 2.5.17 (20)）：
  1. 「下载tab的UI界面美观性已经可以了，但是向下滑动的过程中缩小一点都不丝滑，但是方向是对的，是不是因为没有补帧」→ 确认口径 A：拉长收缩行程 + 缓动 + 每帧只重算头部（不改跟手收缩方向）；
  2. 「导入本地音乐……确实可以导入了，但是及时当文件量一多，及时反馈就差了一些，会让用户以为又失败了，卡住了，是否可以先及时反馈，优化一下用户体验」→ 确认口径 A：保留系统选择器单入口，补即时反馈 + 修恢复（不加 App 内导入入口；不改选择器参数/看门狗）。
- 明确不做：不改 `DocumentPickerLive` 参数/清理/呈现/5s 看门狗；不改 `ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`；不加 App 内导入入口（T49 已否决重复入口）；不恢复 `.folder`/`asCopy:false`/单选；不改 `DownloadModel` 状态机、`DownloadRow`/`SongRow`、收藏页、旧线 `ios/`；不动用户 680 首库与 `Download_backup` 690 个文件；不要求老板实机验证。

## 2 任务台账（逐项；唯一真源 = `docs/dev/v3-M8-18-plan.md`）
- [完成] T52a 需求/口径/计划：`docs/requirements/2026-12-28-导入即时反馈与下载页滚动收缩手感.md`（R1–R7 + 原话 + 17:35 确认 A/A）、本计划、历史查重（KB-0034/KB-0026/KB-0012/KB-0001/KB-0016）。
- [完成] T52b Core 滚动策略：`DownloadHeaderScrollPolicy.collapseDistance` 120→240、`progress` 加 ease-out（`easeOut(t)=t*(2-t)`）；`DownloadHeaderScrollPolicyTests` 更新 + 新增 2 条（1820→1823 的一部分）。
- [完成] T52c UI 滚动结构：`@Observable DownloadHeaderScrollState`（`private(set) collapse` + `update(offset:)` 走唯一策略）+ `DownloadHeaderContainer` 只在其中读 `state.collapse`；`DownloadsScreen` body 不读 collapse、List observer 只调 `headerScroll.update(offset:)`；删除 `@State headerCollapse`/`updateHeaderCollapse`；T50/T51 布局与子曲线未改。
- [完成] T53a Core 导入进度：`ImportProgress.totalFraction`（取回 0→0.5、导入 0.5→1.0；0 分母/夹紧）+ `ImportEngineTests` 1 条（基线 1820→1823）。
- [完成] T53b UI 导入反馈：`LocalLibraryModel` 可观察 `isPicking`/`pickerCancelled`（`clearPickerNotice()`、开始选择/导入/`prepareImport` 清除）、首帧 `.acquiring`；`ImportSheet` 等待态（`import.picker.waiting`+提示、按钮禁用）、取消提示（`import.picker.cancelled`）、`ProgressView(value: progress.totalFraction)`；`LocalImportCopy` 新文案 + `fileHint` 更新。
- [完成] T52d 测试/闸：G36 R15/T52/T53 锚点 + 13 条新红例（禁 `@State headerCollapse`/120pt/普通类丢 @Observable/不走状态对象/去 ease-out；禁缺 `isPicking`/`pickerCancelled`/等待/取消/`totalFraction`/回 `progress.fraction`/回 importing 首帧）；`DownloadsUITests` 14 条未改；本地 gates **66/66**（`evidence/v3-M8-18/local/gates.log`，591.3s）。
- [完成] T52e 版本/CI/出包：`Version.xcconfig` 2.5.18 (21) → 提交 `d597d183` → push origin/fix/m811；CI verify-fast **#61**（run 52274448876）success、ui-targeted **#58**（run 52271822954，`DownloadsUITests` 14 条）= **14 tests / 0 failures / TEST SUCCEEDED**、fast-ipa **#30**（run 52274458670）success → **r30**。历史：verify-fast #60 / fast-ipa #29 因 macOS runner 排队 15 分钟取消（gates/adapters 绿）→ 重派成功，留档 `ci/verify-fast-60-*`、`ci/fast-ipa-29-*`。
- [完成] T52f 真机：r30 签名安装（`device/install-r30-sign.log`，18:33:17 Installation succeed）；滚动同法对照（`device/scroll-r28-before/` 17.4Hz/14 次宽度变化 → `device/scroll-r30-after/` 40.4Hz/42 次；`device/scroll-before-after.json`；捕获窗口覆盖下拉收缩段约 0→0.78/约 127pt，240pt 行程由功能裁判按帧偏移复算吻合，回顶逐帧未在窗口内、终态 `r30-scroll-99-after.png` + CI 覆盖）；导入：新提示/等待态/取消提示「已取消选择，未导入任何文件。」/再弹选择器/选 6 首重复（取回 0/6→取回 2/6→导入 3/6 进度条约 75%→跳过重复 6 首）/关闭回下载页（`device/import-wait/`、`device/import-run/`、`device/import-log-verification.txt`）；容器 baseline vs after 一致（Music 680/Cover 680/Lyrics 662/Download_backup 690/Cache 0/Inbox 0/records 680；import.log 9774→9799 行）。
- [完成] T52g 证据包 + 双裁判 + KB + CHANGELOG + HANDOFF + 交付：README/manifest（`evidence/v3-M8-18/`，criteria 14/14、residuals 9 条）已生成；KB 35 张（新增 KB-0035；KB-0034/KB-0012/KB-0026 追加）；CHANGELOG v2.5.18/21、需求、计划已更新；功能裁判 **PASS**（R1–R7 全 PASS、0 MUST_FIX；`judge/verdict-functional.json`）；证据对账 round1 **FAIL**（5 项：KB-0034 r29→r30、需求/计划 1 首→6 首、plan T52d 过期“待跑”、T52g/HANDOFF 状态、README/manifest SSL 未留档声称）→ 已逐项修正 → **round2 PASS**（must_fix=[]；`judge/verdict-evidence.json`；round1 归档 `verdict-evidence-round1.json`）；doc/evidence 收尾提交随本文件 push。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
- 无。本轮已交付完成：产品 `d597d183`、最终包 r30、双裁判 PASS（功能 + 证据对账 round2）、manifest 已重建（含 round2 判决与裁决文件哈希）、docs/evidence 收尾提交已 push 到 `origin/fix/m811`。下一轮从老板新反馈开始；本轮无遗留项。未验/风险见 `evidence/v3-M8-18/README.md` §4（系统 asCopy 690 首等待仍是 iOS 限制；5s 看门狗失败路径真机未触发；取消后立刻重开偶发不弹未改选择器时序；iOS 17 无 onScrollGeometryChange；HID 输入限速；7.5s 捕获窗口只覆盖下拉收缩段约 0→0.78；UI 只跑 targeted；新歌首次入库未真机验）。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；产品 HEAD **`d597d183`** 已 push（父 `03805480`）；产品树未提交改动：无（docs/evidence 收尾改动在工作区，随本文件提交后 push）；本地未入库：`evidence/v3-M8-18/ipa/`（.gitignore 忽略的未签名 r30 IPA + audit）、`device/*.ipa` 中的 r30 签名包（本轮随证据收尾提交入库与否见此文件同批提交）。
- 版本/最终包：`Version.xcconfig` = **2.5.18 (21)**；**最终包 r30** `evidence/v3-M8-18/ipa/JZ-Music-v2.5.18-d597d18-r30-ios-unsigned.ipa`（6,935,008 B，sha256 `9758cda4f97a3e631e586335f2c3c8c4e79dfdfe5b78d87a0f9ec6fabfc7146c`，main 22,970,128 B `644996a2a0f2f8514436b1e6afcf09b011bbec397dbb066cc45c09683d10b1d0`，audit 16/16，fast-ipa #30 / run `52274458670`）；签名包 `device/JZ 音乐_2.5.18_20261228183250.ipa` 7,129,665 B。
- 手机：iPhone 15 / iOS 27.2.1 / UDID `00008120-0014286E36C2601E`，USB 在线；装 **r30 = 2.5.18 (21)**（18:33:17 Installation succeed）；当前停在下载页展开态；容器 Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / Downloads.json records 680 / import.log 9799 行（`device/after-container.json`）。

## 5 已验证据 / 判据
- 本地：`local/gates.log` 66/66 绿（591.3s）；`local/core-tests.log` 1823 tests/0 failures（基线 1823）；KB 35 张（`kb.py check` 通过）。
- CI（最终 `d597d183`）：verify-fast **#61**（`52274448876`）success（gates/logic/adapters）；ui-targeted **#58**（`52271822954`）= 14 tests/0 failures/TEST SUCCEEDED（`ci/logs-52271822954/0_ui-targeted（受影响子集）.txt`）；fast-ipa **#30**（`52274458670`）success → r30。
- 真机 r30：`device/scroll-r28-before/` vs `scroll-r30-after/`（`analysis.json`/`summary.json`、selected 关键帧、RTP/HEVC/meta、`scroll-before-after.json`）；`device/import-wait/00–09` + selected 帧；`device/import-run/10-result.png`、`11-back-downloads.png` + selected 帧 0080/0086/0091/0120/0123；`device/import-log-verification.txt`；`device/baseline-container.json` vs `after-container.json`；`device/install-r30-sign.log`。
- 双裁判：功能裁判 **PASS**（R1–R7 全 PASS、0 MUST_FIX；`judge/verdict-functional.json`）；证据对账 round1 FAIL（5 项）→ 逐项修正 → round2 **PASS**（must_fix=[]；`judge/verdict-evidence.json`；round1 保留 `judge/verdict-evidence-round1.json`）。
- 详见 `evidence/v3-M8-18/README.md` §2 判据对账与 `manifest.json`（判据 14/14）。

## 5b 本轮 KB
- 开工已查：`kb.py search 滚动/缩放/导入/反馈`；读 KB-0034 / KB-0026 / KB-0012 / KB-0001 / KB-0016。
- **KB 本轮：已更新 KB-0035（新增：滚动跟手头部收缩顺滑 = 240pt 行程 + ease-out + 每帧只重算头部子视图（不是补帧）；含 r28→r30 真机 17.4Hz→40.4Hz、宽度变化 14→42 次实测）、KB-0034（T52/T53 追加；旧 120pt 线性/@State headerCollapse 标 SUPERSEDED）、KB-0012（T53 等待/取消/连续进度 + 17:16 asCopy 风险再证）、KB-0026（17:16 录屏再证 + T53 反馈缺口）；`python tools/dev/kb.py check` 35 张通过。**

## 6 允许改 / 未动文件 / 风险
- 允许改：`DownloadHeaderScrollPolicy.swift`、`LocalImportCopy.swift`、`LocalImportModels.swift`、`DownloadsScreen.swift`、`ImportSheet.swift`、`LocalLibraryModel.swift`、Core 测试、`tools/gates/g36*`、`tools/dev/test_baseline.txt`、`Version.xcconfig`、需求/计划/KB/CHANGELOG/HANDOFF/证据/脚本。
- 未动：旧线 `ios/`；`DocumentPickerLive`（参数/清理/呈现/5s 看门狗）；`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`；`DownloadModel` 状态机；`DownloadRow`/`SongRow`；收藏页；T49/T51 入口与布局；用户 680 首库与 `Download_backup` 690 个文件；未加 App 内导入入口。
- 风险与未知（每条给建议）：
  1. 系统 `asCopy:true` 整批复制 690 首（27GB）的等待/偶发不回调仍是 iOS 行为；本轮不选 690 首，未声称消除。建议：老板再现时先看等待态/`import.log`（`picker.presented`/`picker.failed not-presented`），不要归因导入引擎。
  2. 5s 看门狗失败路径未在真机触发（既有实现 + 等待态 + G36 锚点覆盖）。建议：若再现“点了选择文件没反应”，等 5s 看失败文案/日志。
  3. 取消后立刻重开“选择器再次不弹”的系统时序本轮未改（5s 看门狗重试/失败提示 + 等待态）；建议若卡死另立单查 `DocumentPickerLive` 呈现时序（KB-0026 提醒不要重放 present）。
  4. iOS 17 无 `onScrollGeometryChange` 保持展开（同上一轮）；建议若要覆盖 iOS 17 另补兼容实现。
  5. 真机滚动更新率 40.4Hz 受 HID 60 步/1.6s 限速（非产品上限）；捕获窗口只覆盖下拉收缩段（约 0→0.78），回顶逐帧未在视频窗口内；建议另拍只做回顶的录屏如需逐帧证据（不改产品）。
  6. UI 只跑 targeted 14 条（未跑全量）；新歌首次入库未真机验（只导重复文件）。建议：夜间 ui-full 覆盖全量；新歌入库用独立空库设备。

## 7 新会话第一件事（≤3 条）
1. 读本 HANDOFF、`evidence/v3-M8-18/README.md`、`evidence/v3-M8-18/judge/`；确认 `git log --oneline -3` 中 `docs(v3-M8-18)` 收尾提交已在 `origin/fix/m811` 上。
2. 本轮已交付完成（无未完成项）；若证据对账 round2 仍未回填，先按 README/plan 状态确认最终判决（`judge/verdict-evidence.json`）与 manifest 是否已重生成并提交。
3. 下一轮按老板新反馈走 `private-music-dev-loop`（先读群最新录屏 → 根因 → 方案确认 → 落码 → 验证 → 出包）。

## 8 旧会话 goal 状态
- 本会话未创建 goal（无 active/paused goal）；无需暂停；无自动续跑。

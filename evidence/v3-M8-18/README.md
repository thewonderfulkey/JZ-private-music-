# v3-M8-18 证据包（T52 下载页滚动收缩手感 + T53 导入本地音乐即时反馈）

- 轮次：v3-M8-18（分支 `fix/m811`，基线 `03805480`；**唯一产品提交 = `d597d183`**；docs/evidence 收尾提交在其后、不改产品树）
- 版本：**2.5.18 (21)**；最终包 **r30**（fast-ipa run #30；r29 候选因 macOS runner 容量被取消，无包）
- 需求：`docs/requirements/2026-12-28-导入即时反馈与下载页滚动收缩手感.md`（R1–R7）；计划 `docs/dev/v3-M8-18-plan.md`；KB-0035（新增）/ KB-0034 / KB-0012 / KB-0026 追加
- 来源（老板 2026-12-28 17:19，对群里 17:17 的 91s 录屏 `tools/notify/inbox/12-28_171742_424010358.mov.mov`、消息 `om_x100b7c16ddab14a0c4266149d324d54` 的反馈）：
  1. 「下载tab的UI界面美观性已经可以了，但是向下滑动的过程中缩小一点都不丝滑，但是方向是对的，是不是因为没有补帧」
  2. 「其次，针对导入本地音乐的功能，确实可以导入了，但是及时当文件量一多，及时反馈就差了一些，会让用户以为又失败了，卡住了，是否可以先及时反馈，优化一下用户体验」
  - 已确认口径（ask_user_question，17:35，两问均选 A）：滚动 = 拉长行程 + 缓动 + 每帧只重算头部；导入 = 保留系统选择器单入口，补即时反馈 + 修恢复（不加 App 内导入入口；不改选择器参数/看门狗）。

## 0 根因 / 历史口径

- **滚动不是“没补帧”，是每帧整页重算把 UI 更新拖到 ~17Hz**：
  - r28（T50）用 `DownloadHeaderScrollPolicy.progress = clamp(offset/120)` 线性 120pt 行程，`DownloadsScreen` 每帧写 `@State headerCollapse` → 整页 body（含 680 行 List 的 `model.sections`）每帧重算；
  - 真机同法逐帧量测（`screen stream` ~54fps + HID 慢滑 60 步/1.6s，`device/scroll-r28-before`）：动态滚动窗口 78 帧里只有 **25 帧整屏有更新（~17.4Hz，32%）**，头图宽度只变 **14 次 / 15 档**（236→118px）；相邻帧差分 0.0 → 约 4–5 帧才更新一次（掉帧实锤）。方向对、阈值跳变已在 T50 去掉（KB-0034）；本轮是**同类变体**：行程太短（一次下滑 0.2–0.3s 就缩完）+ 线性无缓动 + 每帧整页重算。
  - 其余取证：r28 群里 30fps 录屏逐帧量头图 111→106→82→77→54px（4 档缩完）；KB-0035 记录。
- **导入不是引擎卡住**（`import.log` 17:15:46–17:16:55，UTC+8）：
  - 17:15:46 `picker.presented` → 17:16:04 `picker.dismissed` + `picker.outcome cancelled`（无 `picker.callback`；`picker.inbox-cleanup removed=64` → 系统复制了 64 个半成品）；
  - 17:16:07 再点「选择文件」写 `picker.presented` 但录屏 4s+ 看不到选择器（5s 看门狗未到）→ 用户切桌面重开 App（17:16:11–14，非崩溃）；
  - 17:16:19 presented → 17:16:29 `picker.callback 690` → 17:16:45 `import.done imported=0 dup=688 fail=2`（2 个 `.json` 非音频）；
  - 录屏：34.4–41s 导入页空白无任何状态（取消后无提示、再点无等待态）；进度条两阶段各走一遍 0→100%（取回满格→导入又从 0 开始），首帧还先显示「正在导入 0/690」（实际未取回）。
  - 归类：asCopy 系统复制等待是既有系统限制（KB-0026/KB-0012）；本轮补 App 侧反馈缺口（等待/取消/连续进度/首帧 acquiring），不谎称消除了系统复制等待。

## 1 实现（产品提交 `d597d183`）

- **T52 滚动**：
  - `JZCore/Policies/DownloadHeaderScrollPolicy.swift`：`collapseDistance` 120→**240**；`progress(offset) = easeOut(clamp(offset/240, 0, 1))`；`easeOut(t) = t * (2 - t)`（起点斜率 2 跟手、终点斜率 0 收拢柔和）；仍无阈值布尔、无 `withAnimation`、无定时器。
  - `JZMusicUI/Download/DownloadsScreen.swift`：新增 `@MainActor @Observable final class DownloadHeaderScrollState`（`private(set) var collapse`，`update(offset:)` 走唯一策略）；`@State private var headerScroll = DownloadHeaderScrollState()`；原头部（大标题、`DownloadHeader`、`DownloadActionBar`、`DownloadSearchRow`、聚焦折叠）收进 `DownloadHeaderContainer`，只有它读 `state.collapse`；List 上 observer 每帧只调 `headerScroll.update(offset:)`；`DownloadsScreen` 的 body 不再读 collapse（680 行 List 不再随每帧滚动重算）；`@State headerCollapse` 与 `updateHeaderCollapse` 删除。
- **T53 导入反馈**：
  - `LocalImportModels.swift`：`ImportProgress.totalFraction`（取回 0→0.5、导入 0.5→1.0；0 分母→0；finished 夹紧）；原 `fraction` 保留。
  - `LocalImportCopy.swift`：新增 `pickerWaitingText`（「正在等待系统选择文件…」）、`pickerWaitingHint`（文件多时系统复制几十秒、别下滑关闭）、`pickerCancelledNotice`（「已取消选择，未导入任何文件。」）；`fileHint` 补多文件复制等待提示。
  - `LocalLibraryModel.swift`：`isPicking`（可观察，点选择文件→回调/取消/失败全程为真，`defer` 复位）、`pickerCancelled`（取消置真；开始下一次选择/导入、`prepareImport`、`clearPickerNotice()` 清除）；`beginImport` / `importFiles` 首帧改 `.acquiring`。
  - `ImportSheet.swift`：等待态卡片（`import.picker.waiting` + 提示；选择器在途/系统复制等待回调期间可见，按钮禁用变暗）；取消提示（`import.picker.cancelled`）；`ProgressView(value: progress.totalFraction)`；`.onAppear` 清上次取消提示。
  - `DocumentPickerLive`（参数/清理/呈现/5s 看门狗）**未动**：5s 看门狗失败仍走 `pickerFailureMessage`，等待期间现在由 `isPicking` 显示等待态（不再是无反馈的死按钮）。
- **闸/测试**：`tools/gates/g36_m8_10_contracts.py` 新增 T52/T53 锚点（策略 240/ease-out、`DownloadHeaderScrollState` + `DownloadHeaderContainer`、禁 `@State headerCollapse`/`updateHeaderCollapse`/`collapseDistance=120`；`isPicking`/`pickerCancelled`/`clearPickerNotice`/acquiring 首帧、ImportSheet 等待/取消/`totalFraction`、禁 `progress.fraction`）；`g36_m8_10_contracts_test.py` 新增 13 条红例、假源更新（含 `_replace_all` 处理主视图+容器同锚点）、`DownloadHeaderScrollPolicy`/`LocalImportModels`/`LocalImportCopy` 假源。Core 新增 `DownloadHeaderScrollPolicyTests` +2、`ImportEngineTests` +1（基线 1820→1823）。`DownloadsUITests` 14 条未改（40pt 慢滚中间态断言在 240pt 行程下仍成立，CI 已复跑通过）。

## 2 验收判据对账（用户可观察）

| ID | 判据 | 结果 | 证据 |
|---|---|---|---|
| R1 | 下载页慢速下滑：约 240pt 行程内大标题与头图卡片每帧连续变小、末段柔和收拢并入单行摘要条；无阈值/withAnimation | PASS（r30 真机：同法慢滑头图宽度 **42 次变化/43 档**、动态窗口 **56/74 帧**有更新，vs r28 14 次/15 档、25/78 帧；捕获窗口内列表滚到约 127pt / collapse≈0.78，240pt 行程由功能裁判按帧偏移复算与 240pt+ease-out 预测一致 + Core 单测 + CI UI 用例覆盖；`device/scroll-r30-after/summary.json`、`analysis.json`、`selected/frame-0095/0110/0120/0130/0140.png`；`device/scroll-before-after.json`；Core 策略单测 5 条；G36 T52 锚点 + 5 红例） | `device/scroll-r30-after/**`、`device/scroll-r28-before/**`、`device/scroll-before-after.json`、`ios-v3/.../DownloadHeaderScrollPolicy.swift` |
| R2 | 滚动期间只有头部子视图随进度重算（状态对象 + 容器；`DownloadsScreen` body 不读 collapse、无 `@State headerCollapse`）；真机逐帧看更新率提升、无整页重算拖住 | PASS：结构由 G36 T52 锚点+红绿考试固化（禁 `@State headerCollapse`/`updateHeaderCollapse`；要求 `DownloadHeaderScrollState` + `DownloadHeaderContainer` + `headerScroll.update(offset:)`）；实测整屏动态更新率 r28 **17.4Hz（25/78 帧）** → r30 **40.4Hz（56/74 帧）**（HID 输入 60 步/1.6s+XPC 延迟本身限速）；`analysis.json` | `device/scroll-r28-before/analysis.json`、`device/scroll-r30-after/analysis.json`、`tools/gates/g36_m8_10_contracts*.py` |
| R3 | 回顶可恢复展开；胶囊行/搜索框保持原大小可点可输入；AX 唯一性不回归 | PASS：`scroll-r30-after/r30-scroll-99-after.png`（回顶终态展开；本次 7.5s 捕获窗口只覆盖下拉收缩段 0→约 0.78，**回顶逐帧恢复未在视频窗口内量测**，由同一 progress 函数对称性 + CI `testHeaderCollapsesWhileScrollingAndKeepsControls` 中间态/紧凑/回顶断言覆盖）；CI ui-targeted #58 `DownloadsUITests` 14/0（含 `testHeaderCollapsesWhileScrollingAndKeepsControls`（40pt 慢滚中间态→紧凑→可点→回顶）、`testHeaderActionsAndSearchSitBelowBanner`（三点/多选同行、三胶囊同排、AX 唯一））；原布局代码未改 | `device/scroll-r30-after/r30-scroll-99-after.png`、`ci/logs-52271822954/0_ui-targeted（受影响子集）.txt` |
| R4 | 导入页点「选择文件」瞬间进入等待态（按钮禁用 +「正在等待系统选择文件…」`import.picker.waiting` + 多文件提示）；选择器退出后 URL 未回调（系统复制中）仍显示等待态 | PASS（r30 真机：`device/import-wait/selected/frame-0060.png`、`frame-0080.png` 显示等待态与禁用按钮；`import-wait/02-import-sheet.png` 新提示文案；`import-run/selected/frame-0080.png` 点打开后选择器退场、回调未到时的等待态） | `device/import-wait/**`、`device/import-run/selected/frame-0080.png` |
| R5 | 系统选择器取消后导入页显示「已取消选择，未导入任何文件」（`import.picker.cancelled`），按钮恢复可点；再点能再弹选择器；5s 看门狗失败沿用失败文案（静态闸） | PASS（r30 真机：`device/import-wait/04-cancelled-notice.png` 取消提示 + 按钮恢复；`05-picker-again.png` 再点选择文件成功再弹；`import.log` 10:39:50 presented → 10:40:40 cancelled/outcome cancelled → 10:40:53 presented（重开成功）→ 10:43:52 callback 6；`device/import-log-verification.txt`）；5s 看门狗失败路径未在真机触发（见 §4 residual 2），由既有实现 + 等待态/G36 静态锚点覆盖 | `device/import-wait/04-cancelled-notice.png`、`05-picker-again.png`、`device/import-log-verification.txt` |
| R6 | 选中返回首帧「正在取回 0/N」；进度条按 `totalFraction` 两阶段连续 0→50%→100% 不归零；结果沿用既有报告 | PASS（r30 真机选 6 首入库重复文件录屏：`import-run/selected/frame-0086.png` 「正在取回 0 / 6」空条 → `frame-0091.png` 「正在取回 2 / 6」→ `frame-0120.png` 「正在导入 3 / 6」进度条约 75%（0.5+0.5×0.5）→ `frame-0123.png`/`10-result.png`「导入结果 跳过重复 6 首」；`import.log` 10:43:52 callback 6 → acquire.done files=6 fail=0 → import.done imported=0 dup=6 fail=0；Core `ImportProgress.totalFraction` 断言 + G36 T53 锚点/红例） | `device/import-run/**`、`device/import-log-verification.txt`、`ios-v3/.../ImportEngineTests.swift` |
| R7 | 既有导入/去重/取消/结果、下载页布局/入口/多选/搜索/收藏页/下载状态机不回归；用户数据不动 | PASS：CI ui-targeted #58 DownloadsUITests **14/0/TEST SUCCEEDED**（布局、编辑、左滑、搜索、导入页/选择器、点行起播等）；CI verify-fast #61 gates+logic+adapters 全 success；`DocumentPickerLive`/`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`DownloadModel`/`DownloadRow`/`SongRow`/收藏页/旧线 `ios/` 未动（diff 只含 Download 相关+Core 策略/文案+测试+闸）；真机容器 baseline vs after 一致：Music 680 / Cover 680 / Lyrics 662 / Download_backup 690 / Cache 0 / Inbox 0 / `Downloads.json` records 680（import.log 9774→9799 行）；本轮只导重复文件（dup=6，imported=0） | `ci/logs-52271822954/0_ui-targeted（受影响子集）.txt`、`ci/logs-52274448876/`、`device/baseline-container.json`、`device/after-container.json`、`device/import-log-verification.txt` |

## 3 CI / 本地判据 / 包

- 本地（产品树 `d597d183`）：
  - `python tools/gates/run_all.py` → **33 道闸 + 33 场考试 66/66 绿**，591.3s（`local/gates.log`；G36 新增 T52/T53 锚点 + 13 条红例）。
  - WSL `verify.sh --core-only` → **1823 tests / 0 failures**（`local/core-tests.log`；基线 1820→1823：`DownloadHeaderScrollPolicyTests` +2、`ImportEngineTests` +1）。
  - `python tools/dev/kb.py check` → **35 张**路径卡通过。
- CI（head `d597d183`，分支 `fix/m811`）：
  - verify-fast **#61**（run `52274448876`）success：gates / logic / adapters 全 success（`ci/verify-fast-61-*`、`ci/logs-52274448876/`）。
  - ui-targeted **#58**（run `52271822954`，`scope=DownloadsUITests`）success：`DownloadsUITests` **14 tests / 0 failures / `TEST SUCCEEDED`**（`ci/ui-targeted-58-*`、`ci/logs-52271822954/0_ui-targeted（受影响子集）.txt`；job 10:08:20→10:48:08Z）。
  - fast-ipa **#30**（run `52274458670`）success 10:24:12→10:31:28Z（`ci/fast-ipa-30-*`、`ci/logs-52274458670/`）→ **r30**。
  - 历史/失败如实记录：verify-fast **#60**（run `52271895583`）= failure（gates/adapters success；logic job 排队 15 分钟被 macOS runner 容量取消）→ 重派 #61 success；fast-ipa **#29**（run `52271834055`）= failure（job 排队 15 分钟 cancelled）→ 重派 #30 success；ui-targeted #58 第 1 次即成功。无失败被写成绿。
- 包（r30，版本 **2.5.18 (21)**）：
  - 未签名 `evidence/v3-M8-18/ipa/JZ-Music-v2.5.18-d597d18-r30-ios-unsigned.ipa`：**6,935,008 B**，sha256 `9758cda4f97a3e631e586335f2c3c8c4e79dfdfe5b78d87a0f9ec6fabfc7146c`，main binary **22,970,128 B** sha256 `644996a2a0f2f8514436b1e6afcf09b011bbec397dbb066cc45c09683d10b1d0`；audit **16/16**（`ci/audit-r30.json`、`ci/audit-fast-ipa-30.json`、`ipa/audit-r30.json`；`ipa/` 目录按 .gitignore 本地留存，audit 已另存 `ci/` 纳入仓库）。
  - 全能签签名包 `evidence/v3-M8-18/device/JZ 音乐_2.5.18_20261228183250.ipa`（7,129,665 B，本地）；`device/install-r30-sign.log`：签名成功、`18:33:17 Installation succeed.`、`launched com.jz.musichelper`。
- 真机（iPhone 15 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`；r30 安装保留数据）：
  - 滚动对照：先装 r28 时抓 `device/scroll-r28-before`（18:09），装 r30 后同法抓 `device/scroll-r30-after`（18:34）；方法/分析脚本 `scripts/scroll_capture.py` + `scripts/analyze_scroll.py`（screen stream RTP→HEVC→逐帧：头图宽度 HSV 连通域 + 整屏帧差分）；对照 `device/scroll-before-after.json`。
  - 导入反馈：`device/import-wait/00-before → 09-selected-6`（导入页→等待态→选择器→取消提示→再弹选择器→JZ 音乐→Download_backup→选 6 首）；`device/import-run/10-result.png`、`11-back-downloads.png`、`selected/frame-0080/0086/0091/0120/0123.png`（等待→取回 0/6→取回 2/6→导入 3/6→结果）；`device/import-log-verification.txt`（25 行）；`device/baseline-container.json` vs `device/after-container.json`。
  - 未验/风险：见 §4。

## 4 允许改 / 未动 / 风险

- 允许改：`JZCore/Policies/DownloadHeaderScrollPolicy.swift`、`JZCore/LocalImportCopy.swift`、`JZDomain/LocalLibrary/LocalImportModels.swift`、`JZMusicUI/Download/{DownloadsScreen,ImportSheet,LocalLibraryModel}.swift`、对应 Core 测试、`tools/gates/g36*`、`tools/dev/test_baseline.txt`、`ios-v3/App/Version.xcconfig`、需求/计划/KB/CHANGELOG/HANDOFF/证据/脚本。
- 未动：旧线 `ios/`；`DocumentPickerLive`（参数/清理/呈现/5s 看门狗）；`ImportEngine`/`LocalDedupe`/`IdentityEngine`/`LocalImportSourceLive`；`DownloadModel` 状态机；`DownloadRow`/`SongRow`；收藏页；T49/T51 入口与布局；用户 680 首库与 `Download_backup` 690 个文件；未加 App 内导入入口。
- 未验 / 风险：
  1. **系统选择器 `asCopy:true` 整批复制 690 首（27GB）的等待/偶发不回调仍是 iOS 行为**（KB-0026/KB-0012）：本轮按口径不选 690 首（保护用户库/备份）；已验证等待态/取消提示/再弹选择器/6 首重复文件连续进度。建议：老板若再现“选 690 首很久”，App 会显示等待态并在取消时明确提示；系统复制本身不可在 App 内显示逐文件进度。
  2. **5 秒看门狗失败路径未在真机触发**（presented 但选择器没出现 → 5s → 失败文案）：由既有 `DocumentPickerLive` 实现 + 本轮等待态 + G36 静态锚点覆盖；真机偶发复现不保证。建议：遇到时看 `import.log` 的 `picker.presented`/`picker.failed not-presented` 与等待态是否可见。
  3. 取消后立刻重开时“选择器再次不弹”的系统时序（17:16:07 事件）未被本轮改变（未动选择器呈现/看门狗）：本轮在等待态 + 5s 后失败文案上给了可见反馈；若仍不弹，5s 看门狗会重试一次/失败提示。建议：若再现并把 App 卡死，另立单查选择器呈现时序（需改 `DocumentPickerLive`，KB-0026 提醒不要用重放 present 当修法）。
  4. 滚动依赖 iOS 18+ `onScrollGeometryChange`（与上一轮相同）：iOS 17 保持展开、不崩溃；真机/CI 均为 iOS 18+。建议：如要覆盖 iOS 17 需另补兼容实现。
  5. 真机滚动实测的有效更新率 40.4Hz 受 HID 输入 60 步/1.6s + XPC 延迟限制（不是产品上限）；120Hz 屏上手感未直接量测；本次 7.5s 捕获窗口只覆盖下拉收缩段 0→约 0.78（列表约 127pt），回顶逐帧恢复未在视频窗口内量测（终态 `r30-scroll-99-after.png` + CI 中间态/紧凑/回顶断言 + 同一 progress 函数对称性覆盖）。建议：以本次 r28→r30 同法对照（17.4Hz→40.4Hz、宽度变化 14→42 次）作为改进证据；要逐帧看回顶可另拍一次只做回顶的录屏（不改产品）。
  6. 本轮 UI 测试只跑 ui-targeted 的 `DownloadsUITests` 14 条（未跑全量 UI）；verify-fast gates/logic/adapters 全绿；未改共享组件之外的页面。建议：夜间 ui-full 继续覆盖全量。
  7. 新歌首次入库未真机验（只导重复文件；导入引擎未改）。建议：要现场看新歌入库用独立空库设备（沿用 12-25 同引擎证据）。

## 5 双裁判（独立裁判，未参与本轮实现）

- **功能裁判**：**PASS**（R1–R7 全 PASS、0 MUST_FIX；`judge/verdict-functional.json`）。要点：独立解码 HEVC 帧、跟踪搜索图标+列表行位移复算，r30 在偏移 25.6/48.1/73.7/90.6/116.2pt 处头图宽 208/183/144/144/126px，与 240pt+ease-out 预测（208.5/183.7/144.5/144.5/125.5）一致，证明 240pt 行程真机属实；确认 R4/R5 等待/取消/再弹、R6 进度条 168/1053≈0.16（取回 2/6）与 760/1053≈0.72（导入 3/6，非 50%）；确认无第二套引擎/进度真源、未动范围、容器不变。notes 记录：捕获窗口只到约 127pt（回顶逐帧未在窗口内，终态+CI 覆盖）、交叉淡变叠影是 T50 起既有口径非本轮回归、等待态期间顶部「关闭」只按 isImporting 禁用（既有行为，不阻塞）。
- **证据对账裁判**：round1 **FAIL**（5 项 MUST_FIX：KB-0034 r29→r30；需求/计划 1 首→6 首；plan T52d 过期"待跑"；T52g/HANDOFF 状态；README/manifest SSL 未留档声称）→ 已逐项修正（含本文件/plan/HANDOFF/KB 与 build_manifest.py）→ round2 **PASS**（must_fix=[]；`judge/verdict-evidence.json`；round1 归档 `verdict-evidence-round1.json`）。核对 manifest files 哈希（152 条）、CI #61/#58/#30 与失败 #60/#29、IPA 审计/哈希、真机/容器、本地 gates/core、KB 35 张、捕获窗口诚实边界。notes：KB-0034 行尾曾变 CRLF（收尾已归一 LF）、CHANGELOG 可补捕获窗口边界（已补）、install 日志带 pylog 前缀（实质一致）。

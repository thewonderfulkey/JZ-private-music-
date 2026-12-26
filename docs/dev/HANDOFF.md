# HANDOFF · M8-14 / 2.5.11 (14)（2026-12-27，最终产品 52782929，最终包 r22）

## 0 一句话状态
本轮目标：老板 2026-12-27 的 4 项反馈（T34 显示更多 10s 恢复窗口/不提前露重试；T35 歌手选择弹层全宽贴底+不透明度；T36 导入本地音乐直达选择器、无中间页；T37 酷我多转义歌手分隔符统一为 `/`）+ T38 知识库本体“每轮固定判定门”与汇报规则；T39 收尾。**完成度：T34–T39 全部完成**（代码、本地验证、真机验证、最终包 r22、UI #42 24/0 TEST SUCCEEDED、manifest criteria 24/24 OK / pending_fields 空、独立裁判第 2 轮 PASS（0 MUST_FIX）、docs/evidence 收尾提交已 push）。最终包 **r22（2.5.11 (14)，`52782929`）**：`evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa`（6,837,573 B，sha256 `fbc772e2cd521599f580ff7ee4240601586bdb1663175f14851ef5c7cca2dc74`，main binary 22,691,352 B / sha256 `62aef03766ce4d81eaa6e8ed572d28a9b0a53f0114ba6cd85b96f7cf4a703b62`，audit 16/16，CI IPA #22 / run 52004058656）；verify-fast **#46** / run 52004055423（head 52782929）success（gates 66/66、logic 1797/0、adapters 37/0）；UI targeted **#42** / run 52008312892（head 52782929）= 24 tests / 0 failures / TEST SUCCEEDED；r22 已装手机（04:37:32 `Installation succeed`）并完成 T36 真机重验。
**重要异常（先于本轮，未修复）**：r19/r20/r22 下载页一直显示 0 首 / 0 B；`Documents/Download/Music` 为空（mtime 2026-12-27 01:19:58），`Data/Downloads.json` payload=[]（born 01:19:58），`Download_backup` 690 个原始文件仍在；早于 r18/r19/r20/r22 安装与本会话，根因未定、未修复、本会话未删除/恢复任何用户文件（详见 `evidence/v3-M8-14/device/container-state-2026-12-27.txt`）。

## 1 本轮目标与非目标
- 已完成（用户 4 项 + KB + 收尾全部）：T34 10s 恢复窗口（3s×3+2×300ms=9.6s<10s；403/429/cancelled 永不自动重试，429 只延迟 10s 显示失败；ArtistDetailModel 迁 JZDomain + 注入 sleeper + ArtistMoreWindow）；T35 全宽贴底、顶部 24 圆角、0.97 不透明；T36 菜单/空态直达系统选择器、无 autoPick 中间页、选中后再开 ImportSheet、选择器退场完成再 `.picked`，并修了 SwiftUI Menu 退场竞态（最终修法：等高于 normal 层的可见临时窗口消失后再按原路径 present；r20 的 host/presentingViewController 重试方案已回退；r22 把 1500ms/30ms 常量放进 TimeBudget 以过 G01）；T37 ArtistText.escapeCode 消费任意层反斜杠+代理对；T38 KB 每轮判定门（AGENTS §0-C / KB README §0f / KB-0007 / HANDOFF 模板 §5b / G37）；T39 UI/IPA #22 日志归档、manifest、独立裁判（第 1 轮 FAIL 3 项文档事实错误已修 → 第 2 轮 PASS）、最终 docs 提交。
- 明确不做：旧线 `ios/`（冻结只读）；下载状态机/存储格式/用户数据；403/429/cancelled 永不重试红线；不恢复旧下载入口；不改播放/取流/搜索/身份引擎（模型迁层只为唯一实现与可测）；不重画播放页整体 UI。

## 2 任务台账（逐项，不得省略；T1–T33 历史轮次全部完成，详见 DSH handoff_tasks）
- [完成] T1–T33 历史轮次（v3-M8-11/12/13 已交付：点击反馈/歌手弹层/歌词/搜索/下载/预取/歌手清洗等）— 全部完成，无未完成项。
- [完成] **T34** 歌手页「显示更多」10 秒恢复窗口 + 延迟失败文案 — `JZCore/Time.swift`、`JZCore/Policies/RetryPolicies.swift`、`JZDomain/Discover/ArtistDetailModel.swift`、`JZDomain/Discover/DiscoverListPhase.swift`、`JZDomainTests/ArtistDetailModelTests.swift`、`RetryPoliciesTests.swift`；G36 R15/T34。验证：Core 1797/0；CI verify-fast #46 gates 66/66、logic 1797/0、adapters 37/0；真机 r19 飞行模式受控离线：0.5s/8.6s 仅转圈、10.1s 才失败、手动重试恢复（`evidence/v3-M8-14/device/final-t34-*`）；10s 精确边界由 `ArtistDetailModelTests`（注入 sleeper）钉死。403/429/cancelled 永不重试；429 只延迟 10s 显示失败。r19→r22 该路径未变（仅 Time.swift 新增常量 + DocumentPickerLive），复用 r19 真机证据；KB-0024 更新。
- [完成] **T35** 播放页多歌手选择弹层全宽贴底 + 不透明度 0.97 — `PlayerArtistSheet.swift`、`DesignTokens.swift`；G36 R15/T35。验证：真机 r19 chooser 全宽贴底、仅顶部 24 圆角、0.97 不透明、点遮罩关闭（`evidence/v3-M8-14/device/final-t35-*`）；CI verify-fast #46 + UI #42；r19→r22 该路径未变（复用 r19）；KB-0028 更新。
- [完成] **T36** 下载 Tab 导入本地音乐直达系统选择器 — 代码完成：`DownloadsScreen.swift`、`ImportSheet.swift`、`LocalLibraryModel.swift`、`DocumentPickerLive.swift`、`DownloadsUITests.swift`；G36 R15/T36（最终锚点：`windowLevel > .normal`、`func waitForTransientOverlaysToDismiss() async`、`await Self.waitForTransientOverlaysToDismiss()`；红例覆盖反条件/未接入）。r22 修法：`DocumentPickerLive.pickAudioFiles()` 先等高于 `normal` 层的可见临时窗口消失（`TimeBudget.pickerOverlayDismissTimeout=1.5s`、`pickerOverlayDismissPoll=30ms`，无临时窗口零等待），再按原 key-window 顶层 VC 宿主 present（保留 0.3s×3 busy 重试、1s 未挂上检查）。r20 的 host/presentingViewController 重试方案在模拟器把空态 CTA 也弄失败且菜单用例丢连接（UI #40 24/2），已回退（KB-0026 记无效尝试）。验证：UI #41（head 93df9db9）24/0；UI #42（head 52782929）24 tests / 0 failures / TEST SUCCEEDED（`evidence/v3-M8-14/ci/ui-targeted-m814-final4-*`）；r22 真机菜单/空态直达选择器、取消回下载页、选中 1 个不支持格式文件后选择器退场才出 ImportSheet、页内追加选择、关闭（`evidence/v3-M8-14/device/final-r22-t36-01..10.png`）；verify-fast #46 绿；IPA #22 r22 已装。注意：r22 真机 picker 在点击后约 2.0s 才出现（等待临时窗口最长 1.5s 的代价，已记 residual）。
- [完成] **T37** 酷我搜索歌手分隔符统一为其他源的 `/` — `JZCore/ArtistText.swift`、`ArtistTextTests.swift`、`SearchParsingTests.swift`；G36 R15/T37。验证：Core 1797/0（2/4 层反斜杠、代理对、真实夹具 `kuwo_search.json` 断言 `林俊杰/周杰伦`）；真机 r19 搜索「千里之外」酷我多歌手行显示单 `/`（`evidence/v3-M8-14/device/final-t37-*`）；r19→r22 该路径未变（复用 r19）；KB-0029 更新。
- [完成] **T38** 知识库本体每轮固定判定门与汇报规则 — AGENTS §0-C、`docs/knowledge/README.md §0f`、KB-0007、HANDOFF 模板 §5b、`tools/dev/kb_lib.py`、G37 闸+考试；`python tools/dev/kb.py check` 29 张通过；本地 33 闸+33 考 66/66（`evidence/v3-M8-14/local/local-gates.log`，146.5s）；CI verify-fast #46 gates 66/66。
- [完成] **T39** M8-14 最终交付收尾（非用户新需求）— UI #42 与 IPA #22 日志归档（IPA #21 亦归档作历史）；`build_manifest.py` 全 r22 口径；README/device README/CHANGELOG/plan 去掉 r20 叙述与占位符；刷新 `local/g36-exam.log`、`local/kb-check.log`；docs/evidence 首轮提交（`93c1c923`）、第 1 轮修复提交（`2a3b5c33`）、最终收尾提交（本文件所在提交）；独立裁判第 1 轮 FAIL 的 3 项文档事实错误已修（r22 安装时间 04:37:32、T39 RUN=IPA #22、夹具反斜杠 4 个）并落盘 `judge/verdict-round1.json` + `judge-m8-14-round1.md`；第 2 轮 **PASS（0 MUST_FIX，2026-12-27T06:03:15+08:00）**，落盘 `judge/verdict-round2.json` + `judge-m8-14-round2.md` + `verdict.json`（final）；manifest 重建为 criteria 24/24 OK、pending_fields 空、files 指纹与磁盘一致；docs/evidence-only 提交 + push。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
- **无未完成项**：M8-14 已交付完毕（T1–T39 全部完成）；没有半成品或待办。产品/证据/真机/CI/裁判全部收口。

## 4 当前分支 / worktree / 版本 / 手机
- 分支 `fix/m811`；最终产品代码 = `527829290e45a06404885fc09ef1dc4147090afb`（r22，已 push 到 origin/fix/m811）；docs/evidence 首轮提交 `93c1c923`、第 1 轮修复提交 `2a3b5c33`、最终收尾提交（本文件所在提交，均已 push）；以上均仅 docs/evidence/知识库，`git diff 52782929..HEAD -- ios-v3/App ios-v3/Packages ios-v3/Widget ios-v3/UITests ios` 为空。
- 版本 `ios-v3/App/Version.xcconfig` = `2.5.11 (14)`。
- 最终包：`evidence/v3-M8-14/ipa/JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa`（6,837,573 B，sha256 `fbc772e2cd521599f580ff7ee4240601586bdb1663175f14851ef5c7cca2dc74`，main 22,691,352 B sha `62aef03766ce4d81eaa6e8ed572d28a9b0a53f0114ba6cd85b96f7cf4a703b62`，本地 audit 16/16 `ipa-audit-r22-local.json`，CI IPA #22 / run 52004058656）。
- 历史包（均不是最终）：r21（93df9db9）IPA #21 success 未下载入 evidence（UI #41 24/0；verify #45 G01 红）；r20（382823a1）`JZ-Music-v2.5.11-382823a-r20-ios-unsigned.ipa`（UI #40 24/2 失败尝试，已回退）；r19（1e533cbd）`...-1e533cb-r19-...ipa`（T34/T35/T37 真机证据来源）；r18（ca6884fd）中间候选。
- 手机：iPhone15,4 / iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线，Wi-Fi 正常（飞行模式已关）；**已装 r22**（04:37:32 `Installation succeed`，`evidence/v3-M8-14/device/install-final.log`）；当前停在下载页空态（`final-r22-t36-10-closed.png`），无遗留系统选择器/弹层。全能签自动发现（不写死热点）。**不要恢复/删除/导入 `Download_backup` 或用户数据**。

## 5 已验证据 / 判据
- 本地：Core **1797/0**（`evidence/v3-M8-14/local/core-tests.log`，WSL Swift 6.0.3；基线 1792→1797）；适配器 **37/0**（`local/adapter-tests.log`，基线 37）；33 闸+33 考 **66/66**（`local/local-gates.log`，146.5s；含更新后的 G36/G37）；G36 考试通过（`local/g36-exam.log`，收尾重跑）；KB 29 张通过（`local/kb-check.log`，收尾重跑）。
- CI：verify-fast **#42**（r18 ca6884fd）success 1795/0；**#43**（r19 1e533cbd）success 1797/0；**#44**（r20 382823a1）success；**#45**（r21 93df9db9）failure = G01 内联数字（1500ms 在 DocumentPickerLive；r22 移入 TimeBudget）；**#46**（r22 52782929）success：gates 66/66、logic 1797/0、adapters 37/0（日志 `ci/verify-fast-m814-final4-*`）。IPA #18(r18)/#19(r19)/#20(r20)/#21(r21)/**#22(r22 final)** 均 success。UI：**#39**(r19) 24/2（菜单退场吞选择器 + SystemSurface 隐藏页 hitTest 偶发）；**#40**(r20) 24/2（r20 host/presentingViewController 方案破坏空态 CTA 且菜单用例 Lost connection）；**#41**(r21 93df9db9) **24/0 TEST SUCCEEDED**；**#42**(r22 52782929) **24 tests / 0 failures / TEST SUCCEEDED**（`ci/ui-targeted-m814-final4-*`）。
- 真机：r22 T36 重验（`device/final-r22-t36-01..10.png`）：菜单「…」→「导入本地音乐」→ 等待菜单窗口退场（1.1s 截图还在等，2.0s 选择器已弹出）→ 取消回下载页；空态 CTA 直达选择器；选 1 个不支持格式文件→打开→选择器退场后 ImportSheet 结果页（失败文案）；页内追加选择→再次弹选择器→取消回结果页→关闭回下载页。r19 证据：T34（`final-t34-*`：成功 20→40 首；飞行模式受控离线 0.5s/8.6s 仅转圈，10.1s 才失败，手动重试恢复）、T35（`final-t35-*`：全宽贴底/顶部 24 圆角/0.97/点遮罩关闭）、T37（`final-t37-*`：酷我多歌手行单 `/`；`final-t34-07` 有酷我 千里之外 周杰伦/费玉清）。`container-state-2026-12-27.txt` 记录下载库清空取证。
- 证据包：`evidence/v3-M8-14/README.md`、`manifest.json`（criteria 24/24 OK、pending_fields 空、files 指纹与磁盘一致、judge_history = round1 FAIL + round2 PASS）、`scripts/build_manifest.py`、`judge/`（第 1 轮 FAIL 报告/判决 + 第 2 轮 PASS 报告/判决；`verdict.json` = round 2 final PASS，0 MUST_FIX）。
- KB：本轮已更新 **KB-0007、KB-0024、KB-0026、KB-0028、KB-0029**（KB-0026 记录了 r20 无效尝试与最终“等临时窗口退场”修法）；`docs/knowledge/index.json` 已登记，共 29 张。

## 5b 本轮 KB（二选一结论）
- **KB 本轮：已更新 KB-0007（每轮固定判定门+规则迭代）、KB-0024（10s 恢复窗口/429 只延迟显示 + ArtistDetailModelTests/迁 Domain）、KB-0026（T36 覆盖 T31 autoPick + DocumentPickerLive 等退场完成 + 菜单退场竞态最终修法 & r20 无效尝试）、KB-0028（T35 弹层贴底/0.97 + frame maxWidth）、KB-0029（T37 双重转义 V 形根因）**。
- 数据清空异常根因未确认，未写入 KB（未验证猜测不固化）；已登记在 plan/证据 README/本 HANDOFF 的 residual。

## 6 允许改 / 未动文件 / 风险
- 允许改：`ios-v3/Packages/JZCoreKit/Sources/JZCore/{ArtistText,Time,Policies/RetryPolicies}.swift`、对应测试、`JZDomain/Discover/{ArtistDetailModel,DiscoverListPhase}.swift`、`JZDomainTests/ArtistDetailModelTests.swift`、`JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift`、`JZMusicUI/.../Discover/Shared/{DiscoverListSupport,DiscoverListScaffold}.swift`、`JZMusicUI/.../Player/PlayerArtistSheet.swift`、`JZUI/DesignTokens.swift`、`JZMusicUI/.../Download/{DownloadsScreen,ImportSheet,LocalLibraryModel}.swift`、`UITests/DownloadsUITests.swift`、`tools/gates/g36*`、`g37*`、`tools/dev/kb_lib.py`、`tools/dev/test_baseline.txt`、`AGENTS.md`、`docs/knowledge/**`、`docs/dev/{v3-M8-14-plan,HANDOFF-TEMPLATE,HANDOFF}.md`、`docs/requirements/2026-12-27-*`、`CHANGELOG.md`、`evidence/v3-M8-14/**`。
- 未动：旧线 `ios/`；下载状态机/存储格式/用户数据；播放/取流/搜索/身份引擎；403/429/cancelled 永不重试；`player.artist.chooser.*`、`downloads.*`、`import.*` 既有标识；未恢复旧下载入口。
- 风险与未知（每条给建议）：
  1. **下载库数据异常**：`Download_backup` 690 个原始文件仍在；建议老板决定是否恢复或排查 01:19:58 来源；不要擅自操作。
  2. **T36 真实音频成功导入未真机**：库为空且不写用户数据；Core 导入引擎 + DownloadsUITests 覆盖；建议恢复库后再用真实文件复核。
  3. **T36 1.5s 等待代价**：当有高层临时窗口可见时最多等 1.5s（r22 真机 picker 在点击后约 2.0s 出现）；建议后续按菜单窗口精确识别缩短等待（本轮不再改，避免再引入波动）。
  4. **T34 429 红线**：429 永不重试、只延迟 10s 显示失败；若老板希望 429 恢复需另立需求。10s 窗口内最多 3 次尝试。
  5. **T37 历史缓存**：旧脏歌手不回溯，按日过期。
  6. **历史 UI 失败**：UI #39（r19）与 #40（r20）失败均已定位并保留历史记录；最终 UI #42 24/0。
  7. **工作区大量历史未跟踪文件**：禁止 `git add -A`；只加本轮 docs/evidence。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 本轮 M8-14 已交付完毕，无未完成项：`evidence/v3-M8-14/judge/verdict.json` 为 round 2 FINAL PASS（0 MUST_FIX），`manifest.json` criteria 24/24 OK、`pending_fields` 为空，HEAD 已 push；`git diff 52782929..HEAD -- ios-v3/App ios-v3/Packages ios-v3/Widget ios-v3/UITests ios` 为空。
2. 等老板新反馈/新需求开下一轮；不要动下载库用户数据（等老板决定是否从 `Download_backup` 恢复）。
3. 读 `docs/dev/v3-M8-14-plan.md`、`docs/requirements/2026-12-27-第三轮反馈与KB判定门.md` 与 `evidence/v3-M8-14/README.md` 了解终态；`python tools/dev/kb.py search <关键词>` 查知识库（AGENTS.md §0-C）；上下文再 >80% 时按 §13 交接。

## 8 旧会话 goal 状态
- 本会话没有创建 goal（`get_goal` 为 null）；无 active goal 需暂停。

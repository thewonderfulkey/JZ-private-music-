# HANDOFF · 2.5.9 (12) · M8-12（2026-12-26，HEAD dfdab2ef + 本轮工作区改动，待提交）

## 0 一句话状态
本轮目标：修复老板 2026-12-26 对 2.5.8 (11) r13 的 12 项真机反馈（T13–T24）。完成度：**T13–T24 全部已落码，本地验证全绿**（Core 1740/0、适配器 31/0、33 闸 + 33 考 66/66、pbxproj/旧线冻结通过、`kb.py check` 25 张）；**尚未提交、未推送、CI（verify-fast / UI targeted / IPA）未跑、真机未验、证据包/独立裁判未做**。手机 USB 在线（iPhone15,4 / iOS 27.2.1，装 2.5.8 (11) r13）。旧会话 `session-648dda8c…` goal 已暂停且停用；本会话 goal `goal-3fcdd333-7afa-46d3-8c58-3e9336ac6e2f` active。

## 1 本轮目标与非目标
- 要做什么（12 条，详见 `docs/requirements/2026-12-26-最新包12项反馈.md` / `docs/dev/v3-M8-12-plan.md`）：
  T13 下载页点行立即开播放页（亮带只显示一次）；T14 播放列表打开当前曲居中；T15 删下载页歌手筛选按钮；T16 播放页去掉进度条下「正在加载」小字；T17 发现页点搜索框转场后聚焦（丝滑）；T18 《花海》补源兜底 + 瞬态重试；T19 歌手大全/歌手详情加载更多瞬态重试；T20 搜索四分类重设计排版；T21 BANNER 网易歌单详情全量；T22 删下载页左侧导入按钮 + 菜单存储自检/补全进度；T23 下载页体积最大适用单位；T24 下载页去掉保存位置展示（设置页保留）。
- 明确不做：旧线 `ios/`（只读）；下载状态机/存储格式/用户数据；身份/播放队列既有口径；删掉的下载页入口不得恢复；403/429/cancelled 永不重试；设置页保存位置保留。

## 2 任务台账（逐项，不得省略）
- [已实现待验（本地）] T13 点行立即进播放页 — 改动：`JZMusicUI/.../Player/PlayerModel.swift`（`play` 校验 tapped 后 `openPlayer()` 再 `await starter.play`；`playAll` 先开后起播）；验证：G36 R13 闸+红例，本地全闸通过；证据：待 UI targeted（`DownloadsUITests.testTappingCompletedRowAutoOpensPlayer`）+ 真机录屏；风险：立即开页瞬间可能短暂显示旧曲/空态。
- [已实现待验（本地）] T14 播放列表当前曲居中 — 改动：`Player/QueueSheet.swift`（`ScrollViewReader` + `.jzOnTransitionCompleted` + `scrollTo(index, anchor: .center)`）；验证：G36 R13；证据：待真机长队列；风险：转场回调时机/LazyVStack。
- [已实现待验（本地）] T15 删下载页歌手筛选按钮 — 改动：删 `Download/DownloadArtistPickerSheet.swift`；`DownloadHeader/DownloadsScreen/DownloadModel` 去掉歌手筛选入口；Core `DownloadListQuery` 查询函数保留；G36 R11 改写 + `DownloadsUITests.testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent`；验证：本地全闸通过，UI 待跑；风险：搜索框筛选体验。
- [已实现待验（本地）] T16 去掉播放页进度条下加载小字 — 改动：`Player/ProgressPane.swift`（只留 failed 行）、`Player/PlayerStyle.swift`（删 `PlayerCopy.loadingSource`）；验证：G36 R13 forbid；风险：无。
- [已实现待验（本地）] T17 发现页点搜索框转场后聚焦 — 改动：新增 `JZUI/TransitionCompletion.swift`（`JZTransitionCompletionView` + `.jzOnTransitionCompleted`），`Search/SearchScreen.swift` 等转场回调 + `MotionPolicies.navigationFocusFallbackSeconds = 0.45` 兜底，`VisualPolicies.swift` 加常量；验证：G36 R13，UI 待跑 `SearchFocusUITests`；风险：`transitionCoordinator` 不回调时靠 0.45s 兜底。
- [已实现待验（本地）] T18 花海补源兜底 + 自动重试 — 改动：新增 `JZCore/Policies/RetryPolicies.swift`（`RetryPolicies`/`RetryPolicy`/`RetryRunner`，只重试瞬态，403/429/cancelled 永不重试，最多 1 次 + 200ms 退避），`Time.swift` 加 attempt 预算，`SearchRescue.swift` 合并 songs+alternates + deadline，`StreamEngine.swift`（sniff 重试、前 3 全败兜底验剩余、补源候选总 deadline），`DiscoverAdapters.swift`/`SearchAdapters.swift`/`StreamAdapterSupport.swift` 接入；测试：`RetryPoliciesTests`、`SearchRescueTests`、`StreamEngineTests`(+5)、`RetryAdaptersTests`；验证：Core 1740/0、适配器 31/0、G36 R13；风险：真实网络/真机《花海》未验，offline/decodeFailed 也会多试一次。
- [已实现待验（本地）] T19 歌手大全加载剩余歌曲自动重试 — 改动：`DiscoverAdapterRunner.fetch` 走 `RetryRunner`（总 20s / 单次 10s）；验证：`RetryAdaptersTests`（503 重试一次成功、429 不重试、timeout 重试）；风险：UI 时序/离线夹具未验。
- [已实现待验（本地）] T20 搜索四分类重设计 — 改动：`Search/SearchHeader.swift`（统一圆角容器 4 段等宽 + 朱砂胶囊 + onAccent + 44pt + 保留 `search.scope.<raw>`）；验证：G36 R13；待 UI/SearchFocus + 真机浅深色。
- [已实现待验（本地）] T21 BANNER 网易歌单全量 — 改动：新增 `NeteasePlaylistRemote.swift`（v6→v3 + trackIds 200/批 song/detail + merge），`NeteasePlaylistImportAdapter` 与 `NeteaseDiscoverAdapter.neteasePlaylistDetail` 复用；`NeteasePlaylistParser` 加 `playCount`；`DiscoverPorts` 加 `neteasePlaylistDetailSongs = ImportPolicies.maxSongs`（1000，酷我仍 100）；`DiscoverRepository` limit；`DemoDiscoverS2` 120/120；UI `DiscoverUITests.testBannerPlaylistDetailLoadsAllSongs`；测试：`PlaylistImportParserTests`(+2)、`DiscoverRepositoryTests`、`NeteaseDiscoverAdapterTests`(6)；验证：Core 1740/0、适配器 31/0、G36 R13；风险：大歌单（数百/1000 首）在 20s 总 deadline 与 2MB 缓存上限下可能受限（未改策略）。
- [已实现待验（本地）] T22 下载页删左侧导入按钮 + 菜单存储自检/补全进度 — 改动：`Download/DownloadsScreen.swift`；UI `DownloadsUITests.testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`；验证：G36 R11 forbid（`downloads.importEntry`/`downloads.storageAudit`/`downloads.completion`）；风险：`StorageAuditSheet.swift` 暂无调用点但保留（后端能力未删）。
- [已实现待验（本地）] T23 体积最大适用单位 — 改动：`JZCore/Policies/DownloadPolicies.swift`（KB/GB/TB 常量）、`JZCore/DownloadQueries.swift`（`ByteText.text`：1MB=1.0 MB、1500MB=1.5 GB、25823MB=25 GB、0=0 B）、调用点（DownloadHeader/DownloadRow/DownloadPanel/StorageAuditSheet/SettingsSectionStorage/SleepCopy）、测试（`DownloadReducerTests`、`SleepCopyTests`、`SettingsUITests`）；验证：Core 1740/0、G36 R13；风险：其它页面若断言旧 MB 文案需同步（已 grep 无遗漏）。
- [已实现待验（本地）] T24 下载页去掉保存位置展示 — 改动：`DownloadHeader.swift` 删 locationRow、`DownloadsScreen.swift` 删保存位置 sheet；`DownloadSaveLocationSheet`/`DownloadBreadcrumb` 仍由 Settings/DownloadPanel 使用；G33 `_check_pm`/`_check_player` 与考试同步（DownloadHeader 不再要求 breadcrumb/minimumScaleFactor）；验证：全闸通过；风险：设置页保存位置需真机确认仍可用。
- [完成] T1–T12 历史轮次（v3-M8-11）已交付 r13，保留台账不再改其交付物。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. **提交本轮改动**（当前全部在工作区，未提交）：按“明确文件路径” git add（禁止 `git add -A`；不要带入 `.tmp-m812/` 与既有未跟踪垃圾），提交到 `fix/m811` 并 push（PAT 用 `git credential fill`）。
2. **触发 CI**：`ios-v3-verify-fast.yml`、`ios-v3-ui-targeted.yml`（scope 建议 `DownloadsUITests DiscoverUITests PlayerUITests SearchFocusUITests SystemSurfaceUITests SettingsUITests`，`ui_plan.py --count` = 47 条）、`ios-v3-ipa.yml`，ref=`fix/m811`（workflow_dispatch 走 GitHub API，参考 `.tmp_dispatch_ci.py`；fetch 用 `tools/dev/ci_fetch_v3.py` / `tools/dev/fetch_ci_ipa.py`；run 结果落 `evidence/v3-M8-12/`）。
3. **真机复验 T13–T24**（装最终 IPA，全能签 `tools/dev/qn_sign.py`，同一 Wi-Fi 不写死 IP；证据 `.tmp-m812/` 已有修复前录屏 `dl-tap.mp4`/`search-tap.mp4`/`banner-playlist-1.png`/`bp-6.png` 等，整理进 `evidence/v3-M8-12/`）。
4. **交付收尾**：写 `evidence/v3-M8-12/README.md` + manifest（参考 `evidence/v3-M8-11/manifest.json` 结构），用独立 subagent 按 `tools/dev/judge-v3.md` 裁判（必须 PASS / 0 MUST_FIX；核对 KB-0023/0024/0025 + KB-0005 更新），更新 `CHANGELOG.md` v2.5.9/12 的 CI/包/真机数字、`v3-M8-12-plan.md` 状态行、HANDOFF 终态，再 commit docs/evidence + manifest（docs_evidence_commit），发最终包到 IPA 群（`tools/notify/lark.py`）并更新 DSH 台账 `handoff_tasks` 全部 done。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；HEAD `dfdab2ef`（上一轮 r13 交付终态）；本轮改动在工作区未提交/未推送。
- 版本：`ios-v3/App/Version.xcconfig` 已 bump 到 `2.5.9 / 12`（工作区）。
- 最终包：待出（上一轮最终包 `evidence/v3-M8-11/ipa/out/JZ-Music-v2.5.8-2963792-r13-ios-unsigned.ipa`，sha256 `fb7cce37…`）。
- 手机：USB 在线 iPhone15,4 / iOS 27.2.1（UDID `00008120-0014286E36C2601E`），装 2.5.8 (11) r13。

## 5 已验证据 / 判据
- 本地（2026-12-26 14:25–14:35）：`bash tools/dev/verify.sh --logic-only` → Core **1740 tests / 0 failures**（基线 1740）、适配器 **31 tests / 0 failures**（基线 31）+ 假绿自检；`bash tools/dev/verify.sh --gates-only` → **33 闸 + 33 考 66/66**（355.1s）+ pbxproj（140 对象 3 target）+ 旧线冻结；`python tools/dev/kb.py check` → **25 张路径卡通过**；日志 `build/verify-logic.log`、`build/adapter-tests.log`。
- CI：本轮未触发（待做）。
- 真机：仅修复前复现（`.tmp-m812/`）；修复后未验。
- 独立裁判：未做。

## 5b 本轮 KB（知识库本体）
- 开工前已查：`kb.py search 网易歌单`（KB-0013、KB-0015）、`kb.py search 重试`（KB-0013/0022/0007）、`kb.py search 搜索框`（KB-0005/0006）、`kb.py search 花海`（无命中）、`kb.py search 兜底`（KB-0008/0004/0015/0022）；并查 CHANGELOG/SESSION-LESSONS/git log -S（详见各 KB 卡「取证」）。
- 本轮新增/更新（已入库，`kb.py check` 通过）：**KB-0023**（网易歌单详情 trackIds 补歌/共享 NeteasePlaylistRemote）、**KB-0024**（SearchRescue alternates + 候选兜底验剩余 + 唯一 RetryRunner，403/429 不重试）、**KB-0025**（点行立即开页 + 搜索转场后聚焦 + 队列居中）、**KB-0005** 追加口径（下载页删歌手筛选入口，搜索框替代）。
- 校验：`python tools/dev/kb.py check` → 25 张通过（G37 在 33 闸内也已跑过）。

## 6 允许改 / 未动文件 / 风险
- 本轮已改（全部未提交）：见 `git status --short`（约 70 个文件，含删 `DownloadArtistPickerSheet.swift`、新增 `RetryPolicies.swift`/`NeteasePlaylistRemote.swift`/`TransitionCompletion.swift`/KB-0023/24/25/plan/requirements、G33/G36、`run_adapter_tests.sh`、`test_baseline.txt`、Version.xcconfig、CHANGELOG、UITests 3 个文件）。
- 未动：旧线 `ios/`；下载状态机/存储格式/用户数据；证书签名/DSH 配置；`StorageAuditSheet.swift` 保留（无调用点）；`NeteaseDiscoverParser.parsePlaylistDetail` 旧解析保留（不再用于发现页详情，测试仍引用）。
- 风险与未知（每条给建议）：
  1. **UI 代码未在本地编译**（Windows 无 Xcode）：`JZUI/TransitionCompletion.swift`、`SearchHeader/SearchScreen/QueueSheet/DownloadsScreen` 等 UI 改动只过了静态闸，必须由 CI ui-targeted（或 IPA build）验证编译与用例；若 UI 首轮失败，先看是产品断言还是编译/时序（KB-0015）。
  2. **T13 立即开页**：`openPlayer()` 时 queue 尚未由 `starter.play` 设置，播放页可能短暂显示上一首/空态；需真机录屏确认亮带单次 0.30s 内开页且标题/加载/失败态正常。
  3. **T17 转场聚焦**：若 `viewDidAppear` 的 `transitionCoordinator` 在 NavigationStack push 下不回调，将走 0.45s 兜底；`SearchFocusUITests.testReentryClearsPreviousQueryAndAutoFocusesKeyboard` 必须绿；真机录屏确认键盘在转场结束后弹出。
  4. **T18/T19 重试**：offline/decodeFailed 也会重试 1 次；403/429/cancelled 严格不重试（单测钉住）；`SearchRescue` 依赖任务取消响应 deadline（生产 URLSession 可取消，fake 已验证）；真机《花海》与“加载更多”未验。
  5. **T21 大歌单**：limit 提到 1000，但发现页详情总 deadline 仍 20s、缓存单文件上限 2MB；数百首以上歌单可能超时或缓存不落盘（只记诊断）；酷我详情仍 100；旧 `NeteaseDiscoverParser.parsePlaylistDetail` 与 `NeteasePlaylistDetailModel` 注释（“≤100 首”）未清理。
  6. **T22**：`StorageAuditSheet.swift` 无调用点但保留；如裁判要求清理需评估是否影响 G33/G36 锚点。
  7. **证据/裁判**：本轮尚无 `evidence/v3-M8-12/`、manifest、独立裁判；CHANGELOG 的 CI/真机栏为“待补”。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 读本 HANDOFF、`docs/dev/v3-M8-12-plan.md`，确认 `git status --short` 中只有本轮文件、`get_goal` 确认 goal active。
2. 用明确文件列表 `git add` 并提交 `fix/m811`，push，记录 commit SHA；触发 `ios-v3-verify-fast.yml`、`ios-v3-ui-targeted.yml`（scope 6 类 47 条）、`ios-v3-ipa.yml`（ref `fix/m811`）。
3. 等 CI 绿后取 IPA → 审计 16/16 → 全能签装真机复验 T13–T24 → 写 `evidence/v3-M8-12/`（含 manifest）+ 独立裁判 PASS → 更新 CHANGELOG/plan/HANDOFF → commit/push/发群/台账 done。

## 8 旧会话 goal 状态
- 旧会话 `session-648dda8c-336b-414f-8d88-438f8cc94283` 的 goal（原 `goal-4bcd248d-5821-4182-90dd-d89427bb6ac6`）已暂停；旧会话已停不再续跑。
- 本会话（`session-fedbe2df-3b49-48de-af00-2b18e9b98506`）goal：`goal-3fcdd333-7afa-46d3-8c58-3e9336ac6e2f`，状态 active；交接时按 §13 先 pause 再开新会话。

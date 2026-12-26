# v3-M8-12 证据（2026-12-26 · 12 项真机反馈 · 2.5.9 (12) r15 / `82913a46`）

> 状态：最终交付候选 = 2.5.9 (12) r15（应用代码提交 `82913a46`；首个产品提交 `3d5cdc0d`，含缓存键 v2 与知识库流程的提交 `82913a46`；之后 docs-only `35d0eb33` 补交 KB-0026 卡片、产品树 `ios-v3/` 无差异）。
> 需求：`docs/requirements/2026-12-26-最新包12项反馈.md`；计划/台账：`docs/dev/v3-M8-12-plan.md`；分支 `fix/m811`，基线 `dfdab2ef`。
> 最终包：`evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa`（6,797,131 B，SHA-256 `02906724b16babe115ffd6a58b5d4e2c9ec629cf58b3ec317efc85bdf4af1a37`，主二进制 `a196f5cc…` 22,565,496 B，来自 CI IPA #15 / run `51912965485`；本地 audit 16/16）。
> 上一候选 r14（`3d5cdc0d`，sha256 `19238faa…`，主二进制 `3dc523fb…`，CI IPA #14）：真机定向复验 T13–T24 全部通过，唯一缺口是 T21 升级后首次仍「已载入 10 首 / 共 20 首」（当日旧缓存 v1 复用）→ r15 修缓存键为 v2 并复验首次即 20/20；r14 保留为中间候选证据。

## 0 本轮目标 / 边界

- 目标（老板 2026-12-26 对 2.5.8 (11) r13 的 12 条反馈，T13–T24）：
  1. 下载页点行立即进播放页（亮带只显示一次）；
  2. 播放列表打开时当前歌曲居中；
  3. 删除下载页按歌手筛选按钮（搜索框替代）；
  4. 播放页去掉进度条下「正在加载」小字（只留播放键转圈）；
  5. 发现页点搜索框转场后聚焦（丝滑）；
  6. 《花海》偶发失败：补源兜底 + 自动重试（合并 alternates / 候选兜底验剩余 / 瞬态重试）；
  7. 歌手大全/歌手详情加载更多自动重试；
  8. 搜索 综合/歌名/歌手/专辑 四按钮重设计排版；
  9. BANNER 网易歌单歌曲显示不全（详情 tracks 只回 10 首）；
  10. 下载页删左侧导入按钮 + 三点菜单补全进度/存储自检；
  11. 下载页文件大小按最大适用单位换算（1500M→GB）；
  12. 下载页去掉保存位置展示（设置页保留）。
- 明确不做：旧线 `ios/`（只读）；下载状态机/存储格式/用户数据；身份/播放队列既有口径；不恢复已删下载页入口；**403/429/cancelled 永不重试**；设置页保存位置保留。

## 1 关键发现与修复历史

1. **T21 网易歌单详情只回 10 首**：修复前真机 BANNER 详情「已载入 10 首 / 共 20 首」（`repro/banner-playlist-1.png`）。根因：`NeteaseDiscoverAdapter.neteasePlaylistDetail` 走 v3 `playlist/detail` 只读 `tracks`（服务端默认 10 首），未按 `trackIds` 补 `api/song/detail`（歌单导入早已有该修复，commit `7091be65`，发现页另写一套 → 旧问题复发）。修复：抽出共享 `NeteasePlaylistRemote`（v6→v3 回退 + trackIds 200/批补歌 + `NeteasePlaylistParser.merge`），导入与发现共用；发现页详情 limit 提到 `ImportPolicies.maxSongs=1000`（酷我仍 100）；Demo 120/120 + UI 用例。
2. **T21 升级后首次仍 10/20（r14 真机新发现）**：r14 首次进 BANNER 详情仍「已载入 10 首 / 共 20 首」（`device/r14/08-t21-banner-playlist.png`），下拉刷新后变 20 首完整（`09-t21-after-refresh.png`、`10-t21-bottom.png`）→ 根因是当日旧版写下的 v1 详情缓存 `netease-playlist-<id>.json` 被复用（旧数据只有 10 首）。修复：`DiscoverCacheKey.neteasePlaylistDetail` 升 `netease-playlist-v2-<id>`（与歌单广场 v2 同口径），测试断言 v2 且旧键不复用，G36 R13 加锚点/红例，KB-0023 追加。r15 真机首次即 20 首（`device/r15/r15-01-t21-playlist.png`、`r15-02-t21-bottom.png`）。
3. **T18/T19 取流/发现缺兜底与瞬态重试**：`SearchRescue` 只遍历 `outcome.songs` 忽略 `SearchMerge` 的 `alternates`；`StreamEngine.resolveParallel` 只验前 3 条候选；`DiscoverAdapterRunner`/`SearchAdapterRunner`/`StreamAdapterSupport.send`/`StreamEngine.sniff` 单次请求无重试。修复：新增唯一共享 `RetryPolicies/RetryRunner`（只重试瞬态 408/5xx/offline/timeout/decodeFailed/URLSession 瞬态码，**403/429/cancelled 永不重试**，最多 1 次 + 200ms 退避），接入四类请求；`SearchRescue` 合并 songs+alternates 并受 deadline 约束；`StreamEngine` 前 3 条全败后兜底验剩余候选、补源候选改用总 deadline。
4. **T13 点行反馈两次**：真机复现点下载行亮带结束后 ~1.0–1.2s 才进播放页（`repro/dl-tap.mp4`），用户重复点击导致“反馈两次”。修复：`PlayerModel.play` 校验 tapped 后立即 `openPlayer()` 再 `await starter.play`（`playAll` 同）；r14 真机 600ms 截图播放页已打开（`device/r14/03-t13-600ms.png`），录屏仅一次亮带脉冲（`t13-contact.png`、`t13-analysis.txt`）。
5. **T17 搜索页卡顿**：`SearchScreen` 在 `.task` 里 `await Task.yield(); focused = true` 与 push 转场同帧抢帧。修复：新增 `JZUI/TransitionCompletion.swift`（UIKit `transitionCoordinator` 转场完成回调 + `.jzOnTransitionCompleted`），转场结束后聚焦，`navigationFocusFallbackSeconds = 0.45` 兜底。
6. **T20/T22/T23/T24/T15/T16**：搜索四段统一圆角容器 + 朱砂胶囊（保留 `search.scope.<raw>`）；下载页删歌手筛选入口/左侧导入/菜单存储自检与补全进度/保存位置行（设置页保留）；`ByteText.text` 最大适用单位（1MB=1.0 MB、1500MB=1.5 GB、25823MB=25 GB、0=0 B）；播放页只留失败行、删 `PlayerCopy.loadingSource`。G36 R11/R13 与 G33 同步；KB-0026 汇总口径。
7. **知识库流程（老板 2026-12-26 授权）**：`AGENTS.md` §0-C、`docs/knowledge/README.md` §0b–§0e、`KB-0007`、skill `private-music-dev-loop` §0-C、`HANDOFF-TEMPLATE` §5b 写入「触发条件 / 免更新清单 / 判断权 / 流程位置」：满足触发条件同轮写卡；纯文档/版本/CI 重跑、一次性环境故障、已有卡覆盖且无新口径、未验证猜测、失败回退无教训、流水账 → 不写卡但在 plan/HANDOFF 写「KB 无新增（原因）」；执行 Agent 可否定但在回复/plan 说明理由，不沉默跳过。

## 2 本地 / CI / 包

- 本地 `verify.sh --logic-only`：Core **1740 tests / 0 failures**（基线 1723→1740）、适配器 **31 / 0**（基线 14→31）+ 假绿自检；日志 `local/core-tests.log`、`local/adapter-tests.log`。缓存键 v2 修复后 Core 重跑 1740/0（记录于 plan；`local/core-tests.log` 为修复前版本，两版测试数相同）。
- 本地 `verify.sh --gates-only`：**33 闸 + 33 考 66/66** + pbxproj（140 对象 3 target）+ 旧线冻结；`local/local-gates-final.log` 记录了重跑 66/66（139.5s）；此前首次全量 66/66 为 355.1s（plan/CHANGELOG 记录）。最终代码判据以 CI #38 的 gates 66/66 为准。
- 知识库：`kb.py check` **26 张路径卡通过**（新增 KB-0023/0024/0025/0026，更新 KB-0005/0007）；日志 `local/kb-check.log`。
- 知识库流程（老板 2026-12-26 授权，见 §1.7）：`AGENTS.md` §0-C、`docs/knowledge/README.md` §0b–§0e、`KB-0007`、skill `private-music-dev-loop` §0-C、`HANDOFF-TEMPLATE` §5b。本轮触发判定：① 新根因（网易详情 tracks 截断/旧缓存 v1 复用；补源 alternates/前 3 候选/瞬态重试缺失）② 口径变更（T16/T20/T22/T23/T24）③ 结构约束（唯一 RetryRunner、缓存键 v2、G36 R13）→ 写 KB-0023/0024/0025/0026；KB-0005 追加删入口口径；KB-0007 追加流程条款。免更新判定：纯 CI/证据/版本/文档提交（`35d0eb33`/`3840db66`/`fdddbb8f` 无新知识）不写新卡。
- CI verify-fast：
  - **#38 / run `51930477016`（head `fdddbb8f`，docs/evidence 提交；`ios-v3` 产品/测试树与 `3840db66` 相同）success**：gates 33+33、logic 1740/0（基线 1740）、adapters 31/0；日志 `ci/verify-fast-final--*.txt`。`docs_evidence_commit = fdddbb8f`。
  - **#37 / run `51913512349`（head `35d0eb33`，docs-only，产品树 = `82913a46`）success**：gates 33+33、logic **1740/0**（基线 1740）、adapters **31/0**（基线 31）；日志 `ci/verify-fast-r15--*.txt`。
  - 历史 #36 / run `51912953769`（head `82913a46`）failure：仅 G37 红（`index.json` 引用的 KB-0026 卡片文件当时漏提交，纯文档遗漏）；已在 `35d0eb33` 补交，产品/测试代码未变，由 #37 全绿替代。
  - 历史 #35 / run `51910058539`（head `3d5cdc0d`，r14）success：gates 33+33、logic 1740/0、adapters 31/0；日志 `ci/verify-fast--*.txt`。
- CI IPA：**#15 / run `51912965485`（head `82913a46`）success** → r15 包（artifact `JZ-Music-v3-m0-ios-ipa` 6,734,906 B zip）；历史 #14 / run `51910068015`（head `3d5cdc0d`）success → r14 包；日志 `ci/ipa-r15--*.txt`、`ci/ipa--*.txt`。
- CI UI targeted：
  - **#35 / run `51921501732`（head `3840db66`，scope 6 类 47 条：Downloads/Discover/Player/SearchFocus/SystemSurface/Settings）**：最终 UI 证据（结果见 manifest `criteria[ci-ui-targeted-final]`；日志 `ci/ui-targeted-r15-rerun--*.txt`、`local/ui-test-rerun.log`）。
  - 历史 #34 / run `51912959324`（head `82913a46`，6 类 47 条）= **45 通过 / 2 失败**，两处均为**测试脚本自身**：① `DownloadsUITests.testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`：工具栏 SwiftUI Menu 直接 `tap()` 触发 XCUITest `kAXErrorCannotComplete`（ScrollToVisible）→ 改元素中心坐标点按；② `SettingsUITests.testPlaybackCacheClearNeedsConfirmAndZeroesUsage`：旧断言要求文案含 `MB`，空缓存现为 `已缓存 0 首 · 0 B` → 改单位正则。测试-only 修复提交 `3840db66`（仅 `ios-v3/UITests` 两文件；app 二进制与 `82913a46` 完全相同 → r15 包仍为最终包）。日志 `ci/ui-targeted-r15--*.txt`、`ipa/v3-uitest.log`。
  - 历史 #33 / run `51910063375`（head `3d5cdc0d`）被同分支并发组新派发自动取消（未完成；不作为证据）。
- 包与审计：r15 `ipa/JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa`（6,797,131 B，sha256 `02906724…`，主二进制 `a196f5cc…` 22,565,496 B，audit 16/16：`ipa/ipa-audit-r15-local.json`）、r14（6,796,879 B，sha256 `19238faa…`，主二进制 `3dc523fb…`，audit 16/16：`ipa/ipa-audit-r14-local.json`）；r15 二进制 ≠ r14 ≠ 上一版 r13 `39acc759…`。
- 版本单一源：`ios-v3/App/Version.xcconfig` = `2.5.9 (12)`（r14/r15 包内 App/Widget 版本一致，audit）。

## 3 真机

- 设备：iPhone15,4（iPhone 15）/ iOS 27.2.1，UDID `00008120-0014286E36C2601E`，USB 在线；手机与电脑同一 Wi-Fi；全能签 `http://192.168.2.246:8080`（注：r15 安装前需在设备「全能签→设置→无线传输」重新打开开关，安装后保持开启）。
- r14 安装（14:53，全能签 `Installation succeed`，`device/install.log`）→ 定向复验 T13–T24 见 `device/r14/README.md`（含 T21 旧缓存问题首次发现）。
- r15 安装（15:18，`Installation succeed`，`device/r15/install.log`）→ T21 首次进 BANNER 网易歌单即 20 首完整（`device/r15/r15-01-t21-playlist.png`、`r15-02-t21-bottom.png`）；app 代码相对 r14 仅 `DiscoverCache` 缓存键与注释变化，其余 UI 复验证据复用 r14。
- 证据诚实口径：录屏（phone_driver RTP→mp4）一律 2.00s（时间戳压缩）只用于视觉序列，不能计秒；**计时证据为墙钟截图**（T13 点行后 600ms 截图播放页已打开）与 UI 测试。未穷举项登记在 manifest `residuals`（T18 真机走搜索入口；大歌单 20s/2MB 限制；旧 v1 缓存文件残留不读）。

## 4 任务对照（T13–T24）

| 任务 | 实现要点 | 自动/CI 证据 | 真机 |
|---|---|---|---|
| T13 | `PlayerModel.play/playAll` 先 `openPlayer()` 再 await starter | G36 R13 锚点+红例；UI `testTappingCompletedRowAutoOpensPlayer` | r14：600ms 截图播放页已开（`03-t13-600ms.png`），亮带单脉冲（`t13-contact.png`） |
| T14 | `QueueSheet` `ScrollViewReader` + 转场结束后 `scrollTo(currentIndex, anchor: .center)` | G36 R13 | r14：第 25 首《如愿》队列居中（`07-t14-queue.png`） |
| T15 | 删 `DownloadArtistPickerSheet` + 头/屏/模型入口；搜索框筛选 | G36 R11/R13 禁旧标识；UI `testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent` | r14：无歌手筛选按钮；搜「周杰伦」命中（`26-t15-search-jay.png`） |
| T16 | `ProgressPane` 只留 failed 行；删 `PlayerCopy.loadingSource` | G36 R13 forbid | r14：650ms 截图只播放键菊花、无加载小字（`17-t16-player-opening.png`） |
| T17 | `JZUI/TransitionCompletion` + `SearchScreen` 转场后聚焦 + 0.45s 兜底 | G36 R13；UI SearchFocus | r14：搜索页已开 + 键盘自动聚焦（`11-t17-t20-search.png`） |
| T18 | 唯一 `RetryRunner`（瞬态 1 次；403/429 不重试）；`SearchRescue` 合并 alternates；候选前 3 全败后验剩余；补源总 deadline | `RetryPoliciesTests`/`SearchRescueTests`/`StreamEngineTests`/`RetryAdaptersTests`；G36 R13；CI 1740/31 | r14：搜《花海》→ 起播 0:05（`16/18-*.png`） |
| T19 | `DiscoverAdapterRunner` 走 RetryRunner（总 20s/单次 10s） | 同上（503 重试一次、429 不重试） | r14：周杰伦歌手页「显示更多」加载后续歌（`19/20/22-*.png`） |
| T20 | `SearchHeader` 统一圆角容器 4 段等宽 + 朱砂胶囊 + 44pt + `search.scope.<raw>` | G36 R13 锚点+红例；UI SearchFocus/SystemSurface | r14：`11-t17-t20-search.png` |
| T21 | `NeteasePlaylistRemote` 共用（v6→v3+trackIds 补歌）；limit 1000；Demo 120/120；详情缓存键 v2 | Core/适配器/UI `testBannerPlaylistDetailLoadsAllSongs`；G36 R13；CI 1740/31 | r14 首次 10/20（旧缓存）→ 刷新 20/20；**r15 首次 20/20**（`device/r15/*`） |
| T22 | 删 toolbar `downloads.importEntry`、菜单 storageAudit/completion | G36 R11；UI `testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent` | r14：菜单仅「导入本地音乐」（`23-t22-more-menu.png`） |
| T23 | `ByteText.text` 最大适用单位（1024 进制） | Core `DownloadReducerTests`/`SleepCopyTests`；UI Settings/Downloads 断言；G36 R13 | r14：下载页「25 GB」（`01-downloads.png`） |
| T24 | 下载页删保存位置/路径行；设置页与下载面板保留 | G36 R11；G33 更新+考试 | r14：下载页无、设置页有（`29-settings-storage.png`） |

## 5 独立裁判

- 第五轮独立裁判（2026-12-26T18:15:00+08:00）：**PASS（0 MUST_FIX）**；最终判决 `judge/verdict.json`、报告 `judge/judge-m8-12.md`（含五轮历史 `judge/verdict-round1..5.json` 与 `judge-m8-12-round1..5.md`）。
- 五轮过程：R1 FAIL（manifest README 指纹过期）→ R2 FAIL（HANDOFF 未终态、manifest files 重复）→ R3 FAIL（HANDOFF §4/§5 旧 HEAD/未提交）→ R4 FAIL（judge_history 缺轮次、§7 旧轮次、residuals 耗时口径）→ R5 PASS（0 MUST_FIX）。五轮均为 docs/evidence 自洽问题，产品/测试/CI/真机事实未变；judge_history 由 `scripts/build_manifest.py` 动态读取 `judge/verdict-round*.json` 生成。
- 最终交付：产品代码 `82913a46`（冻结）、测试-only `3840db66`、evidence 基线 `fdddbb8f`、最终包 r15（`evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-82913a4-r15-ios-unsigned.ipa`，6,797,131 B，sha256 `02906724…`，audit 16/16，已装真机并复验 T21）。

## 6 未验 / 风险（不留空白，如实登记）

- T18 真机仅走搜索入口（同一 SearchRescue/StreamEngine 链路），未单独重走「歌手大全→周杰伦→花海」点击路径。
- 网易歌单 >100 首/1000 首：发现页详情仍受 20s 总 deadline 与 2MB 缓存文件上限，未改策略；>1000 仍截断并显示 loadedNote。
- 旧 v1 缓存文件留在设备磁盘（不再读取）。
- r14 的 UI targeted #33 被并发组取消；#34（head `82913a46`）47 条 = 45/2，两处为测试脚本自身问题，已由 test-only `3840db66` 修复；最终 UI 证据 = #35（head `3840db66`，47/0，TEST SUCCEEDED）。
- T17「丝滑」以代码（等转场完成再聚焦）+ 截图/录屏视觉序列 + SearchFocus UI 用例佐证，未做帧级卡顿量化。
- 知识库流程条款属文档/闸（G37 结构校验），未加“是否写新卡”的自动判定（由执行 Agent 判断 + 裁判核对）。

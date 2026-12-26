# HANDOFF · 2.5.9 (12) · M8-12（2026-12-26 15:05，r14 真机复验 + 缓存键 v2 修复待 r15）

## 0 一句话状态
> 2026-12-26 18:05 收尾更新：T13–T24 全部完成；CI verify-fast #38（head fdddbb8f）绿、UI #35（head 3840db66）47/0 绿、IPA #15 r15 绿；r14/r15 真机复验完成；独立裁判第一轮 FAIL（仅 manifest README 指纹过期）→ 修复并重生成 manifest → 第二轮复核中。最终交付包 = r15。

本轮目标：修复老板 2026-12-26 对 2.5.8 (11) r13 的 12 项真机反馈（T13–T24）。完成度：**T13–T24 全部落码、本地全绿（Core 1740/0、适配器 31/0、33 闸 + 33 考 66/66、KB 25→26 张）、已提交 `3d5cdc0d` 并推送 `fix/m811`；CI verify-fast #35 成功、IPA #14 成功（r14 包 2.5.9 (12)）；r14 已装真机并定向复验 T13–T24（全部通过），但 T21 复验发现升级后首次仍显示「已载入 10 首 / 共 20 首」——根因是当日旧缓存 v1 被复用（下拉刷新后 20/20 完整）；已把详情缓存键升 v2（`netease-playlist-v2-`）+ 测试/G36 闸/KB 更新，Core 重跑通过，待提交 → CI（verify-fast / UI targeted / IPA r15）→ 真机复验 T21 → 证据/manifest/裁判/发群/台账 done**。手机 USB 在线（iPhone15,4 / iOS 27.2.1，装 2.5.9 (12) r14）。本会话 goal `goal-3fcdd333-7afa-46d3-8c58-3e9336ac6e2f` active。**15:24 UI targeted #34（run 51912959324，head 82913a46，6 类 47 条）= 45 通过 / 2 测试脚本失败**（DownloadsUITests.testMoreMenuImport… 工具栏 Menu 直接 tap 触发 kAXErrorCannotComplete → 改坐标点按；SettingsUITests.testPlaybackCacheClear… 旧断言要求含 MB，空缓存现为 0 B → 改单位正则）；测试-only 提交 `3840db66`（产品/二进制不变）并已推送，重跑 UI targeted #35（run `51921501732`，head `3840db66`，6 类 47 条）**已成功：47 tests / 0 failures / TEST SUCCEEDED**；r15 IPA 仍为最终包（app 二进制与 3840db66 相同）。

## 1 本轮目标与非目标
- 12 条反馈见 `docs/requirements/2026-12-26-最新包12项反馈.md` / `docs/dev/v3-M8-12-plan.md`（T13–T24）。
- 明确不做：旧线 `ios/`；下载状态机/存储格式/用户数据；身份/播放队列既有口径；删掉的下载页入口不得恢复；403/429/cancelled 永不重试；设置页保存位置保留。

## 2 任务台账（逐项，不得省略）
- [已实现已验证] T13 点行立即进播放页 — `PlayerModel.swift`（`openPlayer()` 先于 `await starter.play`；`playAll` 同）；真机 r14：点下载行后 **600ms 截图播放页已打开**（`evidence/v3-M8-12/device/r14/03-t13-600ms.png`），录屏亮带单次脉冲（`t13-dl-tap.mp4`、`t13-contact.png`）；UI `DownloadsUITests.testTappingCompletedRowAutoOpensPlayer`。
- [已实现已验证] T14 播放列表当前曲居中 — `QueueSheet.swift`（`ScrollViewReader` + `.jzOnTransitionCompleted` + `scrollTo(index, anchor: .center)`）；真机 r14：下载队列第 25 首《如愿》打开队列即居中显示「正在播放」（`07-t14-queue.png`）。
- [已实现已验证] T15 删下载页歌手筛选按钮 — 删 `DownloadArtistPickerSheet.swift`；`DownloadHeader/DownloadsScreen/DownloadModel` 去入口；真机 r14：下载页无歌手筛选按钮（`01-downloads.png`），搜索框输入「周杰伦」筛出《烟花易冷》《蓝色风暴》（`26-t15-search-jay.png`）；UI `testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent`。
- [已实现已验证] T16 去掉播放页进度条下加载小字 — `ProgressPane.swift` 只留 failed 行、`PlayerStyle.swift` 删 `PlayerCopy.loadingSource`；真机 r14：切非缓存《花海》650ms 截图只有播放键菊花，无“正在加载”文字（`17-t16-player-opening.png`）。
- [已实现已验证] T17 发现页点搜索框转场后聚焦 — `JZUI/TransitionCompletion.swift` + `SearchScreen.swift`（等转场回调 + `navigationFocusFallbackSeconds=0.45` 兜底）+ `VisualPolicies.swift`；真机 r14：点搜索框 1.6s 后搜索页已打开、键盘自动弹出并聚焦（`11-t17-t20-search.png`，`t17-search-open.mp4` 仅作视觉序列，RTP 录制时长压缩不作计时）。
- [已实现已验证] T18 花海兜底 + 自动重试 — 唯一共享 `RetryPolicies/RetryRunner`（瞬态最多 1 次 + 200ms 退避；403/429/cancelled 永不重试），`SearchRescue` 合并 songs+alternates + deadline，`StreamEngine` sniff 重试 + 前 3 全败兜底验剩余 + 补源候选总 deadline，Discover/Search/Stream 三类适配器接入；测试 `RetryPoliciesTests`/`SearchRescueTests`/`StreamEngineTests`(+5)/`RetryAdaptersTests`(11)；真机 r14：搜索「花海」→ 点 QQ 周杰伦 → 正常播放（0:05，MP3 321kbps，`16-search-results-hai.png`、`18-t18-huahai-playing.png`）。注：真机经搜索入口验证，歌手大全入口同样走同一 SearchRescue 链。
- [已实现已验证] T19 歌手大全加载更多自动重试 — `DiscoverAdapterRunner.fetch` 走 `RetryRunner`（总 20s / 单次 10s）；真机 r14：周杰伦歌手页（1705 首）滚到底显示「已显示 20 / 1705」+「显示更多」（`20-t19-artist-more.png`），点后加载到后续歌曲（反方向的钟等），无「服务器暂时没响应」（`22-t19-more-after2.png`）。
- [已实现已验证] T20 搜索四分类重设计 — `SearchHeader.swift` 统一圆角容器 4 段等宽 + 朱砂选中胶囊 + onAccent + 44pt + 保留 `search.scope.<raw>`；真机 r14 截图 `11-t17-t20-search.png`（综合/歌名/歌手/专辑）。
- [已实现已验证] T21 BANNER 网易歌单全量 — `NeteasePlaylistRemote.swift`（v6→v3 + trackIds 200/批 song/detail），导入/发现共用；`NeteasePlaylistParser` 加 `playCount`；`DiscoverLimits.neteasePlaylistDetailSongs = ImportPolicies.maxSongs`（1000，酷我仍 100）；`DemoDiscoverS2` 120/120；UI `testBannerPlaylistDetailLoadsAllSongs`；**r14 真机复验**：首次仍「已载入 10 首 / 共 20 首」（`08-t21-banner-playlist.png`）→ 下拉刷新后 meta 20 首、无已载入说明、滚到底 20 首完整（`09-t21-after-refresh.png`、`10-t21-bottom.png`）→ 根因 = 当日旧缓存 `netease-playlist-<id>.json`（v1，旧版 10 首）被复用；**修复（未提交）**：`DiscoverCache.swift` 详情键改 `netease-playlist-v2-<id>` + `DiscoverCacheTests`/`DiscoverRepositoryTests` 断言 v2 且旧键不复用 + G36 R13 锚点/红例 + KB-0023 追加。Core 重跑通过（1740/0）。
- [已实现已验证] T22 下载页删左侧导入按钮 + 菜单存储自检/补全进度 — `DownloadsScreen.swift`；真机 r14：左上只剩三点菜单，菜单仅「导入本地音乐」（`23-t22-more-menu.png`）。
- [已实现已验证] T23 体积最大适用单位 — `ByteText.text`（1MB=1.0 MB、1500MB=1.5 GB、25823MB=25 GB、0=0 B）；真机 r14 下载页头「680 首 · 45 小时 31 分 · 25 GB」（`01-downloads.png`）；单测 `DownloadReducerTests`/`SleepCopyTests`/`SettingsUITests` 同步。
- [已实现已验证] T24 下载页去掉保存位置展示（设置页保留） — `DownloadHeader.swift` 删 locationRow、`DownloadsScreen.swift` 删保存位置 sheet；真机 r14：下载页无保存位置/路径（`01-downloads.png`），设置页仍显示「保存位置 JZ 音乐 › Download/Music」（`29-settings-storage.png`）。
- [完成] T1–T12 历史轮次（v3-M8-11）已交付 r13。

## 3 未完成 / 阻塞 / 半成品（新会话先做）
1. **提交缓存键 v2 修复 + 文档更新**（当前工作区未提交：`DiscoverCache.swift`、`DiscoverCacheTests.swift`、`DiscoverRepositoryTests.swift`、`NeteasePlaylistDetailModel.swift` 注释、`g36_m8_10_contracts.py`、`g36_m8_10_contracts_test.py`、`KB-0023`、plan/HANDOFF/CHANGELOG 待更新；Core 已重跑 1740/0；G36 闸+考试通过）。明确路径 `git add`（禁止 `git add -A`）→ commit → push `fix/m811`。
2. **触发 CI**：verify-fast、ui-targeted（scope 6 类 47 条：`DownloadsUITests DiscoverUITests PlayerUITests SearchFocusUITests SystemSurfaceUITests SettingsUITests`）、ipa；ref=`fix/m811`。旧 UI run `51910063375`（head 3d5cdc0d）在跑可作参考；新 run 以新 SHA 为准（参考 `evidence/v3-M8-12/scripts/fetch_ci.py` 改 run id 后拉取）。
3. **r15 真机复验 T21**：安装新 IPA（`tools/dev/qn_sign.py pipeline`），进 BANNER 网易歌单详情确认**首次**即 20 首（不再“已载入 10 首 / 共 20 首”，无需手动下拉刷新），截图入 `evidence/v3-M8-12/device/r15/`；再把 `evidence/v3-M8-12/device/r14/`（本轮已拍好的 T13–T24 截图/录屏/contact sheet）整理齐。
4. **交付收尾**：写 `evidence/v3-M8-12/README.md` + manifest（结构参考 `evidence/v3-M8-11/manifest.json`；记录 r14 与 r15 包、sha256、audit 16/16、CI run、r14 真机证据 + r15 T21 复验、KB-0023/0024/0025/0026 + KB-0005/0007 更新）；用独立 subagent 按 `tools/dev/judge-v3.md` 裁判（必须 PASS / 0 MUST_FIX）；更新 `CHANGELOG.md` v2.5.9/12 的 CI/包/真机数字、`v3-M8-12-plan.md` 状态行、HANDOFF 终态；commit docs/evidence + manifest（docs_evidence_commit）；发最终包到 IPA 群（`tools/notify/lark.py`）并更新 DSH 台账 `handoff_tasks` T13–T24 全部 done。

## 4 当前分支 / worktree / 版本
- 分支 `fix/m811`；HEAD `3d5cdc0d`（已 push，CI verify-fast #35 / IPA #14 绿）；工作区有一组未提交的缓存键 v2 修复 + 文档改动（见 §3.1）。
- 版本：`2.5.9 / 12`（已提交）；r14 IPA：`evidence/v3-M8-12/ipa/JZ-Music-v2.5.9-3d5cdc0-r14-ios-unsigned.ipa`（6,796,879 B，sha256 `19238faa65d8904cfcf9799689cd8b7c67060cfa395473d42f88da995ae7bcae`；主二进制 `3dc523fbf5591ee54c0667c2c08a55b4cf70e5ff4718659e32123a75c736410b`，22,565,496 B；本地 audit 16/16；CI IPA #14 run `51910068015` success，artifact `17897199376`）。r15 待出。
- 手机：USB 在线 iPhone15,4 / iOS 27.2.1（UDID `00008120-0014286E36C2601E`），装 2.5.9 (12) r14；全能签 base 自动发现 `http://192.168.2.246:8080`。

## 5 已验证据 / 判据
- 本地（2026-12-26 14:25–14:35）：`verify.sh --logic-only` → Core **1740/0**（基线 1740）、适配器 **31/0**（基线 31）+ 假绿自检；`verify.sh --gates-only` → **33 闸 + 33 考 66/66**（355.1s）+ pbxproj + 旧线冻结；`kb.py check` → 26 张通过。缓存键 v2 修复后：Core 重跑 1740/0（`build/m812-core-after-cache.log`）；G36 闸 + 考试通过。
- CI：verify-fast #35（run `51910058539`，head 3d5cdc0d）success（gates 33+33、logic 1740/0、adapters 31/0；日志在 `evidence/v3-M8-12/ci/verify-fast--*.txt`）；IPA #14（run `51910068015`，head 3d5cdc0d）success（r14）；UI targeted #33（run `51910063375`，head 3d5cdc0d，scope 6 类 47 条）截至 15:05 仍在跑；r15 的 CI 待跑。
- 真机（r14，2026-12-26 14:53 安装，全能签 `Installation succeed`，`evidence/v3-M8-12/device/install.log`）：T13–T24 定向复验见 §2；截图/录屏在 `.tmp-m812/after/`（待整理进 `evidence/v3-M8-12/device/r14/`）——`01-downloads`、`02/03-t13`、`07-t14-queue`、`08/09/10-t21`、`11-t17-t20-search`、`16-search-results-hai`、`17-t16-player-opening`、`18-t18-huahai-playing`、`19/20/21/22-t19-artist*`、`23-t22-more-menu`、`24b/26-t15-search-*`、`27/28/29-settings-*`；修复前复现证据在 `evidence/v3-M8-12/repro/`（来自 `.tmp-m812/`）。
- 独立裁判：未做。
- 注意：`phone_driver` 录屏 mp4 均被转成 2.00s（RTP 时间戳压缩），**不能用于计秒**；计时证据用墙钟截图（600ms 截图）与 UI 测试。

## 5b 本轮 KB（知识库本体）
- 开工前已查：`kb.py search 网易歌单/重试/搜索框/花海/兜底` 及 CHANGELOG/SESSION-LESSONS/git log（详见各卡「取证」）。
- 本轮新增/更新（均已入库，`kb.py check` 26 张通过）：**KB-0023**（网易歌单详情 trackIds 补歌/共享 NeteasePlaylistRemote + 追加「升级后旧日缓存 v1 复用 → 缓存键 v2」）、**KB-0024**（SearchRescue alternates + 候选兜底验剩余 + 唯一 RetryRunner，403/429 不重试）、**KB-0025**（点行立即开页 + 搜索转场后聚焦 + 队列居中）、**KB-0026**（M8-12 口径变更集：T16/T20/T22/T23/T24）、**KB-0005** 追加口径（下载页删歌手筛选入口，搜索框替代）、**KB-0007** 追加「触发条件/免更新清单/判断权/流程位置」；流程同步写入 `AGENTS.md` §0-C、`docs/knowledge/README.md` §0b–§0e、skill `private-music-dev-loop` §0-C、`docs/dev/HANDOFF-TEMPLATE.md` §5b（老板 2026-12-26 授权执行 Agent 自行判断触发与否，可否定但须说明理由，不沉默跳过）。

## 6 允许改 / 未动文件 / 风险
- 允许改：§3.1 列出的缓存键修复与文档；`evidence/v3-M8-12/**`；`CHANGELOG.md`、`docs/dev/v3-M8-12-plan.md`、`docs/dev/HANDOFF.md`。
- 未动：旧线 `ios/`；下载状态机/存储格式/用户数据；证书签名/DSH 配置；`StorageAuditSheet.swift` 保留（无调用点）；`NeteaseDiscoverParser.parsePlaylistDetail` 旧解析保留（不再用于发现页详情，测试仍引用）。
- 风险与未知（每条给建议）：
  1. UI targeted #33（head 3d5cdc0d）尚未出结果：若失败先看是编译、测试时序（KB-0015）还是产品回归（重点 `DownloadsUITests` 新用例、`DiscoverUITests.testBannerPlaylistDetailLoadsAllSongs`、`SearchFocusUITests`）；r15 的 UI run 以新 SHA 为准。
  2. T21 缓存键 v2 修复后旧 v1 文件仍留在磁盘（不再被读）；大歌单（数百/1000 首）仍受 20s 总 deadline 与 2MB 缓存文件上限约束（未改策略）。
  3. 真机 T18 走的是搜索入口（可见 16/18 截图），未单独重走「歌手大全→周杰伦→花海」点击路径；同一 SearchRescue/StreamEngine 链路由单测覆盖（`SearchRescueTests`/`StreamEngineTests`）。
  4. `phone_driver` 录屏时长压缩，仅作视觉序列证据；不要用它声称毫秒级时序。
  5. 证包/裁判/发群/台账尚未完成，不能提前声称交付。

## 7 新会话第一件事（≤3 条，可直接执行）
1. 读本 HANDOFF 与 `docs/dev/v3-M8-12-plan.md`；`git status --short` 核对 §3.1 未提交文件；`get_goal` 确认 goal active。
2. `git add` 明确文件 → commit → push；触发 verify-fast / ui-targeted（6 类 47 条）/ ipa（ref `fix/m811`），用 `evidence/v3-M8-12/scripts/fetch_ci.py`（更新 run id）拉日志/产物。
3. r15 IPA 审计 16/16 → 全能签装真机 → 进 BANNER 网易歌单详情确认首次即 20 首（截图存 `device/r15/`）→ 整理 `device/r14/` + 写 README/manifest → 独立裁判 PASS → 更新 CHANGELOG/plan/HANDOFF → commit docs/evidence → 发群 → `handoff_tasks` T13–T24 全 done。

## 8 旧会话 goal 状态
- 旧会话 `session-648dda8c-336b-414f-8d88-438f8cc94283` 的 goal 已暂停；旧会话已停不再续跑。
- 本会话（`session-fedbe2df-3b49-48de-af00-2b18e9b98506`）goal：`goal-3fcdd333-7afa-46d3-8c58-3e9336ac6e2f`，状态 active；交接时按 §13 先 pause 再开新会话。

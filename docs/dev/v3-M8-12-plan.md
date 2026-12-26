# v3-M8-12 计划（2026-12-26，最新包 12 项反馈修复）

> 基线：`fix/m811` @ `dfdab2ef`（2.5.8 (11) r13 交付完毕；手机已装 r13）。
> 来源：老板 2026-12-26 对 2.5.8 (11) 的 12 条反馈（`docs/requirements/2026-12-26-最新包12项反馈.md`）。
> 任务台账唯一真源：本文件 §2（与 HANDOFF / DSH 台账同步）。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 本轮差异/复用 |
|---|---|---|---|
| T13 点下载行反馈两次才进播放页 | v3 播放页入口 `PlayerModel.play` 先 await `starter.play` 再 openPlayer；旧线 `NowPlayingView` 点行即开 | 同类变体（交互延迟） | 立即 `openPlayer()` 再 await 起播；亮带仍按 `TapFlashTimeline` 单次 0.30s（KB-0001/0006） |
| T14 播放列表当前曲居中 | M8-6 队列弹层重做时只开弹层不定位 | 新问题（缺定位） | 复用 `ScrollViewReader` + `jzOnTransitionCompleted`（转场后滚到 center） |
| T15 删下载歌手筛选入口 | M8-10 T12 新增 `DownloadArtistPickerSheet`（KB-0005 预归一化索引）；本轮老板明确搜索框可替代 | 需求变更（入口删除） | 删除入口与弹层文件；搜索框继续按歌名/歌手/专辑筛选；Core 的 artistFilterIndex 保留为无害查询能力 |
| T16 播放页加载小字 | M8-11 前 `ProgressPane` 在 resolving/loading 显示“正在加载音源…” | 需求变更（只留转圈） | 删除 resolvingRow/loadingSource；失败状态行仍保留 |
| T17 发现页点搜索框卡顿 | M8-10 T14 自动聚焦（`await Task.yield(); focused = true`）；KB-0003（点外收键盘第一下可能只收键盘） | 同类变体（转场与聚焦抢帧） | 新增 `JZUI/TransitionCompletion`（UIKit transitionCoordinator），转场结束后聚焦 + 0.45s 兜底 |
| T18 花海偶发失败/兜底与重试 | 旧线 `NeteaseDiscover.swift` / `PlaylistImport.swift` trackIds 补歌；KB-0008 一套引擎；KB-0013 网易分页 | 同类变体（取流/补源缺口） | 共享 `RetryPolicies/RetryRunner` 只重试瞬态（禁 403/429/cancelled）；SearchRescue 合并 alternates；候选先验前 3 再兜底验剩余；复用身份引擎/时长闸 |
| T19 歌手大全加载更多无响应 | `DiscoverAdapterRunner.fetch` 单次请求无重试；`JZ_DISCOVER_FAIL` 离线夹具 | 新问题（缺瞬态重试） | 同一共享 RetryRunner 接入 discover runner；首尝试 10s、总 20s 内重试 1 次 |
| T20 搜索四按钮重设计 | `SearchHeader.scopePills` 4 个独立描边胶囊（M8-10）；标识 `search.scope.<raw>` 不可丢（历史 UI 用例） | 体验优化 | 统一圆角容器 + 4 段等宽 + 朱砂选中段 + 44pt 命中；保留每段标识/选中 trait |
| T21 BANNER 网易歌单只载入 10/20 首 | 旧线 `PlaylistImport.swift` trackIds 补歌（`7091be65`）；`NeteasePlaylistParser` 已有 parseDetail/parseSongDetail/merge；KB-0013 分页 | 旧问题复发（详情接口 tracks 截断） | 抽共享 `NeteasePlaylistRemote`（v6→v3 回退 + trackIds 200/批 song/detail），发现页网易详情复用它；limit 提到 `ImportPolicies.maxSongs=1000`；酷我详情仍 100 |
| T22 删左侧导入按钮 + 菜单补全进度/存储自检 | M8-10 下载页菜单（导入/存储自检/补全进度/写回）；G-3 空态导入 CTA 保留 | 需求变更（入口删除） | toolbar 删 `downloads.importEntry`；菜单只留 `downloads.import` / 选中时 `downloads.writebackSelected`；导入/补全后端不动 |
| T23 文件大小单位换算 | `ByteText.megabytes` 固定 MB（含 25823 MB） | 体验优化 | `ByteText.text` 1024 进制最大适用单位（B/KB/MB/GB/TB）；1MB→1.0 MB、1500MB→1.5 GB、25823MB→25 GB |
| T24 下载页去掉保存位置 | `DownloadHeader.locationRow` + `downloads.saveLocation`/`downloads.path`；设置页与 DownloadPanel 保留 | 需求变更（显示位置收窄） | 只删下载页展示；`DownloadSaveLocationSheet`/`DownloadBreadcrumb` 仍由设置页与下载面板使用 |

## 1 允许改 / 不许动 / 影响面

- 允许改：`JZCore/Policies/{DownloadPolicies,VisualPolicies,SleepCopy,RetryPolicies(新),Time}.swift`、`JZCore/DownloadQueries.swift`、`JZDomain/Stream/{SearchRescue,StreamEngine}.swift`、`JZDomain/Discover/*`（网易详情 limit）、`JZDomain/PlaylistImport/Parsing/NeteasePlaylistParser.swift`；`JZNetwork/{Discover/DiscoverAdapters,Discover/NeteaseDiscoverAdapter,Search/SearchAdapters,Stream/StreamAdapterSupport,PlaylistImport/NeteasePlaylistImportAdapter,NeteasePlaylistRemote(新)}.swift`；`JZMusicUI` 的 Download/Player/Search/Settings（仅本轮点位）与 `JZUI/TransitionCompletion(新)`；`App/DemoDiscoverS2.swift`；`ios-v3/UITests/*`；`tools/gates/g33*`、`g36*`；`tools/dev/run_adapter_tests.sh`、`test_baseline.txt`；`App/Version.xcconfig`；`CHANGELOG.md`、`docs/**`、`evidence/**`。
- 不许动：旧线 `ios/`；下载状态机/存储格式/用户数据；身份/播放队列既有口径（T18/T19 共享重试引擎除外）；证书/签名；DSH 配置；既有未跟踪文件（禁止 `git add -A`）；不恢复已删入口。
- 影响面：T18/T19 共享重试/补源影响所有搜索/取流/发现请求（必须跑全量 Core + 适配器 + 相关 UI）；T21 影响 BANNER 网易歌单详情与缓存体积；T13/T14/T16/T17/T20/T22/T24 影响播放页/下载页/搜索页；`TransitionCompletion` 只新增不被其它页面复用前不影响全局。

## 2 任务台账

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T13 | 下载页点行立即进播放页（单次点击反馈） | 已实现已验证 | PlayerModel.swift | G36 R13 + DownloadsUITests + 真机录屏 | 开页时播放态/失败态/重复弹页 |
| T14 | 播放列表打开时当前曲居中 | 已实现已验证 | QueueSheet.swift | G36 R13 + UI/真机长队列 | 转场回调时机/LazyVStack scrollTo |
| T15 | 删除下载页按歌手筛选入口 | 已实现已验证 | DownloadHeader/DownloadsScreen/DownloadModel/删 DownloadArtistPickerSheet | G36 R11 + DownloadsUITests | G36/G33/UI 旧标识 |
| T16 | 播放页去掉进度条下加载小字 | 已实现已验证 | ProgressPane.swift / PlayerStyle.swift | G36 R13 | 失败状态行保留 |
| T17 | 发现页点搜索框转场后聚焦（丝滑） | 已实现已验证 | JZUI/TransitionCompletion.swift / SearchScreen.swift / VisualPolicies.swift | G36 R13 + SearchFocusUITests + 真机录屏 | transitionCoordinator 不回调→0.45s 兜底 |
| T18 | 歌手大全《花海》兜底源+自动重试 | 已实现已验证 | RetryPolicies/RetryRunner、SearchRescue、StreamEngine、SearchAdapterRunner/StreamAdapterSupport | Core/适配器测试 + 真机花海 | 严禁重试 403/429/cancelled；不写搜索历史 |
| T19 | 歌手大全加载剩余歌曲自动重试 | 已实现已验证 | DiscoverAdapterRunner.fetch、TimeBudget | 适配器测试 + DiscoverUITests | 离线夹具失败次数变 2、等待变长 |
| T20 | 搜索分类四按钮重设计排版 | 已实现已验证 | SearchHeader.swift | G36 R13 + UI 浅/深色/AX | 保留 search.scope.<raw> |
| T21 | BANNER 网易歌单完整载入 | 已实现已验证（r14 暴露旧缓存 v1 → 缓存键 v2；r15 首次即 20 首完整） | NeteasePlaylistRemote/Parser/Adapter、NeteaseDiscoverAdapter、DiscoverRepository、DemoDiscoverS2、DiscoverUITests | Core/适配器/UI + 真机 BANNER | >100 首首次加载耗时/缓存；酷我仍 100 |
| T22 | 下载页删左侧导入按钮与菜单补全进度/存储自检 | 已实现已验证 | DownloadsScreen.swift | G36 R11 + DownloadsUITests | 保留导入/写回后端与空态 CTA |
| T23 | 下载页体积按最大适用单位换算 | 已实现已验证 | DownloadPolicies/DownloadQueries/调用点/DownloadReducerTests | Core 测试 + G36 R13 + UI | 其它测试断言旧 MB 文案 |
| T24 | 下载页去掉保存位置展示（设置页保留） | 已实现已验证 | DownloadHeader/DownloadsScreen、G33 | G36 R11 + G33 + UI | 设置页保存位置保留 |

## 3 验收判据（用户可观察）

1. T13：下载页点已完成行——亮带只出现一次，0.30s 亮带结束前播放页已打开；不再需要点两次。
2. T14：播放页点播放列表——当前播放歌曲在列表垂直居中（长队列/中间曲目）。
3. T15：下载页没有按歌手筛选按钮；搜索框输入歌手/歌名/专辑仍能筛选（如 beat → Yesterday）。
4. T16：切换非缓存歌曲——播放页只有播放键转圈，进度条下没有“正在加载…”小字；失败时仍有失败提示+重试。
5. T17：发现页点搜索框——转场顺滑，转场结束后键盘弹出并聚焦，可连续输入（SearchFocus 用例通过）。
6. T18：《花海》等歌曲：一个源没有时走其它平台兜底（SearchRescue 含 alternates），候选前 3 条失败后继续验剩余候选，瞬态失败自动重试 1 次；403/429 不重试；重试/补搜不写搜索历史。
7. T19：歌手详情“显示更多”/歌手大全加载更多遇到瞬态网络失败自动重试 1 次（10s 首尝试 + 总 20s 预算内），不再直接“服务器暂时没响应”。
8. T20：搜索页 综合/歌名/歌手/专辑 为统一圆角容器内 4 段等宽分段条，选中朱砂胶囊 + onAccent 字，44pt 命中，浅/深色可读。
9. T21：从 BANNER 进网易歌单详情——歌曲数量与歌单总数一致（Demo 120/120；不再出现“已载入 10 首 / 共 20 首”），第 120 首可搜到；超过 1000 首仍有上限提示。
10. T22：下载页没有左侧导入按钮；三点菜单没有存储自检/补全进度；菜单里“导入本地文件”仍可用。
11. T23：下载页体积按最大适用单位显示（例 1500M→1.5 GB、25823M→25 GB；1MB→1.0 MB；0→0 B）。
12. T24：下载页不显示保存位置/路径；设置页保存位置仍可查看/修改。

## 4 状态行

- 2026-12-26 14:03：承接上一会话（旧会话 9 项已落码未验、3 项已定位未落码）；本会话新开 goal，确认旧会话已停。
- 2026-12-26 14:10：T18/T19（唯一共享 RetryPolicies/RetryRunner + SearchRescue alternates + 候选兜底验剩余 + 四类适配器接入）与 T21（NeteasePlaylistRemote 复用 + trackIds 补歌 + limit 1000 + Demo 120/120）并行落码完成；T15/T22/T24 的 UI 测试与 G33/G36 闸同步更新。
- 2026-12-26 14:25：本地验证全绿：Core 1740/0（基线 1723→1740）、适配器 31/0（基线 14→31）+ 假绿自检；G33/G36 闸与考试同步更新（G36 新增 R13 契约与红例、G33 移除下载头路径要求）；KB 新增 KB-0023/0024/0025/0026、更新 KB-0005（KB 共 26 张，`kb.py check` 通过）。
- 2026-12-26 14:35：本地 33 闸 + 33 考 66/66（355.1s）+ pbxproj + 旧线冻结通过。版本 bump 2.5.9 (12)；准备提交并触发 verify-fast / UI targeted / IPA。


- 2026-12-26 14:36：提交 `3d5cdc0d` 并推送 `fix/m811`；触发 verify-fast #35 / UI targeted #33（6 类 47 条）/ IPA #14。
- 2026-12-26 14:47–15:04：r14（2.5.9 (12)，IPA 6,796,879 B，sha256 `19238faa…`，audit 16/16，全能签安装成功）真机定向复验 T13–T24：T13 点行 600ms 内播放页已打开；T14 第 25 首《如愿》队列居中；T15 搜索「周杰伦」筛出歌曲、无歌手筛选按钮；T16 切《花海》650ms 截图只有播放键菊花、无加载小字；T17 搜索页自动聚焦键盘 + T20 四段条；T18 搜索《花海》正常播放；T19 周杰伦歌手页「显示更多」加载后续歌曲无报错；T21 首次仍「已载入 10 首 / 共 20 首」、下拉刷新后 20/20 完整；T22 菜单仅「导入本地音乐」；T23「25 GB」；T24 设置页保存位置保留。
- 2026-12-26 15:05：T21 根因 = 当日旧缓存 v1（旧版写入 10 首）被复用 → `DiscoverCacheKey.neteasePlaylistDetail` 升 `netease-playlist-v2-`；`DiscoverCacheTests`/`DiscoverRepositoryTests` 断言更新；G36 R13 锚点 + 红例；KB-0023 追加；Core 重跑 1740/0、G36 闸+考试通过。
- 2026-12-26 15:08：流程更新（老板授权）：`AGENTS.md` §0-C / `docs/knowledge/README.md` §0b–§0e / KB-0007 / skill §0-C / HANDOFF-TEMPLATE 写入「触发条件 / 免更新清单 / 判断权 / 流程位置」。KB 26 张（新增 KB-0023/0024/0025/0026，更新 KB-0005/0007）。

- 2026-12-26 15:24：UI targeted #34（run `51912959324`，head `82913a46`，6 类 47 条）= 45 通过 / 2 失败，均为测试脚本自身：工具栏 SwiftUI Menu 直接 tap 触发 kAXErrorCannotComplete(ScrollToVisible)；Settings 旧断言要求体积文案含 MB（空缓存现为 0 B）。测试-only 修复提交 `3840db66`（app 二进制不变）并推送，重跑 UI targeted #35（run `51921501732`，head `3840db66`）。
- 2026-12-26 15:18：r15（`82913a46`）真机复验 T21：首次进 BANNER 网易歌单即显示 20 首、无已载入行、滚到底第 20 首存在（`evidence/v3-M8-12/device/r15/`）；r15 IPA 6,797,131 B sha256 `02906724…`，主二进制 `a196f5cc…`，audit 16/16，CI IPA #15 成功。
- 2026-12-26 17:47：UI targeted #35（run `51921501732`，head `3840db66`，6 类 47 条）= **47 tests / 0 failures / `TEST SUCCEEDED`**（Downloads 11 / Discover 14 / Player 5 / SearchFocus 5 / Settings 4 / SystemSurface 8）；测试-only 提交，app 二进制与 r15（`82913a46`）相同。下一步：证据/README/manifest、独立裁判、发最终包 r15。
- 2026-12-26 18:15：独立裁判第五轮 **PASS（0 MUST_FIX）**；五轮过程（R1 README 指纹 / R2 HANDOFF 未终态 + files 重复 / R3 HANDOFF §4/§5 旧 HEAD / R4 judge_history 缺轮次 + §7 旧轮次 + residuals 耗时口径 → R5 PASS）均为 docs/evidence 自洽问题并逐条修复；manifest `judge`=PASS、`judge_history` 动态含 1–5 轮；最终包 r15 已安装真机并复验 T21；证据在 `evidence/v3-M8-12/`。

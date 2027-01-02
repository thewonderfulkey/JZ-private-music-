# HANDOFF · v3-M8-25 已交付 / v3-M8-26 进行中（T123 + T124）（2027-01-02 11:0x，branch fix/m811）

## 0 一句话状态
**M8-25 交付完成**：产品 `1df36063` / r71 = 2.5.27 (34)；GitHub Release **v2.5.27**（id `507147777`，唯一资产 r71 IPA 10,754,376 B sha256 `3bdeb057…77e4bfbf`）；双裁判 **round3 证据/功能 PASS**（`evidence/v3-M8-25/judge/verdict-evidence.json`、`verdict-functional.json`；历史 round1/2 在 `*-round*.json`）；`evidence/v3-M8-25/manifest.json` 474 files / 15 判据全 True；`fix/m811` 与 `main` 已推到 `74b4d21e`。**⚠ 台账里 T106–T110、T114、T116–T118、T120、T122 仍显示 doing（实际已全部完成并验证）：直接改 state.json 不生效（插件内存态覆盖），必须用 `handoff_tasks update` 逐项标 done（共 11 项，note 写 r71 录屏 + Release v2.5.27 + round3 双裁判 PASS + 证据 evidence/v3-M8-25）。** **T123 下载 tab 延迟**：老板已选口径 = 旧版原样（首屏 8 → 自动分块补到 80 → 滑到底 +24）；代码 WIP 已写（未编译 ICU/未跑 CI），见 §3。**T124 新 bug（老板 2027-01-02 11:0x）**：两首同名不同歌手的歌（86 系：Avid 瑞葵 / LilaS 等）概率性播放/收藏/下载成同一份音频，怀疑取流身份校验；已入台账，根因未定（初步假设见 §3.2）。

## 1 本轮目标与非目标
- 已完成：M8-25 收尾（round3 双裁判 PASS/Release/台账部分——见 §0 ⚠）。
- 进行中：T123 下载 tab 延迟（已实现大半）；T124 同名不同歌手取流串音（新，未开始）。
- 不做：识曲小卡；T102/T104；T119/T121（老板确认不是 bug，但 T124 说明其音频层另有真问题）；`ShareCopy.cardHint`「纸色卡片」文案（记下轮）。

## 2 任务台账（未完成项）
- [doing] **T123** 下载 tab 延迟 — 根因（旧版同型实测 + 代码）：v3 `DownloadsScreen` 把 681 行一次交给 `List` 首帧（无分页；每行 `.contextMenu`/`swipeActions`/`.id`）；旧版 v2.4.53（`41b90e20`）真机 perf 实测 80 行 t0→t1=507–813ms、maxGap 676–952ms，修法=首屏 8 行 + 每拍 +4 补到 80 + 触底 +24 + 懒挂载 + 去 `.id`；v3 重写丢失（`git log -S visibleLimit -- ios-v3` 空，KB-0018 旧能力未迁移）。**老板已选：旧版原样 8→80→+24**。已写（未提交）：`JZCore/DownloadPaging.swift`（唯一策略：firstFrame 8/fillTarget 80/fillChunk 4/pageStep 24、page/hasMore/nextLimit/nextFillLimit/restCount/shownCount/limitRevealing）、`JZCore/DownloadQueries.swift`（新增 `displayOrdered`：组序 active→completed→failed 的唯一展示顺序；`sortedAll` 是 failed 在 completed 前，不能直接当展示顺序）、`DownloadsScreen.swift`（`visibleLimit` 窗口渲染 + `pagedSections`/`pagedRow` + 底部 `DownloadLoadMoreRow`（onAppear 防重入自动加载 + 按钮）+ 首屏 `scheduleFill` 分块 + `onChange(query)` resetPaging + 定位先扩窗 + 去掉行级 `.id`（`scrollTo(item.id)`）+ `armedRows` 懒挂载 `.contextMenu`/`swipeActions`）、`DownloadRow.swift`（`showsSwipeActions` 参数默认 true）、`DownloadHeaderContainer.swift`（从 DownloadsScreen 拆出以满足 G06）、`DownloadSupportViews.swift`（`DownloadLoadMoreRow`，accessibility：`downloads.paging` / `downloads.loadMore`）、`App/DemoDownload.swift` + `AppContainer+Download.swift`（DEBUG+demo `JZ_DEMO_DOWNLOAD_COUNT=681` 大库夹具，默认仍 7 条）、`JZCoreTests/DownloadPagingTests.swift`（6 条测试，**WSL 实测 6/0 通过**：`wsl -d Ubuntu -- bash .tmp-m826/run_tests.sh` 或 `PATH=/home/zhou/swift/usr/bin:$PATH swift test --package-path ios-v3/Packages/JZCoreKit --filter DownloadPagingTests`）。计划 `docs/dev/v3-M8-26-plan.md`。
  - 下一步：① 编写 UI 用例（681 夹具）：首屏窗口/继续加载/搜索重置/全选仍是 681/定位远行/头部收缩回顶/左滑长按仍可用；记录点 Tab→首行耗时（决定是否要真机/模拟器 perf 测量）。② 在 macOS CI 编译验证（尚未编译 JZMusicUI/App！先派 verify-fast 或 ui-targeted 看编译错）。③ G36 闸加锚点+红例（分页策略常量只在 JZCore、DownloadsScreen 不得回退 `ForEach(model.sections)`、必须用 `DownloadListPaging`、继续加载行/懒挂载存在）。④ KB 新增（下载 Tab 首屏分页/旧能力未迁移，关联 KB-0018）。⑤ 版本 **2.5.28 (35)**（Version.xcconfig）+ CHANGELOG + README stats/基线（min_tests=2019+6=2025 起，以实测为准）+ evidence/v3-M8-26/（manifest/CI/证据/双裁判）+ fast-ipa 新包 **r72** + Release v2.5.28 + 发群/真机验证（老板手机离线，新包需老板装；先问老板或按以往流程发交付群）。⑥ 完成后台账 T123 标 done。
- [doing] **T124** 同名不同歌手取流串音（老板 11:0x 原话：「又发现一个bug，之前我们说过误报了一个bug，搜索结果两首看起来几乎一样的歌并不是同一首歌，歌手不一样，歌曲文件也不一样，于是搜藏页出现两首歌，但是本该有一首歌是瑞葵唱的，很明显的音色不同，但是会概率性的出现两个歌的歌曲文件是一样的。具体来讲就是搜索结果点击这两首歌有时会播放同一首歌，听起来是一样的，有时添加收藏后播放收藏的这两首歌还是一样的，有时下载下来听起来还是一样的……所以问题是不是出在了歌曲文件的校验上，如果歌曲文件校验准了，那么无论是收藏还是下载都是准的，你认为问题是什么，怎么修，我会放权给你，你可以查看ipa发布群中录屏」）。
  - 录屏：`tools/notify/inbox/01-02_104524_3539022848.mov.mov`（146s / 30fps / 540×1168，群消息 10:45，id om_x100b7cb20289c4a0b4f563d55692d8f；抽帧在 `.tmp-m826/t124-*.png`）。画面：收藏页 Avid QQ 04:10、LilaS QQ 04:05（SawanoHiroyuki[nZk]/たかはしほのか）、LilaS 网易 04:06（SawanoHiroyuki[nZk]/Honoka Takahashi）；点 QQ LilaS → 播 LilaS（QQ 98kbps）、点 网易 LilaS → 播 LilaS（网易 24行）听感一样；之后下载网易 LilaS 并播放。
  - **已证实缺陷（2027-01-02 11:2x，WSL 单测红→修）**：`IdentityEngine.singerMatches`（Identity.swift:127）只要两边歌手 token 有任意交集就判同一演唱者。测试 `testDifferentVocalistsUnderSharedProjectAreDifferentRecordings`（Avid：["SawanoHiroyuki[nZk]","瑞葵"] vs ["SawanoHiroyuki[nZk]","たかはしほのか"]，同标题、同专辑、时长 250/251）修前 `verdict` 返回 `.same(.exactTitle)`（红）。已改 `singerMatches`：token 集合相等或一方是另一方子集才算同一演唱者（保留 joined 包含做罗马音单 token）；**但 `verdict` 的 `bridgedByTitleAndAlbum`（同标题+同专辑 → 不同歌手也桥接）仍让此测试红**，尚未决定/改（需结合真实平台元数据：同专辑不同演唱者版本是否真实存在；以及跨平台歌手写法不同的合法桥接怎么保）。`SearchRescue` 搜索词只取 `seed.artists.first`（SearchRescue.swift:17），会召回到同企划其它演唱者版本；候选身份闸走同一个 `IdentityEngine.verdict`。
  - **下一步**：决定 bridge 规则（建议：两边歌手集合有冲突（非子集且非单 token 包含）时不桥接；或桥接要求时长差 ≤1s 且专辑非泛化；写红/绿测试）；给 SearchRescue 补「同名不同演唱者候选被拒绝」测试；检查 酷我/妖狐 metadata 适配器的身份闸（`searchesByMetadata` 腿）是否也走唯一 IdentityEngine；改完跑 JZCoreKit 全量 + JZDomainTests（SearchRescueTests/StreamEngineTests/SearchEngineTests）+ gates；与 T123 一起出 r72；KB 新增身份卡。**注意：T123 的 verify-fast 曾因 G01（DemoDownload 1_800_000_000 缺 `// gate-g01-ok`，已加）与 G13（缺 requirements 文档，已加 `docs/requirements/2026-01-02-下载Tab分页与同名歌曲取流身份.md`）失败，已修待重派 CI。**
  - **初步假设（未证实，必须先复现/取证）**：`IdentityEngine.singerMatches`（JZCore/Identity.swift:127-135）只要两边歌手 token 有任意交集就判「同歌手」；`singerTokens` 会去掉方括号内容（"SawanoHiroyuki[nZk]" → "sawanohiroyuki"），两首不同演唱者的歌共享作曲/歌手前缀时会被判 ≥ 同一录音；`IdentityEngine.verdict` 再用标题+时长（≤4s）放行。跨平台补源 `SearchRescue`/`StreamEngine.resolve`（StreamEngine.swift:108-155；`rescueTargets`、`resolveRescue`、`withSource(recording: alternate.seed.recordingRef)`）若把另一歌手的同题歌当补源候选，就会把同一份音频给两首不同歌（在线播放/收藏重放/下载都走同一 StreamEngine）。另需查：`StreamCandidate`（JZCore/Stream.swift）没有候选元数据，`StreamVerifier.admit` 只按时长/容器；`SearchMerge` 去重/身份（T95/W2）；`SearchRescue` 的候选身份闸；平台适配器（QQ/网易 mid 直取 vs 搜索）是否会把另一个录音的 URL 给进来；播放缓存 sidecar 身份（`cachedIdentity` 走 IdentityEngine）是否因此复用错歌。
  - 复核路径（老板：可查群录屏；T124 与该录屏相关）：先在单测里用 "SawanoHiroyuki[nZk]/瑞葵" vs "SawanoHiroyuki[nZk]/たかはしほのか"（同标题不同歌手）跑 `IdentityEngine.verdict` 看是否 .same；再查 SearchRescue 候选过滤与 StreamEngine rescue 是否过同一闸。修复方向（待定根因后）：身份判定必须区分「实际演唱者/主歌手」而不是任一共享作曲前缀；跨平台候选必须用平台候选元数据（标题+歌手+时长）过闸，不能只信请求 seed；无法确认身份就拒绝（不换源/不缓存/不下载错歌），并补结构化闸/单测（含多歌手/feat/合唱/罗马音/简体-繁体既有正当匹配不能误伤）+ KB。真机需新包（与 T123 一起出 r72 更省）。注意：**不许用特判/放宽时长/重试/缓存清空掩盖**；T119/T121「不是去重 bug」的结论仍成立（搜索两行都要保留），但播放/下载必须各播各的录音。

## 3 当前分支 / worktree / 状态
- 分支 `fix/m811`，HEAD `74b4d21e`（已 push 到 fix/m811 与 main）。**未提交改动（T123 WIP，未编译 ICU）**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/DownloadPaging.swift`(新)、`DownloadQueries.swift`、`ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/DownloadPagingTests.swift`(新)、`ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Download/{DownloadsScreen,DownloadRow,DownloadSupportViews,DownloadHeaderContainer(新)}.swift`、`ios-v3/App/{DemoDownload,AppContainer+Download}.swift`、`docs/dev/v3-M8-26-plan.md`(新)、`docs/dev/HANDOFF.md`。`ios-v3/JZMusicHelper.xcodeproj/project.pbxproj` 无需登记新文件？——**检查**：新文件 `DownloadHeaderContainer.swift` / `DownloadPaging.swift` 是 SwiftPM 包内源文件（JZCoreKit/JZMusicUI），包用目录自动收集，不需改 pbxproj；`DownloadPagingTests.swift` 同理。
- 版本 2.5.27 (34)（未 bump）；r71 已发群、老板已录屏核对；Release v2.5.27 已建；未做 r72。
- 手机离线在老板手里。

## 4 已验证据 / 判据（M8-25）
- CI verify-fast 121（logic 2019/0）、fast-ipa 71（head 1df36063 → r71 audit 17/17）、ui-targeted 108（19/21）+109（2/0）；本地 gates 66/66、kb 61 张、min_tests=2019；r71 真机录屏+锁屏截屏核对通过；双裁判 round3 双 PASS；Release v2.5.27 id 507147777；证据 `evidence/v3-M8-25/`（manifest 474 files / 15 判据）。
- 台账：T124 已新增（未完成 13 = T106–T110/T114/T116–T118/T120/T122（实际已完成待标 done，11 项）+ T123 + T124）。

## 5 允许改 / 未动 / 风险
- 允许改（T123）：下载页加载/渲染层（JZCore DownloadPaging/DownloadQueries、DownloadsScreen/DownloadRow/DownloadSupportViews、DEBUG demo 夹具、单测/UI 用例/G36/基线）；不改下载主流程/状态机/记录与文件语义、组序、播放/身份引擎；旧线 `ios/` 只读；不换 LazyVStack。
- 允许改（T124）：身份引擎/搜索补源/取流身份闸/下载选档身份闸 + 对应单测/闸/证据；不得改搜索去重口径把 T119/T121 两行合并掉（老板确认两首不同歌都要保留）；不得用放宽时长/重试/特判掩盖；影响面跨 Search/Stream/Download/Favorites 时先报。
- 必须处理的风险（已入台账）：T123 下载 tab 延迟（WIP）；T124 同名不同歌手串音（未修，老板新报，优先级高）。
- 备注：T122 暂停态 seek/锁屏拖动未真机复测（单测覆盖）；`ShareCopy.cardHint`「纸色卡片」遗留（下轮）；T78/T76/T90 历史缺口。

## 6 新会话第一件事（≤3 条）
1. `handoff_tasks update` 逐项把 **T106、T107、T108、T109、T110、T114、T116、T117、T118、T120、T122** 标 done（note：r71 录屏+Release v2.5.27+round3 双裁判 PASS+evidence/v3-M8-25/；别改 state.json，无效）。
2. T124 优先（老板新报严重 bug）：按 §2 的假设先做单测/夹具复现（IdentityEngine 断言 + StreamEngine rescue 用 fake 适配器复现同题不同歌手换源），确认根因后修 + 闸 + 证据；需要真机与新包时与 T123 合并 r72。
3. T123 收尾：先派 CI 编译（verify-fast/ui-targeted）看 SwiftUI 编译错 → 补 UI 用例/G36/KB/版本 2.5.28 (35)/证据 v3-M8-26/双裁判/Release；上下文 >65% 自动交接。

## 7 旧会话 goal 状态
- 本会话未新建 goal；上一会话 goal 已 paused；无并行活跃会话。

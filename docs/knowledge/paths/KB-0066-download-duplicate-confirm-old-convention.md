# KB-0066 · 重写丢失旧版「下载已存在先确认」约定：重复确认收口唯一规则 + IdentityEngine + 闸/测试

- **类型**：method
- **领域**：下载 / 身份判定 / 旧能力迁移 / 需求与验收（T130）
- **关键词**：下载已存在, 本地已有, 重复下载, 两份并存, 覆盖本地, 删旧再下, 已下载过, alreadyDownloaded, localDuplicate, duplicatePrompt, 旧版约定, 重写遗忘, 下载重复确认, T130
- **状态**：active
- **首次发现**：2027-01-02 20:20（老板：「旧版约定并实现过——点下载时若库里已有该歌，弹窗展示已存在歌曲的完整词条并问『是否还要下载』」；并要求反思为什么被遗忘入 KB）
- **关联**：KB-0018（旧能力未迁移）、KB-0063（身份两类）、KB-0064（实例 vs 一类）、KB-0065（心形热路径）；`ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadDuplicate.swift`、`DownloadEngine+Duplicate.swift`、`JZMusicUI/.../Download/DownloadDuplicateView.swift`；G18 锚点

## 现象（用户可观察）

- 老板 2027-01-02 20:20：v3 点下载已存在的歌（含歌名略差带括号、歌手名翻译写法）时，不再像旧版那样先展示**已存在歌曲的完整词条（封面、歌名、歌手、专辑、时长、音质/格式、大小）**并问「是否还要下载」；同一 TrackID 直接以 `.alreadyDownloaded` 结束，用户既看不到已有那份，也不能选「再存一份」或「删旧再下」。
- 旧版约定（只读参考，冻结旧线）：`ios/JZMusicHelper/Services/DownloadFlow.swift:104–137`（`duplicatePrompt`；`start` 先 `DownloadManager.localDuplicate(of:)`；`resolveDuplicate` keepBoth/replace/cancel）、`JZMusicHelperApp.swift:117–136`（confirmationDialog「本地已有《歌名》」+ 三按钮 + message）、`DownloadManager.localDuplicate(of:) = items.first { $0.status == .completed && FavoriteRules.isSameRecording($0.song, song) }`。
- v3 改前：`DownloadEngine.enqueue` 只按 `track.id` 查已有，无同录音检查；`DownloadPanel.phase` 无重复确认态。

## 取证

- 老板原话（会话 20:20）与 HANDOFF T130 台账条目；旧版代码行号见上。
- v3 改前代码：`DownloadEngine.enqueue`（`case .completed where !existing.fileMissing: return .alreadyDownloaded(existing.id)`）；`DownloadModel.panelPhase` 枚举无 duplicate 分支；G18 只防下载第二源、不防旧交互约定缺失。
- 修复后：`DownloadDuplicateTests` 16 条（红→绿：`Executed 15 tests, with 31 failures` → `16 tests / 0 failures`，日志 `.tmp-m827/t130-red.log` / `t130-targeted.log`）；WSL 全量 2067 / 0（`.tmp-m827/t130-swift-test.log`）；`run_all.py` 34 道闸 + 34 场考试 = 68 项全绿（`.tmp-m827/t130-gates.log`）；G18 新增 ⑤ 视图禁自判 ⑥ 锚点 + 考试红/绿样本。
- 设计口径（本轮）：查重 `DownloadDuplicateRules.matches` 只收「已完成且文件在」；同一 TrackID 也算已有；否则只调唯一 `IdentityEngine.sameRecordingExactTitle`（括号歌名、歌手别名/转写视为同一首；live/instrumental/不同歌手不算）；主条目=最近完成；`details` 缺项 nil 不编造；`plan(for:)` 取消 nil / 并存不删 / 覆盖删提示里列出的全部同录音已完成条目。
- 引擎入口：`DownloadServing.duplicateEntries` / `enqueueKeepingBoth`（新建新 DownloadID + `DownloadFileNaming.uniqueFileName` `(2)` 去重）/ `enqueueReplacingDuplicates(deleteIDs:)`（确认后先 `blockedByNetwork`、复核同录音、删旁车→音频→记录并回查、失败返回 `FailureCopy.downloadDuplicateDeleteFailedCode` 不新建下载）；既有 `enqueue` 语义、状态机、落盘格式未改。
- 界面：`DownloadModel.request` 查重 → `panelPhase = .duplicate(prompt)`（提示期不自动收起）；`DownloadPanel` 的 `.duplicate` 分支 → 新增 `DownloadDuplicateView`（`TrackArtwork` 封面 + 歌名/歌手/专辑/时长/音质格式/大小 + 三按钮 44pt，AX `sheet.download.duplicate.*`）；UI 用例 `DownloadDuplicateUITests`（`JZ_DEMO_DOWNLOAD_DUPLICATE=1` 夹具：播放页演示首曲 晴天/周杰伦/叶惠美/269s 与下载 seed 同录音）。

## 根因（为什么旧版约定被重写遗忘）

1. **旧交互约定没有进 v3 的需求/验收表**：v3 下载域围绕三档选择/低档确认/进度/验真/失败重试/分组重建；旧版入口里的「重复处理分支」不是主流程，没被列成 FR/判据。KB-0018 只要求「用户报障后对照旧线」，没要求**每个旧入口逐个分支对照**。
2. **同一能力两套身份口径**：旧版用 `FavoriteRules.isSameRecording`；v3 重建时换 `IdentityEngine`，下载入口只保留 TrackID 相等，旧语义没平移。
3. **闸只防第二源、不防约定缺失**：G18 管记录/进度/落盘唯一，管不到「已存在先确认」这种交互约定。
4. **旧代码在冻结旧线**：`ios/` 只读，重写时没把旧 `duplicatePrompt` 当必须迁移的旧能力核对；老板不提不会被想起。

## 有效解法

1. 规则收口：`DownloadDuplicateRules`（匹配/主条目/词条投影/动作路由）是唯一口径，只委托 `IdentityEngine.sameRecordingExactTitle`；视图/模型不另写判断。
2. 引擎入口收口：`DownloadServing` 的 `duplicateEntries` / `enqueueKeepingBoth` / `enqueueReplacingDuplicates`；`enqueueNew` 为唯一建项路径；并存新 id + 唯一文件名；覆盖先仅 Wi-Fi 检查、只删同录音已完成条目、失败可见且不新建。
3. 模型/面板：`panelPhase.duplicate(prompt)`；提示期 `panelItem == nil` 沿用「未真正开始下载不自动收起」；三按钮 44pt + AX 标识。
4. 测试/闸：`DownloadDuplicateTests` 16 条正反例；G18 ⑤ 视图禁调 `IdentityEngine`/歌名歌手比较、⑥ 锚点 + 红/绿考试；需求文档 `docs/requirements/2027-01-02-下载重复确认.md`（写明旧版约定与只读参考行号）。

## 防再犯

1. **旧版入口按「分支」对照**：列旧版下载/播放/收藏入口时，把确认/弹窗/失败/空态/重复处理分支一起列出来迁移（KB-0018 补充）。
2. **「已存在/重复/去重」一律先过身份引擎**：任何重复确认、覆盖、去重都走唯一 `IdentityEngine` + 单一规则；发现第二个判断入口先合并（一套引擎）。
3. **闸/测试钉住交互约定**：G18 T130 规则防视图另写判断与锚点丢失；`DownloadDuplicateTests` 钉住正反例与引擎语义；新下载入口必须经 `DownloadModel.request`（否则过不了查重）。
4. **需求文档写旧版约定**：明确「旧版已有这条约定（只读参考 + 行号）」，防止重写时丢分支。

## 检索提示

点下载没反应 / 已下载过 / 想再存一份 / 覆盖旧文件 / 本地已有 / 旧版会弹窗 / 下载重复确认 / 两份并存 → 先看这张。

# KB-0044 · 助眠钢琴（T80）：复用唯一歌单引擎只读取数 + 独立钢琴层接入 SleepEngine 混音/定时，只对当前/下一首发取流

- **类型**：rule
- **领域**：助眠 / 钢琴 / 歌单导入 / 混音
- **关键词**：助眠钢琴, 钢琴分类, 公开歌单, 白噪音叠加, 定时淡出, 只缓存当前下一首, 只缓存当前/下一首, SleepCategoryID.piano, SleepPianoCatalogStore, SleepPianoQueue, SleepPianoPlayerLive, SleepPianoCatalog, fetchPublicDraft, StreamTargets, 歌单导入, TTL, 缓存回退, 不单曲循环, 多源歌单, 换一批, nextBatch, 源配置指纹
- **状态**：active
- **首次发现**：2026-12-30
- **关联**：`docs/requirements/2026-12-29-助眠钢琴.md`、`docs/design/2026-12-29-助眠钢琴设计.md`、`docs/dev/v3-M8-23-plan.md` §17/§22、commit `1d30f273` / `5f3dee52` / `f8b0ce0f`、`evidence/v3-M8-23/t80-piano/`（多源/换一批：`evidence/v3-M8-23/t80-piano/multi-source/`）、单测 `SleepPianoRulesTests` / `SleepPianoCatalogStoreTests` / `SleepPianoEngineTests` / `PlaylistImportEngineTests.fetchPublicDraft`、G23/G26

## 现象（用户可观察）

- 助眠页原本只有 84 种环境音/白噪音，没有钢琴；老板要「自动获取公开助眠钢琴歌单、自动更新、不需要 token」，还要能和至少一路白噪音叠加、共用音量/30s 淡出/定时，在线取流且**只缓存当前/下一首**、不下载/不写标签。
- 助眠页需要新增「钢琴」分类入口，UI 与现有助眠页一致（同一套分类胶囊/音块/音量/定时样式），钢琴不能变成下载库/静态环境音。

## 取证（怎么确认为真）

- 需求门/设计（老板 2026-12-29 拍板 + 追加 3 条）：`docs/requirements/2026-12-29-助眠钢琴.md`、`docs/design/2026-12-29-助眠钢琴设计.md`；A1 只读探测 `evidence/v3-M8-23/t80-piano/summary.json`：网易 `12543759330`《【纯音乐】钢琴治愈助眠》匿名 GET 200 / trackCount 168，QQ `7796524496` 200 / payload 30 首。
- 代码事实：`PlaylistImportEngine.importLink` 会把结果写进用户 `Data/ImportedPlaylists.json`（不适用于内部精选源）；`SleepEngine` 的层/资产链路完全按静态 84 条 `SleepCatalog` + `SleepAssetStore`（下载/缓存+循环 mixer）设计；`PlaybackTarget(` 只允许在 `JZCore/Stream`、`JZDomain/Playback|Stream|Download` 构造（G23）。
- 本地判据：`verify.sh --core-only` 1910/0（基线 1892 → 1910；+18：规则/队列 6、快照仓 4、引擎 7、歌单只读取数 1），`verify.sh --gates-only` 66/66（G01/G06/G23/G26 等全过）；日志 `evidence/v3-M8-23/t80-piano/local-core.log`。
- 测试覆盖（零真实等待/零联网假件）：起播只 resolve 当前+下一首；播完自动下一首、末尾停钢琴层、白噪音继续；钢琴+白噪音共用 1/√n 等响度/音量/30s 淡出/定时保留态；暂停/恢复/关层淡出释放 owner；取流失败提示不拖垮白噪音；预热只刷歌单不占 owner；TTL 内不联网、过期刷新过滤落盘、失败/过滤为空保留旧快照且冷却期不自动重试；`fetchPublicDraft` 不写用户歌单。

## 根因（为什么）

- **不能复用 `importLink`**：它面向用户「导入我的歌单」，会做用户库校验/去重/截断/替换并原子写 `Data/ImportedPlaylists.json`；内部精选源直接调它会污染用户歌单库，属于把两个真值源混在一起。
- **不能把钢琴塞进静态目录**：`SleepCatalog` 是 84 条冻结环境音（G26 唯一目录、`SleepAssetStore` 下载/缓存/循环 mixer）；动态歌单曲目没有静态 `/sounds/` 路径，也不该进下载库；塞成第 85 条会破坏目录契约与「不下载」口径。
- **钢琴是动态层但有同一套混音语义**：需要与白噪音共享 phase/等响度 trim/单层音量/主音量/30s 淡出/定时保留/暂停恢复/让位，所以必须在唯一 `SleepEngine` 里作为一层接入，而不能另起一套音量/定时/混音。
- **取流目标/缓存口径**：只对当前+下一首调用唯一 `StreamEngine.resolve`（它异步落播放缓存）；若自动前进时再 resolve 一次当前曲会重复请求，所以预取要存住并在前进时复用；旧曲目留在共享播放缓存由既有 LRU 管理（不整单批量下载）。

## 无效/错误尝试（避免重走）

- 用 `PlaylistImportEngine.importLink` 取精选钢琴歌单 → 会写用户 `ImportedPlaylists.json` 并出现在「我的歌单」；改为新增只读 `fetchPublicDraft`（走同一短链解析/适配器，但不入库/不发进度/不改快照，互斥 busy）。
- 把「助眠钢琴」做成 `SleepCatalog` 第 85 条/新环境音 → 会被 `SleepAssetStore` 当静态环境音下载并循环播放，违背「只缓存当前/下一首」；改为独立 `SleepPiano*` 层状态 + 非循环 `AVPlayer` 端口。
- 在 `SleepEngine+Piano.swift` 直接写 `PlaybackTarget(...)` → G23 红；改为 `JZDomain/Stream/StreamTargets.swift` 的唯一 `StreamTargets.target(for:)`（复用 `DownloadRecordCodec.displayTrack`，不另写映射）。
- 自动前进时重新 `resolve` 已预取的下一首 → 单测出现 `["T1","T2","T2","T3","T3"]` 重复请求；改为预取结果按 TrackID 存住复用（仍只在当前队列下一首匹配时生效）。
- 在 Domain/Sleep 里写 `URL(string:)`/`Task.sleep`/`Timer`/`MediaCacheLive(` → G26 R2/R3/R6 红；歌单链接只是配置字符串（交给唯一 PlaylistImportEngine 识别），播放器在 `JZAudio/Sleep`，不碰会话/调度。

## 有效解法（现在怎么做）

- **取数**：`SleepPianoCatalog` 只放 1 个初始精选源（网易 `12543759330`，`curated=true`）；`SleepPianoCatalogStore` 落盘 `Data/SleepPiano.json`（`JSONFileStore` 信封），TTL 24h（`SleepPianoPolicies.refreshInterval`），进页/切到钢琴/首次点开时刷新；失败/空/过滤后为空保留旧快照；失败冷却 1h 内不自动重试；通过 App 注入的 `PlaylistImportPianoFetcher` 调 `PlaylistImportServing.fetchPublicDraft`（唯一引擎，不写用户导入库）。
- **过滤/队列纯规则**：`SleepPianoRules` 按时长 45s–12min、负关键词（Live/Remix/伴奏/DJ… ASCII 整词避免 Alive 误伤）、去重、`curated` 信任歌单主题（非精选源还需正关键词）过滤；`SleepPianoQueue` 顺序/随机（确定性 LCG 可测洗牌，切换保持当前曲、随机不立即重复），末尾 `advance()` 返回 false = 停钢琴层不循环。
- **引擎层**：`SleepEngine` 新增 `pianoActive/Preparing/Live/Sounding/Envelope`、`pianoQueue/current` 与 `pianoPrefetchedAudio`；`activeLayerCount = 白噪音层 + 钢琴层`，所有等响度/音量/淡出走既有 `SleepMixRule`/`FadePlanner`/`master`/`envelope`/`SleepTimerState`；`pause/pauseInternal/resumePlayback/yieldToMusic/finishTimerStop/finishIdle/resetMix/tick/publishNowPlaying` 都同步处理钢琴（定时停保留 active/队列，恢复时重新取流命中缓存；播完末尾停层但白噪音继续）。
- **取流/播放**：当前曲和下一首各调用一次 `StreamServing.resolve`（`StreamTargets.target(for:)`；当前+下一首上限；预取结果复用不重复请求）；`SleepPianoPlayerLive` 用单个 `AVPlayer` 非循环播放（带 `ResolvedAudio.headers`，播完/失败发事件），不配置会话/不写锁屏/不使用定时器；取流失败提示（离线/源不可用专用文案在 `FailureCopy`）并停钢琴层，白噪音不受影响。
- **UI**：`SleepCategoryID.piano` + 9 分类（静态 84 条不变）；`SleepPianoTile`（复用 SleepTile 同款 52 色块/迷你滑杆/音量弹层样式，无下载徽标/无整类下载入口）、`SleepPianoControls`（当前曲/下一首/顺序随机/位置）、`SleepPianoSheet`（同款弹层：滑杆/当前曲/下一首/模式/开关）；混音条摘要/层数把钢琴层计入；文案统一 `SleepCopy`、失败文案 `FailureCopy`。

## 防再犯（闸 / 结构约束）

- G26：助眠第二套目录/源/混音/调度/资产/文案/URL 禁止（钢琴不新增 `SleepSound(`、不在 Domain/Sleep 构造 URL/AVFoundation/FileManager/URLSession/UserDefaults/Task.sleep；文案只引用 `SleepCopy/FailureCopy`）。
- G23：`PlaybackTarget(` 唯一允许在 Stream/Playback/Download 层；钢琴曲目 → 目标统一走 `StreamTargets.target(for:)`（复用 `DownloadRecordCodec.displayTrack`）。
- G01：所有阈值/时长窗口/冷却/队列参数在 `SleepPianoPolicies`（Policies 目录），不在调用点内联数字。
- 单测：`SleepPianoRulesTests`（过滤/队列/不循环/随机不立即重复）、`SleepPianoCatalogStoreTests`（TTL/失败回退/冷却/落盘/过滤空回退）、`SleepPianoEngineTests`（起播只取当前下一首/播完自动下一首+末尾停/共用音量淡出定时/retained 恢复/暂停恢复+关层/失败不拖垮白噪音/预热/跳过+模式）、`PlaylistImportEngineTests.testFetchPublicDraftDoesNotWriteUserPlaylists`。
- 后续扩展约束：新增歌单源只加 `SleepPianoCatalog.sources` 配置且先过人工精选/A1 只读探测（不自动抓取/不绕过 403/429）；多源/换一批见下节（2026-12-30 已落码）；自定义组合包含钢琴、锁屏下一首不在需求文档，未做且不默认真加（待老板另行拍板）。

## 检索提示（下次遇到什么先看这张）

- “助眠里加钢琴/钢琴歌单/钢琴分类/钢琴怎么和白噪音一起响/钢琴只缓存当前下一首/钢琴播完就停/钢琴 TTL 刷新/钢琴歌单取不到/钢琴为什么不是环境音目录” → 先看这张。
- 相关：`docs/dev/v3-M8-23-plan.md` §17（本轮允许改/判据/历史查重）、`evidence/v3-M8-23/t80-piano/`。

## 2026-12-30 口径变更（T86）：钢琴层改为列表循环

- 老板原话：“助眠模式的钢琴层，最后一首播完现在是停下，但是我不希望停下除非手动停，因此可以改为列表循环”。
- 口径：`SleepPianoQueue.next` 末首的下一首=开头；`advance()` 末首回绕到 0（空队列仍 false）；顺序/随机都列表循环，不单曲循环；只有用户手动关闭/手动停、定时到点、失败或空歌单才停钢琴层。旧“清单播完停钢琴层”被本小节取代（需求/设计已同步）。
- 证据/测试：`SleepPianoRulesTests`（顺序末首回绕/单曲 next 自身）、`SleepPianoTests`（末首播完回绕第一首并继续、手动跳到末尾回到开头）；`SleepEngine+Piano` 仅在 `advance()` false（空队列/资源无效）时 `turnOffPiano`。

## 2026-12-30 多源 5 歌单 + 换一批（T80 续做）

- **精选源（5 个，均 `curated=true`，匿名只读 200）**：网易 `12543759330` / `9390820200`、QQ `7796524496` / `6995718306`、酷狗 `8873779`（探测见 `evidence/v3-M8-23/t80-piano/multi-source/`；3 新目标各 1 次 GET + 酷狗同目标 info 第 2 次，顺序、不重试、无登录）。
- **源配置指纹 = 快照新鲜度的一部分**：`SleepPianoCatalog.fingerprint`（全部源 id 顺序拼接）写入 `SleepPianoSnapshot.sourceID`；`refreshIfNeeded` 只在「指纹一致 + TTL 24h 内」复用，配置增删源后即使未过 TTL 也重拉（旧单源快照升级即重拉，离线失败则回退旧快照并冷却）。**不要只用 TTL 判断新鲜**，否则新增源最长 24h 不生效。
- **多源刷新语义**：按 `SleepPianoCatalog.sources` 顺序串行 **每源 1 次** 唯一 `fetchPublicDraft`（不并发/不重试）；每源各自过滤；合并用 `SleepPianoRules.merge`：按第 N 首轮询交错（各源都有机会进快照）→ TrackID + 唯一 `IdentityEngine.verdict` 录音身份去重 → 截断 `maxTracks=200`；部分源失败跳过该源仍保存成功源；**全部失败/过滤后为空**保留旧快照 + 冷却 1h；**任一源 403/429（`ImportFailureCode.rateLimited` 或 httpStatus）立即中止本轮并冷却**（不换方法重试）；本地 `busy`/取消整轮中止且**不冷却**。`sourceID` 记完整配置指纹，部分失败也算本轮已刷新，TTL 内不反复打。
- **换一批**：`SleepPianoPolicies.batchSize=60`；`SleepPianoQueue.nextBatch` 在当前 `order` 内跳到 `((position / batch) + 1) * batch`（到尾回 0）；池不足两批退化为 `advance()`（下一首）；单曲/空池返回 false 不操作；**不重新拉歌单**。`SleepEngine.pianoNextBatch` 复用与下一首/播完同一个 `movePiano`（先算新队列、真前进才停旧播放器→取流，只对新当前+下一首 resolve）。UI 在钢琴状态行与弹层各有一个「换一批」。
- **验证**：`SleepPianoRulesTests` +3、`SleepPianoCatalogStoreTests` +5、`SleepPianoEngineTests` +1（Core 1933→1942，0 失败）；gates 66/66；CI verify-fast #95、fast-ipa #52（r52）；真机 r52：进页刷新 5 源 200 首（netease 111 / qq 63 / kugou 26，前 5 首交错来自 5 源），1/200→61/200→121/200 两次换一批且与大雨两层共存，`SleepPiano.json` mtime 不变、Media 缓存每次只新增当前+下一首 2 首；Downloads/ImportedPlaylists 未变。证据 `evidence/v3-M8-23/t80-piano/multi-source/`。
- **不做（老板 2026-12-30 17:29 拍板暂不做，T80 按需求收口）**：自定义组合含钢琴、锁屏下一首（不在 `docs/requirements/2026-12-29-助眠钢琴.md`）。

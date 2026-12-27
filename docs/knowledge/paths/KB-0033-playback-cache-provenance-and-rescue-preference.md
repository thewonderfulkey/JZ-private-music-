# KB-0033 · 星晴信息对却播到伴奏：补源取了第一个过闸候选 + 播放缓存 sidecar 用目标身份自证

- **类型**：bug
- **领域**：取流 / 跨平台补源 / 播放缓存 / 身份闸
- **关键词**：星晴, 伴奏, 播到伴奏, 信息对音频错, 跨平台补源, SearchRescue, 补源顺序, 时长差, 播放缓存, sidecar, MediaCacheSidecar, cachedIdentity, sourceRecording, sourceTrack, 身份自证, 缓存身份, 4:15, 4:19, qq.luoyue, netease_186149, schemaVersion
- **状态**：active
- **首次发现**：2026-12-27
- **关联**：`JZCore/Stream.swift`（`ResolvedAudio.sourceRecording/sourceTrack`、`StreamRejecting`）、`JZDomain/Stream/StreamEngine.swift`、`JZDomain/Stream/SearchRescue.swift`、`JZMusicAdapters/Sources/JZAudio/MediaCacheFiles.swift`、`MediaCacheLive.swift`、`JZCore/Policies/StreamPolicies.swift`（`playbackCacheSidecarSchema`）、单测 `SearchRescueTests.testRescuePrefersDurationClosestCandidateOverAccompanimentVariant`、`StreamEngineTests.testRescueAudioCarriesAlternateSourceAndCacheStoresIt`；KB-0027（预取）、KB-0018（旧能力未迁移）

## 现象

- 老板 2026-12-27 晚：播放周杰伦《星晴》，封面、歌名、歌手、专辑都是对的，但实际放出来是《星晴》伴奏。
- 只读快照：`RecentPlays.json` 第一条 = 星晴 / 周杰伦 / album Jay / 259.4s / `id.platform=netease, raw=186149`；`PlaybackSnapshot` index 709 当前曲也是 `netease:186149`，播放中的 duration=255.37s（不是 259.4s）；点击后 `音源详情` 后端显示 `qq.luoyue`（说明 NetEase 本平台失败，走了跨平台补源）。

## 取证

- 设备只读拉取（未联网探测）：
  - `Library/Caches/Media/netease_186149.mp3` = 4,086,431 B，ffmpeg 实测 **Duration 00:04:15.36 / 128 kbps / encoder Lavf56.41.100**；
  - 同 key 的 `netease_186149.json`（旧 sidecar）= `{"artists":["周杰伦"],"title":"星晴","album":"Jay","versionClass":"studio","duration":259.4,"savedAt":"2026-12-27T13:22:10Z"}`；
  - 目标/当前曲 `星晴` 时长 259.4s、官方 API/播放快照元数据正确；本地导入文件 `周杰伦 - 星晴 2.flac` 实测 4:19.40（259.4s），与备份 `周杰伦 - 星晴.flac` sha256 相同（`b754fcf1…`），但 `LocalAudioLocator` 对 `netease:186149` 不命中（`2` 只是导入重名序号，不是版本号）。
- 复现对照：只读删除 `netease_186149` 缓存并重新点播，SourceSheet 显示后端 `qq.luoyue`、321 kbps MP3、时长 4:19.40；新缓存 10,378,741 B、LAME3.99r、320 kbps、4:19.40（正确时长），说明旧缓存就是**此前某次跨平台补源选中的错误候选**。
- 代码事实（修复前）：
  - `SearchRescue.rescueTargets` 按 `outcome.songs + alternates` 原顺序返回所有过闸候选（exactTitle/歌手/≤12s）；`StreamEngine.resolve` 逐个 `for alternate in targets`，**第一个 resolve 成功就 return**。259.4s 的目标与 255.36s 的伴奏候选差 4.04s，仍过 12s 补源闸，若它排在搜索顺序前面就会先成功。
  - `MediaCacheLive.store` 写 sidecar 用 `target.seed.recordingRef`（目标星晴 259.4s），不是实际候选的来源身份；缓存读取时 `IdentityEngine.verdict(target, sidecar)` 实际上是目标与自己比，永远通过。即使候选是 QQ/Kuwo 的错版，也会被永久洗成 `netease:186149` 的“正确缓存”。

## 根因

- **跨平台补源没有按证据强度选候选**：只看“过了身份闸 + 谁先 resolve 成功”，不看时长差；同一首歌的伴奏/错版与正版元数据同名歌手，时长差 4s 仍落在 12s 补源容差内。
- **播放缓存把目标身份写进 sidecar**：缓存复用身份复核是自我指涉（目标 vs 目标），等于没有复核；一旦错源落盘，后续播放永远从缓存拿错音频。网络成功还把 `ResolvedAudio.identity` 硬编码为 `.same(.exactTitle)`，SourceSheet 的“同一录音”也掩盖了来源。
- 旧线相关教训（v2.4.117：《众》串到《侧脸》）已经立过“身份排在音质/缓存前 + 缓存带真实匹配身份”的口径；v3 重写时丢了这两道。

## 无效/错误尝试（避免重走）

- 不要靠「在 View 层把歌名带伴奏字的过滤掉」或按 `星晴` 加特判：假伴奏的元数据一个字都不差，必须让**补源排序 + 缓存来源身份**在唯一引擎里成立。
- 不要只清一次缓存：若 sidecar 继续写目标身份，下次补源还选错就会再次固化（本轮旧文件在删除缓存后重解析才恢复正确）。
- 不要把 12s 补源容差直接改成 0：“跨平台同录音的元数据时长常有几秒差”；正确做法是**保留闸，但按真实候选时长差排序，优先 0s 差的**。

## 有效解法（现在怎么做）

1. **补源候选按证据排序（`SearchRescue`）**：在过 `IdentityEngine.verdict(..., tolerance: DurationTolerance.crossPlatformRescue)` 后，按候选与目标 `RecordingRef.duration` 的绝对差升序（无时长排最后）；相同时按身份证据强度 `exactTitle > albumDuration > containedTitle > similarTitle`；再按原搜索顺序稳定排序。`StreamEngine` 仍按排好序的 alternates 依次 resolve，但不再“搜索第一个成功就赢”。
2. **缓存记录真实来源（`MediaCacheSidecar` schema v2）**：
   - `ResolvedAudio` 新增 `sourceRecording: RecordingRef?`、`sourceTrack: TrackID?`；`StreamEngine` 在本平台成功时写入本平台 seed 的来源身份，在跨平台补源成功时写入**候选 alternate** 的来源身份/TrackID（不是目标 seed）；`MediaCacheLive.store` 用 `audio.sourceRecording ?? target.seed.recordingRef`、`audio.backend`、`audio.sourceTrack?.key` 写 sidecar；
   - `SchemaVersion` 必填（`StreamPolicies.playbackCacheSidecarSchema = 2`）：旧版无来源身份的 sidecar 解码失败 → `cachedIdentity` 为 nil → 缓存不复用（与旧线“升级清空旧无身份缓存”一致；离线旧缓存失效是已知代价）。新 sidecar 命中时 `IdentityEngine.verdict(target.seed.recordingRef, cachedIdentity)` 真正用候选身份（错版 255.36 vs 259.4 差 4.04>4 → 拒绝）。
3. **取流成功可定位**：`StreamEngine` 记录 `stream.resolved target=… stage=platform|rescue backend=… source=… sourceDuration=… kbps=… container=… bytes=…`；缓存身份不通过记 `stream.cache-reject … reason=identity`；SourceSheet 仍显示后端（补源时是 `qq.luoyue` 等，可一眼看出）。
4. 注意：本轮不动 `LocalAudioLocator` 的按 TrackID 精确匹配口径；本地导入文件 `星晴 2.flac` 与 `netease:186149` 不是同一 TrackID，不参与这次远端点播。

## 防再犯（闸 / 结构约束）

- 单测（`JZCoreKit` 1817/0）：`SearchRescueTests.testRescuePrefersDurationClosestCandidateOverAccompanimentVariant` 固定 255.36s 坏候选排在 259.4s 正确候选前时，返回顺序必须 QQ 正确候选在前；`StreamEngineTests.testRescueAudioCarriesAlternateSourceAndCacheStoresIt` 断言补源成功后 `audio.sourceRecording == alternate.seed.recordingRef` 且落缓存 audio 仍带来源身份；原 `testRescueMergesAlternatesDedupesAndKeepsIdentityGates` 顺序更新为时长更接近者在前。
- 结构约束：缓存 sidecar 的 schema 不带来源身份即解码失败；`ResolvedAudio.sourceRecording` 是缓存 sidecar 的唯一身份来源；`MediaCacheLive.store` 禁止再用 `target.seed.recordingRef` 作为首选身份；`StreamEngine` 补源返回必须先用 `withSource(recording: alternate.seed.recordingRef, track: alternate.seed.trackID)` 再缓存。
- 真机复验：最终包上清掉 `netease_186149` 缓存 → 最近播放点《星晴》→ SourceSheet 后端 `qq.luoyue`、时长 4:19.40；导出的诊断应有 `stream.resolved target=netease_186149 stage=rescue backend=qq.luoyue source=… sourceDuration≈259`；新缓存 sidecar 应有 `schemaVersion=2`、真实来源、backend；再次播放应 `stream.cache` 且音频仍 4:19.40；旧错版缓存（4:15.36）不再被加载。

## 检索提示（下次遇到什么先看这张）

- 「封面/歌名对但播放是伴奏/翻唱/其他版本」「跨平台补源选错」「缓存永远播错」「重新下缓存才好」「SourceSheet 身份结论写着同一录音」→ 先看这张。
- 排查顺序：先只读查 `Library/Caches/Media/<platform>_<id>.json` + 音频 ffmpeg Duration；再清缓存点播看 SourceSheet 后端；最后对照 `SearchRescue` 候选时长排序与 `MediaCacheSidecar` 来源身份。

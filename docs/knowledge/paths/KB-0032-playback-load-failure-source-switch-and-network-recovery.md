# KB-0032 · 下一首偶发加载失败：播放装载层没有同曲换源/离线恢复，失败后只能人工重试

- **类型**：bug
- **领域**：播放引擎 / 取流 / 预取 / 离线恢复
- **关键词**：下一首加载失败, 切歌失败, 点下一首要重试, 预取直载失败, 加载失败, AVPlayer 装载失败, 同曲换源, bad source, SourceBlacklist, StreamRejecting, setRejectedURLs, prefetch 失败重试, 离线恢复, 网恢复自动续播, FR-SRC-007, FR-SRC-008, PlaybackEngine, loadFailed
- **状态**：active
- **首次发现**：2026-12-27
- **关联**：`JZCore/PlaybackReducer.swift`（`loadFailed`）、`JZDomain/Playback/PlaybackEngine.swift`、`JZDomain/Stream/StreamEngine.swift`、`JZMusicAdapters/Sources/JZAudio/NetworkStatusLive.swift`、`JZCore/StreamRules.swift`（`SourceBlacklist.rejectedURLs`）、`JZCore/Stream.swift`（`StreamRejecting`）、单测 `PlaybackReducerTests.testResolveFailedAfterAudioLoadedReResolvesSameSongAndBlacklistsSource`、`testResolveFailedOfflineDoesNotSwitchSource`、`PlaybackEngineTests.testLoadFailureReResolvesSameSongExcludingBadSource`、`testLoadFailureGivesUpAfterMaxSourceSwitches`、`testPrefetchedAudioLoadFailureFallsBackToFreshResolve`、`testOfflineFailureAutoRetriesSameSongWhenNetworkRecovers`；需求 FR-SRC-007/FR-SRC-008/FR-PLAY-006；旧线 `ios/JZMusicHelper/Services/AudioPlayer.swift`（rejectSource / switchSourceWithinSong）

## 现象

- 老板 2026-12-27 晚：在播放页点「下一首」仍**偶发加载失败**；之前提过、没完全改好；期望**不需要人工重试/刷新**。
- 对照旧线：旧 `AudioPlayer` 在 item 装载/播放失败时会 `rejectSource → switchSourceWithinSong`（同曲最多换 3 条源）；离线失败后网络恢复会自动续播同一首。v3 重构把取流做完就当成一定能播，丢了这两条恢复路径。

## 取证

- 代码事实（修复前）：
  - `PlaybackEngine.perform(.load)` 捕获 `audio.load` 抛错后直接发 `.resolveFailed(generation, failure)`；`PlaybackReducer.fail()` 对 `.userTap`（`.command(.next)` 也标成 `.userTap`）直接 `.failed` 停住，只能点重试。
  - `PlaybackReducer` 的 `SourceBlacklist` 只被 `begin/reset`，全仓库生产代码没有任何 `add/contains/exhausted` 调用；`StreamEngine` 不看黑名单；`ResolvedAudio` 没有坏源排除入口。
  - `.prefetchFailed` 不检查 `RetryPolicies.isRetryable`，连 `.noSource`/403/429 也立刻再预取一次（与红线不一致）。
  - `NetworkStatusPort` 只有 `isOffline()`，没有状态变化事件；`failed(.offline)` 后只能等用户点重试；`FailureCopy` 也写「等网恢复后重试」。
- 相关历史（0-B）：KB-0027/T33 只修了「预取只规划不消费」，KB-0028/T32 只修同曲复用；没有播放装载失败的恢复路径。旧线同曲换源证据：`ios/JZMusicHelper/Services/AudioPlayer.swift` `rejectSource`/`switchSourceWithinSong`。方案/实现记录见 `docs/dev/v3-M8-15-plan.md` T46。
- 现有设备诊断没有 T46 的播放现场（`diagnostics-r24.json` 200 条被 T43 import 日志占满）；因此新增了 `playback.resolve.start/ok/fail`、`playback.load.start/fail`、`playback.audio-failed`、`playback.failure … badSources=…`、`playback.retry-on-network`、`stream.exclude-sources` 字段便于下一轮定位。

## 根因

- **取流成功 ≠ 能播**：v3 在 `StreamEngine` 给出 `ResolvedAudio` 之后没有任何「播放器装载失败 → 同一首换源」的闭环；`SourceBlacklist` 是死数据。手动下一首被当作「用户亲手点的歌」，失败后停住并显示重试，用户只能人工点。
- **预取直载路径**（T33）继承同一缺口：预取 URL 过期/装载失败时直接失败，不会回退重新取流。
- **离线恢复没迁入**：`NetworkStatusPort` 只有轮询 `isOffline()`，没有变化事件；离线失败后网恢复不会自动重试同一首（FR-SRC-008 未实现）。
- 次要但同源：`perform(.load)` 未做 generation 守卫，旧代 load 迟到可能污染新歌；`.prefetchFailed` 无条件重试越过 `RetryPolicies` 红线。

## 无效/错误尝试（避免重走）

- 不靠「把重试次数调大 / 失败文案延迟显示 / 给离线加定时器轮询」掩盖；这些都不满足 §0-D「症状掩盖 = FAIL」。
- 不在 View 层给 `下一首` 加特判重试；必须走 reducer/唯一引擎。
- 不把 `.command(.next)` 的 `startIntent` 改成 `.autoNext` 来绕过失败：会改变 FR-PLAY-006「用户点的歌不自动跳」口径，既有测试也钉着 `.userTap`。本次不动意图口径。

## 有效解法（现在怎么做）

1. **装载失败 → 同曲换源闭环（FR-SRC-007）**：`PlaybackReducer` 收到 `.resolveFailed` 时，若 `state.resolved != nil`（说明已拿到音频、失败发生在装载/播放阶段，含预取直载），进入 `loadFailed`：
   - 把失败 URL 记入当前曲 `SourceBlacklist`；403/429/offline/cancelled 不换源，直接按既有失败口径；
   - 未到 `StreamPolicies.maxSameSongSwitches`（3）时清 `resolved`、回 `.resolving`、递增 generation、发 `.resolve`（同一 index，不换歌，不显示失败页）；
   - 到上限才回到原 `fail()`（点行仍停在该首，自动续播按既有跳过规则）。
2. **坏源只有一套真源**：新增 `StreamRejecting.setRejectedURLs(_:for:)`；`PlaybackEngine.beginResolve` 把 reducer 的 `state.blacklist.rejectedURLs(for:)` 交给 `StreamEngine`；`StreamEngine.gatherCandidates` 统一过滤这些 URL 后再验真。空集合会清空（黑名单重置时同步）。`StreamEngine` 本身保留每个 TrackID 的已排除集合，重解析同一首不会再次选到刚失败的源。
3. **预取直载失败自动回退**：预取在 `startWithPrefetchedAudio` 后同样处于 `.loading + resolved`，失败走同一个 `loadFailed`，旧 URL 拉黑后重新取流；不需要用户点重试。
4. **离线失败后网恢复自动续播（FR-SRC-008）**：新增 `NetworkReachabilityObserving.offlineChanges()`；`NetworkStatusLive` 用 NWPathMonitor 状态变化广播（订阅先拿到当前状态）；`PlaybackEngine.start()` 订阅，当状态从离线转在线且当前 `.failed(.offline)` 时自动发 `.command(.play)`（走唯一 `retry()` 口径），日志 `playback.retry-on-network`。
5. **代次守卫与预取红线**：`.load` effect 执行前后校验 `generation == state.generation`，防止迟到的旧代装载覆盖新歌；`.prefetchFailed` 只对 `RetryPolicies.isRetryable` 的瞬态失败重试一次，`.noSource`/403/429/cancelled 立即置 failed。
6. **可定位诊断**：`playback.resolve.start/ok/fail`、`playback.load.start/fail`、`playback.audio-failed`、`playback.failure … badSources=…`、`playback.retry-on-network`、`stream.exclude-sources`。不记录完整签名 URL；只记曲目 key / backend / origin / 原因码 / 坏源数量。

## 防再犯（闸 / 结构约束）

- 单测（`JZCoreKit` 1817/0）：`PlaybackReducerTests` 覆盖装载失败自动重新 resolve、同曲不换歌、黑名单计数、离线/403/429 不换源、预取失败只重试瞬态、3 条源耗尽后停；`PlaybackEngineTests` 覆盖真实引擎「第一条源 load 失败 → 推黑名单 → 第二条源恢复播放」「3 条源耗尽」「预取直载失败回退 fresh resolve」「离线失败网恢复自动重试同一首」；`StreamEngineTests` 覆盖 URL 被排除后不再嗅探/返回 noSource。
- 结构约束：`SourceBlacklist` 是坏源唯一真源，`StreamEngine` 只接收当前曲排除集合（`setRejectedURLs` 空=清空），不再有第二套黑名单；`ResolvedAudio` 不可省略真实来源（T47 卡）。
- 真机复验要点：最终包上播放 `星晴` / 切歌观察 `stream.resolved`/`playback.load.*`/`playback.failure` 日志；弱网/离线→恢复应看到 `playback.retry-on-network` 自动续播，不需要点重试；具体证据路径见 `evidence/v3-M8-15/device/`。

## 检索提示（下次遇到什么先看这张）

- 「点下一首失败 / 偶发加载失败 / 预取失败 / 要人工重试 / 点重试才能放 / 断网恢复不自动播 / 预取 URL 过期 / 换源没生效」→ 先看这张；检查 `PlaybackReducer.loadFailed`、`StreamRejecting`、`PlaybackEngine.subscribeNetwork`、`prefetchFailed` 的瞬态判定。
- 如果用户报「点歌失败不该自动跳」：那是 FR-PLAY-006 的另一面，别把 `loadFailed` 的同曲换源改成自动换歌。

## 2026-12-30 补充（T87）：解析阶段（未 resolved）`noSource` 的自动重试

- 新发现：T46 只覆盖“已有 resolved 后装载/播放失败”的同曲换源；解析阶段 `resolveFailed(.noSource)` 仍直接停失败页（T46 记录中的残余）。
- 真机 r47 复现：B 站榜行《海阔天空》在切歌瞬间 + T84 曲风外部补全并发时 8s 内 `stream.nosource` → 页面显示“重试”；再点同一首（标签已缓存）秒播。详见 `KB-0047`。
- 追加修法：`PlaybackEngine` 对解析阶段 noSource/timeout/decodeFailed/5xx 做 1 次 800ms 退避的同曲自动重试（用户主动点 / 未 resolved / 同代次；403/429/离线/取消/身份拒绝不重试）；标签补全等进入 playing/paused 才发外部请求。阈值 `PlaybackPolicies.maxResolveRetries` / `resolveRetryDelay`。
